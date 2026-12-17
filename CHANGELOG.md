# Changelog

All notable changes to **YT Music Glass** are documented in this file.
GitHub Releases automatically reads the matching `## [X.Y.Z]` section via [`.github/scripts/release-notes.mjs`](.github/scripts/release-notes.mjs) whenever a `v*` tag is pushed.

## [1.4.0] - 2026-12-17

Real Karaoke Mode release for **macOS 14.0+ Apple Silicon (M1–M4)** — sing along with pure instrumental music powered by Hybrid Instant Pro DSP + Apple Silicon MLX Studio AI Minus-One.

### Highlights
- **Hybrid Real Karaoke Mode (`⌥⌘K`) with Non-AI & Studio AI Switcher:** Choose directly in Settings (`⌘,`) or the Karaoke Popover between **Non-AI (Spectral DSP)** — a pure Swift Apple `Accelerate / vDSP` 2048-point STFT Spectral Center-Coherence + Percussive Snare Guard engine (~0.4s CPU, 0 GPU, preserving full stereo field and bass `< 160 Hz`) — and **Studio AI (Apple Silicon MLX)**, both with continuous **Vocal Volume (`0%–100%`, default `0%` Music Only)**
- **Studio AI Minus-One on Apple Silicon MLX GPU:** On-demand 1-click isolated runtime installer in Settings (`⌘,`) provisioning `mlx-audio-separator` + `yt-dlp` inside Application Support (zero PyTorch bloat, zero system pollution, DMG remains ~4 MB) with selectable **Fast Studio** (`UVR_MDXNET_3_9662.onnx`, ~20s/song, ~415 MB peak GPU) and **Ultra Studio** (`UVR_MDXNET_Main.onnx`, ~50s/song) full `0–22 kHz` `fp32` vocal removal, Eco GPU pacing + live `%` progress so 8 GB Macs stay 60fps smooth, and automatic Active-RMS loudness mastering with a soft-knee peak limiter
- **Seamless Auto-Upgrade & Bit-Perfect `AVAudioEngine` Dual-Stem Player:** Starts Native Swift Pro DSP right away while separating AI stems in the background on Apple Silicon GPU, then smoothly crossfades into sample-locked native `AVAudioEngine` playback (with bit-perfect `AVAudioUnitTimePitch` bypass at `0` semitones, hardware-clock drift tracking, and 48 ms AAC priming alignment) synchronized to YouTube Music's timeline, seek bar, volume slider, and 60fps lyrics
- **Smart "Up Next" Queue Pre-Processing & Pre-Roll Hold Mode:** Automatically pre-processes the next track in your YouTube Music queue silently in the background once the current track is ready (showing `Up Next Ready ✓` in the popover so hitting Next starts in **0 ms**), plus an optional **"Wait for Studio AI Before Playing"** setting that holds uncached tracks at `0:00` behind a Liquid Glass Pre-Roll progress card until separation reaches 100% (with 1-click **Play Now (Non-AI DSP)** bypass)
- **Real-Time Key / Pitch Shift (`-6` to `+6` Semitones):** Adjust song key directly inside the Karaoke popover or `⌘K` Command Palette in both Non-AI Spectral DSP and Studio AI modes via macOS native `AVAudioUnitTimePitch` without altering song tempo or lyrics sync
- **Smart 1 GB Auto-LRU Stem Cache & Everywhere Controls:** Encodes stems via Apple native `afconvert` to 256 kbps AAC (~12 MB/song) capped at 1 GB (~80 tracks) for instant 0 ms replay, with interactive Mic pill & popover in the Full-Screen Stage Dock, Lyrics Sidebar Footer, Main Toolbar, `⌘K` Command Palette, Menu Bar, and Settings (`⌘,`)

### Install
1. Download `YT-Music-Glass-macOS-arm64.dmg` below (Apple Silicon M1–M4, macOS 14.0+ Sonoma or later) and drag **YT Music Glass.app** into **Applications**.
2. On first launch, right-click **YT Music Glass.app** → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/v1.3.0...v1.4.0

## [1.3.0] - 2026-12-16

Visual & Liquid Glass 2.0 release focused exclusively on **macOS 14.0+ Apple Silicon (M1–M4)** — pure Swift & Metal with zero Electron bloat.

