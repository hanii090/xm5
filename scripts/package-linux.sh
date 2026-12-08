#!/usr/bin/env bash
# Builds the Linux release, dist/xm5-linux-<arch>.tar.gz.
#
#   scripts/package-linux.sh          On Linux, with the build dependencies installed
#   scripts/package-linux.sh docker   Anywhere with Docker, for this machine's architecture
#
# Releases are built on Ubuntu 22.04 so they run on its glibc and anything
# newer: Ubuntu 22.04+, Debian 12+, Arch and Omarchy.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "${1:-}" = docker ]; then
  docker build -t xm5-package -f scripts/package-linux.Dockerfile scripts
  exec docker run --rm -e XM5_RELEASE_REPO -v "$PWD":/src -v xm5-cargo:/root/.cargo/registry \
    -v xm5-package-target:/target xm5-package
fi

command -v cargo >/dev/null || source "$HOME/.cargo/env"
arch="$(uname -m)"
[ "$arch" = arm64 ] && arch=aarch64
target="${CARGO_TARGET_DIR:-target}"

cargo build --release -p xm5

root="$(mktemp -d)/xm5"
install -Dm755 "$target/release/xm5" "$root/bin/xm5"
strip "$root/bin/xm5"
install -Dm644 assets/icon.svg "$root/share/icons/hicolor/scalable/apps/xm5.svg"
install -Dm644 /dev/stdin "$root/share/applications/xm5.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=XM5
Comment=Your Sony and Bose headphones, one click away
Exec=xm5
Icon=xm5
Categories=AudioVideo;Audio;Settings;
StartupNotify=false
EOF
cp LICENSE "$root/"

mkdir -p dist
tar -czf "dist/xm5-linux-$arch.tar.gz" -C "$(dirname "$root")" xm5
echo "Built dist/xm5-linux-$arch.tar.gz"
