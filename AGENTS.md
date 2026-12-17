# AGENTS.md

Permanent operating conventions for AI coding agents working in **YT Music Glass**.

## Scope & Single Source of Truth

- **Pure macOS Apple Silicon app:** Active target is **macOS 14.0+ (Sonoma or later)** on **Apple Silicon (`arm64`, M1–M4)** only. Intel (`x86_64`), Universal binaries, Windows, Linux, and mobile targets are intentionally unsupported to keep the codebase lean, native, and focused.
- **Flat root layout:**
  - `Sources/`: Pure Swift (`AppKit`, `SwiftUI`, `WKWebView`, `Metal`, `MetalKit`, `MediaPlayer`, `NaturalLanguage`, `ServiceManagement`, `UserNotifications`).
  - `Resources/`: `AppIcon.png`, bundled `Fonts/Roboto-*.ttf`, and `Web/` (`theme-glass.css`, `theme-installer.js`, `bridge.js`) bundled into `Contents/Resources/Web/` and loaded via `Sources/WebAssets.swift`.
  - `scripts/`: `build.sh`, `dmg.sh`, `test.sh`, `verify-web.mjs`, `generate_icons.py`.
  - `website/`: Static landing page kept at repository root for Vercel (`Root Directory: website`).
- **Web bridge convention:** Keep YouTube Music CSS presets, Web Zen Mode rules, ad-blocker hooks, and `WKWebView` bridge (`window.webkit.messageHandlers.ytmgBridge`) inside `Resources/Web/`.

## macOS Build & Packaging Constraints

- Compile strictly for `arm64-apple-macos14.0` via `scripts/build.sh` (`make build`) and package `dist/YT-Music-Glass-macOS-arm64.dmg` via `scripts/dmg.sh` (`make dmg`).
- Keep `YT-Music-Glass-macOS-arm64.dmg` as the release DMG filename so the in-app 1-click self-updater (`Sources/UpdateService.swift`) updates smoothly from older releases.
- Runtime Metal shaders (`Sources/FluidMeshView.swift`) must compile cleanly with `-framework Metal -framework MetalKit` and include a graceful SwiftUI fallback if no Metal device is available.

## Release, Versioning & Changelog Standard (Mandatory)

Never leave GitHub Releases with an empty or auto-generated PR-only changelog. Before pushing a `vX.Y.Z` tag, complete **all** steps below in order:

1. **Synchronize the version string across every target:**
   - `scripts/build.sh` (`APP_VERSION="${YTMG_VERSION:-X.Y.Z}"`)
   - `website/index.html` (`"softwareVersion": "X.Y.Z"`) and `website/app.js` (fallback tag `vX.Y.Z`)

2. **Add an entry at the top of `CHANGELOG.md`:**
   Use heading `## [X.Y.Z] - YYYY-MM-DD` and include all three sections below (read automatically by `.github/workflows/release.yml` via `.github/scripts/release-notes.mjs` to title the release `YT Music Glass vX.Y.Z`):
   - **Intro line:** Concise summary of the release scope for macOS Apple Silicon (14.0+).
   - `### Highlights`: `- **Feature Name:** User-facing detail grounded in verified commits` bullets.
   - `### Install`: Exact instructions for `YT-Music-Glass-macOS-arm64.dmg` (plus `xattr -cr` note).
   - `**Full Changelog**: https://github.com/ravizikrillah/yt-music-glass/compare/<prev_tag>...vX.Y.Z`

3. **Run local verification before committing:**
   - `node .github/scripts/release-notes.mjs --verify`
   - `make test` (`verify-web.mjs` + Swift core unit tests)
   - `make build` and `make dmg`
   - `node --check website/app.js`

4. **Publish cleanly:**
   - Push `main` and wait for `CI Verification (macOS Apple Silicon)` (`ci.yml`) to pass before tagging.
   - Create an annotated tag (`git tag -a vX.Y.Z -m "Release vX.Y.Z"`).
   - After `Build & Release macOS (Apple Silicon)` (`release.yml`) completes, run `gh release view vX.Y.Z` to confirm title `YT Music Glass vX.Y.Z`, structured body, and `YT-Music-Glass-macOS-arm64.dmg`.

## Repository Hygiene

- Keep `dist/` untracked (gitignored).
- Only stage, commit, or push changes when explicitly authorized by the user.