### Highlights
- **Native Metal Fluid Album-Art Mesh:** Upgraded artwork extraction to crisp `800×800` Retina covers with 4-color multi-swatch clustering and a custom runtime-compiled Apple Silicon Metal fragment shader with organic liquid currents and ultra-fine anti-banding film grain across Full-Screen Stage (`⇧⌘F`), Lyrics Sidebar (`⇧⌘S`), and Mini Player (`⇧⌘P`), with automatic pause/occlusion throttling, Reduce Motion support, and `Vivid` / `Subtle` / `Off` intensity control
- **5 Curated Theme Presets & Accent Mode:** Added visual Theme Preset switching across **Obsidian Glass**, **OLED True Black**, **Liquid Aurora**, **Midnight Slate**, and **Original YTM** synchronized across Titlebar, Toolbar, Web YTM, Sidebar, Stage, Mini Player, HUD, and Settings (`⌘,`), plus **Dynamic Album Art** vs 6 curated fixed accent colors (`⇧⌘T` / `⌘K` / Menu Bar)
- **3-Mode Immersive Stage (`⇧⌘F`) & Smart Fallback:** Upgraded Full-Screen Stage with **Split Artwork + Lyrics** (new default, responsive on narrow windows), **Centered Lyrics**, and **Ambient Cover Focus** (elevated Retina cover + 1-click spinning **Vinyl Disc** toggle + subtle active lyric line) switchable via the top pill or `⌘1` / `⌘2` / `⌘3`, plus smart auto-fallback to elevated cover art when tracks are instrumental or lack lyrics
- **Web Zen Mode (`⌥⌘Z`):** Strips YouTube Music's left navigation sidebar and Home distraction chips for a clean full-width browsing and listening workspace while keeping Search, the Floating Glass Player Bar, and the native macOS Toolbar 1 click away
- **Lean Apple Silicon Repository & Landing Page:** Flattened the codebase back to a pure `macOS 14.0+` Apple Silicon (`arm64`) architecture (`Sources/`, `Resources/`, `scripts/`, `website/`), removed Intel/Windows/Linux/Tauri targets and CI overhead, and updated the landing page with an interactive Liquid Glass 2.0 preview

### Install
1. Download `YT-Music-Glass-macOS-arm64.dmg` below (Apple Silicon M1–M4, macOS 14.0+ Sonoma or later) and drag **YT Music Glass.app** into **Applications**.
2. On first launch, right-click **YT Music Glass.app** → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/v1.2.1...v1.3.0

## [1.2.1] - 2026-12-03

Ad-blocking & Windows/Linux desktop parity update for **macOS (Apple Silicon & Intel, 13.0+)**, **Windows**, and **Linux**.

### Highlights
- **Built-In Ad Blocker for Non-Premium Playback:** Intercepts YouTube Music player/ad payloads (`adPlacements`, `playerAds`, `adSlots`) and ad telemetry requests at document start, with an instant runtime auto-mute and auto-skip fallback so tracks start immediately without ads
- **Desktop Full-Screen Lyrics & Word-by-Word Sync:** Added the Full-Screen Lyrics window (`Ctrl+Shift+F`), word-by-word karaoke sweep, instrumental break dots, LRCLIB candidate version switcher, and font style toggle (`Roboto` / `SF Pro`) in `apps/desktop/`
- **Dynamic Artwork Palette & Quick-Control Pill on Windows/Linux:** Extracts dominant album artwork colors for live accent & background blur synchronization, paired with an in-page floating glass quick-bar and keyboard shortcuts (`Ctrl+K`, `Ctrl+L`, `Ctrl+Shift+F`, `Ctrl+H`, `Ctrl+M`, `Ctrl+,`)
- **Windows Lyrics & Window Lifecycle Fixes:** Matched macOS LRCLIB resolution (exact `/api/get` lookup, title-only search fallback, and YouTube Music `nativeLyrics` fallback), ensured `theme-installer.js` reliably injects `theme-glass.css` on WebView2 `document_start`, removed DWM rectangular shadows on transparent overlays, and exited all companion overlays cleanly when closing the main window

### Install
- **macOS (Apple Silicon & Intel, 13.0+):** Download `YT-Music-Glass-macOS-arm64.dmg` (M1–M4) or `YT-Music-Glass-macOS-x86_64.dmg` (Intel), drag **YT Music Glass.app** into **Applications**, and on first launch right-click → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).
- **Windows (10/11 x64):** Run `YT-Music-Glass-Windows-x64-Setup.exe` (NSIS installer) or extract `YT-Music-Glass-Windows-x64-Portable.zip`. If SmartScreen prompts on first launch, click **More info → Run anyway**.
- **Linux (x86_64 / amd64):** Run `chmod +x YT-Music-Glass-Linux-x86_64.AppImage && ./YT-Music-Glass-Linux-x86_64.AppImage` or install via `sudo apt install ./YT-Music-Glass-Linux-amd64.deb`.

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/v1.2.0...v1.2.1

## [1.2.0] - 2026-11-24

