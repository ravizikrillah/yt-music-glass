import AppKit
import SwiftUI

/// Compact circular Mic button for the main macOS Toolbar (opens Karaoke Popover).
struct KaraokeToolbarButton: View {
    @ObservedObject var store: AppStore

    var body: some View {
        Button {
            store.isToolbarKaraokePopoverOpen.toggle()
        } label: {
            ZStack {
                if store.karaokeTier.isUpgrading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.62)
                        .tint(store.palette.accentColor)
                } else {
                    Image(systemName: store.isKaraokeModeEnabled ? "mic.slash.fill" : "music.mic")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(store.isKaraokeModeEnabled ? store.palette.accentColor : .white.opacity(0.76))
                }
            }
            .frame(width: 28, height: 28)
            .background(store.isKaraokeModeEnabled ? store.palette.accentColor.opacity(0.22) : store.themePreset.glassPillSurface)
            .clipShape(Circle())
            .overlay(
                Circle().strokeBorder(
                    store.isKaraokeModeEnabled
                        ? store.palette.accentColor.opacity(0.50)
                        : Color.white.opacity(store.themePreset.glassBorderOpacity),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
        .help(store.isKaraokeModeEnabled ? "Real Karaoke Mode Active (\(store.karaokeTier.badgeLabel)) · ⌥⌘K" : "Real Karaoke Mode — Vocal Removal & Key Shift (⌥⌘K)")
        .popover(isPresented: $store.isToolbarKaraokePopoverOpen, arrowEdge: .bottom) {
            KaraokePopoverContent(store: store)
        }
    }
}

/// Split glass pill for Full-Screen Stage Dock and Lyrics Sidebar Footer:
/// Left tap toggles Karaoke Mode ON/OFF immediately; right slider opens Vocal Slider & Key Shift popover.
struct KaraokeDockPill: View {
    @ObservedObject var store: AppStore
    var compact: Bool = false

    private var pillLabel: String {
        if !store.isKaraokeModeEnabled {
            return compact ? "Sing" : "Karaoke"
        }
        if store.karaokeTier.isStudioAIActive {
            return compact ? "AI" : "Studio AI"
        }
        if store.karaokeTier.isUpgrading {
            return store.karaokeTier.badgeLabel
        }
        return compact ? "DSP" : "Pro DSP"
    }

    private var isPopoverPresented: Binding<Bool> {
        compact ? $store.isSidebarKaraokePopoverOpen : $store.isStageKaraokePopoverOpen
    }

    private var pillHeight: CGFloat {
        compact ? 26 : 28
    }

