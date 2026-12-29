#!/usr/bin/env bash
# Builds a release ClipVault.app and zips it for distribution.
set -euo pipefail

PACKAGE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PACKAGE_DIR"

scripts/bundle_app.sh
rm -f build/ClipVault.zip build/ClipVault.zip.sha256
ditto -c -k --sequesterRsrc --keepParent build/ClipVault.app build/ClipVault.zip
(cd build && shasum -a 256 ClipVault.zip > ClipVault.zip.sha256)
echo "==> Packaged build/ClipVault.zip"
