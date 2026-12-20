<p align="center">
  <img src="docs/icon.png" width="128" alt="PinTop icon">
</p>

<h1 align="center">PinTop</h1>

<p align="center">
  Keep any window on top of all the others on your Mac, with one shortcut.
</p>

<p align="center">
  <a href="https://github.com/Aboode12111/PinTop/releases/latest/download/PinTop.dmg">
    <img src="https://img.shields.io/badge/Download-PinTop.dmg-FF4F6E?style=for-the-badge" alt="Download PinTop.dmg">
  </a>
</p>

<p align="center">
  <img src="docs/demo.gif" width="800" alt="PinTop demo: pin a video call so it stays on top while you work">
</p>


## Install

1. [Download **PinTop.dmg**](https://github.com/Aboode12111/PinTop/releases/latest/download/PinTop.dmg) and open it.
2. Drag **PinTop** into the **Applications** folder.
3. Open PinTop from **Applications** and turn on **Accessibility** when it asks.
   PinTop notices within a few seconds. After each update, macOS asks for this again.
   Still asking? In **System Settings → Privacy & Security → Accessibility**, select PinTop, click **–**, then click **Allow Accessibility** in PinTop again.

> [!NOTE]
> **See "PinTop" Not Opened?** macOS shows this for apps that aren't notarized by Apple.
> PinTop is safe to open:
>
> 1. Click **Done**.
> 2. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to PinTop.
> 3. Click **Open Anyway** again and enter your Mac password.
>
> You only need to do this once.

## Use

Click any window, then press **⌃ ⌥ P**. That window now stays on top.

macOS then shows its **Share a Window** screen: point at the window and click
**Share This Window**. To pin with just the shortcut, turn on **Screen Recording**
for PinTop in PinTop's Settings. It's optional.

| Shortcut | What it does |
|:--:|---|
| **⌃ ⌥ P** | Pin or unpin the window you're using |
| **⌃ ⌥ ⇧ P** | Unpin all windows |
| **⌃ ⌥ H** | Hide or show pinned windows |

- Click a pinned window to type in it. Its close button works as usual.
- Hover the pin badge in its corner and click to unpin.
- Change the shortcuts and colors in **Settings**. Click the pin in the menu bar to find it.

## Screenshots

<table>
  <tr>
    <td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/settings-shortcuts-dark.png"><img src="docs/settings-shortcuts-light.png" alt="Shortcuts settings"></picture></td>
    <td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/settings-appearance-dark.png"><img src="docs/settings-appearance-light.png" alt="Appearance settings"></picture></td>
  </tr>
  <tr>
    <td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/settings-pinned-dark.png"><img src="docs/settings-pinned-light.png" alt="Pinned windows"></picture></td>
    <td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/settings-general-dark.png"><img src="docs/settings-general-light.png" alt="General settings"></picture></td>
  </tr>
</table>

## Requirements

macOS 14 Sonoma or later, on an Apple silicon or Intel Mac.

## Privacy

PinTop works entirely on your Mac. It never saves or sends what it shows.
It needs **Accessibility** to follow the pinned window when it moves.
**Screen Recording** is optional: it only lets the shortcut pin a window
without the macOS picker. With it on, macOS sometimes asks you to confirm;
click **Allow**.

---

Want to build it yourself? See [BUILDING.md](BUILDING.md).
