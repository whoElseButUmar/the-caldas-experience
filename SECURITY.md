# Security and privacy

The pets work offline on both platforms. There’s no account, advertising, usage tracking or automatic crash reporting in the app. Update checks are optional and off by default.

The website serves its own artwork, fonts and videos. It sets no tracking cookies and includes no analytics scripts. Cloudflare serves the website and GitHub serves releases. Each receives ordinary request information such as your IP address when you connect. Cloudflare also adds a Network Error Logging header to the website. Browsers that support it may send details about network failures to Cloudflare. This applies to visits to the website.

## Reporting a concern

Use [GitHub’s private vulnerability reporting form](https://github.com/whoElseButUmar/the-caldas-experience/security/advisories/new) for security issues. Include the version, operating system, impact and steps to reproduce. Please omit passwords, tokens and personal files. The latest public release is the supported version.

## Windows

The Windows app runs under your account. The offline installer requires no administrator privileges and adds no login task or service. The optional installer adds the app to your local Programs folder and creates a Start menu shortcut. Windows downloads are unsigned. Verify the SHA-256 checksums on the Windows release page or [build from source](Windows/README.md#build-and-test).

The pets use pointer position, mouse button and modifier states, display boundaries and visible window edges. When a kitten follows the pointer, the app also listens for mouse wheel movement to adjust the kitten’s gaze. It does not read the clipboard or look up window titles. Only the optional window bite uses pixels. Settings are stored under `HKEY_CURRENT_USER\Software\The Caldas Experience`. The installer removes that key on uninstall. The kittens save their activity preferences separately through Foundation’s local user defaults.

The pets chase a pointer copy by default. **Allow Moving My Pointer** lets a pet carry the real pointer during a requested game or a spontaneous chase. Spontaneous chases need six seconds of pointer inactivity. The app checks recent input and mouse buttons, limits each carry to the current display and stops on user input or after 20 seconds. It never generates clicks or disables input.

Keep the packaged DLLs alongside the executable. The app loads the engine from the application directory and restricts dependency lookup to that directory and Windows system files. **View Releases on GitHub** opens your browser.

### Windows updates

The updater contacts GitHub only for **Check for Updates…** or when **Install Updates Automatically** is on. Automatic updates are off by default. They check once a day while the app is running. GitHub receives normal HTTPS request information such as your IP address. Pet activity and preferences stay on the PC.

The helper runs under the current account for one check. It verifies the Windows release list with a built-in P-256 public key. The signed record binds a stable version to SHA-256 hashes for the x64 and Arm64 ZIPs. The helper checks for a newer version, verifies the chosen ZIP before extraction and checks the packaged version and processor type. It stages the files beside the app, then asks the current copy to exit. It keeps backups while replacing files and tries to restore the previous version if replacement or launch fails. This update signature is separate from Windows publisher signing.

### Publishing a Windows update

Publish both tested installers, both portable ZIPs and SHA256SUMS.txt on GitHub under `windows-vX.Y.Z` with `--latest=false`. Keep the existing asset names. Verify the public asset hashes against the tested files. Then run the following commands on the release Mac with the correct version and download directory.

```sh
mkdir -p .build/update updates
swiftc -swift-version 6 -parse-as-library Tools/SignWindows.swift -o .build/update/sign
.build/update/sign X.Y.Z /path/to/verified/downloads updates/windows.txt
```

Commit the signed record to `main` only after the assets are public. This triggers a live upgrade check for both architectures. The signing key is stored outside the repository in `~/Library/Application Support/Caldas Release Signing/windows-p256.key`. Back it up securely. Existing clients trust the matching public key.

## Mac

The app polls the pointer location, mouse buttons and modifier state. It listens for scroll-wheel changes only in Follow Pointer mode. The desktop overlays let clicks reach the app underneath. Hold Option and move without clicking when cleaning up.

Caldas, Amélia, Ducky and Finnegan carry a drawing of an arrow by default. **Desktop Mischief → Allow Moving My Pointer** lets all four carry the real pointer for up to 20 seconds on the same display. The kittens can pass it between them during a chase. The app checks how long ago you typed or scrolled without reading key codes. Moving the pointer or pressing a mouse button interrupts the carry. The app never generates clicks, hides the pointer or disables mouse input.

While the kittens explore, Ducky takes a window bite or the menu checks whether a jump is possible, the app asks macOS for a list of visible windows. It checks window numbers, positions, sizes, stacking order, opacity and process IDs to find exposed edges and skip its own windows. It ignores window titles and keeps landing spots in memory. Only the optional window bite uses window content.

### Window bites on both platforms

**Take a Window Bite** copies one small image from a visible window edge (112 × 144 points at standard pet size). This can include private text. It displays the piece beside Ducky and covers the matching area with a click-through overlay. It leaves the source app and its files unchanged. The pets discard the image when you catch Ducky, open the menu or interrupt the game. The app never saves or transmits it.

Automatic bites are off by default. They require both automatic mischief and **Allow Automatic Window Bites**. On Mac, the feature also requires Screen Recording permission. Denying access leaves the other games available.

The app stores pet size, movement mode, automatic play, mischief, pointer movement, sound and visibility settings locally. It also saves each kitten’s activity preferences, preferred sleeping side, trust level and shared nap count. The remembered nap location stays in memory and disappears when you quit. It does not record pointer history, capture the screen, read the clipboard or collect analytics. It also stores your update preference and the time of the last automatic check.

## Mac in-app updates

The pets run in App Sandbox without a network entitlement. A bundled XPC service handles updates outside the sandbox with your user permissions. It has no login item or privileged installer. It contacts GitHub when you choose **Check for Updates…** or enable automatic updates. Automatic checks repeat daily while the app is running. GitHub receives normal HTTPS request information such as your IP address. Pet preferences and desktop activity stay on your Mac.

The service checks the [latest GitHub release](https://docs.github.com/en/rest/releases/releases#get-the-latest-release) for this repository and accepts only newer, stable versions. It verifies the ZIP’s Ed25519 signature against the public key in `Tools/Updater/Release.swift` before unpacking it. It checks the app identifier, executable name, version, minimum macOS version and code signature. It swaps the bundles in place and attempts to restore the previous copy if the replacement fails to launch.

### Publishing updates

Run `./package.sh --sign-update` on the release Mac. For a notarized build, add `--notarize` after that flag. The signing tool reads the private key from `~/Library/Application Support/Caldas Release Signing/update.key`. Keep a secure backup outside the repository. A replacement key won’t work with installed versions that trust the original key.

Create a draft release with a tag matching the app version. Attach all four files printed by the packaging script before marking it as the latest stable release.

- Keep the names `The-Caldas-Experience.dmg` and `The-Caldas-Experience.dmg.sha256` for the illustrated installer and its checksum. The website follows [the latest installer](https://github.com/whoElseButUmar/the-caldas-experience/releases/latest/download/The-Caldas-Experience.dmg) by filename.
- Keep the version in the updater ZIP and its matching `.zip.sig`. The app looks for those exact names.

After publishing, download the installer and checksum from the release. Run `shasum -a 256 -c The-Caldas-Experience.dmg.sha256` and open the image to check that the paw prints point from the app to Applications.

## Checking a release

The release uses local ad hoc signing and the hardened runtime. There is no Apple Developer ID signature or Apple notarization ticket. The checksum detects a mismatched download. It cannot authenticate the publisher independently of GitHub.

After mounting the disk image, inspect the bundle with these commands.

```sh
app="/Volumes/The Caldas Experience/The Caldas Experience.app"
codesign --verify --deep --strict --all-architectures "$app"
codesign --display --entitlements - "$app"
lipo -archs "$app/Contents/MacOS/The Caldas Experience"
```

Keep macOS security protections enabled. You can review the build scripts and compile from the release tag instead of using the binary. Tests only cover the configurations and paths exercised.

## Producing a notarized release

Run `security find-identity -v -p codesigning` on the release Mac. It must list a valid [Developer ID Application certificate](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) with its private key. When several match, set `DEVELOPER_ID_SHA1` to the chosen fingerprint. The certificate identifies the publisher publicly.

Store notarization credentials locally with `xcrun notarytool store-credentials caldas-notary` and follow Apple's secure prompts. To use an existing Keychain profile, set `NOTARY_PROFILE` to its name. Keep private keys and passwords out of the repository and command history.

Run `./package.sh --notarize` from a reviewed checkout. This submits a signed app archive and then the signed disk image to Apple. The script attaches both tickets for offline verification and checks both artifacts with Gatekeeper. A successful run writes the disk image and checksum under `.build/notarized/`. Check the exit status before publishing. The ordinary `./package.sh` command still creates a local ad hoc build.

Publish the verified disk image and its checksum together as a new version. Update the release notes and signing status in the README and this file at that time.
