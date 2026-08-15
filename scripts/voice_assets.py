#!/usr/bin/env python3
"""Author, validate, approve, and sign Accent Arcade reference voice releases."""

from __future__ import annotations

import argparse
import base64
import csv
import datetime as dt
import hashlib
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
import wave
from array import array
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE_MANIFEST = ROOT / "Content" / "voice-manifest.csv"
COURSE_MANIFEST = ROOT / "AccentArcade" / "Core" / "Resources" / "course-v1.json"
OVERRIDES_FILE = ROOT / "Content" / "pronunciation-overrides.json"
BUILD_ROOT = ROOT / ".voice-build" / "v1-ai"
MASTER_ROOT = BUILD_ROOT / "masters"
DELIVERY_ROOT = BUILD_ROOT / "delivery"
QA_RESULTS = BUILD_ROOT / "qa-results.json"
REVIEW_CHECKLIST = BUILD_ROOT / "manual-review.csv"
BUNDLE_ROOT = ROOT / "AccentArcade" / "Resources" / "VoiceReleases" / "v1-ai"
RELEASE_MANIFEST = ROOT / "AccentArcade" / "Resources" / "voice-release-v1-ai.json"
RELEASE_SIGNATURE = ROOT / "AccentArcade" / "Resources" / "voice-release-v1-ai.sig"
DEFAULT_SIGNING_KEY = Path.home() / ".config" / "accent-arcade" / "voice-release-ed25519.key"
DEFAULT_GOOGLE_SERVICE_ACCOUNT_KEY = (
    Path.home() / ".config" / "accent-arcade" / "google-service-account.json"
)

RELEASE_ID = "v1-ai"
PROVIDER = "google-cloud-text-to-speech"
MODEL = "Chirp3-HD"
LOCALE = "en-GB"
CHARACTER_LIMIT = 100_000
SLOW_TYPES = {"practice-phrase", "boss-phrase"}
VOICE_IDS = {
    "evelyn": "en-GB-Chirp3-HD-Aoede",
    "theo": "en-GB-Chirp3-HD-Puck",
}
RATES = {"normal": 1.0, "slow": 0.82}
FEATURE_PHONE_HINTS = {
    "schwa": {"ah0", "ax0"},
    "vowel-length": {"iy", "ih", "uw", "uh"},
    "trap-bath-split": {"ae", "aa"},
    "lot-thought": {"oh", "ao"},
    "rp-diphthongs": {"ow", "ey"},
    "kit-fleece": {"ih", "iy"},
    "non-rhotic-r": {"aa", "ao", "er"},
    "linking-r": {"r"},
    "alveolar-t": {"t"},
    "yod-retention": {"y", "uw"},
}


class VoicePipelineError(RuntimeError):
    pass


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="command", required=True)
    subparsers.add_parser("plan", help="Validate the source CSV and print the synthesis plan.")

    auth_check = subparsers.add_parser(
        "auth-check",
        help="Verify Google service-account authentication and required UK voices without generating audio.",
    )
    auth_check.add_argument("--access-token", help="OAuth token; defaults to a local service account or ADC.")
    auth_check.add_argument("--project", default=os.getenv("GOOGLE_CLOUD_PROJECT"))

    generate = subparsers.add_parser("generate", help="Generate provider-native WAV and AAC files.")
    generate.add_argument("--access-token", help="OAuth token; defaults to ADC through gcloud.")
    generate.add_argument("--project", default=os.getenv("GOOGLE_CLOUD_PROJECT"))
    generate.add_argument("--force", action="store_true", help="Regenerate existing files.")

    qa = subparsers.add_parser("qa", help="Run audio, transcription, and reference-score QA.")
    qa.add_argument("--access-token", help="OAuth token; defaults to ADC through gcloud.")
    qa.add_argument("--project", default=os.getenv("GOOGLE_CLOUD_PROJECT"))
    qa.add_argument("--skip-transcription", action="store_true")
    qa.add_argument("--skip-speechace", action="store_true")

    subparsers.add_parser("review-checklist", help="Create the required manual listening checklist.")

    subparsers.add_parser(
        "stage-preview",
        help="Bundle generated clips for a Personal Team preview without marking them production-approved.",
    )

    approve = subparsers.add_parser("approve", help="Bundle, sign, and publish an approved manifest.")
    approve.add_argument("--approver", required=True)
    approve.add_argument(
        "--signing-key",
        type=Path,
        default=Path(os.getenv("VOICE_RELEASE_SIGNING_KEY_PATH", DEFAULT_SIGNING_KEY)),
    )
    return parser.parse_args()