Lightweight cross-platform desktop client for YouTube Music & YouTube — now available for **macOS (Apple Silicon & Intel, 13.0+)**, **Windows**, and **Linux** (zero Electron).

### Highlights
- **Hybrid Multi-Engine Desktop Monorepo:** Restructured the codebase into `apps/macos/` (pure Swift), `apps/desktop/` (Tauri v2 Rust + WebView2 / WebKitGTK), and `packages/shared/` (single-source Glass CSS, JS playback bridge, Swift core modules, and cross-platform JSON test vectors) with CI verification across macOS, Windows, and Linux
- **macOS Intel & Ventura 13.0+ Support:** Added dual-architecture builds (`YT-Music-Glass-macOS-arm64.dmg` and `YT-Music-Glass-macOS-x86_64.dmg`) and lowered the minimum deployment target from macOS 14.0 to macOS 13.0+
- **Windows & Linux Native Desktop App (`apps/desktop/`):** Launched the Tauri v2 desktop client with the Obsidian Liquid Glass UI, Synced Word-Flow Lyrics, Tap-to-Sync, Offline Vault 3-tier matching, Click-Through Floating HUD, Mini Player, System Tray playback controls, Screen-Edge Mini Lyric Pill, embedded Auto-Romanizer with on-demand downloadable Kanji dictionary, offline `whatlang` language detection, Smart Translate, and GitHub Releases update checker
- **Auto-Detecting Website Download Hub:** Updated the landing page with OS/CPU architecture detection and an **All Desktop Platforms** download matrix covering macOS `arm64`/`x86_64`, Windows `.exe`/`.zip`, and Linux `.AppImage`/`.deb`

### Install
- **macOS (Apple Silicon & Intel, 13.0+):** Download `YT-Music-Glass-macOS-arm64.dmg` (M1–M4) or `YT-Music-Glass-macOS-x86_64.dmg` (Intel), drag **YT Music Glass.app** into **Applications**, and on first launch right-click → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).
- **Windows (10/11 x64):** Run `YT-Music-Glass-Windows-x64-Setup.exe` (NSIS installer) or extract `YT-Music-Glass-Windows-x64-Portable.zip`. If SmartScreen prompts on first launch, click **More info → Run anyway**.
- **Linux (x86_64 / amd64):** Run `chmod +x YT-Music-Glass-Linux-x86_64.AppImage && ./YT-Music-Glass-Linux-x86_64.AppImage` or install via `sudo apt install ./YT-Music-Glass-Linux-amd64.deb`.

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/v1.1.4...v1.2.0

## [1.1.4] - 2026-11-24

Lightweight standalone native Swift macOS client for YouTube Music & YouTube (~3.5 MB DMG, zero Electron).

### Highlights
- **1-Click Update & Auto-Relaunch:** Clicking **Update & Relaunch** in About or the toolbar pill now silently mounts the downloaded DMG, stages and swaps the `.app` bundle atomically (with automatic backup rollback on failure), clears quarantine attributes, cleans up the temporary DMG, and relaunches directly into the new version without opening a Finder DMG window
- **Safe Install Path & Fallback:** Automatically updates writable in-place bundles or targets `/Applications/YT Music Glass.app` when launched from a mounted DMG or AppTranslocation, and falls back cleanly to manual **Open DMG** if destination permissions are restricted

### Install
1. Download `YT-Music-Glass-macOS-arm64.dmg` below and drag **YT Music Glass.app** into **Applications**.
2. On first launch, right-click the app → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/v1.1.3...v1.1.4

## [1.1.3] - 2026-11-24

Lightweight standalone native Swift macOS client for YouTube Music & YouTube (~3.4 MB DMG, zero Electron).

### Highlights
- **Live Tap-to-Sync Lyrics:** Convert unsynced plain lyrics into `[mm:ss.xx]` synced karaoke by pressing `Space` (or clicking **Tap Line**) inside the Lyrics Sidebar (`⇧⌘S`), Full Screen Lyrics (`⇧⌘F`), or Command Palette (`⌘K`), with `⌫` undo, line jump, `0:00` restart, and automatic Offline Vault saving (`Tap Sync`)
- **Optional macOS Dock Album Artwork:** Dynamically renders the active song's cover art as a macOS squircle Dock icon with a mini **YT Music Glass** badge (toggleable in **Settings `⌘,`** or **`⌘K`**)
- **Optional Silent Now Playing Banner:** Displays a non-intrusive macOS notification with album artwork plus **Play / Pause** and **Next Track** actions when tracks change while in the background

### Install
1. Download `YT-Music-Glass-macOS-arm64.dmg` below and drag **YT Music Glass.app** into **Applications**.
2. On first launch, right-click the app → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/v1.1.2...v1.1.3

## [1.1.2] - 2026-11-24

