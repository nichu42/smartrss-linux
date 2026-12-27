# SmartRSS for Linux (unofficial AppImage and Flatpak builds)

[![Package upstream release](https://github.com/nichu42/smartrss-linux/actions/workflows/package-release.yml/badge.svg)](https://github.com/nichu42/smartrss-linux/actions/workflows/package-release.yml)

Unofficial, automatically rebuilt Linux **AppImage** and **Flatpak** packages
of [SmartRSS](https://vinsonguo.github.io/projects/smartrss/), the
AI-powered RSS reader by Vinson Guo. Since upstream v1.2.63 these builds
repackage the unchanged `SmartRSS-linux-x64.tar.gz` bundle (earlier builds
used `bundle.zip`) with a proper desktop entry, icon, tray support and —
unlike upstream's own single-file Flatpak — update paths (`flatpak update`
via this repo's signed repository, Gear Lever delta updates for the
AppImage, which upstream does not publish at all).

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
flatpak install --user smartrss-linux io.github.vinsonguo.SmartRSS
flatpak update
```

Or install the single-file bundle attached to each
[release](https://github.com/nichu42/smartrss-linux/releases)
(`SmartRSS-<version>-x86_64.flatpak`); it also registers the signed
repository above for updates.

The Flatpak runs on the Freedesktop runtime, so its GTK stack is bundled and
consistent everywhere. App data lives in
`~/.var/app/io.github.vinsonguo.SmartRSS/data/io.github.vinsonguo.SmartRSS/`;
see [docs/flatpak.md](docs/flatpak.md) to migrate an existing profile.
Pre-1.2.63 builds used the old app-id `com.vinsonguo.flutter_rss_reader`;
that ref stays in the repository (frozen at 1.2.44) so existing installs
keep a working remote, but they cannot update to the new app-id in place —
see "Migrating from ≤1.2.44" below.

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
`~/.local/share/io.github.vinsonguo.SmartRSS/` — the same directory the
raw upstream tarball uses, so switching between them loses nothing.

AppImage releases include `SHA256SUMS` and a Sigstore provenance attestation:

```bash
sha256sum -c SHA256SUMS
gh attestation verify SmartRSS-*.AppImage --repo nichu42/smartrss-linux
```

## Requirements and desktop notes

- **System:** x86_64 Linux. The AppImage needs glibc ≥ 2.43 (Ubuntu
  25.10+, Fedora 44+, or a rolling release) because upstream's bundled
  WebKit requires GLIBC_2.42/2.43 symbols from the host libc; on such
  systems it is fully self-contained (its library stack is built on
  Ubuntu 24.04, plus pinned libraries no Ubuntu ships, built from
  source at package time). The Flatpak carries its own
  Freedesktop runtime, so its host floor is just Flatpak itself. As
  with most GL applications, the mesa EGL vendor driver, fontconfig and
  GObject loader modules are expected from the host (present on any
  desktop GL stack). The Flatpak needs Flatpak 1.12+ and the Flathub
  remote (for the Freedesktop runtime).
- **Wayland icon/dock grouping:** since v1.2.63 the upstream binary has
  the GTK application-id `io.github.vinsonguo.SmartRSS` baked in (earlier
  releases: `com.vinsonguo.flutter_rss_reader`), and Wayland compositors
  match that id against the desktop-entry filename and `StartupWMClass`.
  These packages therefore ship the entry under exactly that name (rather
  than something like `smartrss.desktop`), which is what makes the window
  show the SmartRSS icon in the dock/taskbar and keeps pinning/grouping
  working. If you hand-roll a desktop entry instead, name it
  `io.github.vinsonguo.SmartRSS.desktop`.
- **Tray on vanilla GNOME:** install the AppIndicator extension; the tray
  icon itself is drawn by the app in both formats.
- **If the AppImage does not start** because FUSE mounts are blocked, run it
  with `--appimage-extract-and-run`.

## Migrating from the raw bundle

Your data is in `~/.local/share/io.github.vinsonguo.SmartRSS/` (pre-1.2.63
releases: `~/.local/share/com.vinsonguo.flutter_rss_reader/`).
The AppImage reuses it in place. For the Flatpak, after first launch copy it
into the sandbox:

```bash
cp -a ~/.local/share/io.github.vinsonguo.SmartRSS/. \
  ~/.var/app/io.github.vinsonguo.SmartRSS/data/io.github.vinsonguo.SmartRSS/
```

Then remove your old `smartrss.desktop`/wrapper so the menu does not offer
two SmartRSS entries. Only one instance should run at a time.

## Migrating from ≤1.2.44

Upstream changed the binary's application-id in v1.2.63, so these packages
changed app-id too. Flatpak cannot update `com.vinsonguo.flutter_rss_reader`
into `io.github.vinsonguo.SmartRSS` in place (that ref stays frozen at
1.2.44 in this repository):

1. `flatpak uninstall com.vinsonguo.flutter_rss_reader` (your data is kept
   unless you also pass `--delete-data`).
2. Install the new app (`flatpak install --user smartrss-linux
   io.github.vinsonguo.SmartRSS`, or as an AppImage) and launch it once.
3. Copy your profile over, AppImage first launch aside:

   ```bash
   # Flatpak ← old Flatpak
   cp -a ~/.var/app/com.vinsonguo.flutter_rss_reader/data/com.vinsonguo.flutter_rss_reader/. \
     ~/.var/app/io.github.vinsonguo.SmartRSS/data/io.github.vinsonguo.SmartRSS/
   # AppImage ← old AppImage / raw bundle
   cp -a ~/.local/share/com.vinsonguo.flutter_rss_reader/. \
     ~/.local/share/io.github.vinsonguo.SmartRSS/
   ```

   Feed/account settings also live in the profile; if sync is configured,
   re-syncing is an alternative to copying.

## How it works and development

GitHub Actions watches upstream releases and, for each new tag, downloads
the exact `SmartRSS-linux-x64.tar.gz`, verifies its SHA-256 into `build-info.json`,
repackages it (AppImage via pinned `appimagetool`, bundling the build
host's library closure; Flatpak via `flatpak-builder` on the Freedesktop
runtime, including source-built `libinput`/`libjxl`/`libenchant` which
the runtime lacks and the bundled WebKit needs), runs artifact
assertions and Xvfb smoke tests, and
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
