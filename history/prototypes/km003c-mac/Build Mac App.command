#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(/usr/bin/uname -s)" != Darwin ]]; then
  echo 'Run this setup on a Mac.'
  exit 1
fi
app='KM003C Offline Recordings.app'
if [[ -e "$app" ]]; then
  printf 'Already built: %s\nMove the existing app first if you want to rebuild it.\n' "$app"
  exit 1
fi
temp=$(/usr/bin/mktemp -d)
trap '/bin/rm -rf "$temp"' EXIT
/usr/bin/osacompile -l JavaScript -o "$temp/$app" Native.js
/bin/cp meter_core.py "$temp/$app/Contents/Resources/meter_core.py"
/usr/bin/codesign --force --sign - "$temp/$app"
/usr/bin/codesign --verify "$temp/$app"
/bin/mv "$temp/$app" "$PWD/$app"
printf '\nBuilt %s. Open it from Finder.\n' "$app"
