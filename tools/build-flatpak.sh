#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Build the SmartRSS Flatpak by repackaging upstream's prebuilt single-file
# Flatpak bundle (SmartRSS-linux-x86_64.flatpak), which already carries
# upstream's GNOME-runtime WPE WebKit build and helper executables.
#
# Repackaging keeps upstream's binaries unchanged while stripping the unused
# 125 MiB duplicate libWPEWebKit and dev headers, adding the smartrss-flatpak
# wrapper + assets symlink, full multi-size hicolor icons, tray D-Bus
# ownership, and our signed OSTree repository / single-file bundle pipeline.
#
# Usage: tools/build-flatpak.sh [upstream-tag]
# Env:   UPSTREAM_TAG, UPSTREAM_FLATPAK (local .flatpak path to skip download),
#        SMARTRSS_REPO, OUT_DIR (default dist), WORK_DIR,
#        RUNTIME_VERSION, FLATPAK_BUILDER (default flatpak-builder),
#        RELEASE_DATE (default today, UTC)
#
# Requires: curl, sha256sum, ostree, flatpak, flatpak-builder, node.

set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tools/common.sh
source "$ROOT/tools/common.sh"

TAG="${1:-${UPSTREAM_TAG:-}}"
[ -n "$TAG" ] || TAG="$(resolve_upstream_tag)"
[ -n "$TAG" ] || { echo "build-flatpak: could not resolve upstream tag" >&2; exit 1; }
VERSION="$(version_from_tag "$TAG")"
RELEASE_DATE="${RELEASE_DATE:-$(date -u +%F)}"
OUT_DIR="${OUT_DIR:-$ROOT/dist}"
WORK_DIR="${WORK_DIR:-$ROOT/build/flatpak-work}"
BUILDER="${FLATPAK_BUILDER:-flatpak-builder}"

for cmd in curl sha256sum ostree flatpak "$BUILDER" node; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "build-flatpak: missing command: $cmd" >&2; exit 1; }
done

mkdir -p "$WORK_DIR" "$OUT_DIR"
BUNDLE_URL="$(upstream_flatpak_url "$TAG")"

if [ -n "${UPSTREAM_FLATPAK:-}" ]; then
  cp -f "$UPSTREAM_FLATPAK" "$WORK_DIR/upstream.flatpak"
else
  download_flatpak_asset "$TAG" "$WORK_DIR/upstream.flatpak"
fi
BUNDLE_SHA256="$(sha256sum "$WORK_DIR/upstream.flatpak" | awk '{print $1}')"
echo "build-flatpak: ${UPSTREAM_FLATPAK_ASSET_NAME} sha256 $BUNDLE_SHA256"

# Import upstream's single-file bundle into a scratch OSTree repo and
# check out its /metadata and /files tree.
rm -rf "$WORK_DIR/upstream-repo" "$WORK_DIR/upstream-checkout" "$WORK_DIR/upstream-files"
ostree init --mode=archive-z2 --repo="$WORK_DIR/upstream-repo"
flatpak build-import-bundle "$WORK_DIR/upstream-repo" "$WORK_DIR/upstream.flatpak"

UPSTREAM_REF="$(ostree refs --repo="$WORK_DIR/upstream-repo" | grep "^app/${APP_ID}/" | head -n 1 || true)"
[ -n "$UPSTREAM_REF" ] || {
  echo "build-flatpak: expected app/${APP_ID}/... ref in ${UPSTREAM_FLATPAK_ASSET_NAME}" >&2
  ostree refs --repo="$WORK_DIR/upstream-repo" >&2 || true
  exit 1
}
ostree checkout --repo="$WORK_DIR/upstream-repo" -U "$UPSTREAM_REF" "$WORK_DIR/upstream-checkout"

# Match upstream's exact runtime/SDK (the prebuilt WPE WebKit inside the
# bundle links against that runtime's ABI, e.g. org.gnome.Platform/x86_64/50).
META_RUNTIME="$(awk -F= '/^runtime=/ {print $2; exit}' "$WORK_DIR/upstream-checkout/metadata")"
META_SDK="$(awk -F= '/^sdk=/ {print $2; exit}' "$WORK_DIR/upstream-checkout/metadata")"
RUNTIME_NAME="${RUNTIME_NAME:-${META_RUNTIME%%/*}}"
SDK_NAME="${SDK_NAME:-${META_SDK%%/*}}"
RUNTIME_VERSION="${RUNTIME_VERSION:-${META_RUNTIME##*/}}"
if [ -z "$RUNTIME_NAME" ] || [ -z "$SDK_NAME" ] || [ -z "$RUNTIME_VERSION" ]; then
  echo "build-flatpak: could not parse runtime/sdk from upstream metadata" >&2
  cat "$WORK_DIR/upstream-checkout/metadata" >&2
  exit 1
