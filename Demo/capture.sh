#!/bin/zsh
# Saves what the connected iPhone shows as docs/screenshots/<name>.png, for the README.
# Usage: Demo/capture.sh <device identifier> <name>
set -euo pipefail
device=${1:?device identifier}
name=${2:?screenshot name}
out="${0:A:h}/../docs/screenshots/$name.png"
xcrun devicectl device capture screenshot --device "$device" --destination "$out" > /dev/null
sips -Z 1400 "$out" > /dev/null
echo "$out"
