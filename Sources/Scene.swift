import Foundation

// Tree space: x = 0 at the trunk, y = 0 at the ground, y up. The canopy is about 1.9 wide and 1.56 tall.

@inline(__always) func hash(_ a: Int32, _ b: Int32, _ c: UInt32) -> Float {
    var h = UInt32(bitPattern: a) &* 374761393 &+ UInt32(bitPattern: b) &* 668265263 &+ c &* 2246822519
    h = (h ^ (h >> 13)) &* 1274126177
    h = (h ^ (h >> 16)) &* 2654435769
    h ^= h >> 15
    return Float(h & 0xFFFFFF) / 16777216
}
@inline(__always) func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t)
}
func noise(_ x: Float, _ y: Float, _ s: UInt32) -> Float {
    let fx = floorf(x), fy = floorf(y), ix = Int32(fx), iy = Int32(fy)
    let u = smooth(0, 1, x - fx), v = smooth(0, 1, y - fy)
    let a = hash(ix, iy, s), b = hash(ix + 1, iy, s), c = hash(ix, iy + 1, s), d = hash(ix + 1, iy + 1, s)
    return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v
}
func fbm(_ x: Float, _ y: Float, _ s: UInt32) -> Float {
    noise(x, y, s) * 0.55 + noise(x * 2.1, y * 2.1, s &+ 11) * 0.3 + noise(x * 4.3, y * 4.3, s &+ 23) * 0.15
}
func curve(_ p: [(Float, Float)], _ x: Float) -> Float {
    if x <= p[0].0 { return p[0].1 }
    for i in 1..<p.count where x <= p[i].0 {
        let a = p[i - 1], b = p[i]; return a.1 + (b.1 - a.1) * (x - a.0) / (b.0 - a.0)
    }
    return p[p.count - 1].1
}

/// The still tree, baked once per seed. Every frame samples it through the wind.
final class TreeField {
    static let x0: Float = -1.2, y0: Float = -0.2, step: Float = 0.006
    static let w = 400, h = 340
    var leaf = [Float](repeating: 0, count: w * h)   // foliage density
    var light = [Float](repeating: 0, count: w * h)  // foliage shading
    var wood = [Float](repeating: 0, count: w * h)   // trunk and branch strength
    var slant = [Float](repeating: 0, count: w * h)  // branch direction, dx/dy

    static let top: [(Float, Float)] = [(-0.95, 0.80), (-0.92, 0.88), (-0.84, 0.98), (-0.64, 1.16), (-0.51, 1.25), (-0.26, 1.46), (-0.13, 1.49), (-0.04, 1.50), (0.07, 1.57), (0.18, 1.51), (0.28, 1.43), (0.37, 1.44), (0.51, 1.31), (0.65, 1.24), (0.78, 1.13), (0.85, 0.98), (0.92, 0.84)]
    static let bottom: [(Float, Float)] = [(-0.95, 0.60), (-0.7, 0.60), (-0.49, 0.58), (-0.3, 0.55), (-0.16, 0.52), (-0.08, 0.72), (0.14, 0.64), (0.24, 0.58), (0.3, 0.52), (0.49, 0.57), (0.79, 0.53), (0.92, 0.57)]

