import type { TrustedPhrase } from "./course.ts";

type ScoreComponents = {
  pronunciation: number;
  fluency: number;
  prosody: number;
  completeness: number;
  criticalFeature: number;
};

type PhoneRow = {
  phone: string;
  score: number;
  word: string;
  startMilliseconds?: number;
  endMilliseconds?: number;
};

const featurePhoneHints: Record<string, string[]> = {
  schwa: ["ah0", "ax0"],
  "vowel-length": ["iy", "ih", "uw", "uh"],
  "trap-bath-split": ["ae", "aa"],
  "lot-thought": ["oh", "ao"],
  "rp-diphthongs": ["ow", "ey"],
  "kit-fleece": ["ih", "iy"],
  "non-rhotic-r": ["aa", "ao", "er"],
  "linking-r": ["r"],
  "alveolar-t": ["t"],
  "yod-retention": ["y", "uw"],
};

export function normalizeSpeechaceResponse(phrase: TrustedPhrase, raw: unknown) {
  const root = asRecord(raw);
  const textScore = asRecord(root.text_score);
  const speechace = asRecord(textScore.speechace_score);
  const pronunciation = requiredNumber(speechace.pronunciation, "Missing pronunciation score.");
  const fluency = requiredNumber(
    speechace.fluency ?? nestedNumber(textScore, ["fluency", "speechace_score", "fluency"]),
    "Missing fluency score.",
  );
  const prosody = extractProsody(textScore);
  const completeness = extractCompleteness(textScore);
  const phones = extractPhones(textScore);
  const criticalFeature = extractCriticalScore(
    phrase.criticalFeature,
    phones,
    pronunciation,
    prosody,
  );
  const components: ScoreComponents = {
    pronunciation: clamp(pronunciation),
    fluency: clamp(fluency),
    prosody: clamp(prosody),
    completeness: clamp(completeness),
    criticalFeature: clamp(criticalFeature),
  };
  const overall = round1(
    components.pronunciation * 0.5 + components.fluency * 0.2 +
      components.prosody * 0.2 + components.completeness * 0.1,
  );
  const weakest = [...phones].sort((a, b) => a.score - b.score).slice(0, 3);
  const feedback = weakest.length > 0
    ? weakest.map((row, index) => ({
      id: `${phrase.id}-phone-${index + 1}`,
      phoneme: row.phone,
      score: round1(row.score),
      word: row.word,
      tip: phrase.coachingTip,
      ...(row.startMilliseconds === undefined ? {} : { startMilliseconds: row.startMilliseconds }),
      ...(row.endMilliseconds === undefined ? {} : { endMilliseconds: row.endMilliseconds }),
    }))
    : [{
      id: `${phrase.id}-target`,
      phoneme: phrase.criticalFeature,
      score: round1(criticalFeature),
      word: phrase.text.split(/\s+/).at(-1) ?? phrase.text,
      tip: phrase.coachingTip,
    }];

  return {
    id: crypto.randomUUID(),
    phraseID: phrase.id,
    overall,
    components,
    feedback,
    coachingMessage: coachingMessage(phrase, components),
    assessedAt: new Date().toISOString(),
  };
}

export async function pseudonymousUserID(userID: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const bytes = new Uint8Array(
    await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(userID)),
  );
  return Array.from(bytes).map((byte) => byte.toString(16).padStart(2, "0")).join("").slice(0, 32);
}

function extractPhones(textScore: Record<string, unknown>): PhoneRow[] {
  const words = Array.isArray(textScore.word_score_list) ? textScore.word_score_list : [];
  const rows: PhoneRow[] = [];
  for (const rawWord of words) {
    const word = asRecord(rawWord);
    const label = String(word.word ?? word.text ?? "");
    const phones = Array.isArray(word.phone_score_list) ? word.phone_score_list : [];
    for (const rawPhone of phones) {
      const phone = asRecord(rawPhone);
      const score = optionalNumber(phone.quality_score ?? phone.score);
      if (score === undefined) continue;
      const extent = Array.isArray(phone.extent) ? phone.extent : [];
      const start = optionalNumber(extent[0]);
      const end = optionalNumber(extent[1]);
      rows.push({
        phone: String(phone.phone ?? phone.phoneme ?? ""),
        score,
        word: label,
        ...(start === undefined ? {} : { startMilliseconds: Math.round(start * 10) }),
        ...(end === undefined ? {} : { endMilliseconds: Math.round(end * 10) }),
      });
    }
  }
  return rows;
}

