#!/bin/bash
# Builds the App Store archive, unsigned, and checks what Apple would otherwise reject after the upload.
# Usage: archive.sh <output.xcarchive> <build number>   (from ios/, after xcodegen)
set -euo pipefail
out=$1 build=$2
xcodebuild archive -quiet -project DailyBrief.xcodeproj -scheme DailyBrief -destination "generic/platform=iOS" \
  -archivePath "$out" CODE_SIGNING_ALLOWED=NO CURRENT_PROJECT_VERSION="$build"
app="$out/Products/Applications/DailyBrief.app" widget="$out/Products/Applications/DailyBrief.app/PlugIns/DailyBriefWidget.appex"
read_plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist"; }
id=$(read_plist "$app" CFBundleIdentifier)
[ "$(read_plist "$widget" CFBundleIdentifier)" = "$id.widget" ]
for part in "$app" "$widget"; do [ "$(read_plist "$part" CFBundleVersion)" = "$build" ]; done
[ "$(read_plist "$app" CFBundleShortVersionString)" = "$(read_plist "$widget" CFBundleShortVersionString)" ]
read_plist "$app" CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName
[ "$(read_plist "$app" ITSAppUsesNonExemptEncryption)" = false ]
test -f "$app/PrivacyInfo.xcprivacy"
if [ -e "$app/demo-feed.json" ]; then echo "Test data is in the release build"; exit 1; fi
echo "Archive of $id, version $(read_plist "$app" CFBundleShortVersionString) ($build), is ready to sign."
