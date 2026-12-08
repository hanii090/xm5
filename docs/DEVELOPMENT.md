# XM5 development

XM5 uses Bluetooth RFCOMM for headset controls. SwiftUI and AppKit handle the macOS interface and IOBluetooth owns the link. The Rust driver models the protocol independently of either desktop UI.

| Path | Purpose |
| --- | --- |
| `macos/Sources/XM5` | Native menu-bar panel, settings, scenes, Activity, and macOS Bluetooth transport |
| `macos/Sources/XM5/Resources` | App mark and 18 language catalogs |
| `crates/core` | Sony and Bose drivers, capabilities, settings, and protocol tests |
| `crates/ffi` | Swift bindings generated with UniFFI |
| `crates/bluetooth` and `crates/app` | Bluetooth transports and the Linux tray app |
| `website` | Static landing page |

## macOS

Install Xcode and Rust. Xcode 26 or later builds in Liquid Glass support. The app runs on macOS 14 or later.

```sh
scripts/macos.sh run
scripts/macos.sh build
scripts/macos.sh package
scripts/macos.sh icon
scripts/macos.sh snapshots
swift test --package-path macos
```

The scripts generate Swift bindings and wrap the executable in an app bundle. A local build uses an ad-hoc signature. The universal package requires the Apple silicon and Intel Rust targets. Set `XM5_DEBUG=1` when launching to print headset events. The snapshots command renders app views with simulated headset data.

Apps and scenes ask the headset to change settings over the active connection. Where the protocol supports it, XM5 reads the setting back. Activity records requests as waiting until their reported value matches, or as unconfirmed if they time out or the connection drops. A newer request can replace an earlier request for the same control. XM5 keeps the latest 200 entries, including changes reported by the headset and app settings, on the Mac.

## Linux

Run `scripts/linux-build-deps.sh` to install dependencies on Ubuntu/Debian. Use `cargo run -p xm5` to run the tray app or `scripts/package-linux.sh` to produce a release archive. Run `xm5 status --json --follow` to stream status to scripts and `xm5 mode next` to cycle listening modes. The settings file is `$XDG_CONFIG_HOME/xm5/settings.json`.

## Tests and releases

```sh
cargo fmt --all --check
cargo test --workspace
cargo clippy --workspace --all-targets -- -D warnings
```

The included GitHub workflow packages releases in the repository that owns the workflow. Set `XM5_RELEASE_REPO=owner/repo` when manually building a distribution that should check for updates. Local builds with no repository configured use Bluetooth without a release check. Use `XM5_ARTIFACTS` to install an archive from a local folder.

Open `website/index.html` or run `python3 -m http.server 8000 --directory website` from the repository root. The download link opens [GitHub Releases](https://github.com/hanii090/xm5/releases). The current preview DMG is for Apple silicon Macs.
