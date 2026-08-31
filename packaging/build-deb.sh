#!/usr/bin/env bash
# Builds the UniChat .deb package from a fresh Linux release bundle.
#
# Usage: bash packaging/build-deb.sh
# Output: packaging/unichat_<VERSION>-1_amd64.deb
set -euo pipefail

VERSION=2.0.0
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_DIR="$ROOT_DIR/build/linux/x64/release/bundle"
STAGE="$ROOT_DIR/packaging/.stage"
OUT_DEB="$ROOT_DIR/packaging/unichat_${VERSION}-1_amd64.deb"

cd "$ROOT_DIR"

echo "==> Building Linux release..."
flutter build linux --release

if [ ! -x "$BUNDLE_DIR/unichat" ]; then
  echo "ERROR: expected binary not found: $BUNDLE_DIR/unichat" >&2
  exit 1
fi

echo "==> Preparing staging tree at $STAGE..."
rm -rf "$STAGE"
mkdir -p "$STAGE/opt/unichat" \
         "$STAGE/usr/share/applications" \
         "$STAGE/usr/share/icons/hicolor/scalable/apps" \
         "$STAGE/usr/bin" \
         "$STAGE/DEBIAN"

cp -a "$BUNDLE_DIR/." "$STAGE/opt/unichat/"
install -m 644 packaging/assets/unichat.desktop "$STAGE/usr/share/applications/unichat.desktop"
install -m 644 packaging/assets/unichat.svg "$STAGE/usr/share/icons/hicolor/scalable/apps/unichat.svg"
ln -s /opt/unichat/unichat "$STAGE/usr/bin/unichat"

installed_size="$(du -sk --exclude=DEBIAN "$STAGE" | cut -f1)"
sed "s/REPLACE_INSTALLED_SIZE/$installed_size/" \
  packaging/DEBIAN/control > "$STAGE/DEBIAN/control"
install -m 755 packaging/DEBIAN/postinst "$STAGE/DEBIAN/postinst"
install -m 755 packaging/DEBIAN/prerm "$STAGE/DEBIAN/prerm"

echo "==> Building $OUT_DEB..."
rm -f "$OUT_DEB"
dpkg-deb --build --root-owner-group "$STAGE" "$OUT_DEB"
rm -rf "$STAGE"

echo "==> Done: $OUT_DEB"
echo "    Install with: sudo dpkg -i $(basename "$OUT_DEB")"
