#!/usr/bin/env bash
# Builds and runs XM5 on macOS. macOS only lets a program use
# Bluetooth when it runs as an app bundle that explains why it needs it, so
# every binary gets wrapped in a minimal bundle.
#
#   scripts/macos.sh run            Build a debug copy of the native app and open it
#   scripts/macos.sh build          Build XM5.app for this Mac without opening it
#   scripts/macos.sh app            Build XM5.app into dist/ and open it
#   scripts/macos.sh package        Build the release: a universal app zipped in dist/
#   scripts/macos.sh icon           Rebuild macos/AppIcon.icns from assets/icon.png
#   scripts/macos.sh snapshots      Capture panels with a simulated headset in docs/images
#   scripts/macos.sh gpui           Build the GPUI app (the Linux UI) and open it
#   scripts/macos.sh probe [args]   Build the probe example and print its output
set -euo pipefail

cd "$(dirname "$0")/.."
if ! command -v cargo >/dev/null && [ -f "$HOME/.cargo/env" ]; then source "$HOME/.cargo/env"; fi

VERSION="$(/usr/bin/sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)"

bundle() { # <binary> <app path> <bundle id> <display name> [URL scheme] [Swift resources]
  local binary=$1 app=$2 id=$3 name=$4 scheme=${5:-} resources=${6:-} urls="" release_xml=""
  local repository=${XM5_RELEASE_REPO:-}
  if [ -n "$repository" ]; then
    [[ "$repository" =~ ^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$ ]] || { echo "XM5_RELEASE_REPO must be owner/repo" >&2; return 1; }
    release_xml="<key>XM5ReleaseRepository</key><string>$repository</string>"
  fi
  if [ -n "$scheme" ]; then
    urls="<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>$id</string><key>CFBundleURLSchemes</key><array><string>$scheme</string></array></dict></array>"
  fi

  rm -rf "$app"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  cp "$binary" "$app/Contents/MacOS/"
  cp macos/AppIcon.icns LICENSE "$app/Contents/Resources/"
  if [ -n "$resources" ]; then
    ditto "$resources" "$app/Contents/Resources/XM5_XM5.bundle"
  fi
  cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$id</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>$(basename "$binary")</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSBluetoothAlwaysUsageDescription</key><string>XM5 uses Bluetooth to read and change your headphone settings.</string>
  $urls
  $release_xml
</dict>
</plist>
EOF
  codesign --force --sign - "$app" >/dev/null 2>&1
}

# Compiles the shared Rust protocol core and generates its Swift bindings
# into macos/Generated, where the Swift package expects them. With
# `universal`, the library covers both Apple Silicon and Intel Macs.
core() {
  local out=macos/Generated lib=target/release/libxm5_core.a
  cargo build --release -p sc-ffi
  if [ "${1:-}" = universal ]; then
    rustup target add aarch64-apple-darwin x86_64-apple-darwin >/dev/null
    cargo build --release -p sc-ffi --target aarch64-apple-darwin
    cargo build --release -p sc-ffi --target x86_64-apple-darwin
    lib=target/universal/libxm5_core.a
    mkdir -p target/universal
    lipo -create -output "$lib" \
      target/aarch64-apple-darwin/release/libxm5_core.a \
      target/x86_64-apple-darwin/release/libxm5_core.a
  fi
  rm -rf "$out"
  mkdir -p "$out/XM5Core" "$out/include" "$out/bindings"
  cargo run -q --release -p sc-ffi --bin uniffi-bindgen -- generate \
    --no-format --metadata-no-deps target/release/libxm5_core.dylib --language swift --out-dir "$out/bindings"
  mv "$out/bindings/xm5_core.swift" "$out/XM5Core/"
  mv "$out/bindings/xm5_coreFFI.h" "$out/include/"
  mv "$out/bindings/xm5_coreFFI.modulemap" "$out/include/module.modulemap"
  rm -rf "$out/bindings"
  xcodebuild -create-xcframework -library "$lib" \
    -headers "$out/include" -output "$out/XM5CoreFFI.xcframework" >/dev/null
}

native() { # <debug|release> <bundle path>
  core
  swift build --package-path macos --disable-sandbox -c "$1"
  local bin
  bin="$(swift build --package-path macos --disable-sandbox -c "$1" --show-bin-path)/XM5"
  bundle "$bin" "$2" app.xm5.control "XM5" xm5 "$(dirname "$bin")/XM5_XM5.bundle"
}

relaunch() { # <bundle path>
  pkill -f "$1/Contents/MacOS/" || true
  open "$1"
  echo "Opened $1"
}

case "${1:-run}" in
  run)
    native debug "target/debug/XM5.app"
    relaunch "target/debug/XM5.app"
    ;;
  build)
    native release "dist/XM5.app"
    ;;
  app)
    native release "dist/XM5.app"
    relaunch "dist/XM5.app"
    ;;
  package)
    core universal
    # One build per architecture, joined with lipo: SwiftPM can't link a
    # static xcframework when building both at once.
    bins=()
    for arch in arm64 x86_64; do
      swift build --package-path macos --disable-sandbox -c release --arch "$arch"
      bins+=("$(swift build --package-path macos --disable-sandbox -c release --arch "$arch" --show-bin-path)/XM5")
    done
    bin=target/universal/XM5
    lipo -create -output "$bin" "${bins[@]}"
    rm -rf dist/package
    bundle "$bin" "dist/package/XM5.app" app.xm5.control "XM5" xm5 "$(dirname "${bins[0]}")/XM5_XM5.bundle"
    rm -f dist/XM5-macos.zip
    ditto -c -k --norsrc --noextattr --keepParent "dist/package/XM5.app" dist/XM5-macos.zip
    echo "Built dist/XM5-macos.zip ($VERSION; $(lipo -archs "$bin"))"
    ;;
  icon)
    swift scripts/render-icon.swift assets/icon.png macos/AppIcon.icns
    echo "Built macos/AppIcon.icns"
    ;;
  snapshots)
    core
    swift build --package-path macos --disable-sandbox
    XM5_SNAPSHOTS="$PWD/docs/images" \
      "$(swift build --package-path macos --disable-sandbox --show-bin-path)/XM5"
    echo "Saved pictures in docs/images"
    ;;
  gpui)
    cargo build -p xm5
    bundle target/debug/xm5 "target/debug/XM5 (GPUI).app" \
      app.xm5.control.gpui "XM5 (GPUI)"
    relaunch "target/debug/XM5 (GPUI).app"
    ;;
  probe)
    shift
    cargo build -p sc-bluetooth --example probe
    app="target/debug/Probe.app"
    bundle target/debug/examples/probe "$app" app.xm5.control.probe "XM5 Probe"
    out=$(mktemp)
    open -W --stdout "$out" --stderr "$out" "$app" --args "$@"
    cat "$out"
    rm -f "$out"
    ;;
  *)
    /usr/bin/sed -n '6,12p' "$0"
    exit 1
    ;;
esac
