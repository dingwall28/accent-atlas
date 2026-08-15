# Accent Arcade

Accent Arcade is a portrait-first SwiftUI iPhone app for adult American English speakers learning Modern Received Pronunciation. It includes a six-unit gated course, two selectable native-actor coaches, Academy and Pub presentation settings, strict pronunciation mastery, progress, friends, and private five-phrase challenges.

![Generated visual direction](Design/accent-arcade-visual-direction.png)

## What is implemented

- SwiftUI onboarding with Sign in with Apple, unique username, coach, and setting selection.
- Six units, 24 lessons, 48 listening exercises, and 120 speaking phrases in a versioned course manifest.
- `AVAudioEngine` recording with temporary-file cleanup and conversion to 16 kHz/16-bit mono WAV.
- Provider-neutral scoring, strict practice/boss gates, stars, XP, streaks, and curated feedback.
- Supabase Auth, Postgres/RLS, Edge Functions, and private Storage integration.
- Server-authoritative usernames, friendships, blocks/reports, challenges, attempts, progression, and rewards.
- Speechace Pro proxy with anonymized user IDs; no app-side or backend audio persistence.
- Fresh Sign in with Apple confirmation, Apple token revocation, cascading backend deletion, and Supabase Auth deletion.
- Development fixtures for every account dependency plus a signed, offline-capable AI voice release pipeline.
- Original generated visual direction, two coach identities with both setting variants, and an icon direction. UI text and controls remain native SwiftUI.

## Local setup

1. Install Xcode 26.6 or newer and an iOS simulator runtime. This workspace is currently verified with Xcode 26.6.
2. Install XcodeGen 2.45.4 or newer, then regenerate if `project.yml` changes:

   ```sh
   xcodegen generate
   ```

3. Open `AccentArcade.xcodeproj`, select your development team, and keep the deployment target at iOS 17 or later.
4. Debug uses `com.jameshann.accentarcade.personal`, an empty entitlement file, and local fixtures so it can install through James Hann’s free Personal Team. It intentionally omits Sign in with Apple.
5. Release is also Personal-Team safe for local profiling and archives. The production entitlement template remains at `AccentArcade/Supporting/AccentArcade.entitlements`, but is intentionally not assigned to a build configuration while using the free team.
6. When moving to a paid Apple Developer team, change Release in `project.yml` to bundle ID `com.accentarcade.app`, assign `AccentArcade/Supporting/AccentArcade.entitlements`, remove `PERSONAL_TEAM_BUILD`, and regenerate the project.
7. Create a dedicated Accent Arcade Supabase project. Do not reuse an unrelated project.
8. Put its project URL and publishable key in `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` in `AccentArcade/Supporting/Info.plist`. A publishable key is intended for clients; never put the service-role key in the app.
9. Enable Apple in Supabase Authentication, using the production App ID and Apple provider secret. The Personal Team fixture build does not exercise this path.

The Edge Function secrets file is ignored by Git. Never commit Speechace, Apple, or service-role secrets.

## Backend setup

The backend is Supabase Postgres plus Deno Edge Functions. Install the Supabase CLI, create a dedicated project, and link this directory:

```sh
supabase login
supabase link --project-ref YOUR_ACCENT_ARCADE_PROJECT_REF
supabase db push
```

Configure and deploy the authenticated Edge Functions:

```sh
supabase secrets set \
  SPEECHACE_API_KEY=... USER_ID_HASH_SECRET=... \
  SPEECHACE_API_BASE=https://api4.speechace.com SPEECHACE_API_VERSION=v9 \
  APPLE_CLIENT_ID=com.accentarcade.app APPLE_CLIENT_SECRET=...
supabase functions deploy social
supabase functions deploy score-attempt
supabase functions deploy account-delete
```

For local backend work, use `supabase start` and `supabase db reset`. The migration explicitly enables RLS, grants only read access required by the app, and denies direct client writes to profiles, progress, friendships, challenges, scores, and rewards. Edge Functions authenticate the bearer token and perform privileged operations with the service-role key supplied by Supabase at runtime.

Before production:

- Store `SPEECHACE_API_KEY`, `USER_ID_HASH_SECRET`, `APPLE_CLIENT_ID`, and the rotating `APPLE_CLIENT_SECRET` as Supabase Edge Function secrets.
- Use the Speechace region covered by the signed DPA and configure API data retention to expire audio immediately after processing.
- Obtain written confirmation that displaying normalized private challenge scores is permitted.
- Apply `supabase/migrations`, deploy all three functions, and upload approved actor AAC files to the private `actor-audio` bucket.