def load_rows() -> list[dict[str, str]]:
    with SOURCE_MANIFEST.open(newline="", encoding="utf-8") as handle:
        rows = list(csv.DictReader(handle))
    required = {
        "coach", "asset_id", "asset_type", "setting", "script_or_direction",
        "source_format", "delivery_format", "status",
    }
    if not rows or set(rows[0]) != required:
        raise VoicePipelineError("The source voice manifest has an unexpected schema.")
    if len(rows) != 502:
        raise VoicePipelineError(f"Expected 502 source clips, found {len(rows)}.")
    keys = [(row["coach"], row["asset_id"]) for row in rows]
    if len(keys) != len(set(keys)):
        raise VoicePipelineError("Duplicate coach and asset ID pairs exist.")
    if set(row["coach"] for row in rows) != set(VOICE_IDS):
        raise VoicePipelineError("The manifest must contain exactly Evelyn and Theo.")
    return rows


def work_items(rows: list[dict[str, str]]) -> list[dict[str, str]]:
    items: list[dict[str, str]] = []
    for row in rows:
        variants = ["normal", "slow"] if row["asset_type"] in SLOW_TYPES else ["normal"]
        for variant in variants:
            item = dict(row)
            item["variant"] = variant
            items.append(item)
    if len(items) != 742:
        raise VoicePipelineError(f"Expected 742 generated assets, found {len(items)}.")
    characters = sum(len(item["script_or_direction"]) for item in items)
    if characters > CHARACTER_LIMIT:
        raise VoicePipelineError(
            f"Planned synthesis is {characters:,} characters, above the {CHARACTER_LIMIT:,} hard limit."
        )
    return items


def file_stem(item: dict[str, str]) -> str:
    return f'{RELEASE_ID}-{item["coach"]}-{item["asset_id"]}-{item["variant"]}'


def master_path(item: dict[str, str]) -> Path:
    return MASTER_ROOT / f"{file_stem(item)}.wav"


def delivery_path(item: dict[str, str]) -> Path:
    return DELIVERY_ROOT / f"{file_stem(item)}.m4a"


def print_plan(items: list[dict[str, str]]) -> None:
    normal = sum(item["variant"] == "normal" for item in items)
    slow = sum(item["variant"] == "slow" for item in items)
    characters = sum(len(item["script_or_direction"]) for item in items)
    print(f"release={RELEASE_ID}")
    print(f"normal_assets={normal}")
    print(f"slow_assets={slow}")
    print(f"total_assets={len(items)}")
    print(f"billable_characters={characters}")
    print(f"hard_limit={CHARACTER_LIMIT}")
    for coach, voice_id in VOICE_IDS.items():
        print(f"{coach}_voice={voice_id}")


def service_account_key_path() -> Path | None:
    configured = os.getenv("GOOGLE_APPLICATION_CREDENTIALS") or os.getenv(
        "ACCENT_ARCADE_GOOGLE_SERVICE_ACCOUNT"
    )
    path = Path(configured).expanduser() if configured else DEFAULT_GOOGLE_SERVICE_ACCOUNT_KEY
    return path if path.is_file() else None


def load_service_account(path: Path) -> dict[str, str]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise VoicePipelineError(f"Could not read Google service-account credentials: {error}") from error
    required = {"type", "project_id", "client_email", "private_key", "token_uri"}
    if payload.get("type") != "service_account" or not required.issubset(payload):
        raise VoicePipelineError("The Google credentials file is not a valid service-account key.")
    return {key: str(payload[key]) for key in required}


