# Security and privacy

## Reporting a concern

Use [GitHub’s private vulnerability reporting form](https://github.com/whoElseButUmar/the-caldas-experience/security/advisories/new) for security issues. Include the version, macOS version, impact and steps to reproduce. Please omit passwords, tokens and personal files. The latest public release is the supported version.

## What the app does

The app polls the pointer location, primary mouse button and modifier state, and listens for scroll-wheel changes so the kitten can react across apps. It handles ordinary keys inside the pond when that window has focus. The desktop overlays let clicks reach the app underneath. Hold Option and move without clicking when cleaning up.

The app stores size and sound preferences locally. It does not record pointer history, capture the screen, read the clipboard or collect analytics. It makes no network requests. It has no updater, login item, privileged installer or persistent helper.

## Checking a release

The packaged app requests only the App Sandbox entitlement. It has no network or user-selected file entitlement. The release uses local ad hoc signing and the hardened runtime. There is no Apple Developer ID signature or Apple notarization ticket. The checksum detects a mismatched download. It cannot authenticate the publisher independently of GitHub.

After mounting the disk image, inspect the bundle with these commands.

```sh
app="/Volumes/The Caldas Experience/The Caldas Experience.app"
codesign --verify --deep --strict --all-architectures "$app"
codesign --display --entitlements - "$app"
lipo -archs "$app/Contents/MacOS/The Caldas Experience"
```

Keep macOS security protections enabled. You can review the build scripts and compile from the release tag instead of using the binary. Tests only cover the configurations and paths exercised.