The app calls `/functions/v1/score-attempt` with authenticated multipart fields `phraseID`, optional `challengeID`, and `audio`. It resolves trusted phrase text server-side and never writes the audio buffer to disk or Supabase Storage.

## Reference voices

The `v1-ai` TestFlight release uses pre-generated Google Cloud Chirp 3 HD voices: `en-GB-Chirp3-HD-Aoede` for Evelyn and `en-GB-Chirp3-HD-Puck` for Theo. Synthesis is an authoring operation only; the iOS app contains no Google credential and never performs runtime TTS. Google Cloud billing must be enabled even when generation remains inside the current free allowance.

The source CSV has 502 normal clips. Practice and boss phrases also receive provider-generated 0.82× versions, producing 742 approved delivery files. Inspect the cost guard without credentials:

```sh
scripts/voice_assets.py plan
```

Enable Google Cloud Text-to-Speech and (for automated transcription QA) Speech-to-Text in the billing-enabled project. The authoring script supports either Google Application Default Credentials or a service-account JSON key. Keep that key outside the repository. For a local service account, place it at `~/.config/accent-arcade/google-service-account.json` with mode `600` (or set `GOOGLE_APPLICATION_CREDENTIALS` to its path):

```sh
mkdir -p ~/.config/accent-arcade
install -m 600 /path/to/service-account.json ~/.config/accent-arcade/google-service-account.json
scripts/voice_assets.py auth-check
scripts/voice_assets.py generate
scripts/voice_assets.py stage-preview # enables offline playback in Personal Team/Debug builds
export SPEECHACE_API_KEY=...
scripts/voice_assets.py qa
scripts/voice_assets.py review-checklist
```

Complete every row in `.voice-build/v1-ai/manual-review.csv` with status `approved` and a reviewer name. Then sign and bundle the release:

```sh
scripts/voice_assets.py approve --approver "Modern RP reviewer name"
xcodegen generate
```

The approval command refuses to publish unless all 742 files pass decoding, format, clipping, boundary-silence, SHA-256, exact-transcription, and phrase-reference scoring checks. It also requires the manual checklist. The release signature uses the private Ed25519 key at `~/.config/accent-arcade/voice-release-ed25519.key`; only the public key is committed.

`stage-preview` is deliberately limited to Personal Team and Debug builds. It makes generated clips playable during development but does not change the signed production manifest or represent the voices as approved for release.

Upload the exact approved release to the existing private `actor-audio` bucket after linking the dedicated Supabase project:

```sh
scripts/upload-voice-release.sh
```

The app resolves an approved asset from the signed bundle first, then a matching local cache entry, then authenticated Supabase Storage. It rejects corrupt files and never falls back to device speech synthesis.

Human actors remain the preferred upgrade. See [the recording specification](Content/actor-recording-spec.md) and [rights checklist](Content/voice-rights-checklist.md). A human release uses the same asset IDs under `v2-human`, so lesson UI and scoring do not change.

Generate the complete two-actor recording manifest with:

```sh
scripts/generate-voice-manifest.sh > Content/voice-manifest.csv
```

Human masters replace the synthetic files one-for-one and are published under a new signed release rather than overwriting `v1-ai`.

## Validation

With a healthy Xcode toolchain:

```sh
swift test
xcodebuild -project AccentArcade.xcodeproj -scheme AccentArcade \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' test
scripts/validate_workspace.sh
```

The portable scoring/progression tests cover course shape, score weights, gates, stars, XP, streaks, lesson locks, attempt limits, expiry, and challenge tiebreaking. The migration's RLS policies expose only self-owned or published reads and provide no authenticated write grants; competitive mutations are service-role-only RPCs.

## Production gates

- Paid Apple Developer team, registered App ID, and Sign in with Apple. App Attest is intentionally not enabled because Supabase requires a separately designed verification layer for it.
- Dedicated Supabase project, Speechace Pro agreement/DPA, secrets, migrations, functions, and storage assets.
- Modern RP consultant approval of the AI reference release; Evelyn and Theo actor contracts and recordings remain the preferred human upgrade.
- Speechace content validation for all 120 phrases.
- Human calibration against at least 200 attempts before enabling strict production mastery.
- Privacy policy, support contact, moderation response process, App Store privacy declarations, and formal name/trademark clearance.
