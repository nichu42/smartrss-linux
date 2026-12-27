#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Build the SmartRSS AppImage by repackaging the upstream prebuilt Flutter
# bundle (release asset SmartRSS-linux-x64.tar.gz) unchanged into an AppDir.
#
# Layout (mirrors the bundle so the binary's $ORIGIN/lib RUNPATH and its
# data/flutter_assets/ resolution keep working):
#   AppDir/AppRun                     (cd to AppDir, exec ./smartrss)
#   AppDir/smartrss, lib/, data/      (upstream bundle, verbatim)
#   AppDir/assets -> data/flutter_assets/assets
#                                     (makes the binary's relative
#                                      assets/images/icon.png lookup succeed)
#   AppDir/<app-id>.desktop, .DirIcon, usr/share/{icons,metainfo}
#   AppDir/.upd_info                  (Gear Lever update source, also embedded
#                                      into the runtime ELF section post-build)
#
# Usage: tools/build-appimage.sh [upstream-tag]
# Env:   UPSTREAM_TAG, SMARTRSS_REPO, OUT_DIR (default dist), WORK_DIR,
#        APPIMAGETOOL (path to a local appimagetool AppImage),
#        RELEASE_DATE (default today, UTC)
#
# Requires: curl, tar, node, readelf (binutils), zsyncmake (zsync package),
# ImageMagick only for tools/make-icons.sh (icons are committed).
# cmake/ninja/git/autoconf/nasm additionally, only on hosts lacking the
# pinned SONAMEs (ICU 78, libxml2 .16, libjpeg .62, libjxl .0.13); the
# script then builds those libraries from pinned sources.

set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tools/common.sh
source "$ROOT/tools/common.sh"

TAG="${1:-${UPSTREAM_TAG:-}}"
[ -n "$TAG" ] || TAG="$(resolve_upstream_tag)"
[ -n "$TAG" ] || { echo "build-appimage: could not resolve upstream tag" >&2; exit 1; }
VERSION="$(version_from_tag "$TAG")"
RELEASE_DATE="${RELEASE_DATE:-$(date -u +%F)}"
OUT_DIR="${OUT_DIR:-$ROOT/dist}"
WORK_DIR="${WORK_DIR:-$ROOT/build/appimage-work}"

for cmd in curl tar node readelf sha256sum; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "build-appimage: missing command: $cmd" >&2; exit 1; }
done
command -v zsyncmake >/dev/null 2>&1 || { echo "build-appimage: missing command: zsyncmake (install zsync)" >&2; exit 1; }

rm -rf "$WORK_DIR"
mkdir -p "$WORK_DIR" "$OUT_DIR"
APPDIR="$WORK_DIR/AppDir"
mkdir -p "$APPDIR"

echo "build-appimage: upstream tag $TAG"
download_asset "$TAG" "$WORK_DIR/bundle.tar.gz"
BUNDLE_SHA256="$(sha256sum "$WORK_DIR/bundle.tar.gz" | awk '{print $1}')"
echo "build-appimage: ${UPSTREAM_ASSET_NAME} sha256 $BUNDLE_SHA256"

mkdir -p "$WORK_DIR/unpacked"
tar -xzf "$WORK_DIR/bundle.tar.gz" -C "$WORK_DIR/unpacked"
[ -f "$WORK_DIR/unpacked/smartrss" ] || { echo "build-appimage: unexpected bundle layout" >&2; exit 1; }
# Drop macOS AppleDouble files and any upstream share/ tree (some upstream
# tarballs ship ./share/{applications,metainfo,icons} with a relative Exec;
# the AppDir gets this fork's metadata under usr/share/ below).
find "$WORK_DIR/unpacked" -name '._*' -delete
rm -rf "$WORK_DIR/unpacked/share"
cp -a "$WORK_DIR/unpacked/." "$APPDIR/"
# Before the ldd closure scan below: make DT_NEEDED sonames resolvable.
fix_lib_soname_symlinks "$APPDIR/lib"
chmod +x "$APPDIR/smartrss"

