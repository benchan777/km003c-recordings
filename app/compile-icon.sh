#!/bin/bash
# Build the layered asset catalog and the legacy Finder icon together.
set -euo pipefail
mkdir -p "$1"
xcrun actool AppIcon.icon --compile "$1" --optimization space --platform macosx --target-device mac \
    --minimum-deployment-target 12.0 --app-icon AppIcon --output-partial-info-plist "$2"
test -s "$1/Assets.car"
test -s "$1/AppIcon.icns"
