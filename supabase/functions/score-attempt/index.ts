import { phrases, lessonSequence } from "../_shared/course.ts";
import { errorResponse, HttpError, json, requireText } from "../_shared/http.ts";
import { normalizeSpeechaceResponse, pseudonymousUserID } from "../_shared/scoring.ts";
import { authenticate, ensureNoError, unwrap } from "../_shared/supabase.ts";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.95.0";

const maximumAudioBytes = 1_900_000;

Deno.serve(async (request) => {
  if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);
  try {
    const { user, admin } = await authenticate(request);
    const form = await request.formData();
    const phraseID = requireText(form.get("phraseID"), "phraseID");
    const challengeID = form.get("challengeID")
      ? requireText(form.get("challengeID"), "challengeID")
      : null;
    const audio = form.get("audio");
    const phrase = phrases.get(phraseID);
    if (!phrase || !(audio instanceof File)) {
      throw new HttpError(400, "A trusted phrase ID and WAV recording are required.");
    }
    if (audio.size <= 44 || audio.size > maximumAudioBytes) {
      throw new HttpError(400, "The recording size is invalid.");
    }
    if (!["audio/wav", "audio/x-wav", "application/octet-stream"].includes(audio.type)) {
      throw new HttpError(415, "Only WAV recordings are accepted.");
    }

    ensureNoError(await admin.rpc("server_consume_score_quota", { p_user_id: user.id }));
    await ensureAttemptIsUnlocked(admin, user.id, phrase, challengeID);

    const speechaceKey = Deno.env.get("SPEECHACE_API_KEY");
    const userHashSecret = Deno.env.get("USER_ID_HASH_SECRET");
    if (!speechaceKey || !userHashSecret) {
      throw new HttpError(503, "Scoring is not configured.");
    }

    const endpoint = new URL(
      `/api/scoring/text/${Deno.env.get("SPEECHACE_API_VERSION") ?? "v9"}/json`,
      Deno.env.get("SPEECHACE_API_BASE") ?? "https://api4.speechace.com",
    );
    endpoint.searchParams.set("key", speechaceKey);
    endpoint.searchParams.set("dialect", "en-gb");
    endpoint.searchParams.set("user_id", await pseudonymousUserID(user.id, userHashSecret));

    const providerForm = new FormData();
    providerForm.set("text", phrase.text);
    providerForm.set("question_info", phrase.id);
    providerForm.set("include_fluency", "1");
    providerForm.set("include_intonation", "1");
    providerForm.set("user_audio_file", audio, "attempt.wav");
    const providerResponse = await fetch(endpoint, { method: "POST", body: providerForm });
    if (!providerResponse.ok) {
      console.error("Speechace status", providerResponse.status);
      throw new HttpError(503, "Scoring was unavailable; the attempt was not counted.");
    }

    const result = normalizeSpeechaceResponse(phrase, await providerResponse.json());
    ensureNoError(await admin.rpc("server_apply_assessment", {
      p_user_id: user.id,
      p_phrase_id: phrase.id,
      p_lesson_id: phrase.lessonID,
      p_challenge_id: challengeID,
      p_is_boss: phrase.isBoss,
      p_pronunciation: result.components.pronunciation,
      p_fluency: result.components.fluency,
      p_prosody: result.components.prosody,
      p_completeness: result.components.completeness,
      p_critical_feature: result.components.criticalFeature,
    }));
    if (challengeID) {
      ensureNoError(await admin.rpc("server_finalize_challenge", { p_challenge_id: challengeID }));
    }
    return json(result);
  } catch (error) {
    return errorResponse(error instanceof HttpError ? error : new HttpError(503, "Scoring was unavailable; the attempt was not counted."));
  }
});

async function ensureAttemptIsUnlocked(
  admin: SupabaseClient,
  userID: string,
  phrase: NonNullable<ReturnType<typeof phrases.get>>,
  challengeID: string | null,
) {
  if (challengeID) {
    const challenge = unwrap(await admin.from("challenges")
      .select("id, phrase_ids, challenger_id, challenged_id, status, expires_at")
      .eq("id", challengeID).maybeSingle());
    if (![challenge.challenger_id, challenge.challenged_id].includes(userID) ||
      challenge.status !== "active" || new Date(challenge.expires_at) <= new Date() ||
      !challenge.phrase_ids.includes(phrase.id)) {
      throw new HttpError(403, "This challenge attempt is unavailable.");
    }
    const performance = unwrap(await admin.from("challenge_performances")
      .select("attempt_counts_by_phrase")
      .eq("challenge_id", challengeID).eq("user_id", userID).maybeSingle());
    if (Number(performance.attempt_counts_by_phrase?.[phrase.id] ?? 0) >= 3) {
      throw new HttpError(409, "The three-attempt limit has been reached.");
    }
    return;
  }

  const lessonIndex = lessonSequence.indexOf(phrase.lessonID);
  if (lessonIndex > 0) {
    const previous = await admin.from("lesson_progress").select("mastered_at")
      .eq("user_id", userID).eq("lesson_id", lessonSequence[lessonIndex - 1]).maybeSingle();
    if (previous.error || !previous.data?.mastered_at) {
      throw new HttpError(403, "Master the previous lesson first.");
    }
  }
  if (phrase.order > 0) {
    const current = await admin.from("lesson_progress").select("passed_phrase_ids")
      .eq("user_id", userID).eq("lesson_id", phrase.lessonID).maybeSingle();
    const passed = new Set<string>(current.data?.passed_phrase_ids ?? []);
    for (let index = 0; index < phrase.order; index += 1) {
      if (!passed.has(`${phrase.lessonID}-phrase-${index + 1}`)) {
        throw new HttpError(403, "Complete the earlier practice phrases first.");
      }
    }
  }
}
