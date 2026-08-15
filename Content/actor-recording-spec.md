# Native actor recording specification

This specification applies to the future `v2-human` release. The TestFlight `v1-ai` release is pre-generated, clearly disclosed synthetic reference audio and does not clone or imitate a named person.

## Casting

- Two native Modern RP actors: Evelyn and Theo, approximately 25–40.
- Both actors record every Academy and Pub line. Coach voice and setting must remain independent choices.
- Cast for warmth, natural comic timing, precise connected speech, and the ability to demonstrate controlled contrasts without caricature.
- A qualified Modern RP dialect consultant approves scripts and selected takes.

## Source masters

- 48 kHz, 24-bit, mono, uncompressed WAV.
- Dry booth recording with no EQ, compression, reverb, denoising artefacts, music, or room simulation.
- One asset per file; retain handles in the session archive but deliver clean trimmed files.
- Peaks at or below −3 dBFS, consistent programme loudness, and noise floor at or below −60 dBFS.
- Neutral microphone distance and tone across sessions. Record a room-tone sample for quality control.
- File name: `{coach}-{assetID}.wav`; IDs come from `scripts/generate-voice-manifest.sh`.

## Performance

- Modern, natural RP rather than historical upper-class imitation.
- Academy delivery is polished, warm, and lightly playful.
- Pub delivery is relaxed and witty, never rowdy, intoxicated, or stereotyped.
- Phrase masters use natural pace. Where the director requests a slow version, preserve rhythm and linking rather than reading word by word.
- Listening contrasts are directed by the dialect consultant and must be clearly different without mocking another accent.

## Post-production

- Consultant and producer approve pronunciation, rhythm, humour, consistency, noise, clipping, and edits.
- Preserve WAV masters outside the app repository.
- Create high-quality AAC `.m4a` delivery files without normalising every line independently into audible loudness jumps.
- Upload to the private Supabase `actor-audio` bucket at `voice-releases/v2-human/{coach}/{assetID}/{normal|slow}.m4a`.
- Bundle only onboarding and first-lesson approved audio after the content IDs are final.

## Required common feedback cues

| Asset ID | Exact line |
|---|---|
| `feedback-brilliant` | “Brilliant work.” |
| `feedback-try-again` | “Nearly there. Let’s take that once more.” |
| `feedback-target` | “Listen to the target sound and keep it relaxed.” |
| `feedback-non-rhotic` | “Let the vowel finish the word; don’t add an American final R.” |
| `feedback-vowel` | “Keep the vowel forward and steady before you release it.” |
| `feedback-stress` | “Give the key word the weight and let the smaller words soften.” |
| `feedback-connect` | “Join the words into one thought.” |
| `feedback-pace` | “Slow it down, then let it flow.” |
| `feedback-complete` | “Keep every word in the phrase.” |