# The bundled libWPEWebKit hard-links bleeding-edge SONAMEs that even
# Ubuntu 24.04 does not ship (ICU 78, libxml2 .16, libjpeg .62,
# libjxl .0.13). When the host cannot provide one, build the pinned
# release from source into $WORK_DIR and let the closure scan below
# bundle it (plus its deps). Hosts that already provide a library skip
# its build. EXTRA_LIB_DIRS is the colon-separated search path the
# scan adds after $APPDIR/lib.
EXTRA_LIB_DIRS=""
host_ldcache="$(ldconfig -p 2>/dev/null || true)"
add_extra_lib_dir() {
  EXTRA_LIB_DIRS="${EXTRA_LIB_DIRS:+$EXTRA_LIB_DIRS:}$1"
}
require_cmds() {
  local lib="$1"; shift
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || { echo "build-appimage: missing command: $cmd (needed to build $lib, absent on this host)" >&2; exit 1; }
  done
}

if [ ! -e "$APPDIR/lib/libicuuc.so.78" ] \
  && ! grep -q 'libicuuc\.so\.78' <<<"$host_ldcache"; then
  echo "build-appimage: building ICU 78.1 from source (host lacks libicuuc.so.78)"
  curl -fsSL --proto '=https' --tlsv1.2 -o "$WORK_DIR/icu.tar.gz" \
    "https://github.com/unicode-org/icu/releases/download/release-78.1/icu4c-78.1-sources.tgz"
  echo "6217f58ca39b23127605cfc6c7e0d3475fe4b0d63157011383d716cb41617886  $WORK_DIR/icu.tar.gz" | sha256sum -c - >/dev/null
  tar -xzf "$WORK_DIR/icu.tar.gz" -C "$WORK_DIR"
  (
    cd "$WORK_DIR/icu/source"
    ./configure --prefix="$WORK_DIR/icu-install" --disable-tests --disable-samples
    make -j"$(nproc)"
    make install
  )
  add_extra_lib_dir "$WORK_DIR/icu-install/lib"
fi

if [ ! -e "$APPDIR/lib/libxml2.so.16" ] \
  && ! grep -q 'libxml2\.so\.16' <<<"$host_ldcache"; then
  echo "build-appimage: building libxml2 2.14.6 from source (host lacks libxml2.so.16)"
  curl -fsSL --proto '=https' --tlsv1.2 -o "$WORK_DIR/libxml2.tar.xz" \
    "https://download.gnome.org/sources/libxml2/2.14/libxml2-2.14.6.tar.xz"
  echo "7ce458a0affeb83f0b55f1f4f9e0e55735dbfc1a9de124ee86fb4a66b597203a  $WORK_DIR/libxml2.tar.xz" | sha256sum -c - >/dev/null
  tar -xJf "$WORK_DIR/libxml2.tar.xz" -C "$WORK_DIR"
  (
    cd "$WORK_DIR/libxml2-2.14.6"
    ./configure --prefix="$WORK_DIR/libxml2-install" --disable-static \
      --without-icu --without-python --without-readline --without-lzma
    make -j"$(nproc)"
    make install
  )
  add_extra_lib_dir "$WORK_DIR/libxml2-install/lib"
fi

if [ ! -e "$APPDIR/lib/libjpeg.so.62" ] \
  && ! grep -q 'libjpeg\.so\.62' <<<"$host_ldcache"; then
  require_cmds "mozjpeg (libjpeg.so.62)" cmake ninja git nasm
  echo "build-appimage: building mozjpeg 4.1.1 from source (host lacks libjpeg.so.62)"
  git clone --depth 1 --branch "v4.1.1" --recurse-submodules --shallow-submodules \
    https://github.com/mozilla/mozjpeg.git "$WORK_DIR/mozjpeg-src"
  [ "$(git -C "$WORK_DIR/mozjpeg-src" rev-parse HEAD)" = "a2d2907ff023227e80c1e4efa809812410275a12" ] \
    || { echo "build-appimage: mozjpeg checkout is not at the pinned v4.1.1 commit" >&2; exit 1; }
  cmake -S "$WORK_DIR/mozjpeg-src" -B "$WORK_DIR/mozjpeg-build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$WORK_DIR/mozjpeg-install" \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_INSTALL_LIBDIR="$WORK_DIR/mozjpeg-install/lib" \
    -DENABLE_SHARED=ON -DENABLE_STATIC=OFF -DWITH_TURBOJPEG=OFF -DWITH_JAVA=OFF
  cmake --build "$WORK_DIR/mozjpeg-build" -j"$(nproc)"
  cmake --install "$WORK_DIR/mozjpeg-build"
  # mozjpeg historically installs to lib64/ despite CMAKE_INSTALL_LIBDIR;
  # register whichever directories exist.
  for sub in lib lib64; do
    [ -d "$WORK_DIR/mozjpeg-install/$sub" ] && add_extra_lib_dir "$WORK_DIR/mozjpeg-install/$sub"
  done
