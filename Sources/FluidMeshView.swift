import AppKit
import Metal
import MetalKit
import SwiftUI
import simd

/// Coordinates pausing background Metal Fluid Mesh shader frames while heavy external GPU compute
/// (e.g. Apple Silicon MLX Studio AI Karaoke stem separation) is running so macOS WindowServer stays 60fps smooth.
enum FluidMeshMetalThrottle {
    static let didChangeNotification = Notification.Name("YTMGFluidMeshMetalThrottleChanged")
    private static let lock = NSLock()
    private static var active: Bool = false

    static var isActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return active
    }

    static func setActive(_ newValue: Bool) {
        lock.lock()
        let changed = (active != newValue)
        active = newValue
        lock.unlock()
        if changed {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: didChangeNotification, object: nil)
            }
        }
    }
}

/// Native Apple Silicon Metal fragment shader rendering an organic Apple Music-style
/// liquid album-art mesh with ultra-fine anti-banding film grain, smooth color crossfades,
/// automatic pause/occlusion throttling, and macOS Reduce Motion compliance.
struct FluidMeshView: View {
    let palette: AlbumPalette
    let themePreset: ThemePreset
    let meshIntensity: FluidMeshIntensity
    let surfaceMultiplier: Float
    let isPlaying: Bool
    let preferredFPS: Int

    init(
        palette: AlbumPalette,
        themePreset: ThemePreset,
        meshIntensity: FluidMeshIntensity,
        surfaceMultiplier: Float = 1.0,
        isPlaying: Bool,
        preferredFPS: Int = 30
    ) {
        self.palette = palette
        self.themePreset = themePreset
        self.meshIntensity = meshIntensity
        self.surfaceMultiplier = surfaceMultiplier
        self.isPlaying = isPlaying
        self.preferredFPS = preferredFPS
    }

    private var effectiveIntensity: Float {
        meshIntensity.multiplier * surfaceMultiplier
    }

    var body: some View {
        let base = themePreset.stageBaseRGB
        let baseColor = Color(red: Double(base.x), green: Double(base.y), blue: Double(base.z))

        if effectiveIntensity <= 0.001 {
            baseColor
        } else if FluidMeshMetalShared.shared.isAvailable {
            FluidMeshMetalRepresentable(
                palette: palette,
                baseRGB: base,
                effectiveIntensity: effectiveIntensity,
                isPlaying: isPlaying,
                preferredFPS: preferredFPS
            )
        } else {
            fallbackSwiftUIMesh(baseColor: baseColor)
        }
    }

    private func fallbackSwiftUIMesh(baseColor: Color) -> some View {
        let colors = palette.meshColors
        let c0 = (colors.count > 0 ? colors[0].color : palette.accentColor)
        let c1 = (colors.count > 1 ? colors[1].color : palette.bgTopColor)
        let c2 = (colors.count > 2 ? colors[2].color : palette.accentColor)
        let alpha = Double(min(1.0, effectiveIntensity))

        return ZStack {
            baseColor
            LinearGradient(
                colors: [
                    c0.opacity(0.42 * alpha),
                    c1.opacity(0.32 * alpha),
                    baseColor,
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [c2.opacity(0.34 * alpha), .clear],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 560
            )
        }
        .animation(.easeInOut(duration: 0.85), value: palette)
    }
}

// MARK: - Shared Metal Pipeline (compiled once at runtime for all surfaces)

private final class FluidMeshMetalShared {
    static let shared = FluidMeshMetalShared()

    let device: MTLDevice?
    let commandQueue: MTLCommandQueue?
    let pipelineState: MTLRenderPipelineState?

    var isAvailable: Bool {
        device != nil && commandQueue != nil && pipelineState != nil
    }

    private init() {
        guard let dev = MTLCreateSystemDefaultDevice(),
              let queue = dev.makeCommandQueue()
        else {
            self.device = nil
            self.commandQueue = nil
            self.pipelineState = nil
            return
        }

        self.device = dev
        self.commandQueue = queue

        do {
            let library = try dev.makeLibrary(source: Self.mslSource, options: nil)
            guard let vertexFn = library.makeFunction(name: "fluidMeshVertex"),
                  let fragmentFn = library.makeFunction(name: "fluidMeshFragment")
            else {
                self.pipelineState = nil
                return
            }
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = vertexFn
            desc.fragmentFunction = fragmentFn
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm
            self.pipelineState = try dev.makeRenderPipelineState(descriptor: desc)
        } catch {
            self.pipelineState = nil
        }
    }

