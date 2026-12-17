<div align="center">

<img src="Resources/AppIcon.png" width="124" height="124" alt="YT Music Glass App Icon" />

# YT Music Glass

**A lightweight native Swift & Metal client for YouTube Music & YouTube on Apple Silicon Macs.**  
Liquid Glass 2.0 · Native Metal Fluid Album-Art Mesh · 5 Theme Presets · 3-Mode Stage · Web Zen Mode · Built-In Ad Blocker · Synced 60fps Karaoke · Zero Electron.

<p>
  <a href="https://github.com/ravizikrillah/yt-music-glass/releases/latest">
    <img src="https://img.shields.io/github/v/release/ravizikrillah/yt-music-glass?style=flat-square&color=E11D48&label=Release" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20Apple%20Silicon%20(M1%E2%80%93M4)-18181B?style=flat-square&logo=apple&logoColor=white" alt="macOS 14.0+ Apple Silicon" />
  <img src="https://img.shields.io/badge/Pure%20Swift%20%2B%20Metal-Zero%20Electron-2563EB?style=flat-square&logo=swift&logoColor=white" alt="Pure Swift and Metal" />
  <a href="https://yt-music-glass.vercel.app">
    <img src="https://img.shields.io/badge/Website-yt--music--glass.vercel.app-111827?style=flat-square&logo=vercel&logoColor=white" alt="Website" />
  </a>
</p>

