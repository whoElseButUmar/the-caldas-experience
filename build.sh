#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
name="The Caldas Experience"
stage=$(mktemp -d .build/bundle.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/$name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
service="$app/Contents/XPCServices/CaldasUpdater.xpc"
mkdir -p "$service/Contents/MacOS"
cp Tools/Updater/Info.plist "$service/Contents/"
slices=()
for arch in arm64 x86_64; do
    swiftc -O -whole-module-optimization -target "$arch-apple-macos13.0" \
        -module-name Caldas Sources/Caldas/*.swift -o "$stage/$arch"
    swiftc -O -whole-module-optimization -target "$arch-apple-macos13.0" \
        Sources/Caldas/UpdateProtocol.swift Tools/Updater/*.swift -o "$stage/updater-$arch"
    slices+=("$stage/$arch")
done
lipo -create "$stage/updater-arm64" "$stage/updater-x86_64" -output "$service/Contents/MacOS/CaldasUpdater"
codesign --force --sign - --options runtime "$service"
lipo -create "${slices[@]}" -output "$app/Contents/MacOS/$name"
swiftc -D OFFLINE_RENDER Sources/Caldas/{Drawing,Dynamics,Antics,Motion,Finnegan,Wander,Model,Renderer,Rig}.swift Tools/Art.swift -o "$stage/art"
"$stage/art" "$stage"
iconutil -c icns "$stage/Caldas.iconset" -o "$app/Contents/Resources/Caldas.icns"
cp Tools/Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --options runtime --entitlements Tools/App.entitlements "$app"
codesign --verify --all-architectures --deep --strict --verbose=2 "$app"
lipo "$app/Contents/MacOS/$name" -verify_arch arm64
lipo "$app/Contents/MacOS/$name" -verify_arch x86_64
rm -rf ".build/$name.app"
mv "$app" .build/
