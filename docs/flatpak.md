# Flatpak operations

Unofficial SmartRSS Flatpak: app-id **`io.github.vinsonguo.SmartRSS`**
(the GtkApplication id baked into the upstream binary since v1.2.63 —
this is also the desktop-entry basename, which is what makes the Wayland
window icon work; it must match the packaged binary). Published as a
signed OSTree repository on GitHub Pages plus a single-file `.flatpak`
bundle attached to each GitHub release. Flathub is intentionally out of
scope. (Pre-1.2.63 builds used `com.vinsonguo.flutter_rss_reader`; that
ref is kept frozen in the repository — see "Data migration".)

- Repository: `https://nichu42.github.io/smartrss-linux/flatpak/repo/`
- Remote file: `https://nichu42.github.io/smartrss-linux/flatpak/smartrss-linux.flatpakrepo`
- Build info: `https://nichu42.github.io/smartrss-linux/flatpak/build-info.json`

```bash
flatpak remote-add --user --if-not-exists smartrss-linux \
  https://nichu42.github.io/smartrss-linux/flatpak/smartrss-linux.flatpakrepo
flatpak install --user smartrss-linux io.github.vinsonguo.SmartRSS
```

## How it is built

`tools/build-flatpak.sh <upstream-tag>`:

1. Downloads upstream's release asset `SmartRSS-linux-x86_64.flatpak`
   (which already contains upstream's GNOME-runtime WPE WebKit build and
   `/app/libexec/wpe-webkit-2.0/*` helpers) and records its SHA-256 in
   `flatpak-build-info.json`.
2. Imports the bundle into a scratch OSTree repo, extracts its runtime
   payload and reads the exact `org.gnome.Platform` / `org.gnome.Sdk`
   branch from upstream's `metadata` so the prebuilt WPE WebKit stack
   stays ABI-matched.
3. Renders `flatpak/io.github.vinsonguo.SmartRSS.flatpak.yml.in`
   (desktop entry + metainfo via `tools/render-metadata.sh`, multi-size
   hicolor icons via `tools/generate-icons.sh`).
4. Runs `flatpak-builder` on the single `smartrss` module to strip
   upstream's unused ~125 MiB duplicate `smartrss/lib/libWPEWebKit-2.0.so*`
   and dev headers (`/include`, `/lib/pkgconfig`), add the
   `smartrss-flatpak` wrapper, `assets` symlink, full `32`–`512` hicolor
   icon set, `NOTICE`, and tray D-Bus permissions.
5. Asserts the installed tree (`tools/assert-flatpak.mjs`).

Local build:

```bash
# needs ostree, flatpak, flatpak-builder, node, curl
tools/build-flatpak.sh            # latest upstream tag
tools/publish-flatpak-repo.sh build/flatpak-work/build /tmp/test-repo 1.2.63 -
xvfb-run -a tools/smoke-test-flatpak.sh dist/SmartRSS-1.2.63-x86_64.flatpak
```

## Signing / publishing

The publish job (and only it) holds the repository signing key:

```bash
tools/flatpak-keygen.sh   # once; store FLATPAK_GPG_PRIVATE_KEY / _KEY_ID secrets
```

Publish exports the build into the OSTree repo, refreshes static deltas,
signs with `flatpak build-update-repo --sign`, writes
`smartrss-linux.flatpakrepo` (with the exported public key) and deploys
everything to GitHub Pages via the `deploy-pages` action. The matching
GitHub release gets `SmartRSS-<version>-x86_64.flatpak` +
`SmartRSS-<version>-x86_64.flatpak.sha256` attached; the bundle embeds
`--repo-url` pointing at the Pages repository so single-file installs
update from there.

Keep the Pages URL and remote name stable — installed remotes break
otherwise. The publish job also imports the frozen legacy bundle
(`LEGACY_FLATPAK_BUNDLE`, the final `com.vinsonguo.flutter_rss_reader`
build) into the repository on every publish so pre-1.2.63 installs keep
a working remote; do not prune that ref away. If Pages approaches the
1 GB limit, prune: `flatpak build-update-repo --prune --prune-depth=2`.

## Permissions

Network (sync/AI APIs) · Wayland + X11 fallback · PulseAudio (TTS/podcast
audio) · GPU `dri` (Flutter rendering, media decoding) · StatusNotifier
tray (`--talk-name=org.kde.StatusNotifierWatcher`,
`--own-name=org.kde.StatusNotifierItem-2-1`; sandbox PID is 2) ·
Notifications (`org.freedesktop.Notifications`) · Secret Service
(`org.freedesktop.secrets`). File open/save goes through the portals.
No home directory access by default.

## Data migration

AppImage/raw tarball: `~/.local/share/io.github.vinsonguo.SmartRSS/`.
Flatpak: `~/.var/app/io.github.vinsonguo.SmartRSS/data/io.github.vinsonguo.SmartRSS/`.
Copy the former over the latter after first launch. Do not run both
formats at once.

Pre-1.2.63 profiles live under the old app-id
(`~/.local/share/com.vinsonguo.flutter_rss_reader/` and
`~/.var/app/com.vinsonguo.flutter_rss_reader/data/com.vinsonguo.flutter_rss_reader/`);
copy them into the new locations above. Flatpak cannot update across
the app-id change in place — uninstall the old app (without
`--delete-data`), install the new one, then copy the profile.