Lightweight standalone native Swift macOS client for YouTube Music & YouTube (~3.5 MB DMG, zero Electron).

### Highlights
- **Full Identity Migration to YT Music Glass:** Migrated `CFBundleIdentifier` (`com.ytmusicglass.app`), Application Support folder (`~/Library/Application Support/YTMusicGlass/`), window autosave frame (`YTMusicGlassMainWindow`), menu titles, and internal JS/CSS bridge symbols (`ytmg`)
- **Automatic Legacy Data Preservation:** Seamlessly migrates existing lyrics, translations, preferences, and saved window frame from legacy `YTMKaraoke` / `com.ytmkaraokefloat.app` installations on launch
- **Dynamic Client Header & Core Tests:** `Lrclib-Client` header now reports the running app version dynamically, backed by new migration unit tests in `scripts/test.sh`

### Install
1. Download `YT-Music-Glass-macOS-arm64.dmg` below and drag **YT Music Glass.app** into **Applications**.
2. On first launch, right-click the app → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/v1.1.1...v1.1.2

## [1.1.1] - 2026-11-23

Lightweight standalone native Swift macOS client for YouTube Music & YouTube (~3.5 MB DMG, zero Electron).

### Highlights
- **Toolbar Auto-Update Pill:** Live status capsule in the main window toolbar (`Update v...`, `Downloading %`, `Install v...`) that opens the About & Updater window directly
- **About Auto-Recheck & Cache-Free Checks:** Opening **About YT Music Glass** now refreshes update availability automatically when idle/up-to-date/errored, backed by ephemeral `no-cache` GitHub Releases requests
- **Command Palette Full Screen Action:** Added **Open / End Full Screen Lyrics** (`⇧⌘F`) to the Quick Command Palette (`⌘K`)

### Install
1. Download `YT-Music-Glass-macOS-arm64.dmg` below and drag **YT Music Glass.app** into **Applications**.
2. On first launch, right-click the app → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/v1.1.0...v1.1.1

## [1.1.0] - 2026-11-23

Lightweight standalone native Swift macOS client for YouTube Music & YouTube (~3.4 MB DMG, zero Electron).

### Highlights
- **Centered Full Screen Lyrics Stage (`⇧⌘F`):** Dynamic album-art ambient glow, blurred cover mesh, and smooth spring transition (also accessible from the Lyrics Sidebar or dismissed via `Esc`)
- **Immersive Karaoke Stage:** Centered 60fps word-flow synced lyrics with click-to-seek, Auto-Romaji (`⇧⌘R`), Smart Translate (`⇧⌘E`), Offline Vault save (`⇧⌘D`), and an inline **Choose Lyrics Version** picker
- **Auto-Hiding Floating Dock & Native Full Monitor:** Idle auto-fade track capsule and Obsidian Glass control dock (seek bar, Previous / Play-Pause / Next, `-0.2s` / `+0.2s` sync offset, `A-` / `A+` font size) plus a **Full Monitor / Windowed** macOS Full Screen Space toggle
- **Docs & Landing Page Polish:** Added app icon and feature gallery screenshots to README and updated the landing page with a live 60fps equalizer and interactive karaoke deck

### Install
1. Download `YT-Music-Glass-macOS-arm64.dmg` below and drag **YT Music Glass.app** into **Applications**.
2. On first launch, right-click the app → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/v1.0.0...v1.1.0

## [1.0.0]

Lightweight standalone native Swift macOS client for YouTube Music & YouTube (~2.9 MB DMG, zero Electron).

### Highlights
- **Obsidian Liquid Glass UI & Spotify-style Floating Player Bar** with dynamic album-art logo & accent color
- **Synced Karaoke Lyrics Sidebar** (`⇧⌘S`) + **True Transparent Click-Through Floating HUD** (`⇧⌘L`)
- **100% Offline Auto-Romaji** (Korean, Japanese, Mandarin & more) + **Smart Translate** (`⇧⌘E`) with automatic same-language hiding
- **Permanent Offline Lyrics Vault** (`⇧⌘D` / `⇧⌘O`) auto-synced with YouTube Music Downloads
- **Native macOS Pro:** Menu Bar Live Lyrics (`⇧⌘B`), Floating Mini Player (`⇧⌘P`), Quick Command Palette (`⌘K`), Control Center / AirPods Now Playing, Native Settings (`⌘,`), and GitHub Releases Auto-Updater

### Install
1. Download `YT-Music-Glass-macOS-arm64.dmg` below and drag **YT Music Glass.app** into **Applications**.
2. On first launch, right-click the app → **Open** (or run `xattr -cr "/Applications/YT Music Glass.app"`).

**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/commits/v1.0.0