function extractProsody(textScore: Record<string, unknown>): number {
  const values = [
    nestedNumber(textScore, ["intonation", "speechace_score"]),
    nestedNumber(textScore, ["intonation", "score"]),
    nestedNumber(textScore, ["stress", "score"]),
    nestedNumber(textScore, ["speechace_score", "prosody"]),
  ].filter((value): value is number => value !== undefined);
  if (values.length === 0) throw new Error("Missing stress or intonation score.");
  return average(values);
}

function extractCompleteness(textScore: Record<string, unknown>): number {
  const direct = optionalNumber(textScore.completeness);
  if (direct !== undefined) return direct;
  const metrics = asRecord(asRecord(textScore.fluency).overall_metrics);
  const wordCount = optionalNumber(metrics.word_count);
  const correct = optionalNumber(metrics.correct_word_count);
  if (wordCount !== undefined && wordCount > 0 && correct !== undefined) {
    return correct / wordCount * 100;
  }
  const issues = Array.isArray(textScore.score_issue_list) ? textScore.score_issue_list : [];
  return issues.some((issue) => asRecord(issue).short_message === "response_incomplete") ? 50 : 100;
}

function extractCriticalScore(
  feature: string,
  phones: PhoneRow[],
  pronunciation: number,
  prosody: number,
): number {
  const prosodyFeatures = new Set([
    "balanced-rhythm", "weak-forms", "sentence-stress", "connected-speech", "intonation",
    "polite-intonation", "thought-groups", "understatement", "contrastive-stress",
    "friendly-request", "comic-timing", "narrative-intonation",
  ]);
  if (prosodyFeatures.has(feature)) return prosody;
  const hints = featurePhoneHints[feature] ?? [];
  const matches = phones.filter((phone) => hints.includes(phone.phone.toLowerCase()));
  if (matches.length > 0) return average(matches.map((phone) => phone.score));
  return feature === "modern-rp-mastery" ? Math.min(pronunciation, prosody) : pronunciation;
}

function coachingMessage(phrase: TrustedPhrase, components: ScoreComponents): string {
  if (components.completeness < 70) {
    return "Keep every word in the phrase. Then try it once more at a relaxed pace.";
  }
  if (components.criticalFeature < 75) return phrase.coachingTip;
  if (components.prosody < 70) {
    return "Let the stressed words carry the sentence and keep the small words light.";
  }
  if (components.fluency < 70) {
    return "Join the words into one thought instead of giving each word equal space.";
  }
  return "Brilliant work — clear sounds, natural rhythm, and a confident finish.";
}

function nestedNumber(root: Record<string, unknown>, path: string[]): number | undefined {
  let value: unknown = root;
  for (const key of path) value = asRecord(value)[key];
  return optionalNumber(value);
}

function asRecord(value: unknown): Record<string, unknown> {
  return value && typeof value === "object" ? value as Record<string, unknown> : {};
}

function optionalNumber(value: unknown): number | undefined {
  return typeof value === "number" && Number.isFinite(value) ? value : undefined;
}

function requiredNumber(value: unknown, message: string): number {
  const result = optionalNumber(value);
  if (result === undefined) throw new Error(message);
  return result;
}

function average(values: number[]): number {
  return values.reduce((sum, value) => sum + value, 0) / values.length;
}

function round1(value: number): number {
  return Math.round(value * 10) / 10;
}

function clamp(value: number): number {
  return Math.min(100, Math.max(0, round1(value)));
}