    init(seed: UInt32) {
        let W = TreeField.w, H = TreeField.h
        var rng = seed &* 7919
        func rnd() -> Float { rng = rng &+ 1; return hash(Int32(truncatingIfNeeded: rng), 77, seed) }

        // Trunk and branches.
        func limb(_ ax: Float, _ ay: Float, _ bx: Float, _ by: Float, _ ra: Float, _ rb: Float, _ strength: Float) {
            let dx = bx - ax, dy = by - ay, L2 = max(dx * dx + dy * dy, 1e-6), R = max(ra, rb) + 0.01
            let i0 = max(0, Int((min(ax, bx) - R - TreeField.x0) / TreeField.step)), i1 = min(W - 1, Int((max(ax, bx) + R - TreeField.x0) / TreeField.step))
            let j0 = max(0, Int((min(ay, by) - R - TreeField.y0) / TreeField.step)), j1 = min(H - 1, Int((max(ay, by) + R - TreeField.y0) / TreeField.step))
            guard i0 <= i1, j0 <= j1 else { return }
            for j in j0...j1 { for i in i0...i1 {
                let x = TreeField.x0 + Float(i) * TreeField.step, y = TreeField.y0 + Float(j) * TreeField.step
                let t = min(max(((x - ax) * dx + (y - ay) * dy) / L2, 0), 1)
                let d = hypotf(x - ax - dx * t, y - ay - dy * t), r = ra + (rb - ra) * t
                let roof = curve(TreeField.top, x) - 0.05
                if d < r && y < roof && abs(x) < 0.88 {
                    let side = (x - ax - dx * t) / r
                    let v = strength * (0.75 - 0.35 * side)
                    let k = j * W + i
                    if v > wood[k] { wood[k] = v; slant[k] = dx / (abs(dy) + 0.001) * (dy < 0 ? -1 : 1) }
                }
            } }
        }
        func branch(_ x: Float, _ y: Float, _ a: Float, _ len: Float, _ r: Float, _ depth: Int) {
            var x = x, y = y, a = a
            for s in 0..<3 {
                let nx = x + sinf(a) * len / 3, ny = y + cosf(a) * len / 3
                limb(x, y, nx, ny, r * (1 - Float(s) * 0.14), r * (1 - Float(s + 1) * 0.14), 0.75 - Float(3 - depth) * 0.08)
                x = nx; y = ny; a += (rnd() - 0.5) * 0.25 + (a > 0 ? 0.04 : -0.04)
            }
            guard depth > 0 else { return }
            let spread = 0.28 + rnd() * 0.2
            branch(x, y, a - spread, len * 0.74, r * 0.56, depth - 1)
            branch(x, y, a + spread, len * 0.74, r * 0.56, depth - 1)
        }
        limb(0.09, -0.14, 0.08, 0.02, 0.105, 0.08, 0.95)
        limb(0.08, 0.02, 0.07, 0.34, 0.08, 0.072, 1.0)
        limb(0.07, 0.34, 0.08, 0.62, 0.08, 0.10, 1.0)
        branch(0.03, 0.42, -0.62, 0.42, 0.055, 3)
        branch(0.06, 0.56, -0.16, 0.40, 0.05, 3)
        branch(0.10, 0.56, 0.22, 0.42, 0.05, 3)
        branch(0.12, 0.40, 0.66, 0.46, 0.06, 3)

        // Foliage: soft puffs, shaded from above, streaked outward from the fork.
        struct Puff { var x: Float, y: Float, rx: Float, ry: Float, tilt: Float, tone: Float }
        var puffs = [Puff]()
        while puffs.count < 85 {
            let x = -0.92 + rnd() * 1.82, lo = curve(TreeField.bottom, x), hi = curve(TreeField.top, x)
            let y = lo + 0.04 + rnd() * max(hi - lo - 0.10, 0.02)
            puffs.append(Puff(x: x, y: y, rx: 0.07 + rnd() * 0.07, ry: 0.09 + rnd() * 0.09, tilt: (x - 0.08) * 0.75, tone: rnd()))
        }
        puffs.sort { $0.y > $1.y } // lower puffs sit in front
        for j in 0..<H { for i in 0..<W {
            let x = TreeField.x0 + Float(i) * TreeField.step, y = TreeField.y0 + Float(j) * TreeField.step
            guard abs(x) < 1.02, y > 0.2 else { continue }
            let k = j * W + i
            let ragged = (noise(x * 26, 3, seed) - 0.5) * 0.07 + (noise(x * 9, 8, seed) - 0.5) * 0.06
            let hi = curve(TreeField.top, x) + ragged * 0.7
            let strandSeed = noise(x * 34, 40, seed)
            let edge = smooth(0.55, 0.98, abs(x))
            let strand = max(0, strandSeed - 0.38) * (0.24 + 0.50 * edge)
            let lo = curve(TreeField.bottom, x) + ragged
            var d = smooth(-0.008, 0.02, hi - y) * smooth(-0.015, 0.03, y - lo)
            if y < lo + 0.02 && y > lo - strand { d = max(d, 0.75 * smooth(0, 0.12, y - lo + strand)) }
            d *= smooth(0.985, 0.93, abs(x - 0.0))
            guard d > 0 else { continue }

            var shade: Float = 0.36
            for p in puffs {
                let dy = y - p.y, dx = x - p.x - dy * p.tilt * 0.7
                let q = (dx * dx) / (p.rx * p.rx) + (dy * dy) / (p.ry * p.ry)
                if q < 1 {
                    let up = dy / p.ry * 0.55 - dx / p.rx * 0.18
                    let v = 0.56 + (p.tone - 0.5) * 0.50 + up * 0.50
                    shade += (v - shade) * smooth(1, 0.45, q)
                }
            }
            let px = x - 0.08, py = y - 0.45
            let ang = atan2f(px, py), rad = hypotf(px, py)
            let streak = fbm(ang * 5.0 + 20, rad * 3.4, seed &+ 5)
            shade += (streak - 0.5) * 1.05
            shade += smooth(0.16, 0.0, hi - y) * 0.16
            shade += (fbm(x * 14, y * 14, seed &+ 9) - 0.5) * 0.3
            // Hollows where the branches show through.
            let hole = fbm(ang * 9.5 + 50, rad * 7.0, seed &+ 31)
            let inner = smooth(0.06, 0.2, hi - y) * smooth(0.92, 0.55, abs(x))
            let cut = smooth(0.63, 0.70, hole) * inner
            let fork = smooth(0.17, 0.05, abs(x - 0.09)) * smooth(0.86, 0.66, y) * 0.75
            leaf[k] = d * (1 - max(cut, fork))
            light[k] = min(max(shade - smooth(0.50, 0.63, hole) * inner * 0.38, 0), 1.1)
        } }
    }
}

