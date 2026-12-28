#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
name="The Caldas Experience"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Tools/Info.plist)
# GitHub serves this fixed asset name from /releases/latest/download/.
file="The-Caldas-Experience.dmg"
zip="The-Caldas-Experience-$version-universal.zip"
output=.build
notarize=false
sign_update=false
if [[ ${1:-} == --sign-update ]]; then
    sign_update=true
    shift
fi
if [[ $# == 1 && $1 == --notarize ]]; then
    notarize=true
    output=.build/notarized
    identities=$(security find-identity -v -p codesigning |
        awk '/"Developer ID Application: / {print $2}')
    identity=${DEVELOPER_ID_SHA1:-"$identities"}
    if [[ ! "$identity" =~ ^[[:xdigit:]]{40}$ ]] || ! grep -Fqx "$identity" <<<"$identities"; then
        echo "A valid Developer ID Application certificate and private key are required." >&2
        echo "If you have multiple certificates, set DEVELOPER_ID_SHA1 to the desired fingerprint." >&2
        exit 1
    fi
    profile=${NOTARY_PROFILE:-caldas-notary}
    xcrun notarytool history --keychain-profile "$profile" >/dev/null
elif [[ $# != 0 ]]; then
    echo 'Usage: ./package.sh [--sign-update] [--notarize]' >&2
    exit 2
fi

# Packaging dependencies stay on the build Mac and out of the app bundle.
installer_env=.build/installer-env
if [[ ! -x "$installer_env/bin/python" ]]; then
    python3 -m venv "$installer_env"
fi
python="$installer_env/bin/python"
"$python" -m pip install --disable-pip-version-check --only-binary :all: --require-hashes \
    -r Tools/Installer/requirements.txt

./build.sh
stage=$(mktemp -d .build/disk.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
mkdir -m 755 "$stage/volume"
app="$stage/volume/$name.app"
image="$stage/$file"
ditto ".build/$name.app" "$app"

submit_and_staple() {
    local archive=$1 target=$2 report="$stage/report.plist"
    xcrun notarytool submit "$archive" --keychain-profile "$profile" \
        --wait --output-format plist > "$report"
    local status
    status=$(plutil -extract status raw -o - "$report")
    if [[ "$status" != Accepted ]]; then
        echo "Apple did not accept $archive. Submission details:" >&2
        plutil -p "$report" >&2
        exit 1
    fi
    xcrun stapler staple "$target"
    xcrun stapler validate "$target"
}

if $notarize; then
    codesign --force --sign "$identity" --timestamp --options runtime "$app/Contents/XPCServices/CaldasUpdater.xpc"
    codesign --force --sign "$identity" --timestamp --options runtime \
        --entitlements Tools/App.entitlements "$app"
    codesign --verify --all-architectures --deep --strict "$app"
    ditto -c -k --keepParent "$app" "$stage/app.zip"
    submit_and_staple "$stage/app.zip" "$app"
    codesign --verify --all-architectures --deep --strict "$app"
    spctl --assess --type execute --verbose=2 "$app"
    if command -v syspolicy_check >/dev/null; then
        syspolicy_check distribution "$app"
    fi
fi

"$python" Tools/Installer/disk_image.py build "$app" "$image"
if $notarize; then
    codesign --sign "$identity" --timestamp "$image"
    submit_and_staple "$image" "$image"
    codesign --verify --strict "$image"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$image"
fi
"$python" Tools/Installer/disk_image.py verify "$app" "$image"
(
    cd "$stage"
    shasum -a 256 "$file" > SHA256SUMS
    shasum -a 256 -c SHA256SUMS
)
mkdir -p "$output"
cp "$stage/SHA256SUMS" "$stage/$file.sha256"
mv "$image" "$stage/SHA256SUMS" "$stage/$file.sha256" "$output/"
echo "Created $output/$file"
if $sign_update; then
    ditto -c -k --keepParent "$app" "$stage/$zip"
    swiftc Tools/Updater/Release.swift Tools/SignUpdate.swift -o "$stage/sign-update"
    "$stage/sign-update" "$stage/$zip"
    mv "$stage/$zip" "$stage/$zip.sig" "$output/"
    echo "Publish $output/$file, $output/$file.sha256, $output/$zip and $output/$zip.sig."
fi