    var body: some View {
        let active = store.isKaraokeModeEnabled
        let popoverOpen = isPopoverPresented.wrappedValue
        HStack(spacing: 0) {
            Button {
                store.toggleKaraokeMode()
            } label: {
                HStack(spacing: 4) {
                    if store.karaokeTier.isUpgrading {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.56)
                            .tint(store.palette.accentColor)
                    } else {
                        Image(systemName: active ? "mic.slash.fill" : "music.mic")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(active ? store.palette.accentColor : .white.opacity(0.76))
                    }
                    Text(pillLabel)
                        .font(.system(size: compact ? 10 : 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(active ? .white.opacity(0.96) : .white.opacity(0.76))
                }
                .padding(.leading, compact ? 8 : 9)
                .padding(.trailing, 5)
                .frame(height: pillHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Toggle Real Karaoke Mode (⌥⌘K)")

            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 1, height: 12)

            Button {
                isPopoverPresented.wrappedValue.toggle()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle((popoverOpen || active) ? .white.opacity(0.92) : .white.opacity(0.64))
                    .padding(.horizontal, compact ? 6 : 7)
                    .frame(height: pillHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Vocal Volume, Key Shift & Studio AI Settings")
            .popover(isPresented: isPopoverPresented, arrowEdge: .top) {
                KaraokePopoverContent(store: store)
            }
        }
        .background(
            active
                ? store.palette.accentColor.opacity(0.22)
                : Color.white.opacity(0.06)
        )
        .clipShape(Capsule())
        .overlay(
            Capsule().strokeBorder(
                active
                    ? store.palette.accentColor.opacity(0.48)
                    : Color.white.opacity(0.10),
                lineWidth: 1
            )
        )
        .fixedSize()
    }
}

/// Liquid Glass Popover for Real Karaoke Mode controls:
/// ON/OFF toggle, Vocal Volume Slider (0%–100%, default 0%), Key/Pitch Shift (-6..+6 semitones),
/// live Hybrid tier status, and 1-click Studio AI Upgrade / Install.
struct KaraokePopoverContent: View {
    @ObservedObject var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            // Header + Master Toggle
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(store.palette.accentColor.opacity(store.isKaraokeModeEnabled ? 0.24 : 0.12))
                        .frame(width: 30, height: 30)
                    Image(systemName: store.isKaraokeModeEnabled ? "mic.slash.fill" : "music.mic")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(store.isKaraokeModeEnabled ? store.palette.accentColor : .white.opacity(0.75))
                }

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text("Real Karaoke Mode")
                            .font(AppFont.styled(13.5, weight: .bold, style: store.fontStyle))
                            .foregroundStyle(.white.opacity(0.96))

                        if store.isKaraokeModeEnabled {
                            Text(store.karaokeTier.badgeLabel)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(store.karaokeTier.isStudioAIActive ? .white : store.palette.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    store.karaokeTier.isStudioAIActive
                                        ? store.palette.accentColor.opacity(0.42)
                                        : store.palette.accentColor.opacity(0.18)
                                )
                                .clipShape(Capsule())
                        }
                    }

                    HStack(spacing: 5) {
                        if store.karaokeTier.isUpgrading {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.55)
                                .tint(store.palette.accentColor)
                        }
                        Text(store.karaokeTier.statusLine)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.56))
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 6)

                Toggle("", isOn: $store.isKaraokeModeEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(store.palette.accentColor)
            }

