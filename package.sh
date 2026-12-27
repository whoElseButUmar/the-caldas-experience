#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
name="The Caldas Experience"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Tools/Info.plist)
file="The-Caldas-Experience-$version-universal.dmg"
./build.sh
stage=$(mktemp -d .build/disk.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
chmod 755 "$stage"
ditto ".build/$name.app" "$stage/$name.app"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -format UDZO -fs HFS+ -volname "$name" -srcfolder "$stage" ".build/$file"
hdiutil verify ".build/$file"
(
    cd .build
    shasum -a 256 "$file" > SHA256SUMS
    shasum -a 256 -c SHA256SUMS
)