struct Leaf { var x: Float, y: Float, speed: Float, phase: Float, tone: Float, seed: Int32 }

/// Turns settings and time into a grid of coloured characters plus a glow map.
final class Scene {
    private(set) var cols = 0, rows = 0
    var cells = [UInt8]()      // r, g, b, glyph index
    var glow = [Float16]()     // r, g, b, a
    private var emit = [SIMD4<Float>](), tmp = [SIMD4<Float>]()
    private var h1s = [Float]()
    private var field: TreeField, fieldSeed: UInt32
    private var leaves = [Leaf]()
    private var pile = [Float](repeating: 0, count: 256)
    private var spawn: Float = 0, time: Float = 100, counter: Int32 = 0, windClock: Float = 0
    private(set) var glyphs: [Character] = []
    private var leafCount = 1
    private var ramp = [RGB]()

    static let wood = Array("||//\\\\--rxvYr")
    static let ground = Array("-~:/-_.-")
    static let star = Array(".+*")
    private var woodBase = 0, groundBase = 0
    private(set) var starBase = 0 // stars only add light, so they never darken a wallpaper

    init(seed: UInt32) { field = TreeField(seed: seed); fieldSeed = seed }

    func configure(_ s: TreeSettings) {
        if s.seed != fieldSeed { field = TreeField(seed: s.seed); fieldSeed = s.seed }
        let l = s.charSet.glyphs(custom: s.customChars)
        leafCount = l.count
        woodBase = 1 + l.count; groundBase = woodBase + Scene.wood.count; starBase = groundBase + Scene.ground.count
        glyphs = [" "] + l + Scene.wood + Scene.ground + Scene.star
        ramp = s.palette.ramp(custom: s.customColor)
    }

    func resize(_ c: Int, _ r: Int) {
        guard c != cols || r != rows else { return }
        cols = c; rows = r
        cells = .init(repeating: 0, count: c * r * 4); glow = .init(repeating: 0, count: c * r * 4)
        emit = .init(repeating: .zero, count: c * r); tmp = emit
        h1s = (0..<(c * r)).map { hash(Int32($0 % c), Int32($0 / c), 1) }
    }

    private func shade(_ v: Float) -> RGB {
        let t = min(max(v, 0), 1) * 4, i = min(Int(t), 3)
        return RGB.mix(ramp[i], ramp[i + 1], t - Float(i))
    }

    @inline(__always) private func put(_ i: Int, _ j: Int, _ c: RGB, _ g: Int, _ e: Float) {
        let k = j * cols + i
        cells[k * 4] = UInt8(min(max(c.r, 0), 1) * 255); cells[k * 4 + 1] = UInt8(min(max(c.g, 0), 1) * 255)
        cells[k * 4 + 2] = UInt8(min(max(c.b, 0), 1) * 255); cells[k * 4 + 3] = UInt8(g)
        emit[k] = SIMD4(c.r, c.g, c.b, 0) * e
    }