fi

if [ ! -e "$APPDIR/lib/libjxl.so.0.13" ] \
  && ! grep -q 'libjxl\.so\.0\.13' <<<"$host_ldcache"; then
  require_cmds "libjxl 0.13" cmake ninja git
  echo "build-appimage: building libjxl v0.13.0 from source (host lacks libjxl.so.0.13)"
  git clone --depth 1 --branch "v0.13.0" --recurse-submodules --shallow-submodules \
    https://github.com/libjxl/libjxl.git "$WORK_DIR/libjxl-src"
  [ "$(git -C "$WORK_DIR/libjxl-src" rev-parse HEAD)" = "5a7da83447212fe4900fc29ce97430b881caa67e" ] \
    || { echo "build-appimage: libjxl checkout is not at the pinned v0.13.0 commit" >&2; exit 1; }
  cmake -S "$WORK_DIR/libjxl-src" -B "$WORK_DIR/libjxl-build" -G Ninja \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$WORK_DIR/libjxl-install" \
    -DCMAKE_INSTALL_LIBDIR=lib \
    -DBUILD_TESTING=OFF \
    -DJPEGXL_ENABLE_TOOLS=OFF \
    -DJPEGXL_ENABLE_MANPAGES=OFF \
    -DJPEGXL_ENABLE_DOXYGEN=OFF \
    -DJPEGXL_ENABLE_EXAMPLES=OFF \
    -DJPEGXL_ENABLE_BENCHMARK=OFF \
    -DJPEGXL_ENABLE_SJPEG=OFF \
    -DJPEGXL_ENABLE_OPENEXR=OFF \
    -DJPEGXL_ENABLE_JNI=OFF
  cmake --build "$WORK_DIR/libjxl-build" -j"$(nproc)"
  cmake --install "$WORK_DIR/libjxl-build"
  add_extra_lib_dir "$WORK_DIR/libjxl-install/lib"
fi

# Bundle the runtime library closure from the build host into lib/
# (everything ldd resolves for the binary and its plugins, except the
# glibc core set). CI builds on ubuntu-26.04; the runtime floor is
# glibc >= 2.43, set by upstream's bundled WebKit requiring
# GLIBC_2.42/2.43 symbols from the host libc. Libraries already
# shipped in the upstream bundle take precedence and are never replaced.
# dlopen'ed GObject modules (pango/gdk-pixbuf loaders, IM modules) are not
# part of the ldd closure and remain host-provided.
BLACKLIST=" ld-linux-x86-64.so.2 libc.so.6 libm.so.6 libdl.so.2 libpthread.so.0 libstdc++.so.6 libgcc_s.so.1 "
DEP_PATHS="$(mktemp)"
DEP_MISSING="$(mktemp)"
trap 'rm -f "$DEP_PATHS" "$DEP_MISSING"' EXIT
while IFS= read -r elf; do
  ldd_out="$(LD_LIBRARY_PATH="$APPDIR/lib${EXTRA_LIB_DIRS:+:$EXTRA_LIB_DIRS}" ldd "$elf" 2>/dev/null || true)"
  printf '%s\n' "$ldd_out" | awk '/=> \// {print $3}' >> "$DEP_PATHS"
  # Unresolved on the build host means unresolved on minimal desktops
  # too (the smoke job has no system stack). Fail here with the
  # full list instead of one smoke failure per missing library.
  printf '%s\n' "$ldd_out" | awk '/=> not found/ {print $1}' >> "$DEP_MISSING"
