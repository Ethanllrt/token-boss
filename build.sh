#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="Token Boss.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Info.plist "$app/"
# Which published version this is: the update button compares it with GitHub.
version="${TB_VERSION:-$(git rev-parse HEAD 2>/dev/null || true)}"
/usr/libexec/PlistBuddy -c "Add :TBVersion string $version" "$app/Info.plist"
swiftc -O -swift-version 5 -module-cache-path /private/tmp/TokenBossModules *.swift -o "$app/MacOS/TokenBoss"
if test -f Boss.icns; then cp Boss.icns "$app/Resources/"; fi
# What macOS itself shows (the microphone question), in each language.
cp -R *.lproj "$app/Resources/"
codesign --force --sign - "Token Boss.app"
# The installed copy, the one Spotlight and the Applications folder show.
if [ -z "${TB_NOINSTALL:-}" ]; then ditto "Token Boss.app" "/Applications/Token Boss.app"; fi
