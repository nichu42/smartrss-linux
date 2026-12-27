#!/usr/bin/env node
// SPDX-License-Identifier: MIT
//
// Assert the installed /app tree of a flatpak-builder build directory:
// desktop entry (Wayland app-id match), metainfo, icons, wrapper, WPE WebKit
// libraries + helpers, dead-duplicate cleanup, tray D-Bus permissions, bundle
// layout and license placement.
//
// Usage: node tools/assert-flatpak.mjs <build-dir>

import fs from 'node:fs';
import path from 'node:path';

const APP_ID = 'io.github.vinsonguo.SmartRSS';
const [buildDir] = process.argv.slice(2);
if (!buildDir) {
  console.error('usage: assert-flatpak.mjs <build-dir>');
  process.exit(2);
}

const failures = [];
function check(ok, label) {
  console.log(`${ok ? 'ok' : 'FAIL'}  ${label}`);
  if (!ok) failures.push(label);
}

const app = path.join(buildDir, 'files');
const read = (rel) => {
  const p = path.join(app, rel);
  return fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : '';
};
const isExec = (rel) => {
  try {
    fs.accessSync(path.join(app, rel), fs.constants.X_OK);
    return true;
  } catch {
    return false;
  }
};

const metadataPath = path.join(buildDir, 'metadata');
const metadata = fs.existsSync(metadataPath) ? fs.readFileSync(metadataPath, 'utf8') : '';
check(metadata.length > 0, 'flatpak metadata present');
check(metadata.includes('org.kde.StatusNotifierWatcher=talk'), 'metadata grants StatusNotifierWatcher talk');
check(metadata.includes('org.kde.StatusNotifierItem-2-1=own'), 'metadata grants StatusNotifierItem-2-1 own');
check(metadata.includes('WEBKIT_EXEC_PATH=/app/libexec/wpe-webkit-2.0'), 'metadata sets WEBKIT_EXEC_PATH');

const desktop = read(`share/applications/${APP_ID}.desktop`);
check(desktop.includes(`StartupWMClass=${APP_ID}`), 'desktop StartupWMClass matches app-id');
check(desktop.includes(`Icon=${APP_ID}`), 'desktop Icon names the app-id icon');
check(/^Exec=smartrss-flatpak( %u)?$/m.test(desktop), 'desktop Exec is the flatpak wrapper');

const metainfo = read(`share/metainfo/${APP_ID}.metainfo.xml`);
check(metainfo.includes(`<id>${APP_ID}</id>`), 'metainfo id matches app-id');
check(
  metainfo.includes(`<launchable type="desktop-id">${APP_ID}.desktop</launchable>`),
  'metainfo launchable matches desktop file',
);

for (const size of [512, 256, 128, 64, 48, 32]) {
  check(
    fs.existsSync(path.join(app, `share/icons/hicolor/${size}x${size}/apps/${APP_ID}.png`)),
    `hicolor ${size} icon present`,
  );
}

check(isExec('bin/smartrss-flatpak'), 'flatpak wrapper is executable');
check(isExec('smartrss/smartrss'), 'smartrss binary is executable');
check(
  fs.existsSync(path.join(app, 'smartrss/lib/libflutter_linux_gtk.so')),
  'Flutter engine library present',
);

// WPE WebKit runtime + helper executables (repackaged from upstream's Flatpak).
for (const exe of ['WPENetworkProcess', 'WPEWebProcess', 'WPEGPUProcess']) {
  check(
    isExec(`libexec/wpe-webkit-2.0/${exe}`),
    `${exe} present in libexec (WPE WebKit helper)`,
  );
}
check(
  fs.existsSync(path.join(app, 'lib/libWPEWebKit-2.0.so.1')),
  'libWPEWebKit-2.0.so.1 present in /app/lib',
);
check(
  fs.existsSync(path.join(app, 'lib/libwpe-1.0.so.1')),
  'libwpe-1.0.so.1 present in /app/lib',
);
check(
  fs.existsSync(path.join(app, 'lib/libWPEBackend-fdo-1.0.so.1')),
  'libWPEBackend-fdo-1.0.so.1 present in /app/lib',
);

// Ensure upstream's unused duplicate WPE libs and build headers were stripped.
const smartrssLibs = fs.existsSync(path.join(app, 'smartrss/lib'))
  ? fs.readdirSync(path.join(app, 'smartrss/lib'))
  : [];
check(
  !smartrssLibs.some((f) => f.startsWith('libWPEWebKit-2.0.so')),
  'duplicate libWPEWebKit removed from smartrss/lib',
);
check(
  !smartrssLibs.some((f) => f.startsWith('libwpe-1.0.so')),
  'duplicate libwpe removed from smartrss/lib',
);
check(!fs.existsSync(path.join(app, 'include')), 'dev headers (/app/include) stripped');
check(!fs.existsSync(path.join(app, 'lib/pkgconfig')), 'pkgconfig files stripped');

// assets symlink bridges the binary's relative icon lookup.
check(
  fs.existsSync(path.join(app, 'smartrss/assets/images/icon.png')),
  'assets symlink resolves to flutter_assets icon',
);
check(
  fs.existsSync(path.join(app, `share/licenses/${APP_ID}/NOTICE`)),
  'NOTICE installed under share/licenses',
);

if (failures.length > 0) {
  console.error(`assert-flatpak: ${failures.length} check(s) failed`);
  process.exit(1);
}
console.log('assert-flatpak: all checks passed');