def base64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode("ascii").rstrip("=")


def service_account_token(path: Path) -> str:
    credentials = load_service_account(path)
    now = int(time.time())
    header = base64url(json.dumps({"alg": "RS256", "typ": "JWT"}, separators=(",", ":")).encode())
    claims = base64url(
        json.dumps(
            {
                "iss": credentials["client_email"],
                "scope": "https://www.googleapis.com/auth/cloud-platform",
                "aud": credentials["token_uri"],
                "iat": now,
                "exp": now + 3600,
            },
            separators=(",", ":"),
        ).encode()
    )
    unsigned = f"{header}.{claims}".encode("ascii")
    key_file: Path | None = None
    try:
        with tempfile.NamedTemporaryFile("w", encoding="utf-8", delete=False) as handle:
            key_file = Path(handle.name)
            os.chmod(key_file, 0o600)
            handle.write(credentials["private_key"])
        signed = subprocess.run(
            ["/usr/bin/openssl", "dgst", "-sha256", "-sign", str(key_file)],
            input=unsigned,
            capture_output=True,
            check=False,
        )
        if signed.returncode != 0:
            raise VoicePipelineError("Could not sign the Google service-account token request.")
    finally:
        if key_file:
            key_file.unlink(missing_ok=True)
    assertion = f"{header}.{claims}.{base64url(signed.stdout)}"
    body = urllib.parse.urlencode(
        {
            "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
            "assertion": assertion,
        }
    ).encode("utf-8")
    request = urllib.request.Request(
        credentials["token_uri"], body, {"Content-Type": "application/x-www-form-urlencoded"}
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            token_response = json.loads(response.read().decode("utf-8"))
    except (urllib.error.URLError, urllib.error.HTTPError, json.JSONDecodeError) as error:
        raise VoicePipelineError("Google rejected the service-account credentials.") from error
    token = token_response.get("access_token")
    if not isinstance(token, str) or not token:
        raise VoicePipelineError("Google did not return an access token for the service account.")
    return token


def configured_project(explicit: str | None) -> str | None:
    if explicit:
        return explicit
    key_path = service_account_key_path()
    return load_service_account(key_path)["project_id"] if key_path else None


def access_token(explicit: str | None) -> str:
    if explicit:
        return explicit
    if os.getenv("GOOGLE_OAUTH_ACCESS_TOKEN"):
        return os.environ["GOOGLE_OAUTH_ACCESS_TOKEN"]
    key_path = service_account_key_path()
    if key_path:
        return service_account_token(key_path)
    gcloud = shutil.which("gcloud")
    if not gcloud:
        raise VoicePipelineError(
            "Google credentials are unavailable. Set GOOGLE_APPLICATION_CREDENTIALS to a service-account "
            "key, install the local key at ~/.config/accent-arcade/google-service-account.json, or use ADC."
        )
    result = subprocess.run(
        [gcloud, "auth", "application-default", "print-access-token"],
        check=False,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0 or not result.stdout.strip():
        raise VoicePipelineError("Could not obtain a Google Application Default Credentials token.")
    return result.stdout.strip()


def api_request(
    url: str,
    payload: dict[str, object],
    token: str,
    project: str | None,
) -> dict[str, object]:
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json; charset=utf-8",
    }
    if project:
        headers["x-goog-user-project"] = project
    request = urllib.request.Request(
        url,
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers=headers,
        method="POST",
    )
    for attempt in range(3):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return json.loads(response.read())
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", errors="replace")
            if error.code < 500 and error.code != 429:
                raise VoicePipelineError(f"Google API returned HTTP {error.code}: {detail}") from error
            if attempt == 2:
                raise VoicePipelineError(f"Google API remained unavailable: {detail}") from error
        except urllib.error.URLError as error:
            if attempt == 2:
                raise VoicePipelineError(f"Google API network failure: {error}") from error
        time.sleep(2 ** attempt)
    raise AssertionError("unreachable")


def api_get(url: str, token: str, project: str | None) -> dict[str, object]:
    headers = {"Authorization": f"Bearer {token}"}
    if project:
        headers["x-goog-user-project"] = project
    request = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", errors="replace")
        raise VoicePipelineError(f"Google API check failed ({error.code}): {detail}") from error


def auth_check(token: str, project: str | None) -> None:
    response = api_get(
        "https://texttospeech.googleapis.com/v1/voices?languageCode=en-GB", token, project
    )
    names = {
        voice.get("name")
        for voice in response.get("voices", [])
        if isinstance(voice, dict) and isinstance(voice.get("name"), str)
    }
    missing = sorted(set(VOICE_IDS.values()) - names)
    if missing:
        raise VoicePipelineError(
            "Google authentication works, but the required Chirp 3 HD voices were not returned: "
            + ", ".join(missing)
        )
    source = service_account_key_path()
    source_description = f"service account ({source})" if source else "ADC or supplied token"
    print(f"Google authentication verified for {source_description}.")
    print(f"Billing project: {project or 'not specified'}")
    print("Required Chirp 3 HD voices are available.")


def load_overrides() -> dict[str, list[dict[str, str]]]:
    value = json.loads(OVERRIDES_FILE.read_text(encoding="utf-8"))
    if not isinstance(value, dict):
        raise VoicePipelineError("Pronunciation overrides must be a JSON object keyed by asset ID.")
    return value


def synthesize(item: dict[str, str], token: str, project: str | None) -> bytes:
    input_value: dict[str, object] = {"text": item["script_or_direction"]}
    overrides = load_overrides().get(item["asset_id"], [])
    if overrides:
        input_value["customPronunciations"] = {
            "pronunciations": [
                {
                    "phrase": row["phrase"],
                    "phoneticEncoding": "PHONETIC_ENCODING_IPA",
                    "pronunciation": row["ipa"],
                }
                for row in overrides
            ]
        }
    result = api_request(
        "https://texttospeech.googleapis.com/v1/text:synthesize",
        {
            "input": input_value,
            "voice": {
                "languageCode": LOCALE,
                "name": VOICE_IDS[item["coach"]],
            },
            "audioConfig": {
                "audioEncoding": "LINEAR16",
                "speakingRate": RATES[item["variant"]],
                "sampleRateHertz": 24_000,
            },
        },
        token,
        project,
    )
    encoded = result.get("audioContent")
    if not isinstance(encoded, str):
        raise VoicePipelineError("Google TTS returned no audioContent.")
    return base64.b64decode(encoded)


def transcode(wav_path: Path, m4a_path: Path) -> None:
    m4a_path.parent.mkdir(parents=True, exist_ok=True)
    result = subprocess.run(
        [
            "/usr/bin/afconvert", str(wav_path), str(m4a_path),
            "-f", "m4af", "-d", "aac", "-c", "1", "-b", "64000", "-q", "127", "-s", "2",
        ],
        check=False,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise VoicePipelineError(f"afconvert failed for {wav_path.name}: {result.stderr}")


def generate(items: list[dict[str, str]], token: str, project: str | None, force: bool) -> None:
    MASTER_ROOT.mkdir(parents=True, exist_ok=True)
    DELIVERY_ROOT.mkdir(parents=True, exist_ok=True)
    for index, item in enumerate(items, start=1):
        wav_path = master_path(item)
        m4a_path = delivery_path(item)
        if force or not wav_path.exists():
            audio = synthesize(item, token, project)
            wav_path.write_bytes(audio)
        if force or not m4a_path.exists():
            transcode(wav_path, m4a_path)
        print(f"[{index}/{len(items)}] {m4a_path.name}")


def decode_and_measure(path: Path) -> dict[str, object]:
    if not path.exists() or path.stat().st_size < 256:
        raise VoicePipelineError(f"Missing or empty delivery asset: {path}")
    with tempfile.TemporaryDirectory(prefix="accent-voice-qa-") as temp_dir:
        decoded = Path(temp_dir) / "decoded.wav"
        result = subprocess.run(
            [
                "/usr/bin/afconvert", str(path), str(decoded),
                "-f", "WAVE", "-d", "LEI16@24000", "-c", "1",
            ],
            check=False,
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            raise VoicePipelineError(f"Cannot decode {path.name}: {result.stderr}")
        with wave.open(str(decoded), "rb") as audio:
            channels = audio.getnchannels()
            sample_rate = audio.getframerate()
            sample_width = audio.getsampwidth()
            frames = audio.getnframes()
            samples = array("h")
            samples.frombytes(audio.readframes(frames))
    if channels != 1 or sample_width != 2 or sample_rate != 24_000:
        raise VoicePipelineError(
            f"{path.name} must decode to 24 kHz, 16-bit mono; got {sample_rate} Hz, "
            f"{sample_width * 8}-bit, {channels} channels."
        )
    if not samples:
        raise VoicePipelineError(f"{path.name} contains no samples.")
    maximum = max(abs(value) for value in samples)
    if maximum >= 32_760:
        raise VoicePipelineError(f"{path.name} appears clipped ({maximum}).")
    threshold = 200
    active = [index for index, value in enumerate(samples) if abs(value) >= threshold]
    if not active:
        raise VoicePipelineError(f"{path.name} contains no audible speech.")
    leading = active[0] / sample_rate
    trailing = (len(samples) - active[-1] - 1) / sample_rate
    if leading > 1.0 or trailing > 1.2:
        raise VoicePipelineError(
            f"{path.name} has excessive boundary silence ({leading:.2f}s/{trailing:.2f}s)."
        )
    return {
        "durationSeconds": round(frames / sample_rate, 3),
        "sampleRateHz": sample_rate,
        "channels": channels,
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "peakSample": maximum,
        "leadingSilenceSeconds": round(leading, 3),
        "trailingSilenceSeconds": round(trailing, 3),
    }


def normalize_transcript(value: str) -> str:
    value = unicodedata.normalize("NFKD", value).lower().replace("’", "'")
    return " ".join(re.sub(r"[^a-z0-9']+", " ", value).split())


def transcribe(item: dict[str, str], token: str, project: str | None) -> dict[str, object]:
    audio = master_path(item).read_bytes()
    result = api_request(
        "https://speech.googleapis.com/v1/speech:recognize",
        {
            "config": {
                "languageCode": LOCALE,
                "model": "latest_short",
                "enableAutomaticPunctuation": True,
            },
            "audio": {"content": base64.b64encode(audio).decode("ascii")},
        },
        token,
        project,
    )
    result_rows = result.get("results", [])
    transcript = " ".join(
        row.get("alternatives", [{}])[0].get("transcript", "")
        for row in result_rows if isinstance(row, dict)
    ).strip()
    expected = normalize_transcript(item["script_or_direction"])
    actual = normalize_transcript(transcript)
    return {"expected": expected, "actual": actual, "passed": expected == actual}


def speechace_score(item: dict[str, str]) -> dict[str, object]:
    key = os.getenv("SPEECHACE_API_KEY")
    if not key:
        raise VoicePipelineError("SPEECHACE_API_KEY is required for reference scoring QA.")
    base = os.getenv("SPEECHACE_API_BASE", "https://api4.speechace.com").rstrip("/")
    version = os.getenv("SPEECHACE_API_VERSION", "v9")
    url = f"{base}/api/scoring/text/{version}/json?" + urllib.parse.urlencode(
        {"key": key, "dialect": "en-gb", "user_id": "accent-arcade-reference-qa"}
    )
    boundary = f"AccentArcadeVoiceQA{time.time_ns()}"
    audio = master_path(item).read_bytes()
    parts: list[bytes] = []

    def field(name: str, value: str) -> None:
        parts.extend([
            f"--{boundary}\r\n".encode(),
            f'Content-Disposition: form-data; name="{name}"\r\n\r\n'.encode(),
            value.encode("utf-8"), b"\r\n",
        ])

    field("text", item["script_or_direction"])
    field("question_info", item["asset_id"])
    field("include_fluency", "1")
    field("include_intonation", "1")
    parts.extend([
        f"--{boundary}\r\n".encode(),
        b'Content-Disposition: form-data; name="user_audio_file"; filename="reference.wav"\r\n',
        b"Content-Type: audio/wav\r\n\r\n", audio, b"\r\n",
        f"--{boundary}--\r\n".encode(),
    ])
    request = urllib.request.Request(
        url,
        data=b"".join(parts),
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            raw = json.loads(response.read())
    except urllib.error.HTTPError as error:
        raise VoicePipelineError(
            f"Speechace returned HTTP {error.code}: {error.read().decode(errors='replace')}"
        ) from error
    text_score = raw.get("text_score", {})
    provider = text_score.get("speechace_score", {})
    pronunciation = float(provider.get("pronunciation", 0))
    prosody_values = []
    for path in (("intonation", "speechace_score"), ("intonation", "score"), ("stress", "score")):
        node: object = text_score
        for component in path:
            node = node.get(component, {}) if isinstance(node, dict) else {}
        if isinstance(node, (int, float)):
            prosody_values.append(float(node))
    feature = phrase_features().get(item["asset_id"], "")
    prosody_features = {
        "balanced-rhythm", "weak-forms", "sentence-stress", "connected-speech", "intonation",
        "polite-intonation", "thought-groups", "understatement", "contrastive-stress",
        "friendly-request", "comic-timing", "narrative-intonation",
    }
    phones: list[tuple[str, float]] = []
    for word in text_score.get("word_score_list", []):
        if not isinstance(word, dict):
            continue
        for phone in word.get("phone_score_list", []):
            if not isinstance(phone, dict):
                continue
            score = phone.get("quality_score", phone.get("score"))
            if isinstance(score, (int, float)):
                phones.append((str(phone.get("phone", phone.get("phoneme", ""))).lower(), float(score)))
    matches = [score for phone, score in phones if phone in FEATURE_PHONE_HINTS.get(feature, set())]
    if feature in prosody_features and prosody_values:
        critical = sum(prosody_values) / len(prosody_values)
    elif matches:
        critical = sum(matches) / len(matches)
    elif feature == "modern-rp-mastery" and prosody_values:
        critical = min(pronunciation, sum(prosody_values) / len(prosody_values))
    else:
        critical = pronunciation
    passed = pronunciation >= 95 and critical >= 90
    return {"pronunciation": pronunciation, "criticalFeature": critical, "passed": passed}


def phrase_features() -> dict[str, str]:
    course = json.loads(COURSE_MANIFEST.read_text(encoding="utf-8"))
    return {
        phrase["id"]: phrase["criticalFeature"]
        for unit in course["units"]
        for lesson in unit["lessons"]
        for phrase in lesson["phrases"]
    }


def run_qa(
    items: list[dict[str, str]],
    token: str | None,
    project: str | None,
    skip_transcription: bool,
    skip_speechace: bool,
) -> None:
    rows: list[dict[str, object]] = []
    for index, item in enumerate(items, start=1):
        measured = decode_and_measure(delivery_path(item))
        row: dict[str, object] = {
            "coach": item["coach"],
            "assetID": item["asset_id"],
            "assetType": item["asset_type"],
            "variant": item["variant"],
            "audio": measured,
        }
        if not skip_transcription:
            if not token:
                raise VoicePipelineError("Google credentials are required for transcription QA.")
            row["transcription"] = transcribe(item, token, project)
        if not skip_speechace and item["asset_type"] in SLOW_TYPES and item["variant"] == "normal":
            row["speechace"] = speechace_score(item)
        rows.append(row)
        print(f"[{index}/{len(items)}] validated {delivery_path(item).name}")
    result = {
        "releaseID": RELEASE_ID,
        "generatedAt": iso_now(),
        "transcriptionRequired": not skip_transcription,
        "speechaceRequired": not skip_speechace,
        "assets": rows,
    }
    QA_RESULTS.parent.mkdir(parents=True, exist_ok=True)
    QA_RESULTS.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    failures = [
        row for row in rows
        if row.get("transcription", {}).get("passed") is False
        or row.get("speechace", {}).get("passed") is False
    ]
    if failures:
        raise VoicePipelineError(f"{len(failures)} assets failed transcription or reference scoring QA.")


def create_review_checklist(rows: list[dict[str, str]]) -> None:
    required: list[dict[str, str]] = []
    for row in rows:
        review = row["asset_type"] in {"onboarding-preview", "boss-phrase", "listening-target"}
        review = review or row["asset_type"] == "instruction"
        if review:
            required.append(row)
    REVIEW_CHECKLIST.parent.mkdir(parents=True, exist_ok=True)
    with REVIEW_CHECKLIST.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(["coach", "asset_id", "asset_type", "script", "status", "reviewer", "notes"])
        for row in required:
            writer.writerow([
                row["coach"], row["asset_id"], row["asset_type"],
                row["script_or_direction"], "pending", "", "",
            ])
    print(f"Wrote {len(required)} required listening reviews to {REVIEW_CHECKLIST}")


def stage_preview(items: list[dict[str, str]]) -> None:
    missing = [delivery_path(item) for item in items if not delivery_path(item).is_file()]
    if missing:
        raise VoicePipelineError(
            f"Cannot stage preview audio: {len(missing)} generated AAC files are missing."
        )
    BUNDLE_ROOT.mkdir(parents=True, exist_ok=True)
    for item in items:
        source = delivery_path(item)
        shutil.copy2(source, BUNDLE_ROOT / source.name)
    print(
        f"Staged {len(items)} unreviewed preview clips in {BUNDLE_ROOT}. "
        "They are available only to Personal Team/Debug builds."
    )


def require_qa(items: list[dict[str, str]]) -> dict[str, dict[str, object]]:
    if not QA_RESULTS.exists():
        raise VoicePipelineError("Run full `voice_assets.py qa` before approval.")
    qa = json.loads(QA_RESULTS.read_text(encoding="utf-8"))
    if not qa.get("transcriptionRequired") or not qa.get("speechaceRequired"):
        raise VoicePipelineError("Approval requires QA without either provider check skipped.")
    records = {
        f'{row["coach"]}|{row["assetID"]}|{row["variant"]}': row
        for row in qa.get("assets", [])
    }
    for item in items:
        key = f'{item["coach"]}|{item["asset_id"]}|{item["variant"]}'
        row = records.get(key)
        if not row or row.get("transcription", {}).get("passed") is not True:
            raise VoicePipelineError(f"Missing passing transcription QA for {key}.")
        if item["asset_type"] in SLOW_TYPES and item["variant"] == "normal":
            if row.get("speechace", {}).get("passed") is not True:
                raise VoicePipelineError(f"Missing passing Speechace QA for {key}.")
    return records


def require_manual_review() -> None:
    if not REVIEW_CHECKLIST.exists():
        raise VoicePipelineError("Generate and complete the manual listening checklist before approval.")
    with REVIEW_CHECKLIST.open(newline="", encoding="utf-8") as handle:
        rows = list(csv.DictReader(handle))
    pending = [row for row in rows if row.get("status", "").strip().lower() != "approved"]
    incomplete = [row for row in rows if not row.get("reviewer", "").strip()]
    if pending or incomplete:
        raise VoicePipelineError(
            f"Manual listening review is incomplete ({len(pending)} unapproved, {len(incomplete)} unnamed)."
        )


def iso_now() -> str:
    return dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def approve(items: list[dict[str, str]], approver: str, key_path: Path) -> None:
    qa_records = require_qa(items)
    require_manual_review()
    if not key_path.exists():
        raise VoicePipelineError(f"Voice release signing key is missing: {key_path}")
    if BUNDLE_ROOT.exists():
        shutil.rmtree(BUNDLE_ROOT)
    BUNDLE_ROOT.mkdir(parents=True)
    assets: list[dict[str, object]] = []
    for item in items:
        source = delivery_path(item)
        qa = qa_records[f'{item["coach"]}|{item["asset_id"]}|{item["variant"]}']
        measured = qa["audio"]
        destination = BUNDLE_ROOT / source.name
        shutil.copy2(source, destination)
        assets.append({
            "approved": True,
            "assetID": item["asset_id"],
            "bundledFileName": source.name,
            "channels": measured["channels"],
            "coach": item["coach"],
            "durationSeconds": measured["durationSeconds"],
            "remotePath": (
                f'voice-releases/{RELEASE_ID}/{item["coach"]}/'
                f'{item["asset_id"]}/{item["variant"]}.m4a'
            ),
            "sampleRateHz": measured["sampleRateHz"],
            "sha256": measured["sha256"],
            "variant": item["variant"],
            "voiceID": VOICE_IDS[item["coach"]],
        })
    now = iso_now()
    manifest = {
        "approved": True,
        "approvedAt": now,
        "approvedBy": approver,
        "assets": assets,
        "generatedAt": now,
        "locale": LOCALE,
        "model": MODEL,
        "provider": PROVIDER,
        "releaseID": RELEASE_ID,
        "schemaVersion": 1,
        "source": "synthetic",
    }
    data = (json.dumps(manifest, indent=2, sort_keys=True, ensure_ascii=False) + "\n").encode("utf-8")
    with tempfile.TemporaryDirectory(prefix="accent-voice-sign-") as temp_dir:
        pending_manifest = Path(temp_dir) / "manifest.json"
        pending_manifest.write_bytes(data)
        swift_program = (
            "import CryptoKit; import Foundation; "
            "let keyText = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)"
            ".trimmingCharacters(in: .whitespacesAndNewlines); "
            "guard let keyData = Data(base64Encoded: keyText) else { fatalError(\"Invalid key\") }; "
            "let key = try Curve25519.Signing.PrivateKey(rawRepresentation: keyData); "
            "let message = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])); "
            "print(try key.signature(for: message).base64EncodedString())"
        )
        signed = subprocess.run(
            ["/usr/bin/swift", "-e", swift_program, str(key_path), str(pending_manifest)],
            check=False,
            capture_output=True,
            text=True,
        )
        if signed.returncode != 0 or not signed.stdout.strip():
            raise VoicePipelineError(f"Swift CryptoKit signing failed: {signed.stderr}")
        pending_signature = Path(temp_dir) / "manifest.sig"
        pending_signature.write_text(signed.stdout.strip() + "\n", encoding="utf-8")
        shutil.copy2(pending_manifest, RELEASE_MANIFEST)
        shutil.copy2(pending_signature, RELEASE_SIGNATURE)
    print(f"Approved and signed {len(assets)} assets as {RELEASE_ID}.")
    print("Regenerate AccentArcade.xcodeproj with XcodeGen so all new AAC files are bundled.")


def main() -> int:
    args = parse_args()
    rows = load_rows()
    items = work_items(rows)
    if args.command == "plan":
        print_plan(items)
    elif args.command == "auth-check":
        auth_check(access_token(args.access_token), configured_project(args.project))
    elif args.command == "generate":
        generate(items, access_token(args.access_token), configured_project(args.project), args.force)
    elif args.command == "qa":
        token = None if args.skip_transcription else access_token(args.access_token)
        run_qa(items, token, configured_project(args.project), args.skip_transcription, args.skip_speechace)
    elif args.command == "review-checklist":
        create_review_checklist(rows)
    elif args.command == "stage-preview":
        stage_preview(items)
    elif args.command == "approve":
        approve(items, args.approver, args.signing_key)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except VoicePipelineError as error:
        print(f"voice-assets: {error}", file=sys.stderr)
        raise SystemExit(1)