            if let pct = store.karaokeTier.progressPercent, pct > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(store.palette.accentColor)
                            .frame(width: max(8, geo.size.width * CGFloat(min(100, pct)) / 100.0))
                            .animation(.easeOut(duration: 0.25), value: pct)
                    }
                }
                .frame(height: 3.5)
            }

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            // Quick Engine Switcher (Non-AI Instant vDSP STFT vs Studio AI MLX)
            HStack(spacing: 6) {
                Text("Engine")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.76))
                Spacer()
                HStack(spacing: 4) {
                    ForEach(KaraokeEngineMode.allCases) { mode in
                        let selected = store.karaokeEngineMode == mode
                        Button {
                            store.karaokeEngineMode = mode
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: mode == .studioAI ? "sparkles" : "waveform")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(mode.shortLabel)
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            .foregroundStyle(selected ? .white : .white.opacity(0.66))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(selected ? store.palette.accentColor.opacity(0.32) : Color.white.opacity(0.06))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().strokeBorder(
                                    selected ? store.palette.accentColor.opacity(0.62) : Color.white.opacity(0.10),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Vocal Volume Fader (0% Pure Instrumental -> 100% Full Vocals)
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Vocal Volume")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                    Spacer()
                    Text(store.karaokeVocalLevel <= 0.005 ? "0% · Music Only" : "\(Int((store.karaokeVocalLevel * 100).rounded()))%")
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(store.palette.accentColor)
                }

                HStack(spacing: 8) {
                    Image(systemName: "mic.slash")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                    Slider(value: $store.karaokeVocalLevel, in: 0.0...1.0)
                        .controlSize(.small)
                        .tint(store.palette.accentColor)
                    Image(systemName: "mic.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }

                HStack(spacing: 6) {
                    vocalPresetChip("0% Instrumental", value: 0.0)
                    vocalPresetChip("20% Guide", value: 0.20)
                    vocalPresetChip("100% Full", value: 1.0)
                }
            }
            .opacity(store.isKaraokeModeEnabled ? 1.0 : 0.55)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            // Key / Pitch Shift (-6 to +6 Semitones via AVAudioUnitTimePitch)
            let pitchReady = store.karaokeStemPlayer.isActive
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Key / Pitch Shift")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                        Text(
                            pitchReady
                                ? "Shifts pitch without changing lyrics tempo"
                                : "Turn on Karaoke Mode to shift key"
                        )
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.46))
                    }

                    Spacer()

                    HStack(spacing: 3) {
                        Button {
                            store.adjustKaraokePitch(by: -1)
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.86))
                                .frame(width: 24, height: 24)
                                .background(Color.white.opacity(0.08))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!pitchReady || store.karaokePitchSemitones <= KaraokeMath.minSemitones)

                        Button {
                            store.resetKaraokePitch()
                        } label: {
                            Text(KaraokeMath.formatKeyShift(store.karaokePitchSemitones))
                                .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                                .foregroundStyle(store.karaokePitchSemitones == 0 ? .white.opacity(0.88) : store.palette.accentColor)
                                .frame(minWidth: 32)
                                .frame(height: 24)
                                .background(Color.white.opacity(0.06))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(!pitchReady)
                        .help("Reset Key to Original (0)")

                        Button {
                            store.adjustKaraokePitch(by: 1)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.86))
                                .frame(width: 24, height: 24)
                                .background(Color.white.opacity(0.08))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!pitchReady || store.karaokePitchSemitones >= KaraokeMath.maxSemitones)
                    }
                }
            }
            .opacity(pitchReady ? 1.0 : 0.56)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            // Studio AI Engine Footer (Install / Progress / Upgrade / Ready)
            studioAIFooter

            // Up Next Queue Pre-Processing Status Pill
            let prewarmText = store.karaokePrewarmState.shortLabel
            if !prewarmText.isEmpty {
                HStack(spacing: 6) {
                    if store.karaokePrewarmState.isPreparing {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.55)
                            .tint(store.palette.accentColor)
                    } else {
                        Image(systemName: "forward.end.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(store.palette.accentColor)
                    }
                    Text(prewarmText)
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
            }
        }
        .padding(14)
        .frame(width: 304)
        .background(Color(red: 0.055, green: 0.055, blue: 0.080))
    }

    @ViewBuilder
    private var studioAIFooter: some View {
        switch store.karaokeEngineStatus {
        case .notInstalled:
            Button {
                store.installKaraokeStudioEngine()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Install Studio AI (99% Clean MLX)")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(store.palette.accentColor.opacity(0.28))
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(store.palette.accentColor.opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(.plain)

        case .installing(let stage):
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
                    .tint(store.palette.accentColor)
                Text(stage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.84))
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .failed(let msg):
            VStack(alignment: .leading, spacing: 6) {
                Text(msg)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(red: 1.0, green: 0.52, blue: 0.56))
                    .lineLimit(2)
                Button {
                    store.installKaraokeStudioEngine()
                } label: {
                    Text("Retry Studio AI Install")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(store.palette.accentColor.opacity(0.24))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

        case .ready:
            if store.karaokeTier.isStudioAIActive {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(store.palette.accentColor)
                    Text("Studio AI Minus-One Active · Cached")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                    Spacer()
                }
            } else if store.karaokeTier.isUpgrading {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.72)
                        .tint(store.palette.accentColor)
                    Text(store.karaokeTier.statusLine)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.86))
                        .lineLimit(1)
                    Spacer()
                }
            } else {
                Button {
                    store.upgradeCurrentTrackToStudioAI()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(store.palette.accentColor)
                        Text(store.isCurrentTrackStudioAICached ? "Switch to Cached Studio AI" : "Upgrade Track to Studio AI")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.95))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(store.palette.accentColor.opacity(0.22))
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(store.palette.accentColor.opacity(0.48), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(store.track == nil)
            }
        }
    }

    private func vocalPresetChip(_ title: String, value: Double) -> some View {
        let active = abs(store.karaokeVocalLevel - value) < 0.03
        return Button {
            store.karaokeVocalLevel = value
        } label: {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(active ? .white : .white.opacity(0.66))
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(active ? store.palette.accentColor.opacity(0.26) : Color.white.opacity(0.06))
                .clipShape(Capsule())
                .overlay(
                    Capsule().strokeBorder(
                        active ? store.palette.accentColor.opacity(0.50) : Color.white.opacity(0.09),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(.plain)
    }
}

/// Liquid Glass Pre-Roll Curtain shown when "Wait for Studio AI Before Playing" is enabled
/// and the current song is still being separated on Apple Silicon MLX (holds playback at 0:00 until 100%).
struct KaraokePreRollOverlayView: View {
    @ObservedObject var store: AppStore

    var body: some View {
        let pct = store.karaokeTier.progressPercent
        ZStack {
            // Soft dark glass veil
            VisualEffectBlur(material: .hudWindow, blendingMode: .withinWindow)
                .opacity(0.82)
            Color.black.opacity(0.58)

            // Subtle ambient accent halo behind the card
            RadialGradient(
                colors: [
                    store.palette.accentColor.opacity(0.26),
                    Color.clear,
                ],
                center: .center,
                startRadius: 20,
                endRadius: 320
            )
            .allowsHitTesting(false)

            // Centered Liquid Glass Pre-Roll Card
            VStack(spacing: 18) {
                // Eyebrow badge
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(store.palette.accentColor)
                    Text("STUDIO AI KARAOKE · \(store.karaokeQualityProfile.title.uppercased())")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.white.opacity(0.78))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(store.palette.accentColor.opacity(0.16))
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(store.palette.accentColor.opacity(0.40), lineWidth: 1))

                // Album artwork with glowing ring
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(store.palette.accentColor.opacity(0.32))
                        .frame(width: 112, height: 112)
                        .blur(radius: 24)

                    Group {
                        if let art = store.artworkImage {
                            Image(nsImage: art)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fill)
                        } else {
                            ZStack {
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                                Image(systemName: "music.mic")
                                    .font(.system(size: 32, weight: .semibold))
                                    .foregroundStyle(store.palette.accentColor)
                            }
                        }
                    }
                    .frame(width: 104, height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.24), lineWidth: 1.2)
                    )
                    .shadow(color: .black.opacity(0.50), radius: 18, x: 0, y: 8)
                }

                // Track title & artist
                VStack(spacing: 4) {
                    Text(store.track?.title ?? "Preparing Track…")
                        .font(AppFont.styled(18, weight: .bold, style: store.fontStyle))
                        .foregroundStyle(.white.opacity(0.96))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let artist = store.track?.artist, !artist.isEmpty {
                        Text(artist)
                            .font(AppFont.styled(13, weight: .medium, style: store.fontStyle))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }

                // Live Progress Section
                VStack(spacing: 9) {
                    HStack(alignment: .firstTextBaseline) {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.68)
                                .tint(store.palette.accentColor)
                            Text(store.karaokeTier.statusLine)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.84))
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(pct.map { "\($0)%" } ?? "…")
                            .font(.system(size: 16, weight: .bold).monospacedDigit())
                            .foregroundStyle(store.palette.accentColor)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.12))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            store.palette.accentColor.opacity(0.85),
                                            store.palette.accentColor,
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(12, geo.size.width * CGFloat(min(100, max(4, pct ?? 6))) / 100.0))
                                .shadow(color: store.palette.accentColor.opacity(0.65), radius: 8)
                                .animation(.easeOut(duration: 0.25), value: pct ?? 6)
                        }
                    }
                    .frame(height: 6.5)

                    Text("Playback starts automatically at 0:00 once Studio AI reaches 100%.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.48))
                        .multilineTextAlignment(.center)
                }

                // Bypass / Cancel actions
                HStack(spacing: 10) {
                    Button {
                        store.bypassKaraokePreRollAndPlayNow()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "waveform")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(store.palette.accentColor)
                            Text("Play Now (Non-AI DSP)")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.94))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(store.palette.accentColor.opacity(0.22))
                        .clipShape(Capsule())
                        .overlay(Capsule().strokeBorder(store.palette.accentColor.opacity(0.50), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.cancelKaraokeFromPreRoll()
                    } label: {
                        Text("Turn Off Karaoke")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.74))
                            .lineLimit(1)
                            .padding(.horizontal, 14)
                            .frame(height: 32)
                            .background(Color.white.opacity(0.07))
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 26)
            .frame(maxWidth: 420)
            .background {
                ZStack {
                    VisualEffectBlur(material: .popover, blendingMode: .withinWindow)
                        .opacity(0.92)
                    Color(red: 0.065, green: 0.065, blue: 0.098).opacity(0.88)
                }
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.58), radius: 34, x: 0, y: 16)
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
