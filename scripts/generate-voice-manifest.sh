#!/bin/sh
set -eu

course_file="${1:-AccentArcade/Core/Resources/course-v1.json}"
printf '%s\n' 'coach,asset_id,asset_type,setting,script_or_direction,source_format,delivery_format,status'

  for coach in evelyn theo; do
    jq -nr --arg coach "$coach" '
      ([$coach, "onboarding-academy", "onboarding-preview", "academy", "One simply cannot critique the scones before tea.", "48kHz-24bit-mono-WAV", "AAC-m4a", "pending"] | @csv),
      ([$coach, "onboarding-pub", "onboarding-preview", "pub", "I ordered one round and somehow became captain of the darts team.", "48kHz-24bit-mono-WAV", "AAC-m4a", "pending"] | @csv)
    '
    jq -r --arg coach "$coach" '
    .units[].lessons[] as $lesson |
    ([{
      coach: $coach,
      asset_id: ($lesson.id + "-instruction"),
      asset_type: "instruction",
      setting: ($lesson.setting // "either"),
      script: $lesson.instruction
    }] +
    [range(0; ($lesson.listeningPairs | length)) as $i |
      {
        coach: $coach,
        asset_id: ($lesson.id + "-listen-" + (($i + 1) | tostring) + "-target"),
        asset_type: "listening-target",
        setting: ($lesson.setting // "either"),
        script: $lesson.listeningPairs[$i].target
      },
      {
        coach: $coach,
        asset_id: ($lesson.id + "-listen-" + (($i + 1) | tostring) + "-contrast"),
        asset_type: "listening-contrast-direction",
        setting: ($lesson.setting // "either"),
        script: $lesson.listeningPairs[$i].contrast
      }
    ] +
    [range(0; ($lesson.phrases | length)) as $i | {
      coach: $coach,
      asset_id: ($lesson.id + "-phrase-" + (($i + 1) | tostring)),
      asset_type: (if $i == 4 then "boss-phrase" else "practice-phrase" end),
      setting: ($lesson.setting // "either"),
      script: $lesson.phrases[$i]
    }])[] |
    [.coach, .asset_id, .asset_type, .setting, .script, "48kHz-24bit-mono-WAV", "AAC-m4a", "pending"] | @csv
  ' "$course_file"

  jq -nr --arg coach "$coach" '
    [
      ["feedback-brilliant", "Brilliant work."],
      ["feedback-try-again", "Nearly there. Let’s take that once more."],
      ["feedback-target", "Listen to the target sound and keep it relaxed."],
      ["feedback-non-rhotic", "Let the vowel finish the word; don’t add an American final R."],
      ["feedback-vowel", "Keep the vowel forward and steady before you release it."],
      ["feedback-stress", "Give the key word the weight and let the smaller words soften."],
      ["feedback-connect", "Join the words into one thought."],
      ["feedback-pace", "Slow it down, then let it flow."],
      ["feedback-complete", "Keep every word in the phrase."]
    ][] |
    [$coach, .[0], "feedback-cue", "either", .[1], "48kHz-24bit-mono-WAV", "AAC-m4a", "pending"] | @csv
  '
done