fi
echo "build-flatpak: upstream tag $TAG, runtime ${RUNTIME_NAME}//${RUNTIME_VERSION}"

# Stage only the prebuilt runtime payload (avoid copying upstream /include,
# /share/app-info, /share/applications, /share/icons, /share/metainfo).
mkdir -p "$WORK_DIR/upstream-files"
cp -a "$WORK_DIR/upstream-checkout/files/lib" "$WORK_DIR/upstream-files/"
cp -a "$WORK_DIR/upstream-checkout/files/libexec" "$WORK_DIR/upstream-files/"
cp -a "$WORK_DIR/upstream-checkout/files/smartrss" "$WORK_DIR/upstream-files/"
if [ -d "$WORK_DIR/upstream-checkout/files/share/wpe-webkit-2.0" ]; then
  mkdir -p "$WORK_DIR/upstream-files/share"
  cp -a "$WORK_DIR/upstream-checkout/files/share/wpe-webkit-2.0" "$WORK_DIR/upstream-files/share/"
fi

# Stage packaging payload next to the rendered manifest.
rm -rf "$WORK_DIR/flatpak-src" "$WORK_DIR/packaging" "$WORK_DIR/metadata"
mkdir -p "$WORK_DIR/flatpak-src"
cp -a "$ROOT/packaging" "$WORK_DIR/packaging"
# Generate the full hicolor icon set from this exact bundle's icon.png
# (fallback: committed set, with a warning from generate-icons).
"$ROOT/tools/generate-icons.sh" \
  "$WORK_DIR/upstream-files/smartrss/data/flutter_assets/assets/images/icon.png" \
  "$WORK_DIR/packaging/icons/hicolor"
cp "$ROOT/NOTICE" "$WORK_DIR/NOTICE"
"$ROOT/tools/render-metadata.sh" "$WORK_DIR/metadata" "$VERSION" "$RELEASE_DATE" "smartrss-flatpak"

sed \
  -e "s|@RUNTIME_NAME@|${RUNTIME_NAME}|g" \
  -e "s|@RUNTIME_VERSION@|${RUNTIME_VERSION}|g" \
  -e "s|@SDK_NAME@|${SDK_NAME}|g" \
  -e "s|@UPSTREAM_FLATPAK_URL@|${BUNDLE_URL}|g" \
  -e "s|@UPSTREAM_FLATPAK_SHA256@|${BUNDLE_SHA256}|g" \
  "$ROOT/flatpak/${APP_ID}.flatpak.yml.in" \
  > "$WORK_DIR/flatpak-src/${APP_ID}.flatpak.yml"
cp "$WORK_DIR/flatpak-src/${APP_ID}.flatpak.yml" "$OUT_DIR/${APP_ID}.flatpak.yml"

flatpak remote-add --user --if-not-exists flathub \
  https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1 || true

"$BUILDER" --user --install-deps-from=flathub --force-clean --disable-rofiles-fuse \
  "$WORK_DIR/build" "$WORK_DIR/flatpak-src/${APP_ID}.flatpak.yml"

node "$ROOT/tools/assert-flatpak.mjs" "$WORK_DIR/build"

cat > "$OUT_DIR/flatpak-build-info.json" <<EOF
{
  "schema": 1,
  "app_id": "${APP_ID}",
  "packaging_repo": "${PACKAGING_REPO}",
  "upstream_repo": "${UPSTREAM_REPO}",
  "upstream_tag": "${TAG}",
  "upstream_asset": "${UPSTREAM_FLATPAK_ASSET_NAME}",
  "upstream_bundle_sha256": "${BUNDLE_SHA256}",
  "version": "${VERSION}",
  "release_date": "${RELEASE_DATE}",
  "format": "Flatpak",
  "runtime": "${RUNTIME_NAME}//${RUNTIME_VERSION}",
  "built_at": "$(date -u +%FT%TZ)"
}
EOF
# build-info.json is the release-level merge target for the publish job.
cp "$OUT_DIR/flatpak-build-info.json" "$OUT_DIR/build-info.json"

echo "build-flatpak: built $APP_ID $VERSION (runtime ${RUNTIME_NAME}//${RUNTIME_VERSION}) in $WORK_DIR/build"
echo "build-flatpak: next: tools/publish-flatpak-repo.sh <build-dir> <repo-dir> <version> <key-id|->"
