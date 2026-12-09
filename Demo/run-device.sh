#!/bin/zsh
# Loads the demo journal (journal.json + Demo/Media) into the Debug app on a connected iPhone, for README screenshots.
# The demo trips are added next to the journal already on the iPhone; trips it already holds are skipped.
# Usage: Demo/run-device.sh <device identifier>
# Voice notes are spoken by macOS `say` from each entry's "said" text the first time.
set -euo pipefail

device=${1:?device identifier}
here=${0:A:h}
local_config="$here/../Config/Signing.local.xcconfig"
bundle=${BUNDLE_ID:-$(sed -n 's/^PRODUCT_BUNDLE_IDENTIFIER *= *//p' "$local_config" 2>/dev/null)}
bundle=${bundle:-com.example.TravelJournal}
container=(--domain-type appDataContainer --domain-identifier "$bundle")

mkdir -p "$here/Media"
python3 -I - "$here/journal.json" "$here/Media" <<'PY'
import json, os, subprocess, sys
journal, media = sys.argv[1], sys.argv[2]
for trip in json.load(open(journal))["trips"]:
    for entry in trip["entries"]:
        voice, said = entry.get("voice"), entry.get("said")
        if voice and said and not os.path.exists(os.path.join(media, voice)):
            subprocess.run(["say", "-o", os.path.join(media, voice), "--data-format=aac", said], check=True)
PY

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
mkdir "$staging/Demo"
cp "$here/journal.json" "$here/Media"/* "$staging/Demo"/

xcrun devicectl device copy to --device "$device" "${container[@]}" \
    --source "$staging/Demo" --destination Documents/Demo > /dev/null
xcrun devicectl device process launch --device "$device" --terminate-existing "$bundle" -- -demoJournal > /dev/null
echo "Loading on the iPhone. Keep it unlocked with the app open until every memory has its tags."
