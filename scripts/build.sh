#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCES_DIR="${ROOT_DIR}/Sources"
RESOURCES_SRC="${ROOT_DIR}/Resources"
WEB_SRC="${RESOURCES_SRC}/Web"

ARCH="arm64"
TARGET="arm64-apple-macos14.0"
APP_VERSION="${YTMG_VERSION:-1.4.0}"

APP_NAME="YT Music Glass"
OUT_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${OUT_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
WEB_RES_DIR="${RESOURCES_DIR}/Web"
BINARY_PATH="${MACOS_DIR}/YTMusicGlass"
ICONSET_DIR="${OUT_DIR}/AppIcon.iconset"

rm -rf "${APP_BUNDLE}" "${ICONSET_DIR}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}" "${WEB_RES_DIR}" "${ICONSET_DIR}"

# Build crisp multi-resolution macOS AppIcon.icns from Resources/AppIcon.png (fallback to procedural icon)
if [ -f "${RESOURCES_SRC}/AppIcon.png" ] && command -v sips >/dev/null 2>&1; then
  for spec in \
    "16:icon_16x16.png" \
    "32:icon_16x16@2x.png" \
    "32:icon_32x32.png" \
    "64:icon_32x32@2x.png" \
    "128:icon_128x128.png" \
    "256:icon_128x128@2x.png" \
    "256:icon_256x256.png" \
    "512:icon_256x256@2x.png" \
    "512:icon_512x512.png" \
    "1024:icon_512x512@2x.png"
  do
    px="${spec%%:*}"
    name="${spec#*:}"
    sips -z "${px}" "${px}" "${RESOURCES_SRC}/AppIcon.png" --out "${ICONSET_DIR}/${name}" >/dev/null 2>&1
  done
else
  PYTHONDONTWRITEBYTECODE=1 python3 - "${ROOT_DIR}" "${ICONSET_DIR}" <<'PY'
import os, sys, importlib.util
root_dir, iconset = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("gen", os.path.join(root_dir, "scripts", "generate_icons.py"))
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
sizes = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
]
for px, name in sizes:
    with open(os.path.join(iconset, name), "wb") as f:
        f.write(mod.render_icon(px))
PY
fi

if command -v iconutil >/dev/null 2>&1; then
  iconutil -c icns "${ICONSET_DIR}" -o "${RESOURCES_DIR}/AppIcon.icns" || true
fi
rm -rf "${ICONSET_DIR}"

if [ -d "${RESOURCES_SRC}/Fonts" ]; then
  mkdir -p "${RESOURCES_DIR}/Fonts"
  cp -f "${RESOURCES_SRC}/Fonts/"*.ttf "${RESOURCES_DIR}/Fonts/" 2>/dev/null || true
fi

cp -f "${WEB_SRC}/theme-glass.css" "${WEB_SRC}/theme-installer.js" "${WEB_SRC}/bridge.js" "${WEB_RES_DIR}/"

echo "Compiling ${APP_NAME}.app (${TARGET}, v${APP_VERSION})..."
swiftc \
  -O \
  -parse-as-library \
  -target "${TARGET}" \
  -framework Accelerate \
  -framework AppKit \
  -framework AVFoundation \
  -framework AudioToolbox \
  -framework SwiftUI \
  -framework WebKit \
  -framework Combine \
  -framework CoreText \
  -framework MediaPlayer \
  -framework Metal \
  -framework MetalKit \
  -framework QuartzCore \
  -framework NaturalLanguage \
  -framework ServiceManagement \
  -framework UserNotifications \
  "${SOURCES_DIR}/AppIdentity.swift" \
  "${SOURCES_DIR}/Models.swift" \
  "${SOURCES_DIR}/MetadataNormalizer.swift" \
  "${SOURCES_DIR}/LrcParser.swift" \
  "${SOURCES_DIR}/TapSyncEngine.swift" \
  "${SOURCES_DIR}/Romanizer.swift" \
  "${SOURCES_DIR}/TranslationService.swift" \
  "${SOURCES_DIR}/LyricsService.swift" \
  "${SOURCES_DIR}/WebAssets.swift" \
  "${SOURCES_DIR}/ThemePreset.swift" \
  "${SOURCES_DIR}/ArtworkPalette.swift" \
  "${SOURCES_DIR}/FluidMeshView.swift" \
  "${SOURCES_DIR}/KaraokeModels.swift" \
  "${SOURCES_DIR}/KaraokeDspProcessor.swift" \
  "${SOURCES_DIR}/KaraokeStemPlayer.swift" \
  "${SOURCES_DIR}/KaraokeStudioService.swift" \
  "${SOURCES_DIR}/AudioVisualizerView.swift" \
  "${SOURCES_DIR}/UpdateService.swift" \
  "${SOURCES_DIR}/NowPlayingBridge.swift" \
  "${SOURCES_DIR}/NativeDesktopExperience.swift" \
  "${SOURCES_DIR}/AppStore.swift" \
  "${SOURCES_DIR}/KaraokeControlView.swift" \
  "${SOURCES_DIR}/FloatingHudPanel.swift" \
  "${SOURCES_DIR}/MiniPlayerPanel.swift" \
  "${SOURCES_DIR}/SettingsWindow.swift" \
  "${SOURCES_DIR}/AboutWindow.swift" \
  "${SOURCES_DIR}/CommandPalettePanel.swift" \
  "${SOURCES_DIR}/TapSyncPanelView.swift" \
  "${SOURCES_DIR}/HudContentView.swift" \
  "${SOURCES_DIR}/SidebarLyricsView.swift" \
  "${SOURCES_DIR}/FullScreenLyricsView.swift" \
  "${SOURCES_DIR}/PlayerWindowController.swift" \
  "${SOURCES_DIR}/AppDelegate.swift" \
  -o "${BINARY_PATH}"

cat > "${CONTENTS_DIR}/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>YT Music Glass</string>
  <key>CFBundleDisplayName</key>
  <string>YT Music Glass</string>
  <key>CFBundleIdentifier</key>
  <string>com.ytmusicglass.app</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>CFBundleShortVersionString</key>
  <string>${APP_VERSION}</string>
  <key>CFBundleExecutable</key>
  <string>YTMusicGlass</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>ATSApplicationFontsPath</key>
  <string>Fonts</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "${APP_BUNDLE}" >/dev/null 2>&1 || true

echo "Built native Apple Silicon macOS app -> ${APP_BUNDLE}"
