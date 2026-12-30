<div align="center">
  <img src="assets/logo.png" width="160" alt="Floating Dock logo">
  <h1>Floating Dock</h1>
  <p>A glass launcher that stays out of sight until you point at its edge. Your whole screen, and still a dock.</p>
  <p>
    <a href="../../actions/workflows/ci.yml"><img src="../../actions/workflows/ci.yml/badge.svg" alt="CI status"></a>
    <a href="https://sharat.github.io/floating-dock/">Website</a> ·
    <a href="#install">Install</a> ·
    <a href="docs/architecture.md">How it works</a> ·
    <a href="CONTRIBUTING.md">Contributing</a>
  </p>
</div>

<p align="center"><img src="docs/images/popup.png" width="640" alt="The popup, searching for “w”: a Wi-Fi switch, apps and settings pages"></p>

## What it does

<img src="docs/images/bar.png" width="150" align="right" alt="The bar on the left edge of the screen holding five apps, with dots beside the two that are open">

**The bar** hides past the edge of your screen, so your windows get all of it.

- Rest the pointer on its edge and it slides in, even over a full-screen app. Move away and it's gone.
- Drag it to any edge. It snaps there and stays clear of the Dock and menu bar.
- Brushing past the edge, clicking there or selecting text up to it doesn't bring it up.
- Holds apps, websites, files and folders. Drag them to its edge and drop them on, or add them in Settings.
- A dot marks the apps that are open.
- Four sizes: tiny, small, medium and large. If you'd rather always see it, turn hiding off in Settings.

**The popup** opens with <kbd>⌘</kbd><kbd>⇧</kbd><kbd>\\</kbd> from anywhere.

- Shows what you opened recently, topped up from the bar.
- Type to find apps, System Settings pages and your Apple Shortcuts. No web results.
- Flip Wi-Fi, Bluetooth, dark mode, mute and hiding the Mac's Dock without leaving it.
- Press <kbd>1</kbd> to <kbd>9</kbd> to open a row, or use <kbd>↑</kbd> <kbd>↓</kbd> and <kbd>Return</kbd>.

Both use Apple's own Liquid Glass and follow your Appearance and Accessibility settings.

## Install

Floating Dock is in **beta**. You need **macOS 27**, a Mac with **Apple silicon** and **Xcode 27.3**.

```sh
git clone https://github.com/sharat/floating-dock
cd floating-dock
./install.sh
```

That builds the app on your Mac, puts it in Applications and opens it. To update, run `git pull` and
`./install.sh` again. Your settings are kept.

### Without Xcode

Download the `.dmg` from [Releases](../../releases) and drag Floating Dock to Applications. It is marked
**unsigned** because Apple hasn't checked it, so macOS blocks the first launch: open **System Settings › Privacy & Security**, scroll
down and choose **Open Anyway**.

To check that a download was built from this repository, use the [GitHub CLI](https://cli.github.com),
where `0.9.0` is your version:

```sh
gh attestation verify Floating-Dock-0.9.0-arm64-unsigned.dmg --repo sharat/floating-dock
```

## Build

There are no dependencies beyond Xcode.

| Command | What it does |
| --- | --- |
| `./install.sh` | Builds, installs and opens the app |
| `swift test` | Runs the tests |
| `./scripts/build-app.sh` | Builds the app into `build/` |
| `./scripts/package.sh` | Builds the `.dmg` and `.zip` into `dist/` |
| `./scripts/render-assets.sh` | Re-renders the logo and app icon (needs Blender 5) |

## Good to know

- **Can't find the bar?** It shows itself for a few seconds when the app opens. It starts in the middle of the
  right edge.
- **Want the whole screen?** The Mac's own Dock can hide too: use the switch in the menu bar menu or the popup.
- **No menu bar icon?** macOS hides it when the menu bar is full. Search the popup for "Turn Bar
  On or Off" or "Floating Dock Settings" instead.
- **Safari's Show Tab Overview** uses the same shortcut and won't work while this app runs. Change
  the popup's shortcut in Settings.
- **Digits open rows,** so you can't type a digit that matches a row number. To find 1Password, type "pass".
- **Bluetooth** has no public switch, so the app uses undocumented macOS calls. If they stop working,
  it opens Bluetooth settings instead.

## Privacy

Floating Dock collects nothing. It uses the network only when you add a website, to ask that site for its
icon. Your setup, and a record of what you
open and when, stay in `~/Library/Application Support/Floating Dock/`. Delete that folder to reset them.

It asks for two permissions, each only when you first use the switch that needs it: Bluetooth, and control
of System Events for dark mode and hiding the Dock.

## Licence

[MIT](LICENSE)
