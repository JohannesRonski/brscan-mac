#!/bin/bash
# Builds a self-contained macOS installer package (.pkg) for the ICA scanner
# module and the brscan-cli tool.
#
#   packaging/build-pkg.sh [VERSION]
#
# Output: dist/brscan-mac-<VERSION>.pkg
#
# The build links libturbojpeg statically (BRSCAN_STATIC_TURBOJPEG), so the
# installed files need nothing from Homebrew or MacPorts on the target Mac.
# Build-time requirements: Xcode Command Line Tools, cmake, pkg-config and
# jpeg-turbo (e.g. `brew install cmake pkgconf jpeg-turbo`).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-0.1.0}"
IDENTIFIER="io.github.johannesronski.brscan-mac"
BUILD="${ROOT}/build-release"
STAGE="${ROOT}/build-release/pkgroot"
DIST="${ROOT}/dist"
BUNDLE_NAME="BrScan Mac ICA.app"

cmake -S "${ROOT}" -B "${BUILD}" \
  -DCMAKE_BUILD_TYPE=Release \
  -DBRSCAN_STATIC_TURBOJPEG=ON \
  -DBRSCAN_BUILD_CONFIG_APP=OFF
# Always rebuild the bundle from scratch: its Resources are copied only once.
rm -rf "${BUILD}/${BUNDLE_NAME}"
cmake --build "${BUILD}" -j"$(sysctl -n hw.ncpu)" --target brscan-ica brscan-cli

# Refuse to package anything that still links a non-system dylib.
for bin in "${BUILD}/${BUNDLE_NAME}/Contents/MacOS/BrScan Mac ICA" \
           "${BUILD}/brscan-cli"; do
  if otool -L "${bin}" | tail -n +2 | grep -v -E '^\s+(/System/|/usr/lib/)'; then
    echo "error: ${bin} links a non-system library (see above)" >&2
    exit 1
  fi
done

rm -rf "${STAGE}"
mkdir -p "${STAGE}/Library/Image Capture/Devices" "${STAGE}/usr/local/bin"
cp -R "${BUILD}/${BUNDLE_NAME}" "${STAGE}/Library/Image Capture/Devices/"
cp "${BUILD}/brscan-cli" "${STAGE}/usr/local/bin/"
# Drop removable extended attributes (e.g. quarantine). macOS keeps
# com.apple.provenance, which pkgbuild stores as "._" entries; the installer
# turns those back into xattrs, so they never appear as files.
xattr -cr "${STAGE}"
codesign --verify --strict "${STAGE}/Library/Image Capture/Devices/${BUNDLE_NAME}"

# Keep the bundle at its fixed path: icdd only looks in
# /Library/Image Capture/Devices, so the installer must not "relocate" it.
COMPONENTS="${BUILD}/components.plist"
pkgbuild --analyze --root "${STAGE}" "${COMPONENTS}" >/dev/null
/usr/libexec/PlistBuddy -c "Delete :0:BundleIsRelocatable" "${COMPONENTS}" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :0:BundleIsRelocatable bool false" "${COMPONENTS}"
# Always replace the installed bundle, even when reinstalling the same version.
/usr/libexec/PlistBuddy -c "Set :0:BundleIsVersionChecked false" "${COMPONENTS}"

mkdir -p "${DIST}"
PKG="${DIST}/brscan-mac-${VERSION}.pkg"
COPYFILE_DISABLE=1 pkgbuild \
  --root "${STAGE}" \
  --component-plist "${COMPONENTS}" \
  --scripts "${ROOT}/packaging/scripts" \
  --identifier "${IDENTIFIER}" \
  --version "${VERSION}" \
  --install-location / \
  "${PKG}"

echo "Built ${PKG}"