    private static let mslSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct VertexOut {
        float4 position [[position]];
        float2 uv;
    };

    struct FluidUniforms {
        float time;
        float intensity;
        float grainStrength;
        float padding0;
        float2 resolution;
        float2 padding1;
        float4 color0;
        float4 color1;
        float4 color2;
        float4 color3;
        float4 baseColor;
    };

    vertex VertexOut fluidMeshVertex(uint vid [[vertex_id]]) {
        // Oversized single full-screen triangle (zero vertex buffers)
        float2 positions[3] = {
            float2(-1.0, -1.0),
            float2( 3.0, -1.0),
            float2(-1.0,  3.0)
        };
        VertexOut out;
        out.position = float4(positions[vid], 0.0, 1.0);
        out.uv = positions[vid] * 0.5 + 0.5;
        return out;
    }

    static inline float hash21(float2 p) {
        p = fract(p * float2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    static inline float valueNoise(float2 p) {
        float2 i = floor(p);
        float2 f = fract(p);
        float2 u = f * f * (3.0 - 2.0 * f);
        float a = hash21(i);
        float b = hash21(i + float2(1.0, 0.0));
        float c = hash21(i + float2(0.0, 1.0));
        float d = hash21(i + float2(1.0, 1.0));
        return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
    }

    static inline float fbm2(float2 p) {
        float v = 0.0;
        float a = 0.55;
        float2x2 rot = float2x2(0.80, -0.60, 0.60, 0.80);
        for (int i = 0; i < 3; i++) {
            v += a * valueNoise(p);
            p = rot * p * 1.92 + float2(1.7, 3.1);
            a *= 0.50;
        }
        return v;
    }

    fragment float4 fluidMeshFragment(VertexOut in [[stage_in]], constant FluidUniforms& u [[buffer(0)]]) {
        float2 uv = in.uv;
        float aspect = max(u.resolution.x, 1.0) / max(u.resolution.y, 1.0);
        float2 p = (uv - 0.5) * float2(aspect, 1.0);

        float t = u.time;

        // Smooth viscous domain warping for Apple Music Sing-like liquid currents
        float2 q = float2(
            fbm2(p * 1.35 + float2(t * 0.085, -t * 0.062)),
            fbm2(p * 1.35 + float2(-t * 0.071 + 4.2, t * 0.094 + 1.8))
        );
        float2 warped = p + (q - 0.5) * 0.68;

        // Four slowly orbiting harmonic color centers (non-repeating irrational ratios)
        float2 c0Pos = float2(sin(t * 0.23) * 0.44 * aspect * 0.62, cos(t * 0.19) * 0.36);
        float2 c1Pos = float2(cos(t * 0.17 + 1.4) * 0.48 * aspect * 0.62, sin(t * 0.21 + 0.9) * 0.40);
        float2 c2Pos = float2(sin(t * 0.15 + 3.1) * 0.46 * aspect * 0.62, cos(t * 0.25 + 2.3) * 0.38);
        float2 c3Pos = float2(cos(t * 0.13 + 4.7) * 0.40 * aspect * 0.62, sin(t * 0.16 + 4.1) * 0.34);

        float w0 = exp(-dot(warped - c0Pos, warped - c0Pos) * 1.65);
        float w1 = exp(-dot(warped - c1Pos, warped - c1Pos) * 1.55);
        float w2 = exp(-dot(warped - c2Pos, warped - c2Pos) * 1.75);
        float w3 = exp(-dot(warped - c3Pos, warped - c3Pos) * 1.25);

        float wSum = w0 + w1 + w2 + w3 + 0.42;
        float3 swirl = (
            u.color0.rgb * (w0 * 1.05) +
            u.color1.rgb * (w1 * 0.96) +
            u.color2.rgb * (w2 * 0.90) +
            u.color3.rgb * (w3 * 1.15)
        ) / wSum;

        // Subtle luminous liquid caustics ribbon
        float ribbon = smoothstep(0.32, 0.84, fbm2(warped * 2.1 + q * 1.25 + float2(t * 0.05, -t * 0.04)));
        float3 highlight = mix(u.color0.rgb, u.color2.rgb, 0.5) * ribbon * 0.24;

        // Soft edge vignette so centered & split white lyrics always maintain crisp readability
        float distCenter = length((uv - 0.5) * float2(1.15, 1.25));
        float vignette = smoothstep(1.18, 0.22, distCenter);

        float3 composed = mix(u.baseColor.rgb, swirl + highlight, clamp(u.intensity * 0.78, 0.0, 0.94));
        composed = mix(u.baseColor.rgb, composed, mix(0.62, 1.0, vignette));

        // Gentle dark readability ceiling for white karaoke typography
        float lum = dot(composed, float3(0.299, 0.587, 0.114));
        if (lum > 0.44) {
            composed *= 0.44 / lum;
        }

        // Ultra-fine anti-banding film grain (eliminates 8-bit gradient steps on macOS displays)
        float grain = (hash21(in.position.xy + fract(t * 0.17)) - 0.5) * u.grainStrength;
        composed = clamp(composed + grain, 0.0, 1.0);

        return float4(composed, 1.0);
    }
    """
}

// MARK: - SwiftUI Representable & MTKView Renderer

private struct FluidMeshUniforms {
    var time: Float
    var intensity: Float
    var grainStrength: Float
    var padding0: Float
    var resolution: SIMD2<Float>
    var padding1: SIMD2<Float>
    var color0: SIMD4<Float>
    var color1: SIMD4<Float>
    var color2: SIMD4<Float>
    var color3: SIMD4<Float>
    var baseColor: SIMD4<Float>
}

private struct FluidMeshMetalRepresentable: NSViewRepresentable {
    let palette: AlbumPalette
    let baseRGB: SIMD3<Float>
    let effectiveIntensity: Float
    let isPlaying: Bool
    let preferredFPS: Int

    func makeCoordinator() -> Renderer {
        Renderer()
    }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: FluidMeshMetalShared.shared.device)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.clearColor = MTLClearColor(red: 0.015, green: 0.015, blue: 0.022, alpha: 1.0)
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        view.preferredFramesPerSecond = preferredFPS
        view.delegate = context.coordinator
        view.wantsLayer = true
        view.layer?.isOpaque = true
        context.coordinator.attach(view: view)
        context.coordinator.updateTargets(
            palette: palette,
            baseRGB: baseRGB,
            intensity: effectiveIntensity,
            isPlaying: isPlaying,
            preferredFPS: preferredFPS,
            immediate: true
        )
        return view
    }

    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.updateTargets(
            palette: palette,
            baseRGB: baseRGB,
            intensity: effectiveIntensity,
            isPlaying: isPlaying,
            preferredFPS: preferredFPS,
            immediate: false
        )
    }

    final class Renderer: NSObject, MTKViewDelegate {
        private weak var mtkView: MTKView?
        private var lastTimestamp: CFTimeInterval = CACurrentMediaTime()
        private var shaderTime: Float = Float.random(in: 0...40)

        private var currentColors: [SIMD3<Float>] = [
            SIMD3<Float>(0.95, 0.25, 0.42),
            SIMD3<Float>(0.55, 0.28, 0.92),
            SIMD3<Float>(0.98, 0.52, 0.36),
            SIMD3<Float>(0.13, 0.06, 0.14),
        ]
        private var targetColors: [SIMD3<Float>] = [
            SIMD3<Float>(0.95, 0.25, 0.42),
            SIMD3<Float>(0.55, 0.28, 0.92),
            SIMD3<Float>(0.98, 0.52, 0.36),
            SIMD3<Float>(0.13, 0.06, 0.14),
        ]
        private var currentBase = SIMD3<Float>(0.020, 0.020, 0.028)
        private var targetBase = SIMD3<Float>(0.020, 0.020, 0.028)
        private var currentIntensity: Float = 0.8
        private var targetIntensity: Float = 0.8
        private var isPlaying: Bool = false
        private var preferredFPS: Int = 30
        private var reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        private var reduceMotionObserver: NSObjectProtocol?
        private var throttleObserver: NSObjectProtocol?

        override init() {
            super.init()
            reduceMotionObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self else { return }
                self.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                self.refreshFrameCadence()
            }
            throttleObserver = NotificationCenter.default.addObserver(
                forName: FluidMeshMetalThrottle.didChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.refreshFrameCadence()
            }
        }

        deinit {
            if let obs = reduceMotionObserver {
                NSWorkspace.shared.notificationCenter.removeObserver(obs)
            }
            if let obs = throttleObserver {
                NotificationCenter.default.removeObserver(obs)
            }
        }

        func attach(view: MTKView) {
            self.mtkView = view
            refreshFrameCadence()
        }

        func updateTargets(
            palette: AlbumPalette,
            baseRGB: SIMD3<Float>,
            intensity: Float,
            isPlaying: Bool,
            preferredFPS: Int,
            immediate: Bool
        ) {
            let swatches = palette.meshColors
            let c0 = swatches.count > 0 ? swatches[0].simdFloat3 : SIMD3<Float>(Float(palette.accentR / 255.0), Float(palette.accentG / 255.0), Float(palette.accentB / 255.0))
            let c1 = swatches.count > 1 ? swatches[1].simdFloat3 : c0
            let c2 = swatches.count > 2 ? swatches[2].simdFloat3 : c0
            let c3 = swatches.count > 3 ? swatches[3].simdFloat3 : baseRGB

            targetColors = [c0, c1, c2, c3]
            targetBase = baseRGB
            targetIntensity = max(0, min(1.35, intensity))
            self.isPlaying = isPlaying
            self.preferredFPS = preferredFPS

            if immediate {
                currentColors = targetColors
                currentBase = targetBase
                currentIntensity = targetIntensity
            }

            refreshFrameCadence()
            if reduceMotion, let view = mtkView {
                currentColors = targetColors
                currentBase = targetBase
                currentIntensity = targetIntensity
                view.draw()
            }
        }

        private func hasUnsettledTransition() -> Bool {
            if abs(currentIntensity - targetIntensity) > 0.004 { return true }
            if simd_distance(currentBase, targetBase) > 0.004 { return true }
            for i in 0..<4 {
                if simd_distance(currentColors[i], targetColors[i]) > 0.004 { return true }
            }
            return false
        }

        private func refreshFrameCadence() {
            guard let view = mtkView else { return }
            if reduceMotion || FluidMeshMetalThrottle.isActive {
                view.isPaused = true
                view.enableSetNeedsDisplay = true
                return
            }
            view.enableSetNeedsDisplay = false
            view.isPaused = false
            if isPlaying || hasUnsettledTransition() {
                view.preferredFramesPerSecond = preferredFPS
            } else {
                // Ultra-gentle low-power drift while paused
                view.preferredFramesPerSecond = min(14, preferredFPS)
            }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            if reduceMotion {
                view.draw()
            }
        }

        func draw(in view: MTKView) {
            // Skip GPU work entirely when window is hidden or occluded
            if let win = view.window {
                if !win.isVisible || !win.occlusionState.contains(.visible) {
                    return
                }
            } else {
                return
            }

            let now = CACurrentMediaTime()
            let dt = Float(min(0.1, max(0.0, now - lastTimestamp)))
            lastTimestamp = now

            // Smooth ~0.9s exponential color crossfade on track or preset change
            let lerpAlpha = min(1.0, 1.0 - exp(-dt * 3.4))
            for i in 0..<4 {
                currentColors[i] = simd_mix(currentColors[i], targetColors[i], SIMD3<Float>(repeating: lerpAlpha))
            }
            currentBase = simd_mix(currentBase, targetBase, SIMD3<Float>(repeating: lerpAlpha))
            currentIntensity += (targetIntensity - currentIntensity) * lerpAlpha

            if !reduceMotion {
                let speed: Float = isPlaying ? 1.0 : 0.14
                shaderTime += dt * speed
            }

            if !isPlaying && !reduceMotion && !hasUnsettledTransition() {
                let idleFPS = min(14, preferredFPS)
                if view.preferredFramesPerSecond != idleFPS {
                    view.preferredFramesPerSecond = idleFPS
                }
            }

            guard let pipeline = FluidMeshMetalShared.shared.pipelineState,
                  let queue = FluidMeshMetalShared.shared.commandQueue,
                  let passDescriptor = view.currentRenderPassDescriptor,
                  let drawable = view.currentDrawable,
                  let commandBuffer = queue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor)
            else { return }

            var uniforms = FluidMeshUniforms(
                time: shaderTime,
                intensity: currentIntensity,
                grainStrength: 0.022,
                padding0: 0,
                resolution: SIMD2<Float>(Float(view.drawableSize.width), Float(view.drawableSize.height)),
                padding1: .zero,
                color0: SIMD4<Float>(currentColors[0], 1.0),
                color1: SIMD4<Float>(currentColors[1], 1.0),
                color2: SIMD4<Float>(currentColors[2], 1.0),
                color3: SIMD4<Float>(currentColors[3], 1.0),
                baseColor: SIMD4<Float>(currentBase, 1.0)
            )

            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FluidMeshUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()

            commandBuffer.present(drawable)
            commandBuffer.commit()
        }
    }
}
