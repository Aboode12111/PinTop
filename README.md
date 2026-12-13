# PinTop

[![Build](https://github.com/Aboode12111/PinTop/actions/workflows/build.yml/badge.svg)](https://github.com/Aboode12111/PinTop/actions/workflows/build.yml)

Keep any window on top of every other window on your Mac with one shortcut.

Click a window, press **⌃⌥P** (Control-Option-P), and it floats above everything.
Press it again to let go.

## Install

1. **[Download PinTop.dmg](https://github.com/Aboode12111/PinTop/releases/latest/download/PinTop.dmg)**
   and open it.
2. Drag **PinTop** onto the **Applications** folder.
3. Open PinTop from Applications. A pin appears in your menu bar.

Works on macOS 14 Sonoma or later, on Apple silicon and Intel Macs.

**First time opening it?** PinTop isn't from the App Store, so macOS may say it
can't check the app. Open **System Settings → Privacy & Security**, scroll down
and click **Open Anyway**. You only need to do this once.

## First launch: two permissions

PinTop opens its **Permissions** page and walks you through both steps:

| Permission | Why PinTop needs it |
|---|---|
| **Accessibility** | To find the window you're using, follow it when it moves, and bring it forward when you click it. |
| **Screen Recording** | To draw a live copy of the pinned window above other apps. Nothing is saved or sent anywhere. |

After you allow Screen Recording, macOS needs PinTop to restart. The page shows
a **Restart PinTop** button for this.

> **Updating?** macOS may ask for both permissions again after you install a new
> version. Turn PinTop off and on again in each list if pinning stops working.

## Using it

| Shortcut (default) | What it does |
|---|---|
| **⌃⌥P** | Pin or unpin the window you're using |
| **⌃⌥⇧P** | Unpin all windows |
| **⌃⌥H** | Hide or show pinned windows without unpinning them |

You can change all three in **Settings → Shortcuts**: click a shortcut and press
the new keys. Esc cancels and Delete clears it.

While a window is pinned:

- **Click it** to use it, like any other window.
- **Drag its title bar** to move it, even while it floats.
- **Hover the pin badge** in its top-right corner and click to unpin.
- **Right-click it** for Bring to Front, Unpin, and background opacity.

You can also pin without the keyboard. In the menu bar, choose **Choose a Window
to Pin…** to see thumbnails of your open windows and pick one.

## Settings

- **General:** open at login, menu bar icon, on-screen messages and sounds,
  float level, showing pins on every desktop, and smoothness (30, 60 or 120 fps).
- **Shortcuts:** record your own keys, with a check for keys macOS won't allow.
- **Appearance:** outline color, thickness and corner roundness, the pin badge,
  and background opacity, with a live preview you can drag around.
- **Pinned Windows:** everything pinned right now, with Show and Unpin buttons.
- **Permissions:** live status for both permissions.

If you hide the menu bar icon, open PinTop again from Applications to get back
to Settings.

## How it works

macOS doesn't let one app change the stacking order of another app's windows
(unless you turn off System Integrity Protection, which PinTop never asks for).
PinTop works around that:

1. It streams the pinned window's pixels with ScreenCaptureKit into a borderless
   panel at the floating window level, placed exactly over the real window.
2. It tracks the real window with Accessibility notifications, so the copy
   follows it when it moves or resizes.
3. When you click the floating copy, PinTop brings the real window forward and
   hides the copy, so you're typing into the real app. When you switch to
   something else, the copy takes over again.

The window unpins itself when you close it or quit its app.

## Known limits

- Scrolling over a floating copy doesn't scroll it. Click it first.
- With "Follow me to every desktop" on, a window that lives on another desktop
  may show a paused image until you go back to its desktop.
- macOS 15 and later may occasionally ask you to confirm PinTop's Screen
  Recording access again. That's a system prompt that every screen-capture app
  gets.

## Build from source

You need macOS 14 or later and Apple's command line tools. If `swift` isn't
installed yet, run this once:

```bash
xcode-select --install
```

Then, from this folder, build and install straight into Applications:

```bash
./build.sh install
```

Or build the drag-to-install disk image in `dist/PinTop.dmg`:

```bash
./scripts/make-dmg.sh
```

For the styled installer window, install `create-dmg` first with
`brew install create-dmg`.

**Rebuilding often?** Local builds are ad-hoc signed, so macOS treats every
rebuild as a new app and asks for both permissions again. To avoid that, create
a code-signing certificate in Keychain Access (Certificate Assistant → Create a
Certificate → type "Code Signing") and build with
`SIGN_IDENTITY="Your Cert Name" ./build.sh install`.

### Releases

Every push to `main` builds PinTop on GitHub's Mac machines. The disk image is
attached to the run under **Actions**. Pushing a tag such as `v1.0.1`
also publishes it on the **Releases** page, which is where the download link
above points.

To ship an app that opens without the "can't check" warning, add these
repository secrets from an Apple Developer account. The workflow then signs and
notarizes it automatically.

| Secret | Value |
|---|---|
| `MACOS_CERT_P12` | Your "Developer ID Application" certificate exported as .p12, base64-encoded |
| `MACOS_CERT_PASSWORD` | The password of that .p12 |
| `MACOS_SIGN_IDENTITY` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `APPLE_ID` | Your Apple ID email |
| `APPLE_APP_PASSWORD` | An app-specific password from appleid.apple.com |
| `APPLE_TEAM_ID` | Your 10-character team ID |

## Project layout

```
Package.swift            Swift package (macOS 14+)
build.sh                 Builds, bundles and signs PinTop.app
scripts/make-dmg.sh      Wraps the app in a drag-to-Applications disk image
.github/workflows/       Builds the disk image and publishes releases
Resources/               Info.plist, app icon, installer background
Sources/PinTop/
  main.swift, AppDelegate.swift
  Core/                  Hotkeys, Accessibility, capture, overlay, pin logic, settings
  UI/                    Menu bar, on-screen message, Settings window and pages
```
