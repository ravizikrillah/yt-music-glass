#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, '..');

function assert(cond, msg) {
  if (!cond) {
    console.error(`FAIL: ${msg}`);
    process.exit(1);
  }
}

const cssPath = path.join(rootDir, 'Resources', 'Web', 'theme-glass.css');
const installerPath = path.join(rootDir, 'Resources', 'Web', 'theme-installer.js');
const bridgePath = path.join(rootDir, 'Resources', 'Web', 'bridge.js');

const css = fs.readFileSync(cssPath, 'utf8');
const installer = fs.readFileSync(installerPath, 'utf8');
const bridge = fs.readFileSync(bridgePath, 'utf8');

assert(css.includes('--ytmg-accent-rgb'), 'theme-glass.css has accent CSS variable');
assert(css.includes('ytmusic-player-bar'), 'theme-glass.css styles ytmusic-player-bar');
assert(css.includes('data-ytmg-theme="oled-black"'), 'theme-glass.css has OLED True Black preset');
assert(css.includes('data-ytmg-theme="liquid-aurora"'), 'theme-glass.css has Liquid Aurora preset');
assert(css.includes('data-ytmg-theme="midnight-slate"'), 'theme-glass.css has Midnight Slate preset');
assert(css.includes('data-ytmg-zen="true"'), 'theme-glass.css has Web Zen Mode rules');
assert(!css.includes('#ytmg-desktop-quickbar'), 'theme-glass.css removes Tauri desktop quickbar');

// Syntax-check JS scripts with Node VM without executing DOM runtime
new vm.Script(installer, { filename: 'theme-installer.js' });
new vm.Script(bridge, { filename: 'bridge.js' });

assert(installer.includes('window.__ytmgSetThemePreset'), 'theme-installer.js supports theme presets');
assert(installer.includes('window.__ytmgSetZenMode'), 'theme-installer.js supports Web Zen Mode');
assert(installer.includes('captureQueueTracks'), 'theme-installer.js captures InnerTube queue tracks');
assert(bridge.includes('emitToNative('), 'bridge.js uses emitToNative');
assert(bridge.includes('window.webkit.messageHandlers.ytmgBridge'), 'bridge.js supports WKWebView bridge');
assert(bridge.includes('window.__ytmgSetStudioStemMute'), 'bridge.js supports Studio AI stem mute handoff');
assert(bridge.includes('extractNextQueueTrack'), 'bridge.js extracts Up Next queue track for background pre-processing');
assert(bridge.includes('playlistPanelVideoWrapperRenderer'), 'bridge.js unwraps Song/Video wrapper queue items');
assert(!bridge.includes('createMediaElementSource'), 'bridge.js avoids broken WebKit MSE createMediaElementSource');
assert(!bridge.includes('__TAURI_INTERNALS__'), 'bridge.js removes Tauri IPC');

console.log('WEB_ASSETS_VERIFIED');
