# YT Music Glass — Native macOS Apple Silicon Specification

## Problem Statement

Listening to YouTube Music on macOS typically forces users into browser tabs or heavy 180+ MB Electron wrappers. Apple Silicon Mac users deserve a lightweight, ultra-fluid native Swift + Metal desktop experience with Liquid Glass 2.0 visuals, ad-free playback, 60fps synced word-flow karaoke lyrics, offline Auto-Romaji, Smart Translate, and an Offline Lyrics Vault.

## Architecture (Pure macOS 14.0+ Apple Silicon `arm64`)

- **`Sources/`:** 100% pure Swift (`AppKit`, `SwiftUI`, `Metal`, `MetalKit`, `WKWebView`, `MediaPlayer`, `NaturalLanguage`, `ServiceManagement`, `UserNotifications`), compiled via `swiftc -O -target arm64-apple-macos14.0`.
- **`Resources/`:** AppIcon, bundled `Roboto` fonts, and `Web/` (`theme-glass.css`, `theme-installer.js`, `bridge.js`) injected into `WKWebView` via `Sources/WebAssets.swift`.
- **Visual & Liquid Glass 2.0:**
  - `Sources/ThemePreset.swift`: 5 curated presets (`Obsidian Glass`, `OLED True Black`, `Liquid Aurora`, `Midnight Slate`, `Original YTM`), `FluidMeshIntensity` (`Vivid` / `Subtle` / `Off`), `AccentColorMode` (`Dynamic` + 6 fixed accents), `FullScreenStageLayout` (`Split`, `Centered`, `Ambient`), and `AmbientArtStyle` (`Cover`, `Vinyl`).
  - `Sources/ArtworkPalette.swift`: High-res `800×800` Retina artwork fetching + 4–5 color multi-swatch extraction.
  - `Sources/FluidMeshView.swift`: Runtime-compiled Metal fragment shader (`MTKView`) with organic fluid swirls, anti-banding film grain, smooth color crossfade, pause/occlusion throttling, Reduce Motion compliance, and SwiftUI fallback.
  - `Sources/FullScreenLyricsView.swift`, `Sources/SidebarLyricsView.swift`, `Sources/MiniPlayerPanel.swift`, `Sources/PlayerWindowController.swift`: 3-mode stage, Web Zen Mode (`⌥⌘Z`), and unified theme synchronization.
- **`website/` & `.github/workflows/`:** Static Vercel landing page for macOS Apple Silicon + GitHub Actions CI (`ci.yml`) and single-DMG release workflow (`release.yml`).

## Verification

- `node scripts/verify-web.mjs` validates `Resources/Web/*` syntax, theme presets, Web Zen Mode, and pure WebKit bridge.
- `bash scripts/test.sh` (`make test`) executes Swift unit tests covering normalization, LRC parsing, sync math, romanization, smart translation, Offline Vault 3-tier matching, Tap-to-Sync, SemVer, updater resolution, theme presets, multi-color palette, and web asset loading.
- `make build` and `make dmg` verify native `arm64-apple-macos14.0` compilation and `dist/YT-Music-Glass-macOS-arm64.dmg` packaging.
