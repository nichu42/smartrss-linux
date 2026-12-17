# SmartRSS for Linux (unofficial AppImage and Flatpak builds)

[![Build Linux AppImage](https://github.com/nichu42/smartrss-linux/actions/workflows/build-appimage.yml/badge.svg)](https://github.com/nichu42/smartrss-linux/actions/workflows/build-appimage.yml)
[![Build Flatpak](https://github.com/nichu42/smartrss-linux/actions/workflows/flatpak.yml/badge.svg)](https://github.com/nichu42/smartrss-linux/actions/workflows/flatpak.yml)

Unofficial, automatically rebuilt Linux **AppImage** and **Flatpak** packages
of [SmartRSS](https://vinsonguo.github.io/projects/smartrss/), the
AI-powered RSS reader by Vinson Guo. Upstream only publishes a `bundle.zip`
that you unzip and launch from a terminal; these builds repackage that exact
bundle (unchanged) with a proper desktop entry, icon, tray support and
update paths — no more wrapper scripts, `cd`s and hand-maintained
`.desktop` files.

- Upstream: <https://github.com/VinsonGuo/SmartRSS-Linux> ·
  Project page: <https://vinsonguo.github.io/projects/smartrss/>
- This is an unofficial community repackaging, not affiliated with or
  endorsed by the author. The binary is his; see [NOTICE](NOTICE).

Install **either** the Flatpak **or** the AppImage, not both — they would
register the same desktop entry/app-id and fight over the running instance.

## Flatpak (recommended)

```bash
flatpak remote-add --user --if-not-exists smartrss-linux \
  https://nichu42.github.io/smartrss-linux/flatpak/smartrss-linux.flatpakrepo
flatpak install --user smartrss-linux com.vinsonguo.flutter_rss_reader
flatpak update
```

Or install the single-file bundle attached to each
[release](https://github.com/nichu42/smartrss-linux/releases)
(`SmartRSS-<version>-x86_64.flatpak`); it also registers the signed
repository above for updates.

The Flatpak runs on the Freedesktop runtime, so its GTK stack is bundled and
consistent everywhere. App data lives in
`~/.var/app/com.vinsonguo.flutter_rss_reader/data/com.vinsonguo.flutter_rss_reader/`;
see [docs/flatpak.md](docs/flatpak.md) to migrate an existing profile.

## AppImage

Download `SmartRSS-<version>-x86_64.AppImage` from the
[latest release](https://github.com/nichu42/smartrss-linux/releases/latest)
and either

- **Gear Lever (recommended):** open the AppImage with Gear Lever
  (“Install”) — updates are then detected automatically via the embedded
  update metadata (`gh-releases-zsync|…|latest|SmartRSS-*x86_64.AppImage.zsync`).
- **Manual:** `chmod +x` the AppImage and run it directly.
- **`install.sh`:** `curl -fsSLO https://raw.githubusercontent.com/nichu42/smartrss-linux/main/install.sh && bash install.sh`
  installs to `~/.local/bin/smartrss.AppImage` with a correctly named
  desktop entry, icon and metainfo (`--version`, `--dry-run`, `--uninstall`
  supported). Do not combine with Gear Lever for the same install.

The AppImage uses your system GTK 3 libraries and reuses the profile in
`~/.local/share/com.vinsonguo.flutter_rss_reader/` — the same directory the
raw upstream bundle uses, so switching between them loses nothing.

AppImage releases include `SHA256SUMS` and a Sigstore provenance attestation:

```bash
sha256sum -c SHA256SUMS
gh attestation verify SmartRSS-*.AppImage --repo nichu42/smartrss-linux
```

## Requirements and desktop notes

- **System:** x86_64 Linux, glibc ≥ 2.34 (Ubuntu 22.04+). Both formats
  bundle their library closure (the AppImage builds its bundled GTK/audio/
  tray stack on Ubuntu 22.04, so it runs on any newer-glibc desktop). As
  with most GL applications, the mesa EGL vendor driver, fontconfig and
  GObject loader modules are expected from the host (present on any
  desktop GL stack). The Flatpak needs Flatpak 1.12+ and the Flathub
  remote (for the Freedesktop runtime).
- **Wayland icon/dock grouping:** the upstream binary has the GTK
  application-id `com.vinsonguo.flutter_rss_reader` baked in, and Wayland
  compositors match that id against the desktop-entry filename and
  `StartupWMClass`. These packages therefore ship the entry under exactly
  that name (rather than something like `smartrss.desktop`), which is what
  makes the window show the SmartRSS icon in the dock/taskbar and keeps
  pinning/grouping working. If you hand-roll a desktop entry instead,
  name it `com.vinsonguo.flutter_rss_reader.desktop`.
- **Tray on vanilla GNOME:** install the AppIndicator extension; the tray
  icon itself is drawn by the app in both formats.
- **If the AppImage does not start** because FUSE mounts are blocked, run it
  with `--appimage-extract-and-run`.

## Migrating from the raw bundle

Your data is already in `~/.local/share/com.vinsonguo.flutter_rss_reader/`.
The AppImage reuses it in place. For the Flatpak, after first launch copy it
into the sandbox:

```bash
cp -a ~/.local/share/com.vinsonguo.flutter_rss_reader/. \
  ~/.var/app/com.vinsonguo.flutter_rss_reader/data/com.vinsonguo.flutter_rss_reader/
```

Then remove your old `smartrss.desktop`/wrapper so the menu does not offer
two SmartRSS entries. Only one instance should run at a time.

## How it works and development

GitHub Actions watches upstream releases and, for each new tag, downloads
the exact `bundle.zip`, verifies its SHA-256 into `build-info.json`,
repackages it (AppImage via pinned `appimagetool`; Flatpak via
`flatpak-builder` on the Freedesktop runtime, including source-built
`libayatana-appindicator`/`libdbusmenu-glib` which the runtime lacks and
the tray plugin needs), runs artifact assertions and Xvfb smoke tests, and
publishes signed releases plus a signed Flatpak repository on GitHub Pages.
The AppImage build job is read-only; only the publish job receives write
access or the Flatpak GPG key. See [AGENTS.md](AGENTS.md) for invariants and
[docs/flatpak.md](docs/flatpak.md) for Flatpak operations.

Code, workflows, and documentation in this repository were developed with AI
assistance and reviewed by the maintainer; CI releases run deterministically
from the pinned upstream bundle without AI.

## License and disclaimer

Packaging code in this repository is MIT (see [LICENSE](LICENSE)). The
SmartRSS binary is © Vinson Guo, distributed upstream without a license
statement and repackaged here with the author's permission — see
[NOTICE](NOTICE) for exactly what this packaging changes (layout, symlink,
metadata; the binary itself is unchanged).

Provided **as-is, without warranty of any kind**; use at your own risk.
