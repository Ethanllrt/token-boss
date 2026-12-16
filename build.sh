#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="Token Boss.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Info.plist "$app/"
swiftc -O -swift-version 5 -module-cache-path /private/tmp/TokenBossModules *.swift -o "$app/MacOS/TokenBoss"
if test -f Boss.icns; then cp Boss.icns "$app/Resources/"; fi
codesign --force --sign - "Token Boss.app"
# The installed copy, the one Spotlight and the Applications folder show.
ditto "Token Boss.app" "/Applications/Token Boss.app"