    /// - cw, ch: cell size in tree units; ox: tree-space x of column 0; oy: tree-space y of row 0 (top).
    func step(_ dt: Float, _ s: TreeSettings, cw: Float, ch: Float, ox: Float, oy: Float) {
        time += dt
        let wind = Float(s.wind); windClock += dt * (0.6 + 0.4 * wind)
        let bright = Float(s.brightness), full = Float(s.fullness)
        cells.withUnsafeMutableBytes { _ = memset($0.baseAddress!, 0, $0.count) }
        emit.withUnsafeMutableBytes { _ = memset($0.baseAddress!, 0, $0.count) }
        let groundTop: (Float) -> Float = { x in
            0.035 * expf(-(x / 0.75) * (x / 0.75)) - 0.055 + (noise(x * 7, 2, 99) - 0.5) * 0.05
        }

        // Falling leaves.
        spawn += dt * 26 * Float(s.leafFall)
        while spawn >= 1 {
            spawn -= 1; counter &+= 1
            let x = -0.93 + 1.84 * hash(counter, 1, 5)
            let y = curve(TreeField.bottom, x) + hash(counter, 2, 5) * 0.25 - 0.04
            leaves.append(Leaf(x: x, y: y, speed: 0.10 + 0.11 * hash(counter, 3, 5), phase: hash(counter, 4, 5) * 6.28, tone: 0.42 + 0.5 * hash(counter, 5, 5), seed: counter))
        }
        let blow = wind * 0.035 * (noise(windClock * 0.3, 9, 3) - 0.3)
        for i in leaves.indices {
            leaves[i].y -= leaves[i].speed * dt
            leaves[i].x += (sinf(time * 1.6 + leaves[i].phase) * 0.06 * (0.4 + 0.6 * wind) + blow) * dt
        }
        leaves.removeAll { l in
            guard l.y < groundTop(l.x) - 0.02 - 0.05 * hash(l.seed, 8, 5) else { return false }
            let b = Int((l.x + 1.6) / 3.2 * 256); if b >= 0 && b < 256 { pile[b] = min(pile[b] + 0.10, 1) }
            return true
        }
        let decay = expf(-dt / 25); for i in pile.indices { pile[i] *= decay }

        // Wind is a sum of waves, split into per-column and per-row parts so no cell needs its own sine.
        let wt = windClock, gust = wind * (0.55 + 0.75 * noise(wt * 0.22, 4, 3))
        let wcol: [(a: Float, s2: Float, c2: Float, s3: Float, c3: Float, reach: Float)] = (0..<cols).map { i in
            let x = ox + (Float(i) + 0.5) * cw
            return (0.026 * sinf(wt * 0.8 + x * 1.2), sinf(wt * 1.7 + x * 4), cosf(wt * 1.7 + x * 4), sinf(wt * 3.1 + x * 11), cosf(wt * 3.1 + x * 11), abs(x) * 0.35)
        }
        let tw = Float(s.stars), shimmer = Float(s.shimmer)
        for j in 0..<rows {
            let y = oy - (Float(j) + 0.5) * ch
            let s2 = 0.014 * sinf(y * 3), c2 = 0.014 * cosf(y * 3), s3 = 0.007 * sinf(y * 6), c3 = 0.007 * cosf(y * 6)
            let lift = smooth(0.35, 1.5, y)
            for i in 0..<cols {
                let x = ox + (Float(i) + 0.5) * cw
                let I = Int32(i), J = Int32(j)
                let h1 = h1s[j * cols + i]
                // Canopy and wood.
                if abs(x) < 1.12 && y > -0.17 && y < 1.75 {
                    let q = wcol[i], sw = gust * (lift + q.reach) * (q.a + q.s2 * c2 + q.c2 * s2 + q.s3 * c3 + q.c3 * s3)
                    let fi = Int((x - sw - TreeField.x0) / TreeField.step), fj = Int((y + abs(sw) * 0.25 - TreeField.y0) / TreeField.step)
                    if fi >= 0 && fi < TreeField.w && fj >= 0 && fj < TreeField.h {
                        let k = fj * TreeField.w + fi
                        let d = field.leaf[k] * min(full, 1) + (full > 1 && field.light[k] > 0 ? (full - 1) : 0)
                        if d > 0.02 && d > h1 * 0.93 {
                            let roll = floorf(time * 0.45 * shimmer + hash(I, J, 2) * 17)
                            let g = hash(I, J, 300 &+ UInt32(roll))
                            var v = field.light[k] + (hash(I, J, 4) - 0.5) * 0.22
                            v += (noise(x * 2.6 - windClock * 0.35, y * 2.2 + windClock * 0.08, 12) - 0.5) * 0.42 * min(shimmer, 1.5)
                            v = min(max(v, 0.02), 1)
                            let gi = min(leafCount - 1, max(0, Int((v * 0.55 + g * 0.55 - 0.05) * Float(leafCount))))
                            put(i, j, shade(v).scaled(bright * (0.72 + 0.28 * v)), 1 + gi, smooth(0.50, 0.95, v) * 1.15 + 0.05)
                            continue
                        }
                    }
                    let f2 = Int((x - (y > 0.5 ? sw * 0.6 : 0) - TreeField.x0) / TreeField.step), j2 = Int((y - TreeField.y0) / TreeField.step)
                    if f2 >= 0 && f2 < TreeField.w && j2 >= 0 && j2 < TreeField.h {
                        let k = j2 * TreeField.w + f2, w = field.wood[k]
                        if w > 0 {
                            let sl = field.slant[k], a = hash(I, J, 6)
                            var g = abs(sl) > 2.2 ? 6 : (sl > 0.28 ? 2 : (sl < -0.28 ? 4 : 0))
                            if a > 0.84 { g = 8 + Int(hash(I, J, 7) * 5) } else if a > 0.70 { g = hash(I, J, 7) > 0.5 ? 2 : 4 }
                            let v = w * (0.65 + 0.5 * hash(I, J, 8)) * bright * 0.62
                            put(i, j, RGB(0.80 * v, 0.56 * v, 0.40 * v), woodBase + g, 0.03)
                            continue
                        }
                    }
                }
                // Leaf litter.
                if y < 0.06 && y > -0.23 {
                    let top = groundTop(x)
                    let b = Int((x + 1.6) / 3.2 * 256), p = b >= 0 && b < 256 ? pile[b] : 0
                    let depth = top + p * 0.022 - y
                    let near = expf(-(x / 1.15) * (x / 1.15))
                    let band = smooth(-0.005, 0.025, depth) * smooth(0.135, 0.06, depth)
                    if band * (0.50 + 0.36 * near + 0.16 * p) > hash(I, J, 20) {
                        let a = hash(I, J, 21)
                        let v = 0.12 + 0.36 * hash(I, J, 22) + p * 0.10
                        if a > 0.50 { put(i, j, RGB.mix(shade(v), ramp[1], 0.4).scaled(bright * 0.92), 1 + Int(hash(I, J, 23) * Float(leafCount)), 0.10) }
                        else { put(i, j, RGB.mix(ramp[0], ramp[1], 0.7).scaled(bright * 0.9), groundBase + Int(hash(I, J, 24) * Float(Scene.ground.count)), 0.04) }
                        continue
                    }
                }
                // Stars.
                if y > -0.04 && tw > 0 {
                    let q = h1 / tw
                    if q < 0.10 {
                        let big = q < 0.010, mid = q < 0.024
                        let tws = 0.5 + 0.5 * sinf(time * (0.5 + 1.3 * hash(I, J, 31)) + hash(I, J, 32) * 6.28)
                        let v = (big ? 0.35 + 0.6 * tws : (mid ? 0.16 + 0.4 * tws : 0.08 + 0.16 * tws)) * bright
                        put(i, j, RGB(0.86 * v, 0.90 * v, 0.96 * v), starBase + (big ? (hash(I, J, 33) > 0.6 ? 2 : 1) : (mid ? 1 : 0)), big ? 2.6 * tws : 0.1)
                    }
                }
            }
        }
        for l in leaves {
            let i = Int(floorf((l.x - ox) / cw)), j = Int(floorf((oy - l.y) / ch))
            guard i >= 0, i < cols, j >= 0, j < rows else { continue }
            let old = Int(cells[(j * cols + i) * 4 + 3])
            if old >= 1 && old < woodBase && l.y > 0.1 { continue }
            put(i, j, shade(l.tone).scaled(bright * 0.95), 1 + Int(hash(l.seed, 6, 5) * Float(leafCount)), 0.35)
        }
        blur()
    }

