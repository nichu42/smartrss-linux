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

1. Resolves the newest `org.freedesktop.Platform` branch
   (`tools/resolve-runtime.sh`, override with `RUNTIME_VERSION`).
2. Downloads the upstream release asset `SmartRSS-linux-x64.tar.gz` and
   pins it in the manifest by URL + SHA-256 (also recorded in
   `build-info.json`).
3. Renders `flatpak/io.github.vinsonguo.SmartRSS.flatpak.yml.in`
   (desktop entry + metainfo via `tools/render-metadata.sh`).
4. Builds modules in order: vendored `intltool` (build-only, removed from
   the final app), `libdbusmenu-glib` (git pin; autotools with local
   GTK_DOC/HAVE_VALGRIND workarounds — see manifest comments),
   `libayatana-indicator`, `libayatana-appindicator`, then the app itself.
   The two Ayatana/dbusmenu libraries are required because the upstream
   tray plugin links them (`DT_NEEDED`) and the Freedesktop runtime does
   not ship them.
5. Asserts the installed tree (`tools/assert-flatpak.mjs`).

Local build:

```bash
# needs flatpak, flatpak-builder, node, curl, tar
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
`--own-name=org.freedesktop.StatusNotifierItem-2-1`; sandbox PID is 2).
File open/save goes through the portals. No home directory access by
default.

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
