# Building PinTop

## From source

You need macOS 14 or later and Apple's command line tools. If `swift` isn't
installed yet, run this once:

```bash
xcode-select --install
```

Build and install straight into Applications:

```bash
./build.sh install
```

Or build the drag-to-install disk image in `dist/PinTop.dmg`:

```bash
./scripts/make-dmg.sh
```

For the styled installer window, install `create-dmg` first with
`brew install create-dmg`.

**Rebuilding often?** Local builds are ad-hoc signed, so macOS asks for both
permissions again after every rebuild. To avoid that, create a code-signing
certificate in Keychain Access (Certificate Assistant → Create a Certificate →
type "Code Signing") and build with:

```bash
SIGN_IDENTITY="Your Cert Name" ./build.sh install
```

## Releases

Every push to `main` builds PinTop on GitHub's Mac machines. The disk image and
fresh Settings screenshots are attached to each run under **Actions**.

To publish a version, go to **Releases → Draft a new release** on GitHub, type a
new tag such as `v1.0.1`, and click **Publish release**. The build then attaches
`PinTop.dmg` to it automatically, which is where the README's download link
points. Pushing a `v*` tag does the same.

### Removing the "can't check" warning

Add these repository secrets from an Apple Developer account. The build then
signs and notarizes the app automatically.

| Secret | Value |
|---|---|
| `MACOS_CERT_P12` | Your "Developer ID Application" certificate as .p12, base64-encoded |
| `MACOS_CERT_PASSWORD` | The password of that .p12 |
| `MACOS_SIGN_IDENTITY` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `APPLE_ID` | Your Apple ID email |
| `APPLE_APP_PASSWORD` | An app-specific password from appleid.apple.com |
| `APPLE_TEAM_ID` | Your 10-character team ID |

## Screenshots

`PinTop --snapshots <folder>` draws every Settings page in light and dark mode
to PNG files and quits. The build runs it on each push.

## How it works

macOS doesn't let one app change the stacking order of another app's windows.
PinTop works around that:

1. It streams the pinned window with ScreenCaptureKit into a borderless panel
   at the floating window level, exactly over the real window. The window is
   chosen in macOS's window picker (`SCContentSharingPicker`), so PinTop needs
   no Screen Recording permission.
2. It follows the real window with Accessibility notifications as it moves or
   resizes.
3. Clicking the floating copy brings the real window forward, so you type
   into the real app. When you switch away, the copy takes over again.

## Project layout

```
Package.swift            Swift package (macOS 14+)
build.sh                 Builds, bundles and signs PinTop.app
scripts/make-dmg.sh      Wraps the app in a drag-to-Applications disk image
.github/workflows/       Builds the disk image and publishes releases
Resources/               Info.plist, app icon, installer background
docs/                    README images and demo
Sources/PinTop/
  Core/                  Hotkeys, Accessibility, capture, overlay, pin logic, settings
  UI/                    Menu bar, toast, Settings window and pages
```