    private func blur() {
        let C = cols, N = rows
        let k0: Float = 0.20, k1: Float = 0.175, k2: Float = 0.12, k3: Float = 0.065, k4: Float = 0.025
        emit.withUnsafeBufferPointer { e in tmp.withUnsafeMutableBufferPointer { t in
            for j in 0..<N {
                let o = j * C
                @inline(__always) func at(_ i: Int) -> SIMD4<Float> { i >= 0 && i < C ? e[o + i] : .zero }
                for i in 0..<C {
                    var v = e[o + i] * k0
                    v += (at(i - 1) + at(i + 1)) * k1; v += (at(i - 2) + at(i + 2)) * k2
                    v += (at(i - 3) + at(i + 3)) * k3; v += (at(i - 4) + at(i + 4)) * k4
                    t[o + i] = v
                }
            }
        } }
        tmp.withUnsafeBufferPointer { t in glow.withUnsafeMutableBytes { raw in
            let g = raw.bindMemory(to: SIMD4<Float16>.self)
            for j in 0..<N { for i in 0..<C {
                @inline(__always) func at(_ r: Int) -> SIMD4<Float> { r >= 0 && r < N ? t[r * C + i] : .zero }
                var v = t[j * C + i] * k0
                v += (at(j - 1) + at(j + 1)) * k1; v += (at(j - 2) + at(j + 2)) * k2
                v += (at(j - 3) + at(j + 3)) * k3; v += (at(j - 4) + at(j + 4)) * k4
                g[j * C + i] = SIMD4<Float16>(v)
            } }
        } }
    }
}
