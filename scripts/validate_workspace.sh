#!/bin/sh
set -eu

jq -e '
  .version == "1.0.0" and
  .accent == "modern-rp" and
  (.units | length) == 6 and
  ([.units[].lessons[]] | length) == 24 and
  ([.units[].lessons[].phrases[]] | length) == 120 and
  ([.units[].lessons[] | select((.listeningPairs | length) != 2 or (.phrases | length) != 5)] | length) == 0
' AccentArcade/Core/Resources/course-v1.json >/dev/null

cmp -s AccentArcade/Core/Resources/course-v1.json supabase/functions/_shared/course-v1.json
manifest_check="$(mktemp)"
trap 'rm -f "$manifest_check"' EXIT
./scripts/generate-voice-manifest.sh > "$manifest_check"
cmp -s "$manifest_check" Content/voice-manifest.csv
[ "$(wc -l < Content/voice-manifest.csv | tr -d ' ')" -eq 503 ]
[ -f AccentArcade/Resources/Assets.xcassets/CourseHeader.imageset/course-header-modern-rp.png ]
[ -f Design/accent-arcade-visual-direction.png ]
find AccentArcade -type f \( -name '*.plist' -o -name '*.entitlements' -o -name '*.xcprivacy' \) -print0 |
  xargs -0 -n1 plutil -lint
plutil -lint AccentArcade.xcodeproj/project.pbxproj
jq empty supabase/functions/_shared/course-v1.json
[ -s supabase/migrations/20260802045143_accent_arcade_schema.sql ]
[ -f supabase/functions/social/index.ts ]
[ -f supabase/functions/score-attempt/index.ts ]
[ -f supabase/functions/account-delete/index.ts ]
! rg -q 'import Firebase|FirebaseServiceFactory|GoogleService-Info|SCORING_ENDPOINT' AccentArcade project.yml
./scripts/voice_assets.py plan >/dev/null
jq -e '
  .schemaVersion == 1 and
  .releaseID == "v1-ai" and
  .provider == "google-cloud-text-to-speech" and
  .model == "Chirp3-HD" and
  .locale == "en-GB"
' AccentArcade/Resources/voice-release-v1-ai.json >/dev/null
[ -s AccentArcade/Resources/voice-release-v1-ai.sig ]
[ -s Content/voice-release-public-key.txt ]
voice_public_key="$(tr -d '\r\n' < Content/voice-release-public-key.txt)"
rg -Fq "publicKeyBase64 = \"$voice_public_key\"" AccentArcade/Services/VoiceReleaseCatalog.swift
! rg -q 'GOOGLE_OAUTH_ACCESS_TOKEN|BEGIN PRIVATE KEY|private_key_id' AccentArcade
! rg -q 'AVSpeechSynthesizer|enableRate|player\.rate' AccentArcade
if [ "$(jq -r '.approved' AccentArcade/Resources/voice-release-v1-ai.json)" = "true" ]; then
  [ "$(jq '.assets | length' AccentArcade/Resources/voice-release-v1-ai.json)" -eq 742 ]
  [ "$(find AccentArcade/Resources/VoiceReleases/v1-ai -type f -name '*.m4a' | wc -l | tr -d ' ')" -eq 742 ]
fi

echo 'Accent Arcade workspace validation passed.'
