#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Resolve the newest org.gnome.Platform runtime branch on Flathub.
# Used by the advisory dependency-check workflow in CI; build-flatpak.sh
# pins the exact runtime branch from upstream's SmartRSS-linux-x86_64.flatpak
# metadata so the prebuilt WPE WebKit stack stays ABI-matched.
#
# Usage: resolve-runtime.sh           # prints e.g. 50 or 51
# Env:   RUNTIME_VERSION             # override, skips the lookup

set -euo pipefail

if [ -n "${RUNTIME_VERSION:-}" ]; then
  echo "$RUNTIME_VERSION"
  exit 0
fi

flatpak remote-add --user --if-not-exists flathub \
  https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1 || true

flatpak remote-ls --user flathub --runtime --all --columns=ref 2>/dev/null \
  | sed -n 's|^runtime/org\.gnome\.Platform/x86_64/\([0-9][0-9.]*\)$|\1|p' \
  | sort -V | tail -n 1
