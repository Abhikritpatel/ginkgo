import AppKit
import MetalKit

private let shader = """
#include <metal_stdlib>
using namespace metal;
struct U { float2 cell; float2 grid; float glow; float backdrop; float star; };
struct V { float4 p [[position]]; };
vertex V vs(uint i [[vertex_id]]) { V o; o.p = float4(i == 1 ? 3.0 : -1.0, i == 2 ? 3.0 : -1.0, 0, 1); return o; }
fragment float4 fs(V in [[stage_in]], constant U &u [[buffer(0)]], texture2d<float> cells [[texture(0)]],
                   texture2d<float> glow [[texture(1)]], texture2d<float> atlas [[texture(2)]]) {
    constexpr sampler ls(filter::linear, address::clamp_to_edge);
    float2 px = floor(in.p.xy), c = floor(px / u.cell);
    float3 col = 0; float cov = 0, solid = 0;
    if (c.x < u.grid.x && c.y < u.grid.y) {
        float4 v = cells.read(uint2(c));
        uint g = uint(v.a * 255.0 + 0.5);
        if (g > 0) { cov = atlas.read(uint2(px - c * u.cell) + uint2(g * uint(u.cell.x), 0)).r; col = v.rgb * cov; solid = float(g) < u.star ? cov : 0.0; }
    }
    float3 b = glow.sample(ls, in.p.xy / u.cell / u.grid).rgb * u.glow;
    col = min(col + b * (0.42 + 0.5 * cov), 1.0);
    float a = max(u.backdrop, max(solid, max(col.r, max(col.g, col.b))));
    return float4(col, a);
}
"""

struct Uniforms { var cell: SIMD2<Float>; var grid: SIMD2<Float>; var glow: Float; var backdrop: Float; var star: Float }

final class Renderer: NSObject, MTKViewDelegate {
    let device: MTLDevice, queue: MTLCommandQueue, pipe: MTLRenderPipelineState
    let scene: Scene
    var settings: TreeSettings { didSet { scene.configure(settings); if settings.cell != oldValue.cell || settings.charSet != oldValue.charSet || settings.customChars != oldValue.customChars { atlas = nil } } }
    /// Space to keep clear at the bottom for the Dock and at the top for the menu bar, in points.
    var insets: (top: CGFloat, bottom: CGFloat) = (0, 0)
    private var atlas: MTLTexture?, atlasCell = (0, 0)
    private var cellTex = [MTLTexture](), glowTex = [MTLTexture](), slot = 0
    private let gate = DispatchSemaphore(value: 3)
    private var last = CACurrentMediaTime()
    private var stepTime = 0.0
    private(set) var frames = 0

    init?(_ s: TreeSettings) {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { return nil }
        device = d; queue = q; settings = s; scene = Scene(seed: s.seed)
        do {
            let lib = try d.makeLibrary(source: shader, options: nil)
            let p = MTLRenderPipelineDescriptor()
            p.vertexFunction = lib.makeFunction(name: "vs"); p.fragmentFunction = lib.makeFunction(name: "fs")
            p.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipe = try d.makeRenderPipelineState(descriptor: p)
        } catch { NSLog("Ginkgo: Metal setup failed: \(error)"); return nil }
        super.init()
        scene.configure(s)
    }

