# AGENTS.md

Instructions for agents working in this repository.

## What this is

Unofficial Linux **AppImage** and **Flatpak** builds of SmartRSS, produced
by repackaging the prebuilt Flutter bundle that upstream publishes as the
`bundle.zip` release asset in
[`VinsonGuo/SmartRSS-Linux`](https://github.com/VinsonGuo/SmartRSS-Linux).
There is no upstream source in that repository — packaging is the whole
product here. The binary is repackaged unchanged; upstream previously
agreed to packaging help from the maintainer, and public redistribution
should still be flagged to the author when the upstream PR is sent.

- Repository: `nichu42/smartrss-linux` (public **fork** of
  `VinsonGuo/SmartRSS-Linux`; keep the fork relationship intact — it is
  what makes an upstream PR possible). Default branch: `main` (this
  packaging tree, force-pushed root history so the fork does not carry
  upstream's `bundle.zip` blobs in its default tree).
- `upstream` branch: pristine mirror of upstream `main` at fork time
  (README + bundle.zip + screenshots). Reference only — builds always
  use upstream **release assets**, never this branch. The fork inherits
  upstream's ~263 MB history; that is expected, do not try to shrink it.
  `main`'s history includes upstream's ancestry via an `-s ours` merge
  (tree unchanged), so GitHub's ahead/behind badge only counts packaging
  commits; as upstream adds release commits the fork will show as
  "behind" again until the next `-s ours` merge of the updated
  `upstream` branch — cosmetic only, do not merge upstream trees.
- AppImage: single-file artifact with Gear Lever `.zsync` updates.
- Flatpak: signed OSTree repository on GitHub Pages plus a single-file
  `.flatpak` bundle attached to each release. Flathub is out of scope.

## Invariants

1. **The app-id is `io.github.vinsonguo.SmartRSS` and must match the
   `GtkApplication` application-id baked into the packaged binary.**
   Upstream changed it in v1.2.63 (was `com.vinsonguo.flutter_rss_reader`);
   this packaging followed in the same release — Flatpak cannot update
   across the change, so pre-1.2.63 installs stay frozen on the old ref
   (imported into the Pages repo on every publish) and migrate manually.
   Desktop entry filename, `Icon=`, `StartupWMClass=`, Flatpak id,
   metainfo id and hicolor icon names all derive from it; that chain is
   what makes the Wayland window icon/dock grouping work.
2. Build only from upstream **release assets**:
   - AppImage: `SmartRSS-linux-x64.tar.gz` (pinned by SHA-256 into
     `build-info.json`), replacing upstream's incomplete WPE WebKit
     libraries (missing helpers, hardcoded `PKGLIBEXECDIR`, glibc 2.43)
     with a cached relocatable WPE WebKit 2.54.6 build (`WEBKIT_EXEC_PATH`
     enabled) built on `ubuntu-24.04` (glibc 2.39 floor).
   - Flatpak: `SmartRSS-linux-x86_64.flatpak` (pinned by SHA-256 into
     `flatpak-build-info.json`), repackaging upstream's GNOME-runtime
     Flatpak to strip the unused 125 MiB duplicate `libWPEWebKit` and dev
     headers while adding our wrapper, `assets` symlink, multi-size
     hicolor icons, tray `--own-name=org.kde.StatusNotifierItem-2-1`, and
     signed GitHub Pages OSTree repository.
   Never build from a loose checkout. Tags may or may not carry a `v`
   prefix — the raw tag is the download path, `version_from_tag` derives
   the plain version for artifact names.
3. The bundle is installed **verbatim** (`smartrss`, `lib/`, `data/`). The
   only additions are packaging metadata and the `assets` symlink
   (`AppDir/assets`, `/app/smartrss/assets` →
   `data/flutter_assets/assets`), which makes the binary's relative
   `assets/images/icon.png` lookup succeed. `AppRun`/wrapper `cd` to the
   app dir and exec the binary in place (its `$ORIGIN/lib` RUNPATH and
   relative asset resolution depend on it).
4. Icons are **generated at build time** from each bundle's own
   `icon.png` (`tools/generate-icons.sh`, host-side ImageMagick), so they
   always match the packaged release. The committed set in
   `packaging/icons/` is only a fallback for build hosts without
   ImageMagick (refresh it with `tools/make-icons.sh` when the upstream
   icon changes).
5. **Never publish without that format's gate.** AppImage: artifact
   assertions, Xvfb smoke on `ubuntu-24.04` (glibc 2.39 floor — minimal
   host without system GTK/WPE). Flatpak: `assert-flatpak`, Xvfb smoke,
   manifest/metainfo validation. Releases start as drafts (AppImage) and
   are only published after download-back verification; the Flatpak repo
   deploy happens only after its smoke test. Both smoke tests assert the
   app stays alive for 7+ seconds after the window appears (v1.2.63's
   in-app WebView aborts within seconds when WPE WebKit helper
   executables are missing or unreachable).
6. Build jobs are read-only (`contents: read`, `persist-credentials:
   false`, no write token). Only `publish` jobs get write permissions;
   only the Flatpak publish job may receive `FLATPAK_GPG_PRIVATE_KEY`.
7. Pin every third-party action to a full commit SHA. Use explicit runner
   labels (`ubuntu-24.04`), never `ubuntu-latest`
   for artifact builds. Tools fetched at build time (appimagetool) are
   pinned by URL **and** SHA-256.
8. Gear Lever compatibility: the embedded `.upd_info` string is
   `gh-releases-zsync|nichu42|smartrss-linux|latest|SmartRSS-*x86_64.AppImage.zsync`
   and every release ships the matching `.zsync` asset. `tools/embed-updateinfo.mjs`
   writes it into the AppImage runtime section in place — run it **before**
   `zsyncmake`, never rebuild the AppImage afterwards.
9. Do not add an `.appdata.xml` copy/symlink next to the metainfo:
   appimagetool then runs strict AppStream validation in a context where
   warnings abort the build. `.metainfo.xml` is the standard name.
10. Smoke tests force X11 (`env -u WAYLAND_DISPLAY`) because they run
    headless under Xvfb and assert via `xwininfo`. That is test-only:
    shipped packages use native Wayland (Flatpak: `--socket=wayland` with
    `--socket=fallback-x11`). Do not "fix" the smoke tests by removing
    Wayland from the packages.
11. No personal data in releases or `build-info.json`. App logs can
    contain feed/account URLs — never commit them.
12. Keep the GitHub Pages URL, the `smartrss-linux` remote name and the
    Flatpak signing key stable; changing them breaks installed remotes.

## Layout

| Path | Purpose |
|---|---|
| `packaging/` | AppRun, desktop/metainfo templates, Flatpak wrapper, committed icons, NOTICE copy |
| `flatpak/*.yml.in` | Flatpak manifest template (rendered at build time) |
| `tools/common.sh` | App-id, upstream/packaging repos, pinned tool hashes, upstream helpers |
| `tools/build-appimage.sh` | Download bundle → AppDir → appimagetool → embed upd_info → zsync + build-info |
| `tools/build-flatpak.sh` | Download upstream `.flatpak`, extract payload, render manifest, flatpak-builder, assert |
| `tools/publish-flatpak-repo.sh` | Export/sign OSTree repo + single-file bundle |
| `tools/resolve-runtime.sh` | Newest GNOME runtime branch from Flathub (for advisory drift check) |
| `tools/render-metadata.sh` | Render desktop entry + metainfo from templates |
| `tools/generate-icons.sh` | Generate hicolor set from a bundle icon.png (fallback: committed set) |
| `tools/make-icons.sh` | Regenerate the committed fallback hicolor set from `packaging/icons/icon-1024.png` |
| `tools/assert-appimage.mjs` / `assert-flatpak.mjs` | Artifact structure assertions |
| `tools/smoke-test-*.sh` | Xvfb launch smoke tests (window + icon-load assertions) |
| `tools/embed-updateinfo.mjs` | Write Gear Lever string into AppImage `.upd_info` section |
| `tools/flatpak-keygen.sh` | One-time Flatpak repo signing key generation |
| `install.sh` | AppImage install/update helper (non-Gear-Lever path) |
| `docs/flatpak.md` | Flatpak build/sign/publish operations |

## CI

- `package-release.yml`: the **single scheduled resolver**. Every 6h
  (offset `:17`) it resolves the upstream tag once, decides per format
  whether packaging is needed (and the exact `-rN` revision when forced),
  then calls the reusable pipelines. Manual dispatch supports
  `tag`/`force`/`publish`/`target` (all|appimage|flatpak). The Flatpak
  call is serialized after the AppImage call (no draft-release race) but
  runs regardless of its result. Also hosts the advisory
  `dependency-check` job (never gates).
- `build-appimage.yml`: reusable pipeline (`workflow_call` only) —
  `context` → `build` (with cached WPE WebKit stack) → `smoke-2404` →
  `publish`, plus `report-failure`/`report-success` issue bookkeeping.
- `flatpak.yml`: reusable pipeline (`workflow_call`) + push canaries on
  packaging paths (build+smoke, publish gated off). Jobs: `context` →
  `build` (repackage upstream `.flatpak` + unsigned test bundle + smoke) →
  `publish` (sign, Pages, attach bundle) plus failure/success reporting.
- `lint.yml`: shellcheck, `node --check`, desktop/metainfo validation,
  workflow YAML parse. `upstream-health.yml`: daily release-missing and
  release-missing issue bookkeeping. `keepalive.yml`: monthly empty commit.

Both publish flows tolerate either pipeline creating the `v<version>`
release first: the second one uploads missing assets with `--clobber`
instead of failing. Tags: `v<version>` first build, `v<version>-rN` for
forced rebuilds.

## Releases

Assets per version: `SmartRSS-<v>-x86_64.AppImage` (+ `.zsync`),
`SmartRSS-<v>-x86_64.flatpak` (+ `.sha256`), `smartrss.png`,
`io.github.vinsonguo.SmartRSS.metainfo.xml`, `SHA256SUMS`,
`build-info.json` (merged AppImage+Flatpak fields after both publish).
Do not prune releases.

## Local checks

AppImage build needs: curl, tar, node, binutils (`readelf`), `zsync`,
ImageMagick (icon generation). Flatpak additionally needs
`flatpak`, `flatpak-builder` and network for runtime/SDK download.

```bash
tools/build-appimage.sh v1.2.63
node tools/assert-appimage.mjs dist/SmartRSS-1.2.63-x86_64.AppImage \
  "$(jq -r .upd_info dist/build-info.json)"
xvfb-run -a tools/smoke-test-appimage.sh dist/SmartRSS-1.2.63-x86_64.AppImage

tools/build-flatpak.sh v1.2.63
tools/publish-flatpak-repo.sh build/flatpak-work/build /tmp/repo 1.2.63 - "" dist
xvfb-run -a tools/smoke-test-flatpak.sh dist/SmartRSS-1.2.63-x86_64.flatpak
```

Manual acceptance after a build: launch from the application menu on a
Wayland session (correct dock icon + pinning, no generic icon), confirm
the tray icon/menu, sync a feed, play one podcast/article audio item,
save a file via a dialog, and update once via Gear Lever (AppImage) or
`flatpak update`. AppImage profile:
`~/.local/share/io.github.vinsonguo.SmartRSS/`; Flatpak:
`~/.var/app/io.github.vinsonguo.SmartRSS/data/io.github.vinsonguo.SmartRSS/`
(pre-1.2.63 profiles/state under the old `com.vinsonguo…` id; see README
migration section).

## Common tasks

- **New upstream release**: nothing (the `package-release` schedule
  resolves it). Wrong build →
  `gh workflow run package-release.yml -f force=true`
  (add `-f target=appimage|flatpak` for one format, `-f publish=false`
  for a canary).
- **Icon changed upstream**: nothing needed for builds (icons are
  generated from the bundle). Optionally refresh the fallback set:
  copy the new `icon.png` to `packaging/icons/icon-1024.png`, run
  `tools/make-icons.sh`, commit, push.
- **Packaging regression**: run the workflow canary
  (`-f publish=false`), check assert output and `smoke-*.log`.
- **Gear Lever metadata broken**: verify `.upd_info` (runtime section via
  `--appimage-updateinfo`), `.zsync` presence and asset glob.
- **Flatpak signing**: `tools/flatpak-keygen.sh` once, add secrets, enable
  Pages (GitHub Actions source). Never give the key to build jobs.
