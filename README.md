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

<p align="center"><a href="docs/demo.mp4">Watch the demo in HD</a></p>

## Install

1. [Download **PinTop.dmg**](https://github.com/Aboode12111/PinTop/releases/latest/download/PinTop.dmg) and open it.
2. Drag **PinTop** into the **Applications** folder.
3. Open PinTop and allow the two permissions it asks for.

> [!NOTE]
> If macOS says it can't check PinTop, open **System Settings → Privacy & Security**
> and click **Open Anyway**. You only need to do this once.

## Use

Click any window, then press **⌃ ⌥ P**. That window now stays on top.

| Shortcut | What it does |
|:--:|---|
| **⌃ ⌥ P** | Pin or unpin the window you're using |
| **⌃ ⌥ ⇧ P** | Unpin all windows |
| **⌃ ⌥ H** | Hide or show pinned windows |

- Click a pinned window to type in it.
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
It needs **Screen Recording** to draw the pinned window on top, and
**Accessibility** to follow the window when it moves.

---

Want to build it yourself? See [BUILDING.md](BUILDING.md).