    private func makeAtlas(_ w: Int, _ h: Int) {
        let n = scene.glyphs.count
        guard let ctx = CGContext(data: nil, width: w * n, height: h, bitsPerComponent: 8, bytesPerRow: w * n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
        let font = NSFont.monospacedSystemFont(ofSize: CGFloat(h) * 0.98, weight: .semibold)
        for (i, g) in scene.glyphs.enumerated() where i > 0 {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(g), attributes: [.font: font, .foregroundColor: NSColor.white]))
            let lw = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            ctx.saveGState()
            ctx.clip(to: CGRect(x: i * w, y: 0, width: w, height: h))
            ctx.textPosition = CGPoint(x: CGFloat(i * w) + (CGFloat(w) - lw) / 2, y: CGFloat(h) * 0.20)
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: w * n, height: h, mipmapped: false)
        atlas = device.makeTexture(descriptor: d)
        if let p = ctx.data { atlas?.replace(region: MTLRegionMake2D(0, 0, w * n, h), mipmapLevel: 0, withBytes: p, bytesPerRow: w * n) }
        atlasCell = (w, h)
    }

    func encode(_ cb: MTLCommandBuffer, _ pass: MTLRenderPassDescriptor, _ size: CGSize, _ scale: CGFloat, _ dt: Float) {
        let s = settings
        let chPx = max(8, Int((CGFloat(s.cell) * scale).rounded())), cwPx = max(6, Int((CGFloat(chPx) * 0.79).rounded()))
        if atlas == nil || atlasCell != (cwPx, chPx) { makeAtlas(cwPx, chPx) }
        let cols = Int((size.width / CGFloat(cwPx)).rounded(.up)), rows = Int((size.height / CGFloat(chPx)).rounded(.up))
        guard cols > 0, rows > 0 else { return }
        if cols != scene.cols || rows != scene.rows || cellTex.isEmpty {
            scene.resize(cols, rows)
            func tex(_ f: MTLPixelFormat) -> [MTLTexture] {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: cols, height: rows, mipmapped: false)
                return (0..<3).compactMap { _ in device.makeTexture(descriptor: d) }
            }
            cellTex = tex(.rgba8Unorm); glowTex = tex(.rgba16Float)
        }
        let usable = size.height - (insets.top + insets.bottom) * scale
        let unit = Float(usable) / 2.11 * Float(s.size)               // pixels per tree unit
        let groundPx = Float(size.height - insets.bottom * scale) - 0.23 * unit
        let trunkPx = Float(size.width) * (0.5 + Float(s.positionX) * 0.5)
        let t0 = CACurrentMediaTime()
        scene.step(dt, s, cw: Float(cwPx) / unit, ch: Float(chPx) / unit, ox: -trunkPx / unit, oy: groundPx / unit)

        stepTime += CACurrentMediaTime() - t0
        slot = (slot + 1) % 3
        let r = MTLRegionMake2D(0, 0, cols, rows)
        cellTex[slot].replace(region: r, mipmapLevel: 0, withBytes: scene.cells, bytesPerRow: cols * 4)
        glowTex[slot].replace(region: r, mipmapLevel: 0, withBytes: scene.glow, bytesPerRow: cols * 8)
        var u = Uniforms(cell: [Float(cwPx), Float(chPx)], grid: [Float(cols), Float(rows)], glow: Float(s.glow), backdrop: Float(s.backdrop), star: Float(scene.starBase))
        guard let e = cb.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.setRenderPipelineState(pipe)
        e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        e.setFragmentTexture(cellTex[slot], index: 0); e.setFragmentTexture(glowTex[slot], index: 1); e.setFragmentTexture(atlas, index: 2)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        gate.wait()
        guard let pass = view.currentRenderPassDescriptor, let dr = view.currentDrawable, let cb = queue.makeCommandBuffer() else { gate.signal(); return }
        let now = CACurrentMediaTime(), dt = Float(min(now - last, 0.1)); last = now
        encode(cb, pass, view.drawableSize, view.window?.backingScaleFactor ?? 2, dt)
        cb.addCompletedHandler { [gate] _ in gate.signal() }
        cb.present(dr); cb.commit(); frames += 1
    }

    /// Renders one frame off screen, after letting the scene run for `seconds`.
    func snapshot(_ w: Int, _ h: Int, scale: CGFloat, seconds: Float) -> CGImage? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = t; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
        let n = max(1, Int(seconds * 30)), t0 = CACurrentMediaTime()
        for _ in 0..<n {
            guard let cb = queue.makeCommandBuffer() else { return nil }
            encode(cb, pass, CGSize(width: w, height: h), scale, 1 / 30); cb.commit(); cb.waitUntilCompleted()
        }
        print(String(format: "%d frames, %.2f ms each (scene %.2f ms), grid %dx%d", n, (CACurrentMediaTime() - t0) * 1000 / Double(n), stepTime * 1000 / Double(n), scene.cols, scene.rows))
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        t.getBytes(&buf, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return buf.withUnsafeMutableBytes { p in
            CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)?.makeImage()
        }
    }
}
