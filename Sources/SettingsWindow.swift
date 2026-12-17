import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    let window: NSWindow
    private let store: AppStore

    init(store: AppStore) {
        self.store = store
        let rect = NSRect(x: 0, y: 0, width: 520, height: 650)
        self.window = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        self.window.title = "YT Music Glass Settings"
        self.window.titleVisibility = .hidden
        self.window.titlebarAppearsTransparent = true
        self.window.isMovableByWindowBackground = true
        self.window.appearance = NSAppearance(named: .darkAqua)
        self.window.backgroundColor = NSColor(red: 0.04, green: 0.04, blue: 0.055, alpha: 1.0)
        self.window.isReleasedWhenClosed = false
        self.window.center()

        super.init()
        self.window.delegate = self

        let hosting = NSHostingView(rootView: SettingsContentView(store: store))
        hosting.safeAreaRegions = []
        hosting.sizingOptions = []
        self.window.contentView = hosting
    }

    func show() {
        store.refreshLaunchAtLoginStatus()
        store.refreshNotificationStatus()
        store.refreshKaraokeEngineAndCacheStatus()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct SettingsContentView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        ZStack {
            store.themePreset.sidebarCanvasColor
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(store.palette.accentColor.opacity(0.20))
                            .frame(width: 34, height: 34)
                            .overlay(Circle().strokeBorder(store.palette.accentColor.opacity(0.45), lineWidth: 1))
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(store.palette.accentColor)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Settings")
                            .font(AppFont.styled(16, weight: .bold, style: store.fontStyle))
                            .foregroundStyle(.white.opacity(0.96))
                        Text("YT Music Glass · Apple Silicon · Metal")
                            .font(AppFont.styled(11.5, weight: .regular, style: store.fontStyle))
                            .foregroundStyle(.white.opacity(0.50))
                    }
                    Spacer()
                }
                .padding(.top, 34)
                .padding(.horizontal, 22)
                .padding(.bottom, 14)

                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 1)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 14) {
                        // Section 1: Liquid Glass 2.0, Theme Presets & Metal Fluid Mesh
                        settingsCard(title: "Liquid Glass 2.0 & Visuals", icon: "sparkles") {
                            VStack(alignment: .leading, spacing: 12) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("Theme Preset")
                                            .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                            .foregroundStyle(.white.opacity(0.92))
                                        Spacer()
                                        Text(store.themePreset.displayName)
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(store.palette.accentColor)
                                    }

                                    HStack(spacing: 7) {
                                        ForEach(ThemePreset.allCases) { preset in
                                            let active = store.themePreset == preset
                                            Button {
                                                withAnimation(.easeInOut(duration: 0.2)) {
                                                    store.themePreset = preset
                                                }
                                            } label: {
                                                VStack(spacing: 5) {
                                                    ZStack {
                                                        LinearGradient(
                                                            colors: Array(preset.previewSwatches.prefix(2)),
                                                            startPoint: .topLeading,
                                                            endPoint: .bottomTrailing
                                                        )
                                                        Circle()
                                                            .fill(preset.previewSwatches.last ?? store.palette.accentColor)
                                                            .frame(width: 11, height: 11)
                                                            .shadow(color: (preset.previewSwatches.last ?? .white).opacity(0.6), radius: 4)
                                                    }
                                                    .frame(height: 30)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                            .strokeBorder(
                                                                active ? store.palette.accentColor : Color.white.opacity(0.14),
                                                                lineWidth: active ? 1.8 : 1
                                                            )
                                                    )

                                                    Text(preset.shortName)
                                                        .font(.system(size: 10, weight: active ? .bold : .medium))
                                                        .foregroundStyle(active ? .white : .white.opacity(0.58))
                                                        .lineLimit(1)
                                                }
                                                .frame(maxWidth: .infinity)
                                            }
                                            .buttonStyle(.plain)
                                            .help(preset.subtitle)
                                        }
                                    }

                                    Text(store.themePreset.subtitle)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.white.opacity(0.46))
                                }

                                dividerLine

                                // Metal Fluid Album-Art Mesh Intensity
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Metal Fluid Mesh")
                                            .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                            .foregroundStyle(.white.opacity(0.92))
                                        Text("Apple Silicon GPU shader in Stage, Sidebar & Mini Player")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.white.opacity(0.48))
                                    }
                                    Spacer()
                                    HStack(spacing: 2) {
                                        ForEach(FluidMeshIntensity.allCases) { level in
                                            let active = store.fluidMeshIntensity == level
                                            Button {
                                                store.fluidMeshIntensity = level
                                            } label: {
                                                Text(level.shortLabel)
                                                    .font(.system(size: 11, weight: .semibold))
                                                    .foregroundStyle(active ? .white : .white.opacity(0.56))
                                                    .padding(.horizontal, 10)
                                                    .frame(height: 24)
                                                    .background(active ? store.palette.accentColor.opacity(0.24) : Color.clear)
                                                    .clipShape(Capsule())
                                                    .overlay(
                                                        Capsule().strokeBorder(
                                                            active ? store.palette.accentColor.opacity(0.48) : Color.clear,
                                                            lineWidth: 1
                                                        )
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(2)
                                    .background(Color.white.opacity(0.06))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                                }

                                dividerLine

                                // Accent Color Mode (Dynamic Album Art vs 6 Curated Fixed Swatches)
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Accent Color")
                                            .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                            .foregroundStyle(.white.opacity(0.92))
                                        Text(store.accentColorMode == .dynamic ? "Adapts live from current album art" : "Fixed \(store.accentColorMode.displayName) UI accent")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.white.opacity(0.48))
                                    }
                                    Spacer()
                                    HStack(spacing: 6) {
                                        Button {
                                            store.accentColorMode = .dynamic
                                        } label: {
                                            HStack(spacing: 4) {
                                                Circle()
                                                    .fill(
                                                        AngularGradient(
                                                            colors: [.pink, .purple, .blue, .cyan, .mint, .orange, .pink],
                                                            center: .center
                                                        )
                                                    )
                                                    .frame(width: 11, height: 11)
                                                Text("Auto")
                                                    .font(.system(size: 10.5, weight: .semibold))
                                                    .foregroundStyle(store.accentColorMode == .dynamic ? .white : .white.opacity(0.60))
                                            }
                                            .padding(.horizontal, 8)
                                            .frame(height: 24)
                                            .background(store.accentColorMode == .dynamic ? store.palette.accentColor.opacity(0.24) : Color.white.opacity(0.06))
                                            .clipShape(Capsule())
                                            .overlay(
                                                Capsule().strokeBorder(
                                                    store.accentColorMode == .dynamic ? store.palette.accentColor.opacity(0.55) : Color.white.opacity(0.10),
                                                    lineWidth: 1
                                                )
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .help("Dynamic Album Art Accent")

                                        ForEach(AccentColorMode.allCases.filter { $0 != .dynamic }) { mode in
                                            let active = store.accentColorMode == mode
                                            Button {
                                                store.accentColorMode = mode
                                            } label: {
                                                ZStack {
                                                    Circle()
                                                        .fill(mode.swatchColor)
                                                        .frame(width: 16, height: 16)
                                                    if active {
                                                        Circle()
                                                            .strokeBorder(Color.white, lineWidth: 2)
                                                            .frame(width: 21, height: 21)
                                                    }
                                                }
                                                .frame(width: 21, height: 21)
                                            }
                                            .buttonStyle(.plain)
                                            .help(mode.displayName)
                                        }
                                    }
                                }

                                dividerLine

                                // Default Full-Screen Stage Layout
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Full-Screen Stage Layout")
                                            .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                            .foregroundStyle(.white.opacity(0.92))
                                        Text("Switch anytime with ⌘1, ⌘2, ⌘3 inside Stage (⇧⌘F)")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.white.opacity(0.48))
                                    }
                                    Spacer()
                                    HStack(spacing: 2) {
                                        ForEach(FullScreenStageLayout.allCases) { layout in
                                            let active = store.fullScreenStageLayout == layout
                                            Button {
                                                store.fullScreenStageLayout = layout
                                            } label: {
                                                Text(layout.label)
                                                    .font(.system(size: 11, weight: .semibold))
                                                    .foregroundStyle(active ? .white : .white.opacity(0.56))
                                                    .padding(.horizontal, 9)
                                                    .frame(height: 24)
                                                    .background(active ? store.palette.accentColor.opacity(0.24) : Color.clear)
                                                    .clipShape(Capsule())
                                                    .overlay(
                                                        Capsule().strokeBorder(
                                                            active ? store.palette.accentColor.opacity(0.48) : Color.clear,
                                                            lineWidth: 1
                                                        )
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(2)
                                    .background(Color.white.opacity(0.06))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                                }

                                dividerLine

                                settingsToggleRow(
                                    title: "Web Zen Mode (⌥⌘Z)",
                                    subtitle: "Hide YouTube Music left navigation sidebar & Home chips for focus",
                                    isOn: $store.isZenModeEnabled
                                )
                            }
                        }

                        // Section 2: Typography & Visualizer
                        settingsCard(title: "Typography & Visualizer", icon: "textformat") {
                            VStack(spacing: 12) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("App & Lyrics Font")
                                            .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                            .foregroundStyle(.white.opacity(0.92))
                                        Text("Switch live between YouTube Music Roboto and macOS SF Pro")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.white.opacity(0.48))
                                    }
                                    Spacer()
                                    HStack(spacing: 2) {
                                        ForEach(AppFontStyle.allCases) { style in
                                            let active = store.fontStyle == style
                                            Button {
                                                store.fontStyle = style
                                            } label: {
                                                Text(style.shortLabel)
                                                    .font(.system(size: 11, weight: .semibold))
                                                    .foregroundStyle(active ? .white : .white.opacity(0.56))
                                                    .padding(.horizontal, 10)
                                                    .frame(height: 24)
                                                    .background(active ? store.palette.accentColor.opacity(0.24) : Color.clear)
                                                    .clipShape(Capsule())
                                                    .overlay(
                                                        Capsule().strokeBorder(
                                                            active ? store.palette.accentColor.opacity(0.48) : Color.clear,
                                                            lineWidth: 1
                                                        )
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(2)
                                    .background(Color.white.opacity(0.06))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                                }

                                dividerLine

                                settingsToggleRow(
                                    title: "Live Mini Audio Visualizer",
                                    subtitle: "Animated theme-colored equalizer bars while music plays",
                                    isOn: $store.audioVisualizerEnabled
                                )

                                dividerLine

                                HStack {
                                    Text("Lyrics Text Size")
                                        .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                        .foregroundStyle(.white.opacity(0.92))
                                    Spacer()
                                    Slider(value: $store.fontScale, in: 0.75...1.6)
                                        .controlSize(.small)
                                        .frame(width: 145)
                                        .tint(store.palette.accentColor)
                                    Text("\(Int((store.fontScale * 100).rounded()))%")
                                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(.white.opacity(0.72))
                                        .frame(width: 38, alignment: .trailing)
                                }
                            }
                        }

                        // Section 2: Romaji & Smart Translate
                        settingsCard(title: "Lyrics, Romaji & Translate", icon: "character.bubble") {
                            VStack(spacing: 12) {
                                settingsToggleRow(
                                    title: "Auto Romaji / Romanization",
                                    subtitle: "100% offline pronunciation for Korean, Japanese, Mandarin & more",
                                    isOn: $store.autoRomanizeEnabled
                                )

                                dividerLine

                                settingsToggleRow(
                                    title: "Smart Lyrics Translation",
                                    subtitle: "Auto-hides when song already matches your target language",
                                    isOn: $store.translateEnabled
                                )

                                dividerLine

                                HStack(spacing: 12) {
                                    HStack(spacing: 6) {
                                        Text("From")
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.56))
                                        Picker("", selection: $store.translateSource) {
                                            ForEach(TranslateSourceLanguage.allCases) { src in
                                                Text(src.displayName).tag(src)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(maxWidth: .infinity)
                                    }

                                    HStack(spacing: 6) {
                                        Text("To")
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.56))
                                        Picker("", selection: $store.translateTarget) {
                                            ForEach(TranslateTargetLanguage.allCases) { dst in
                                                Text(dst.displayName).tag(dst)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(maxWidth: .infinity)
                                    }
                                }
                            }
                        }

                        // Section 3: Real Karaoke Studio (Hybrid Pro DSP + Apple Silicon MLX)
                        settingsCard(title: "Real Karaoke Studio (Hybrid MLX)", icon: "music.mic") {
                            VStack(spacing: 12) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Studio AI Engine (Apple Silicon MLX)")
                                            .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                            .foregroundStyle(.white.opacity(0.92))
                                        Text("Isolated runtime in App Support · 95–99% clean Minus-One + Key Shift")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.white.opacity(0.48))
                                    }
                                    Spacer()
                                    Text(store.karaokeEngineStatus.shortLabel)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(store.karaokeEngineStatus.isReady ? store.palette.accentColor : .white.opacity(0.76))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(
                                            store.karaokeEngineStatus.isReady
                                                ? store.palette.accentColor.opacity(0.18)
                                                : Color.white.opacity(0.08)
                                        )
                                        .clipShape(Capsule())
                                }

                                if case .installing(let stage) = store.karaokeEngineStatus {
                                    HStack(spacing: 8) {
                                        ProgressView()
                                            .controlSize(.small)
                                            .scaleEffect(0.75)
                                            .tint(store.palette.accentColor)
                                        Text(stage)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(.white.opacity(0.84))
                                        Spacer()
                                    }
                                } else {
                                    HStack(spacing: 8) {
                                        if store.karaokeEngineStatus.isReady {
                                            settingsActionButton("Reinstall Engine", icon: "arrow.clockwise") {
                                                store.installKaraokeStudioEngine()
                                            }
                                            settingsActionButton("Uninstall Engine", icon: "trash") {
                                                store.uninstallKaraokeStudioEngine()
                                            }
                                        } else {
                                            settingsActionButton("Install Studio AI Engine", icon: "sparkles", accent: true) {
                                                store.installKaraokeStudioEngine()
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }
                                }

                                if case .failed(let errMsg) = store.karaokeEngineStatus {
                                    Text(errMsg)
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color(red: 1.0, green: 0.52, blue: 0.56))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }

                                dividerLine

                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Karaoke Processing Engine")
                                                .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                                .foregroundStyle(.white.opacity(0.92))
                                            Text(store.karaokeEngineMode.subtitle)
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(.white.opacity(0.48))
                                        }
                                        Spacer()
                                        HStack(spacing: 4) {
                                            ForEach(KaraokeEngineMode.allCases) { mode in
                                                let selected = store.karaokeEngineMode == mode
                                                Button {
                                                    store.karaokeEngineMode = mode
                                                } label: {
                                                    Text(mode.shortLabel)
                                                        .font(.system(size: 10.5, weight: .semibold))
                                                        .foregroundStyle(selected ? .white : .white.opacity(0.68))
                                                        .padding(.horizontal, 10)
                                                        .padding(.vertical, 5)
                                                        .background(
                                                            selected
                                                                ? store.palette.accentColor.opacity(0.32)
                                                                : Color.white.opacity(0.06)
                                                        )
                                                        .clipShape(Capsule())
                                                        .overlay(
                                                            Capsule().strokeBorder(
                                                                selected
                                                                    ? store.palette.accentColor.opacity(0.62)
                                                                    : Color.white.opacity(0.10),
                                                                lineWidth: 1
                                                            )
                                                        )
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }

                                if store.karaokeEngineMode == .studioAI {
                                    dividerLine

                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("Studio AI Quality")
                                                    .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                                    .foregroundStyle(.white.opacity(0.92))
                                                Text(store.karaokeQualityProfile.subtitle)
                                                    .font(.system(size: 10.5))
                                                    .foregroundStyle(.white.opacity(0.48))
                                            }
                                            Spacer()
                                            HStack(spacing: 4) {
                                                ForEach(KaraokeQualityProfile.allCases) { profile in
                                                    let selected = store.karaokeQualityProfile == profile
                                                    Button {
                                                        store.karaokeQualityProfile = profile
                                                    } label: {
                                                        Text(profile.shortLabel)
                                                            .font(.system(size: 10.5, weight: .semibold))
                                                            .foregroundStyle(selected ? .white : .white.opacity(0.68))
                                                            .padding(.horizontal, 9)
                                                            .padding(.vertical, 5)
                                                            .background(
                                                                selected
                                                                    ? store.palette.accentColor.opacity(0.32)
                                                                    : Color.white.opacity(0.06)
                                                            )
                                                            .clipShape(Capsule())
                                                            .overlay(
                                                                Capsule().strokeBorder(
                                                                    selected
                                                                        ? store.palette.accentColor.opacity(0.62)
                                                                        : Color.white.opacity(0.10),
                                                                    lineWidth: 1
                                                                )
                                                            )
                                                    }
                                                    .buttonStyle(.plain)
                                                }
                                            }
                                        }
                                    }

                                    dividerLine

                                    settingsToggleRow(
                                        title: "Pre-process Next Song in Queue",
                                        subtitle: "Quietly prepare the Up Next track in background so Next Song starts in 0ms",
                                        isOn: $store.karaokePreprocessNextEnabled
                                    )

                                    dividerLine

                                    settingsToggleRow(
                                        title: "Wait for Studio AI Before Playing",
                                        subtitle: "Hold uncached songs at 0:00 with a Pre-Roll loading card until Studio AI reaches 100%",
                                        isOn: $store.karaokeWaitForAIEnabled
                                    )
                                }

                                dividerLine

                                HStack {
                                    Text("Vocal Level")
                                        .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                        .foregroundStyle(.white.opacity(0.92))
                                    Spacer()
                                    Slider(value: $store.karaokeVocalLevel, in: 0.0...1.0)
                                        .controlSize(.small)
                                        .frame(width: 145)
                                        .tint(store.palette.accentColor)
                                    Text("\(Int((store.karaokeVocalLevel * 100).rounded()))%")
                                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(.white.opacity(0.72))
                                        .frame(width: 38, alignment: .trailing)
                                }

                                dividerLine

                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Cached Studio AI Stems")
                                            .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                            .foregroundStyle(.white.opacity(0.92))
                                        Text("256kbps AAC stems (~12 MB/song) · Auto-LRU capped at 1 GB")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.white.opacity(0.48))
                                    }
                                    Spacer()
                                    Text("\(store.karaokeCachedStemCount) tracks · \(KaraokeMath.formatBytes(store.karaokeCachedStemBytes))")
                                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(store.palette.accentColor)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(store.palette.accentColor.opacity(0.16))
                                        .clipShape(Capsule())
                                }

                                if store.karaokeCachedStemCount > 0 {
                                    HStack {
                                        settingsActionButton("Clear Stem Cache", icon: "xmark.bin") {
                                            store.clearKaraokeStemCache()
                                        }
                                        Spacer(minLength: 0)
                                    }
                                }
                            }
                        }

                        // Section 4: Native macOS Integration
                        settingsCard(title: "macOS Integration", icon: "macwindow") {
                            VStack(spacing: 12) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Launch at Login")
                                            .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                            .foregroundStyle(.white.opacity(0.92))
                                        Text(store.launchAtLoginHint)
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.white.opacity(0.48))
                                    }
                                    Spacer()
                                    Toggle("", isOn: Binding(
                                        get: { store.launchAtLoginEnabled },
                                        set: { store.setLaunchAtLogin($0) }
                                    ))
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                                    .tint(store.palette.accentColor)
                                }

                                dividerLine

                                settingsToggleRow(
                                    title: "Menu Bar Live Lyrics (⇧⌘B)",
                                    subtitle: "Show active lyric line right next to the top Menu Bar icon",
                                    isOn: $store.menuBarLyricsEnabled
                                )

                                dividerLine

                                settingsToggleRow(
                                    title: "Floating Mini Player (⇧⌘P)",
                                    subtitle: "Compact floating widget with artwork, controls & 1-line lyrics",
                                    isOn: $store.isMiniPlayerVisible
                                )

                                dividerLine

                                settingsToggleRow(
                                    title: "Dock Album Artwork",
                                    subtitle: "Show the current song cover on the macOS Dock icon",
                                    isOn: $store.dockAlbumArtEnabled
                                )

                                dividerLine

                                settingsToggleRow(
                                    title: "Now Playing Track Banner",
                                    subtitle: store.notificationStatusHint,
                                    isOn: $store.nowPlayingNotificationsEnabled
                                )

                                if store.nowPlayingNotificationsEnabled && store.notificationStatusHint.lowercased().contains("disabled") {
                                    HStack {
                                        Spacer()
                                        settingsActionButton("Open Notification Settings", icon: "bell.badge") {
                                            if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                                                NSWorkspace.shared.open(url)
                                            }
                                        }
                                    }
                                }

                                dividerLine

                                settingsToggleRow(
                                    title: "Auto-Check Updates (GitHub Releases)",
                                    subtitle: "Silently check github.com/\(AppIdentity.githubOwner)/\(AppIdentity.githubRepo) on launch",
                                    isOn: $store.autoCheckUpdatesEnabled
                                )
                            }
                        }

                        // Section 4: Offline Vault & Cache
                        settingsCard(title: "Offline Vault & Storage", icon: "arrow.down.circle") {
                            VStack(spacing: 12) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Saved Offline Lyrics")
                                            .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                                            .foregroundStyle(.white.opacity(0.92))
                                        Text("Permanently pinned from Downloads & manual saves")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(.white.opacity(0.48))
                                    }
                                    Spacer()
                                    Text("\(store.offlineSavedCount) tracks")
                                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(store.palette.accentColor)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(store.palette.accentColor.opacity(0.16))
                                        .clipShape(Capsule())
                                }

                                HStack(spacing: 8) {
                                    settingsActionButton("Sync Current Page", icon: "arrow.down.circle", accent: true) {
                                        store.downloadOfflineLyricsForCurrentPage()
                                    }
                                    settingsActionButton("Clear Temp Cache (\(store.lyricsService.cacheCount()))", icon: "trash") {
                                        store.clearCache()
                                    }
                                    if store.offlineSavedCount > 0 {
                                        settingsActionButton("Clear Vault", icon: "xmark.bin") {
                                            store.clearOfflineVault()
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                    .padding(18)
                }
            }
        }
        .ignoresSafeArea()
    }

    private var dividerLine: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 1)
    }

    private func settingsCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(store.palette.accentColor)
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.56))
            }

            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.072, green: 0.072, blue: 0.102).opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private func settingsToggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppFont.styled(12.5, weight: .medium, style: store.fontStyle))
                    .foregroundStyle(.white.opacity(0.92))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.48))
            }
            Spacer(minLength: 10)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(store.palette.accentColor)
        }
    }

    private func settingsActionButton(
        _ title: String,
        icon: String,
        accent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(accent ? store.palette.accentColor : .white.opacity(0.76))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(accent ? store.palette.accentColor.opacity(0.18) : Color.white.opacity(0.07))
            .clipShape(Capsule())
            .overlay(
                Capsule().strokeBorder(
                    accent ? store.palette.accentColor.opacity(0.42) : Color.white.opacity(0.11),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
    }
}
