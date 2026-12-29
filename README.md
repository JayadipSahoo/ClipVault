<p align="center"><img src="website/assets/icon.png" width="128" alt="ClipVault icon"></p>

<h1 align="center">ClipVault</h1>

<p align="center">A private, offline clipboard manager for macOS.</p>

<p align="center">
  <a href="https://jayadipsahoo.github.io/ClipVault/">Website</a> ·
  <a href="https://github.com/JayadipSahoo/ClipVault/releases/latest/download/ClipVault.dmg">Download for Mac</a>
</p>

## Privacy

- No networking code. ClipVault never connects to the internet.
- No automatic updates, analytics, telemetry, or accounts.
- No third-party dependencies.
- Clipboard history is kept in memory and cleared when you quit.
- Items marked as concealed or transient by password managers are ignored.

Accessibility access is used only to send `⌘V` to the app you are using. Folder access is used only to find new screenshots and move them to the Trash when you delete them from history.

## Features

- History of your 50 most recent text and image copies
- Floating history panel with click-to-paste and keyboard navigation
- Quick paste with `⌥V`
- Automatic capture of new screenshots (PNG, HEIC, JPG) from your macOS screenshot folder
- Screenshot detection by filename or `kMDItemIsScreenCapture` metadata
- Linked deletion that moves a screenshot file to the Trash when its history entry is deleted
- Cached images that stay usable if the source file is moved or deleted
- Menu bar toggles for screenshot auto-copy and linked deletion

## Install

Requires macOS 14 Sonoma or later on Apple Silicon or Intel.

1. Download [`ClipVault.dmg`](https://github.com/JayadipSahoo/ClipVault/releases/latest/download/ClipVault.dmg).
2. Open the DMG and drag **ClipVault** onto **Applications**.
3. Open ClipVault. Because the app isn't notarized by Apple, macOS shows a warning the first time. Click **Done**, then open **System Settings → Privacy & Security** and click **Open Anyway**. On macOS 14 you can Control-click the app and choose **Open**.
4. Allow access to your screenshot folder when prompted.
5. Click the ClipVault menu bar icon, choose **Grant Access…**, and enable ClipVault under **Privacy & Security → Accessibility**.

## Usage

| Shortcut | Action |
| --- | --- |
| `⌥V` | Paste the current clipboard |
| `⌥⇧V` | Open or close history |
| `↑` `↓` | Move through history |
| `↩` or click | Paste an item |
| `⌫` | Delete the selected item |
| `esc` | Close history |

## Build from source

```sh
scripts/bundle_app.sh --open
```

Run the tests:

```sh
swift test
```

If you only have the Command Line Tools installed and the build fails on SwiftUI macros, point `SDKROOT` at an older SDK:

```sh
SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift test
```

Package a release DMG:

```sh
scripts/package_release.sh
```

## Project layout

- `Sources/ClipVaultCore` — clipboard store, screenshot watcher, settings
- `Sources/ClipVault` — menu bar app, history panel, hotkeys, pasting
- `Tests` — unit and integration tests
- `website` — the project website, deployed to GitHub Pages
- `scripts` — build, signing, and packaging scripts

## License

[MIT](LICENSE)
