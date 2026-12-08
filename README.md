<div align="center">
  <img src="assets/icon.png" alt="XM5 app icon" width="96" height="96">
  <h1>XM5</h1>
  <p><strong>Your WH-1000XM5 controls in the Mac menu bar.</strong></p>
  <p>Switch noise modes, tune the equalizer, and recall your favourite listening settings with a shortcut.</p>
  <p><a href="https://github.com/hanii090/xm5/raw/f9b829549392e1aead66b66132b1bc9eabf97275/XM5-macos-arm64.dmg"><strong>Download for Mac (.dmg)</strong></a> · <a href="#build-from-source">Build from source</a> · <a href="https://github.com/hanii090/xm5/issues">Report an issue</a></p>
  <p>Apple silicon preview · macOS 14+ · MIT</p>
</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/images/overview-light.png">
    <img src="docs/images/overview-dark.png" alt="XM5 Overview with headset battery, listening modes, and Focus, Commute, and Calls scenes" width="704">
  </picture>
</p>

## Install

1. Download [**XM5 for Mac (.dmg)**](https://github.com/hanii090/xm5/raw/f9b829549392e1aead66b66132b1bc9eabf97275/XM5-macos-arm64.dmg), open it, and drag **XM5** into **Applications**.
2. Pair your headset in **System Settings → Bluetooth**.
3. Open XM5 from **Applications**, allow Bluetooth access, then click the headphones icon in the menu bar.

The downloadable preview is for **Apple silicon** Macs running **macOS 14 or later**. Liquid Glass appears on macOS 26 and later. The preview is ad-hoc signed, so macOS may ask for first-launch approval. [Apple’s guide to opening an app safely](https://support.apple.com/en-gb/102445)

<details>
<summary>Verify the installer checksum</summary>

```sh
shasum -a 256 XM5-macos-arm64.dmg
```

The SHA-256 should be `2d7a4e7f61ceb1412509a8431705042f6b079aa6039f0bf11ed0a16376250ecb`.

</details>

## What you can do

| | |
| --- | --- |
| **Noise and sound** | Switch noise cancelling, ambient sound, or off. Adjust ambient level, focus on voices, tune the EQ, and see battery and connection details. |
| **Listening scenes** | Use Focus for quiet work, Commute for announcements, and Calls to bring voices forward. Save a custom scene with your current mode, ambient settings, sound effects, and EQ. |
| **Activity** | See what was sent, what the headset reported, and what it confirmed. A request stays unconfirmed if XM5 cannot read back a matching setting. |
| **Reconnect and open at login** | XM5 remembers the last connected headset. Keep it available in the menu bar by enabling **Open at login** in Settings. |
| **18 interface languages** | Follow your Mac’s language or choose one in Settings, including Arabic, Urdu, Japanese, and Simplified and Traditional Chinese. |

<details>
<summary>See the Activity page</summary>

<img src="website/media/activity-dark.webp" alt="XM5 Activity shows confirmed changes, a headset report, and an unconfirmed change" width="704">

</details>

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘1` through `⌘8` | Overview, Noise Control, Sound, Devices, Headset, Scenes, Activity, Settings |
| `⌃⌘1` through `⌃⌘9` | Apply one of the first nine scenes while the panel is open |
| `⌘K` | Connect the last headset or choose a paired device |
| `⌘R` | Refresh headset state and battery |
| `⌃⌥⌘N` | Cycle listening modes from any app after enabling the global shortcut in Settings |

For Shortcuts, Raycast, or another launcher, use `xm5://mode/next` or `xm5://mode/noise-cancelling`.

## Compatibility and privacy

XM5 is designed around the **Sony WH-1000XM5**. The shared driver also includes support for WH-1000XM6, WH-CH720N, ULT WEAR, WF-1000XM4, WF-1000XM5, WF-1000XM6, LinkBuds S, and Bose QuietComfort 35 and 35 II. Controls and hardware coverage vary by model.

The app communicates directly with your headset over Bluetooth. Scenes, preferences, and recent Activity stay on your Mac. No account is required. When a build has a release repository configured, it can check GitHub for updates.

## Build from source

Install [Xcode 26 or newer](https://developer.apple.com/xcode/) and [Rust](https://rustup.rs/), then run:

```sh
git clone https://github.com/hanii090/xm5.git
cd xm5
scripts/macos.sh build
open dist/XM5.app
```

The app uses SwiftUI, AppKit, and IOBluetooth. A shared Rust core handles the headset protocol with UniFFI bindings. See the [development guide](docs/DEVELOPMENT.md) for tests, the Linux tray app, and running the [static website](website/).

For a hardware issue, include the exact headset model, firmware, macOS version, and steps to reproduce. [Open an issue](https://github.com/hanii090/xm5/issues/new)

## Credits and licence

XM5 is distributed under the [MIT License](LICENSE). It builds on [Sound Connect by aecca and contributors](https://github.com/aecca/sound-connect).

The headset drivers draw on protocol research from [Gadgetbridge](https://gadgetbridge.org), [SonyHeadphonesClient](https://github.com/mos9527/SonyHeadphonesClient), [Sony Device Center](https://github.com/marconvcm/sony-device-center), [acouplet](https://github.com/baglayan/acouplet), [bosectl](https://github.com/alabalag1/bosectl), and [based-connect](https://github.com/Denton-L/based-connect).

XM5 is an independent project. Sony, Bose, and their product names are trademarks of their respective owners.