**[Download Apple Silicon DMG](https://github.com/ravizikrillah/yt-music-glass/releases/latest)** · **[Website](https://yt-music-glass.vercel.app)** · **[Highlights](#highlights)** · **[Build & Install](#installation)**

</div>

---

## Preview

<p align="center">
  <img src="docs/screenshot-main.png" width="100%" alt="YT Music Glass running on Apple Silicon Mac with Liquid Glass theme, floating player bar, and synced karaoke lyrics" />
</p>

---

## Highlights

### Visual & Liquid Glass 2.0 (Apple Silicon + Metal)
- **Native Metal Fluid Album-Art Mesh:** Extracts a 4–5 color palette and high-resolution `800×800` Retina cover art per track, rendering an organic liquid GPU shader with ultra-fine anti-banding film grain across Full-Screen Stage (`⇧⌘F`), Lyrics Sidebar (`⇧⌘S`), and Mini Player (`⇧⌘P`). Automatically slows when paused/hidden and respects macOS Reduce Motion.
- **5 Curated Theme Presets & Accent Mode:** Switch instantly between **Obsidian Glass**, **OLED True Black**, **Liquid Aurora**, **Midnight Slate**, and **Original YTM** across every surface (titlebar, toolbar, web player, sidebar, stage, mini player, HUD, settings) — plus choose **Dynamic Album Art** or **6 curated fixed accent colors**, and **Fluid Mesh (`Vivid` / `Subtle` / `Off`)**.
- **3-Mode Immersive Stage (`⇧⌘F`):** Switch between **Split Artwork + Lyrics** (default, Apple Music style), **Centered Lyrics**, and **Ambient Cover Focus** (elevated Retina artwork with a 1-click spinning **Vinyl Disc** toggle) via the top pill switcher or `⌘1` / `⌘2` / `⌘3`, with smart auto-fallback on instrumental/no-lyrics tracks.
- **Web Zen Mode (`⌥⌘Z`):** Strips YouTube Music's left navigation sidebar and distraction chips for a clean full-width browsing and listening workspace while keeping Search, the Floating Glass Player Bar, and the native macOS Toolbar 1 click away.

### Playback, Real Karaoke Mode & Native macOS Pro
- **Real Karaoke Mode (`⌥⌘K` — Selectable Non-AI Spectral DSP & Apple Silicon MLX Studio AI):** Switch live in Settings (`⌘,`) or the Karaoke popover between **Non-AI (Spectral DSP)** — instant pure Swift `Accelerate / vDSP` STFT Center-Coherence + Percussive Guard (0 GPU, preserves stereo instruments & bass) — and **Studio AI (MLX)** (**Fast Studio** `UVR_MDXNET_3_9662.onnx` ~20s / 415 MB GPU or **Ultra Studio** `UVR_MDXNET_Main.onnx`, automatic **Up Next queue pre-processing** for 0 ms Next Song transitions, optional **Wait-for-100% Pre-Roll** loading overlay, Eco GPU pacing + live `%` progress + Active-RMS Loudness Mastering + **±6 Semitone Key/Pitch Shift** with bit-perfect bypass + 1 GB Auto-LRU AAC stem cache).
- **Built-In Ad Blocker:** Strips YouTube Music ad payloads and telemetry at document start, backed by an instant runtime mute/skip safety net.
- **60fps Word-Flow Karaoke & Tap-to-Sync:** LRCLIB search + Enhanced LRC word timing, click-to-seek, per-track sync offsets, version switcher, and interactive Tap-to-Sync LRC recording.
- **100% Offline Auto-Romaji & Smart Translate:** Built-in offline Korean, Japanese Kanji/Kana (`CFStringTokenizer`), Mandarin Pinyin, and multi-script transliteration + `NLLanguageRecognizer` same-language auto-skip.
- **Offline Karaoke Vault:** 3-tier offline matching (`trackKey` → `videoId` → normalized `artist + title`) automatically synced with YouTube Music Downloads.
- **Deep macOS Integration:** `0%–85%` click-through Floating HUD (`⇧⌘L`), Menu Bar Live Lyrics (`⇧⌘B`), Floating Mini Player (`⇧⌘P`), `⌘K` Command Palette, Dock Album Artwork, silent Now Playing banners, Control Center / AirPods media keys, `SMAppService` Launch at Login, and 1-click `.dmg` self-updater.

---

## Project Layout

| Path | Role |
| :--- | :--- |
| [`Sources/`](Sources) | Pure Swift (`AppKit`, `SwiftUI`, `Metal`, `MetalKit`, `WKWebView`, `MediaPlayer`, `NaturalLanguage`) |
| [`Resources/`](Resources) | App icon, bundled `Roboto` fonts, and `Web/` (`theme-glass.css`, `theme-installer.js`, `bridge.js`) |
| [`scripts/`](scripts) | `build.sh`, `dmg.sh`, `test.sh`, `verify-web.mjs`, `generate_icons.py` |
| [`website/`](website) | Static landing page deployed on Vercel (`Root Directory: website`) |

---

## Installation

### Prebuilt Download (macOS 14.0+ Apple Silicon, M1–M4)
Download **`YT-Music-Glass-macOS-arm64.dmg`** from [GitHub Releases](https://github.com/ravizikrillah/yt-music-glass/releases/latest) or [yt-music-glass.vercel.app](https://yt-music-glass.vercel.app):

1. Drag **YT Music Glass.app** into **Applications**.
2. On first launch (unsigned indie build), right-click **YT Music Glass.app** → **Open**, or run:
   ```bash
   xattr -cr "/Applications/YT Music Glass.app"
   ```

### Build From Source (Apple Silicon Mac, Xcode Command Line Tools)
```bash
make test     # Verify web assets + run Swift core unit tests
make build    # Compile dist/YT Music Glass.app (arm64-apple-macos14.0)
make run      # Build and launch immediately
make install  # Build and install into /Applications
make dmg      # Package dist/YT-Music-Glass-macOS-arm64.dmg
```

---

## Author

Built by **Ravi Bangkit Nur Zikrillah** ([@ravizikrillah](https://github.com/ravizikrillah)) · **[yt-music-glass.vercel.app](https://yt-music-glass.vercel.app)**

<sub>Disclaimer: YT Music Glass is an independent, unofficial client and is not affiliated with, endorsed by, or connected to Google LLC or YouTube.</sub>