done < <(find "$APPDIR/lib" "$APPDIR/smartrss" -type f 2>/dev/null | sort -u)
if [ -s "$DEP_MISSING" ]; then
  echo "build-appimage: libraries not resolved on this host (install their -dev/runtime packages):" >&2
  sort -u "$DEP_MISSING" >&2
  exit 1
fi
BUNDLED_COUNT=0
while IFS= read -r path; do
  if [ -z "$path" ] || [ ! -e "$path" ]; then
    continue
  fi
  base="$(basename "$path")"
  case "$BLACKLIST" in *" $base "*) continue ;; esac
  [ -e "$APPDIR/lib/$base" ] && continue
  cp -L "$path" "$APPDIR/lib/$base"
  BUNDLED_COUNT=$((BUNDLED_COUNT + 1))
done < <(sort -u "$DEP_PATHS")
echo "build-appimage: bundled $BUNDLED_COUNT host libraries into lib/"
# Host copies may have landed under versioned names only; ensure every
# SONAME a bundled ELF needs has a file/symlink in lib/.
fix_lib_soname_symlinks "$APPDIR/lib"
[ -e "$APPDIR/lib/libpulse.so.0" ] || echo "build-appimage: WARNING: libpulse.so.0 was not bundled (missing on build host?)" >&2

# dlopen'ed at runtime by the Flutter engine (not in any DT_NEEDED closure):
# EGL/GLES/GL dispatch libraries. Their DRI driver modules remain
# host-provided, as with most GL-bundling AppImages.
EXTRA_COUNT=0
ldcache="$(ldconfig -p 2>/dev/null || true)"
for lib in libEGL.so.1 libGLESv2.so.2 libGL.so.1 libGLX.so.0 libGLdispatch.so.0; do
  src="$(printf '%s\n' "$ldcache" | awk -v l="$lib" '$1 == l && !found {print $NF; found=1}')"
  if [ -n "$src" ] && [ -e "$src" ] && [ ! -e "$APPDIR/lib/$lib" ]; then
    cp -L "$src" "$APPDIR/lib/$lib"
    EXTRA_COUNT=$((EXTRA_COUNT + 1))
  fi
done
echo "build-appimage: bundled $EXTRA_COUNT dlopen'ed GL libraries into lib/"
[ -e "$APPDIR/lib/libEGL.so.1" ] || echo "build-appimage: WARNING: libEGL.so.1 not bundled (install libegl1 on the build host)" >&2

# The binary loads assets/images/icon.png relative to cwd; the bundle keeps
# it at data/flutter_assets/assets/images/icon.png. Bridge the gap.
ln -s data/flutter_assets/assets "$APPDIR/assets"

install -m 755 "$ROOT/packaging/AppRun" "$APPDIR/AppRun"

# Desktop entry + metainfo (Exec is the in-AppDir binary name; Gear Lever
# rewrites it to the AppImage path on install).
"$ROOT/tools/render-metadata.sh" "$WORK_DIR/metadata" "$VERSION" "$RELEASE_DATE" "smartrss"
install -Dm644 "$WORK_DIR/metadata/${DESKTOP_FILE}" "$APPDIR/${DESKTOP_FILE}"
install -Dm644 "$WORK_DIR/metadata/${METAINFO_FILE}" \
  "$APPDIR/usr/share/metainfo/${METAINFO_FILE}"
# NOTE: no legacy .appdata.xml symlink here — its presence makes
# appimagetool run appstreamcli validation in a context where warnings
# (e.g. desktop-file-not-found) abort the build. .metainfo.xml is the
# current standard name and is what Gear Lever/GNOME Software read.

# Hicolor icons generated from the bundle's own icon.png (falls back to the
# committed set in packaging/icons/ when ImageMagick is unavailable).
"$ROOT/tools/generate-icons.sh" \
  "$APPDIR/data/flutter_assets/assets/images/icon.png" \
  "$APPDIR/usr/share/icons/hicolor"
