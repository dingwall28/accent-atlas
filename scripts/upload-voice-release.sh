#!/bin/sh
set -eu

release_id="v1-ai"
bundle_dir="AccentArcade/Resources/VoiceReleases/$release_id"
manifest="AccentArcade/Resources/voice-release-$release_id.json"
signature="AccentArcade/Resources/voice-release-$release_id.sig"

if [ ! -d "$bundle_dir" ] || [ ! -s "$manifest" ] || [ ! -s "$signature" ]; then
  echo "An approved bundled voice release is required before upload." >&2
  exit 1
fi

if ! jq -e '.approved == true and (.assets | length) == 742' "$manifest" >/dev/null; then
  echo "The release manifest is not approved or does not contain 742 assets." >&2
  exit 1
fi

if command -v supabase >/dev/null 2>&1; then
  supabase_cli="supabase"
elif command -v pnpm >/dev/null 2>&1; then
  supabase_cli="pnpm dlx supabase@latest"
else
  echo "Install the Supabase CLI or pnpm before uploading." >&2
  exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/voice-releases/$release_id"
jq -r '.assets[] | [.bundledFileName, .remotePath] | @tsv' "$manifest" |
while IFS="$(printf '\t')" read -r file_name remote_path; do
  target="$tmp_dir/$remote_path"
  mkdir -p "$(dirname "$target")"
  cp "$bundle_dir/$file_name" "$target"
done
cp "$manifest" "$tmp_dir/voice-releases/$release_id/manifest.json"
cp "$signature" "$tmp_dir/voice-releases/$release_id/manifest.sig"

# shellcheck disable=SC2086
$supabase_cli storage cp --linked --recursive --jobs 8 \
  "$tmp_dir/voice-releases/$release_id" \
  "ss:///actor-audio/voice-releases/$release_id"