ln -s "usr/share/icons/hicolor/512x512/apps/${APP_ID}.png" "$APPDIR/.DirIcon"
ln -s "usr/share/icons/hicolor/512x512/apps/${APP_ID}.png" "$APPDIR/${APP_ID}.png"

install -Dm644 "$ROOT/NOTICE" "$APPDIR/NOTICE"

# Gear Lever update info. Keep the owner/repo/glob format and the `latest`
# channel stable: installed clients poll /releases/latest for the .zsync.
UPD_INFO="gh-releases-zsync|${PACKAGING_REPO%%/*}|${PACKAGING_REPO##*/}|latest|${APP_NAME}-*x86_64.AppImage.zsync"
printf '%s' "$UPD_INFO" > "$APPDIR/.upd_info"

# --- appimagetool -----------------------------------------------------------
TOOL="${APPIMAGETOOL:-$WORK_DIR/appimagetool-x86_64.AppImage}"
if [ ! -x "$TOOL" ]; then
  curl -fsSL --proto '=https' --tlsv1.2 -o "$TOOL" "$APPIMAGETOOL_URL"
  chmod +x "$TOOL"
fi
ACTUAL_TOOL_SHA="$(sha256sum "$TOOL" | awk '{print $1}')"
if [ "$ACTUAL_TOOL_SHA" != "$APPIMAGETOOL_SHA256" ]; then
  echo "build-appimage: appimagetool sha256 mismatch (got $ACTUAL_TOOL_SHA)" >&2
  echo "Update APPIMAGETOOL_SHA256 in tools/common.sh after reviewing the new build." >&2
  exit 1
fi

ARTIFACT="${APP_NAME}-${VERSION}-x86_64.AppImage"
echo "build-appimage: running appimagetool"
# --appimage-extract-and-run avoids FUSE (CI containers have no /dev/fuse).
ARCH=x86_64 "$TOOL" --appimage-extract-and-run "$APPDIR" "$OUT_DIR/$ARTIFACT"

# Embed the Gear Lever update string into the runtime's .upd_info section.
node "$ROOT/tools/embed-updateinfo.mjs" "$OUT_DIR/$ARTIFACT" "$UPD_INFO"

# Delta updates for Gear Lever. Relative URL (just the filename), matching
# the proven Wire setup: Gear Lever resolves it against the release asset
# URL it downloaded the .zsync from.
zsyncmake -u "$ARTIFACT" -o "$OUT_DIR/${ARTIFACT}.zsync" "$OUT_DIR/$ARTIFACT"

# Release-side assets.
cp -a "$APPDIR/usr/share/icons/hicolor/512x512/apps/${APP_ID}.png" "$OUT_DIR/smartrss.png"
cp "$WORK_DIR/metadata/${METAINFO_FILE}" "$OUT_DIR/${METAINFO_FILE}"
(
  cd "$OUT_DIR"
  sha256sum "$ARTIFACT" "${ARTIFACT}.zsync" > SHA256SUMS
)

APPIMAGE_SHA256="$(sha256sum "$OUT_DIR/$ARTIFACT" | awk '{print $1}')"
cat > "$OUT_DIR/build-info.json" <<EOF
{
  "schema": 1,
  "app_id": "${APP_ID}",
  "packaging_repo": "${PACKAGING_REPO}",
  "upstream_repo": "${UPSTREAM_REPO}",
  "upstream_tag": "${TAG}",
  "upstream_asset": "${UPSTREAM_ASSET_NAME}",
  "upstream_bundle_sha256": "${BUNDLE_SHA256}",
  "version": "${VERSION}",
  "release_date": "${RELEASE_DATE}",
  "format": "AppImage",
  "appimage": "${ARTIFACT}",
  "appimage_sha256": "${APPIMAGE_SHA256}",
  "upd_info": "${UPD_INFO}",
  "built_at": "$(date -u +%FT%TZ)"
}
EOF

echo "build-appimage: wrote $OUT_DIR/$ARTIFACT (+ .zsync, SHA256SUMS, build-info.json)"
