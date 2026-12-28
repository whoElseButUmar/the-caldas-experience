import Foundation
#if !WINDOWS_PORT
import simd
#endif

typealias V = SIMD3<Float>
typealias Q = SIMD4<Float>
typealias M = simd_float4x4
func bell(_ v: Float) -> Float { exp(-v * v) }
func spot(_ x: Float, _ y: Float) -> Float { exp(-x * x - y * y) }
let cream = V(0.993, 0.960, 0.909)
let pearl = V(0.909, 0.892, 0.867)
let white = V(1, 0.987, 0.968)
let biscuit = V(0.83, 0.739, 0.666)
let seal = V(0.328, 0.234, 0.216)
let dark = V(0.156, 0.102, 0.105)
let pink = V(0.952, 0.565, 0.551)
let up = V(0, 1, 0)
let front = V(0, 0, 1)
let right = V(1, 0, 0)

func blend(_ a: V, _ b: V, _ t: Float) -> V { a + (b - a) * min(1, max(0, t)) }
func norm(_ v: V) -> V { v / max(0.00001, length(v)) }
func ease(_ t: Float) -> Float {
    let v = max(0, min(t, 1))
    return v * v * (3 - 2 * v)
}
func position(_ v: V) -> M {
    var m = matrix_identity_float4x4
    m.columns.3 = Q(v, 1)
    return m
}
func scale(_ v: V) -> M { M(diagonal: Q(v, 1)) }
func rotation(_ angle: Float, _ axis: V) -> M { M(simd_quatf(angle: angle, axis: axis)) }
func point(_ m: M, _ v: V) -> V {
    let p = m * Q(v, 1)
    return V(p.x, p.y, p.z)
}
func link(_ a: V, _ b: V, _ radius: Float, _ depth: Float) -> M {
    let axis = b - a
    let q = simd_quatf(from: up, to: norm(axis))
    return position((a + b) * 0.5) * M(q) * scale(V(radius, length(axis) * 0.5 + radius * 0.54, depth))
}

enum Part: Int, CaseIterable {
    case hip, body, bib, head, chin, mouth, tongue, leftEye, rightEye, leftEar, rightEar
    case armL, armR, wristL, wristR, pawL, pawR, thighL, thighR, ankleL, ankleR, footL, footR
    case string, ball, feather, treat, butterflyL, butterflyR, light
    case hockL, hockR, poop, scratchL, scratchR
    case bow, ribbonL, ribbonR
}
let tailCount = 16
let tailIndex = Part.allCases.count
let boneCount = tailIndex + tailCount

struct Vertex {
    var pos: Q
    var normal: Q
    var tint: Q
    var strand: Q
}

struct Coat {
    var rgb: V
    var length: Float
    var comb: V
    init(_ color: V, _ l: Float = 0, _ v: V = -up) {
        rgb = color
        length = l
        comb = v
    }
}

final class Model {
    private(set) var vertices = [Vertex]()
    private(set) var elements = [UInt32]()
    private(set) var hairs = [Vertex]()
    private var seed: UInt64 = 234578
    private func random() -> Float {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float(seed >> 40) / 16_777_216
    }
    private func jitter() -> Float { random() * 2 - 1 }
    static let noseTip = profile(noseSurface(front).0)

    // Keep the nose leather, whiskers and hair roots on the same profile.
    private static func profile(_ p: V) -> V {
        let crown = 0.027 * ease((p.y - 0.17) * 2.54)
        let forward = ease((p.z - 0.14) * 3.42)
        let muzzle = 0.035 * ease((-p.y - 0.018) * 7.9) * forward
        let snout = ease((-p.y + 0.006) * 8.6) * ease((p.z - 0.474) * 3.9)
        let chin = 0.071 * ease((-p.y - 0.279) * 8.7) * forward
        return p + up * (crown - muzzle) + front * (chin - 0.042 * snout)
    }
    // Nearby hairs share a direction, but each patch of fur has its own
    // tilt. Sample in head space once when the coat is built.
    private static func tuftNoise(_ p: V) -> V {
        let cell = floor(p)
        let f = p - cell
        let w = f * f * (3 - 2 * f)
        func corner(_ x: Int, _ y: Int, _ z: Int) -> V {
            let i = UInt32(truncatingIfNeeded: Int(cell.x) + x)
            let j = UInt32(truncatingIfNeeded: Int(cell.y) + y)
            let k = UInt32(truncatingIfNeeded: Int(cell.z) + z)
            var h = (i &* 73_856_093) ^ (j &* 19_349_663) ^ (k &* 83_492_791) ^ 0x9e37_79b9
            h = (h ^ (h >> 16)) &* 0x7feb_352d
            h = (h ^ (h >> 15)) &* 0x846c_a68b
            h ^= h >> 16
            return V(Float(h & 255), Float((h >> 8) & 255), Float((h >> 16) & 255)) / 127.5 - 1
        }
        func slice(_ z: Int) -> V {
            let low = blend(corner(0, 0, z), corner(1, 0, z), w.x)
            let high = blend(corner(0, 1, z), corner(1, 1, z), w.x)
            return blend(low, high, w.y)
        }
        return blend(slice(0), slice(1), w.z)
    }

    private func surface(
        _ bone: Int, _ segments: Int, _ rows: Int, _ amount: Int,
        material: Float = 0, _ fn: (Float, Float) -> (V, V, Coat)
    ) {
        func profile(_ p: V) -> V {
            bone == Part.head.rawValue ? Self.profile(p) : p
        }
        for j in 0...rows {
            for i in 0...segments {
                let (p, n, d) = fn(Float(i) / Float(segments), Float(j) / Float(rows))
                let a = UInt32(vertices.count)
                let b = a + UInt32(segments) + 1
                vertices.append(
                    Vertex(
                        pos: Q(profile(p), Float(bone)), normal: Q(n, material),
                        tint: Q(d.rgb, 0), strand: .zero))
                if i < segments && j < rows { elements += [a, a + 1, b, b, a + 1, b + 1] }
            }
        }
        let firstHair = hairs.count
        let facialCoat = bone == Part.head.rawValue && amount > 0
        let fine = facialCoat ? 26800 : 0
        for i in 0..<(amount + fine) {
            var u = random()
            var v = random()
            if i >= amount {
                // Fine short hairs over the eyes, muzzle and forehead.
                u = (u - 0.5) * 0.246
                v = 0.163 + v * 0.693
            }
            let (p, n, d) = fn(u, v)
            if d.length < 0.001 { continue }
            let undercoat = random() < (facialCoat ? 0.33 : 0.222)
            let tuft: V
            let tuft2: V
            if facialCoat {
                tuft = Self.tuftNoise(p * 13)
                tuft2 = Self.tuftNoise(p * 39 + V(2.1, 5.7, 8.2))
            } else {
                tuft = V(
                    sin(p.y * 28 + p.x * 21 + sin(p.z * 27)), cos(p.z * 23 + p.x * 19), sin(p.y * 27 - p.z * 14))
                tuft2 = V(sin(p.z * 70 + p.x * 26), sin(p.y * 62 + p.x * 43), cos(p.x * 52 - p.z * 33))
            }
            let frizz = V(jitter(), jitter(), jitter())
            let tangent = d.comb - dot(d.comb, n) * n
            let flyaway = random() < 0.009
            let height: Float = undercoat ? 0.64 : (facialCoat ? 0.365 : 0.277)
            let clump = tuft * (bone == Part.bib.rawValue ? 0.25 : 0.161) + tuft2 * 0.091
            let direction = norm(n * height + tangent + clump + frizz * (flyaway ? 0.22 : 0.051))
            let wave: Float = 1 + 0.136 * tuft.x + 0.049 * tuft2.y
            let stretch: Float = undercoat ? 0.59 : (flyaway ? 1.21 : 1.0)
            let len = d.length * (0.74 + 0.49 * random()) * stretch * wave
            let tint = 0.944 + 0.074 * random() + 0.052 * tuft.y + 0.036 * tuft2.y
            let pigment: Float = facialCoat ? (0.075 + 0.071 * bell(p.x * 6)) : 0.023
            let color = d.rgb * tint + V(repeating: jitter() * pigment)
            let width = (0.00078 + min(0.00153, d.length * 0.012)) * (undercoat ? 1.443 : 0.903)
            hairs.append(
                Vertex(
                    pos: Q(profile(p) - n * 0.00024, Float(bone)), normal: Q(n, 1),
                    tint: Q(color, width), strand: Q(direction * len, jitter())))
        }
        if hairs.count - firstHair > 1024 {
            // Nearby strands hit the same tiles and tend to face the same way.
            var cells = [[Vertex]](repeating: [], count: 512)
            for h in hairs[firstHair...] {
                let v = h.normal
                func bin(_ x: Float) -> Int { min(7, max(0, Int(4 + 4 * x))) }
                cells[bin(v.x) + 8 * bin(v.y) + 64 * bin(v.z)].append(h)
            }
            var index = firstHair
            for cell in cells {
                for hair in cell {
                    hairs[index] = hair
                    index += 1
                }
            }
        }
    }

    private func ellipsoid(
        _ part: Part, _ origin: V, _ radius: V, _ count: Int, _ material: Float = 0,
        _ pattern: (V, V) -> Coat
    ) {
        let high = count > 6000 || material == 2
        surface(part.rawValue, high ? 68 : 24, high ? 44 : 14, count, material: material) { u, v in
            let a = u * 2 * Float.pi
            let y = 2 * v - 1
            let w = sqrt(max(0, 1 - y * y))
            let sphere = V(sin(a) * w, y, cos(a) * w)
            let p = origin + sphere * radius
            return (p, norm(sphere / radius), pattern(sphere, p))
        }
    }

    private func solid(_ part: Part, _ p: V, _ r: V, _ col: V, _ mat: Float = 0) {
        ellipsoid(part, p, r, 0, mat) { _, _ in Coat(col) }
    }

    private func strand(_ part: Part, _ a: V, _ b: V, _ c: V, width: Float, color: V, mat: Float = 0) {
        surface(part.rawValue, 6, 10, 0, material: mat) { u, v in
            let q = a * (1 - v) * (1 - v) + b * (2 * v * (1 - v)) + c * v * v
            let tangent = norm((b - a) * (1 - v) + (c - b) * v)
            let x = norm(cross(tangent, abs(tangent.z) > 0.9 ? up : front))
            let n = cos(u * 6.2832) * x + sin(u * 6.2832) * cross(tangent, x)
            return (q + width * (1 - v * 0.83) * n, n, Coat(color))
        }
    }

    init() {
        hairs.reserveCapacity(262144)
        head()
        body()
        accessories()
        ribbon()
    }

    // Each loop folds back under the knot. The two free ends have a
    // V-shaped cut and separate pivots so they can trail the ear.
    private func ribbon() {
        let silk = V(0.967, 0.667, 0.633)
        func fabric(_ part: Part, _ side: Float, _ shape: (Float, Float) -> V) {
            surface(part.rawValue, 28, 32, 0, material: 6) { u, v in
                let x = u * 2 - 1
                let point = shape(x, v)
                let tangent = shape(x + 0.001, v) - shape(x - 0.001, v)
                let length = shape(x, v + 0.001) - shape(x, v - 0.001)
                let normal = norm(cross(tangent, length) * (side * 1_000_000))
                let seam = bell((abs(x) - 0.93) * 32)
                let dye = silk * (0.73 + 0.26 * ease(v * 5) - 0.083 * seam)
                return (point, normal, Coat(blend(dye, V(1, 0.87, 0.786), ease((abs(x) - 0.94) * 18))))
            }
        }
        for sign: Float in [-1, 1] {
            fabric(.bow, sign) { x, v in
                let a = Float.pi * v
                let spread = sin(a)
                let q = 0.02 + 0.207 * spread
                let width = 0.038 + 0.047 * spread
                let pleat = 0.016 * cos(5.1 * x) * (1 - spread)
                let z = 0.047 * sin(2 * a) + pleat + 0.021 * (1 - x * x)
                return V(sign * (q - 0.033 * x * spread), 0.042 * spread + width * x, z)
            }
            fabric(sign < 0 ? .ribbonL : .ribbonR, sign) { x, v in
                let t = v * (1 - 0.19 * (1 - abs(x)) * v)
                let across = x * (0.035 + 0.032 * t)
                let drop = 0.263 + sign * 0.018
                let z = -0.034 + 0.115 * t + 0.024 * sin(t * 5 + 0.55 * sign) + 0.011 * cos(x * 3.7 + 2 * t)
                return V(sign * (0.154 * t + across), -drop * t + 0.057 * t * t + 0.65 * across, z)
            }
        }
        solid(.bow, V(0, 0, 0.038), V(0.047, 0.052, 0.041), silk, 6)
        solid(.bow, V(0, 0, 0.042), V(0.034, 0.055, 0.041), silk * 0.96, 6)
    }

    // The same nose bridge, eye sockets and cheek pads shape the skull and its coat.
    private func skull(_ s: V) -> V {
        let y = s.y * 0.563
        let x = s.x * (0.617 + 0.053 * bell((y + 0.179) * 6) - 0.067 * ease((-y - 0.235) * 3.7))
        let a = abs(x)
        let z = s.z * 0.534
        let nose = 0.114 * spot(a * 6.73, (y + 0.15) * 7.51)
        let pad = 0.131 * spot((a - 0.128) * 5.94, (y + 0.234) * 8.11)
        let chin = 0.075 * spot(a * 4.86, (y + 0.332) * 8.17)
        let forehead = 0.032 * spot(a * 2.78, (y - 0.26) * 3.94) * ease((y + 0.017) * 4.47)
        let brow = forehead + 0.023 * spot((a - 0.249) * 6.5, (y - 0.18) * 13.5)
        let recess = 0.081 * spot((a - 0.237) * 7.63, (y - 0.024) * 8.3)
        let lid = 0.031 * spot((a - 0.236) * 11.1, (y - 0.025) * 14.1)
        let cheek = 0.083 * spot((a - 0.368) * 4.45, (y + 0.164) * 7.75)
        return V(x, y, z + ease(s.z * 2) * (nose + pad + chin + brow + cheek - recess + lid))
    }

    private func face(_ s: V, _ p: V) -> Coat {
        let x = abs(p.x)
        let y = p.y
        let side: Float = p.x < 0 ? -1 : 1
        let wave = 0.009 * sin(32 * x + 17 * y) + 0.012 * sin(p.x * 61 - y * 59)
        let mask = ease((s.z - 0.03) * 2.1)
        let bridge = spot(x * 7.3, (y + 0.045) * 4.97)
        let socket = spot((x - 0.217) * 5.13, (y + 0.013) * 7.15)
        let lineY = y - 0.029 - (x - 0.236) * 0.144
        let lidX = (x - 0.236) / 0.109
        let lidY = lineY / 0.082
        let rim = sqrt(lidX * lidX + lidY * lidY * (1 + 0.39 * min(1.4, abs(lidX))))
        let brow = x - 0.151 - 0.201 * (y - 0.108) + wave * 0.57
        let fore = ease((y - 0.066) * 17) * ease((0.35 - y) * 6.28)
        let marks =
            bell(brow * 31) * 0.788 + bell((brow - 0.077) * 29) * 0.32 + bell((x - 0.035 - wave) * 44) * 0.176
        let stripe = lineY + wave - 0.013 - 0.026 * sin((x - 0.35) * 7.4)
        let mantle = spot((x - 0.295) * 4.34, (y + 0.115 - 0.35 * (x - 0.27)) * 14)
        var col = blend(cream, pearl, 0.35 + 0.09 * s.y + 0.043 * side)
        col = blend(
            col, V(0.728, 0.653, 0.558), 0.42 * ease((y + 0.13) * 2) + 0.131 * sin(s.x * 19 + s.z * 3) * fore)
        col = blend(col, V(0.354, 0.315, 0.306), mask * marks * fore)
        col = blend(col, V(0.412, 0.378, 0.354), mask * (0.746 * socket + 0.385 * mantle))
        col = blend(col, V(0.287, 0.283, 0.292), mask * bridge * 0.98)
        let ridge = spot(x * 12, (y + 0.139) * 24)
        col = blend(col, V(0.528, 0.471, 0.404), mask * ridge * 0.94)
        let temple = bell(stripe * 24)
        col = blend(col, V(0.313, 0.24, 0.211), mask * temple * spot((x - 0.371) * 8, y * 8) * 0.28)
        // A broken cream crescent follows the lower rim and rises beside the nose.
        let border = bell((rim - 1.203 + wave * 2) * 4.54)
        let crescent = max(ease((-lidY + 0.06) * 1.41), ease((-lidX - 0.14) * 1.76))
        col = blend(col, V(0.992, 0.959, 0.89), mask * border * crescent)
        let tear = spot((x - 0.13 - 0.17 * lineY) * 54, (lineY + 0.041) * 24)
        col = blend(col, V(0.116, 0.084, 0.068), mask * (1.39 * tear + 0.13 * bell((rim - 0.966) * 9)))
        let bib =
            ease((-y - 0.106 - 0.089 * bell(x * 13) + 0.006 * sin(54 * x)) * 19) * ease((0.369 - x) * 7) * mask
        col = blend(col, cream, bib * 0.995)
        let lip = y + 0.278 + 0.009 * sin(min(3.4, 16 * x))
        let split = bell(x * 130) * ease((y + 0.293) * 47) * ease((-y - 0.182) * 31)
        let mouth = spot(5.3 * x, lip * 103)
        col = blend(col, V(0.354, 0.231, 0.202), mask * (split + 0.816 * mouth))
        col = blend(col, V(0.657, 0.397, 0.365), mask * spot(10.2 * x, (y + 0.299) * 45) * 0.615)
        let mane = ease((x - 0.28) * 3.76) * ease((0.295 - y) * 4.1)
        let crown = ease((y - 0.11) * 2.45)
        let back = 1 - ease((s.z + 0.23) * 0.98)
        let long = 0.063 + 0.153 * mane + 0.092 * crown + 0.113 * back
        let length = long * (1 - mask * 0.73 * ease((1.68 - rim) * 1.53)) * (1 - 0.29 * bridge)
        let arch = ease((y + 0.038) * 7)
        let down = 0.36 + ease((-y - 0.08) * 4.31) * 0.94
        var flow = V(
            p.x * 2.07, arch * (1.01 - mane) - down + 0.12 * sin(x * 10) + 0.055 * mane * s.z,
            -1.19 - 0.56 * mane)
        let bridgeFlow = V(0.213 * side, 0.98, -0.12)
        flow = blend(flow, bridgeFlow, bridge)
        let templeFlow = V(side * 0.79, 0.18 + 2.1 * lineY, -0.63)
        flow = blend(flow, templeFlow, mask * ease((1.77 - rim) * 2.51))
        flow = blend(flow, V(side, -0.43, -0.12), bib)
        return Coat(col, max(0.021, length * (1 - bib * 0.458)), flow)
    }

    private func head() {
        surface(Part.head.rawValue, 186, 122, 69900) { u, v in
            let a = u * 2 * Float.pi
            let y = v * 2 - 1
            let w = sqrt(max(0, 1 - y * y))
            let s = V(sin(a) * w, y, cos(a) * w)
            let p = skull(s)
            let dx = norm(cross(up, s))
            let dy = cross(s, dx)
            let normal: V
            if w > 0.01 && s.z > 0 {
                let h = skull(norm(s + dx * 0.004)) - p
                let k = skull(norm(s + dy * 0.004)) - p
                normal = norm(cross(h, k))
            } else {
                normal = s
            }
            return (p, normal, face(s, p))
        }
        for d: Float in [-1, 1] {
            ear(d)
            eye(d)
            // Whisker follicles follow three staggered rows on the muzzle.
            for j in 0..<13 {
                let f = Float(j)
                let row = Float(j % 3)
                let x = (0.094 + 0.028 * floor(f / 3) + 0.006 * row + 0.004 * sin(f * 32)) * d
                let y = -0.179 - 0.025 * row - abs(x) * 0.084 + 0.005 * sin(f * 13)
                let a = muzzle(x, y)
                let span = 0.493 + random() * 0.437
                let h = 0.037 - 0.106 * row + jitter() * 0.102
                let b = a + V(d * span * 0.46, h * 0.78 + 0.059, 0.21 + 0.077 * jitter())
                let end = a + V(d * span, h - 0.136 + 0.098 * jitter(), 0.073 + 0.29 * jitter())
                strand(.head, a, b, end, width: 0.00092 + random() * 0.00034, color: cream, mat: 3)
                solid(.head, a + front * 0.007, V(0.006, 0.0048, 0.003), V(0.509, 0.47, 0.434))
            }
            for j in 0...4 {
                let f = Float(j)
                strand(
                    .head, V(d * (0.285 + 0.017 * f), 0.263 - 0.013 * f, 0.409),
                    V(d * (0.369 + 0.018 * f), 0.443 - 0.017 * f, 0.54),
                    V(d * (0.503 + 0.056 * f), 0.565 - f * 0.043, 0.48 + 0.051 * jitter()), width: 0.00075,
                    color: cream, mat: 3)
            }
        }
        ellipsoid(.chin, .zero, V(0.201, 0.109, 0.143), 1830) { _, _ in Coat(cream, 0.061) }
        surface(Part.mouth.rawValue, 48, 30, 0) { u, v in
            let a = 2 * Float.pi * u
            let y = 2 * v - 1
            let w = sqrt(max(0, 1 - y * y))
            let n = V(sin(a) * w, y, cos(a) * w)
            let lip = blend(V(0.103, 0.027, 0.038), V(0.39, 0.132, 0.159), 1 - max(0, n.z))
            let p = n * V(0.124 + 0.019 * y, 0.098, 0.062)
            return (p, n, Coat(lip))
        }
        for d: Float in [-1, 1] {
            surface(Part.mouth.rawValue, 18, 12, 0) { u, v in
                let a = 2 * Float.pi * u
                let taper = pow(1 - v, 0.66)
                let n = norm(V(sin(a), -0.3, cos(a)))
                let p = V(
                    d * (0.081 - 0.006 * v) + 0.012 * taper * n.x, 0.082 - 0.038 * v, 0.047 + 0.014 * taper * n.z)
                return (p, n, Coat(V(0.965, 0.884, 0.775)))
            }
        }
        surface(Part.tongue.rawValue, 32, 32, 0) { u, v in
            let a = 2 * Float.pi * u
            let end = ease((v - 0.74) / 0.26)
            let w = sqrt(max(0, 1 - end * end))
            let x = cos(a)
            let y = sin(a)
            let groove = bell(6 * x)
            let radius = 0.069 - 0.016 * v
            let n = norm(V(x, y * 2.42, end * 1.83))
            let base = blend(V(0.585, 0.203, 0.232), V(0.952, 0.495, 0.532), ease(v * 1.27))
            return (
                V(radius * w * x, w * (0.026 * y - 0.005 * groove), v), n,
                Coat(blend(base, V(0.59, 0.175, 0.222), groove * 0.38))
            )
        }
        nose()
    }

    private func muzzle(_ x: Float, _ y: Float) -> V {
        let sx = x / 0.665
        let sy = y / 0.563
        return skull(V(sx, sy, sqrt(max(0, 1 - sx * sx - sy * sy))))
    }

    private static func noseSurface(_ n: V) -> (V, V, Float) {
        let y = n.y
        let x = n.x * (0.08 + 0.053 * y)
        let h = -0.18 + 0.057 * y + 0.008 * abs(n.x) - 0.003 * bell(x * 84)
        let groove = bell(x * 156)
        let tone = blend(V(0.145, 0.109, 0.094), V(0.39, 0.325, 0.288), 0.54 + 0.40 * y - 0.39 * groove)
        let nostril = spot((abs(x) - 0.051) * 55, (h + 0.172 - 0.72 * (abs(x) - 0.051)) * 88)
        let dip = 0.012 * nostril + 0.003 * groove
        let p = V(x, h, 0.711 + n.z * (0.055 - dip) - 0.006 * y)
        return (p, tone, nostril)
    }

    private func nose() {
        surface(Part.head.rawValue, 56, 32, 0, material: 4) { u, v in
            let a = u * 6.283185
            let y = 2 * v - 1
            let w = sqrt(1 - y * y)
            let n = V(sin(a) * w, y, cos(a) * w)
            let (p, tone, nostril) = Self.noseSurface(n)
            return (p, n, Coat(blend(tone, V(0.018, 0.007, 0.01), nostril * 1.24)))
        }
        strand(
            .head, V(0, -0.221, 0.692), V(0, -0.249, 0.648), V(0, -0.281, 0.596),
            width: 0.004, color: V(0.232, 0.14, 0.132))
    }

    private func ear(_ d: Float) {
        let part: Part = d < 0 ? .leftEar : .rightEar
        surface(part.rawValue, 66, 46, 6600) { u, v in
            let a = u * 6.283185
            let w = pow(1 - v, 0.574) * (1 + 0.073 * sin(.pi * v))
            let x = sin(a)
            let z = cos(a)
            let inset = ease(z * 3) * ease((0.925 - abs(x)) * 6) * ease(v * 9) * ease((1 - v) * 6)
            let p = V(0.247 * x * w + d * 0.176 * v, 0.524 * v, 0.152 * z * w - 0.144 * inset * w + 0.038 * v)
            let n = norm(V(x - 0.79 * x * inset, 0.28, z * 1.45))
            let wall = blend(V(0.511, 0.44, 0.387), V(0.924, 0.86, 0.77), ease(z + 0.44))
            let tone = blend(wall, V(0.378, 0.273, 0.257), inset)
            let inner = ease((0.955 - v) * 2) * ease(z * 3) * ease(abs(x) * 1.6)
            let fringe = ease((v - 0.83) * 6)
            let len = 0.014 + 0.211 * inner * ease((0.897 - v) * 4.24) + 0.006 * fringe + 0.034 * ease(-z * 2)
            let comb = V(-x * 2.41 * inner + 0.33 * d, 0.96 + 0.13 * x * d, 0.18)
            return (p, n, Coat(blend(tone, cream, inner * 0.41), len, comb))
        }
    }

    private func eye(_ d: Float) {
        let cols = 64
        let rows = 26
        for i in 0...rows {
            for j in 0...cols {
                let r = 1.046 * Float(i) / Float(rows)
                let a = 2 * Float.pi * Float(j) / Float(cols)
                let x = r * cos(a)
                let y = r * sin(a)
                let b = UInt32(vertices.count)
                let c = b + UInt32(cols) + 1
                // A continuous lens and eyelid patch. Metal slides the rims over the cornea.
                vertices.append(
                    Vertex(
                        pos: Q(x, y, d, Float(Part.head.rawValue)), normal: Q(0, 0, 1, 2),
                        tint: Q(1, 1, 1, 0), strand: Q(r, 0, 0, 0)))
                if i < rows && j < cols { elements += [b, b + 1, c, c, b + 1, c + 1] }
            }
        }
    }
    private func body() {
        ellipsoid(.hip, .zero, V(0.514, 0.488, 0.555), 14900) { n, p in
            let coat = blend(cream, pearl, 0.47 + n.y * 0.24)
            let trouser = ease(0.61 - n.y) * ease(0.6 - n.z)
            return Coat(coat, 0.194 + 0.095 * abs(n.x) + 0.123 * trouser, V(n.x * 0.31, -0.95, -0.55))
        }
        ellipsoid(.body, .zero, V(repeating: 1), 18300) { n, _ in
            // Along the ribs local +y points to the shoulders and +z down.
            let skirt = ease(n.z + 0.56)
            let locks = sin(n.y * 16 + 4 * n.z + sin(n.z * 7))
            let length = 0.216 + 0.176 * skirt + 0.039 * locks
            let flow = V(0.32 * n.x, -0.72 + 0.13 * locks, 1.07 + 0.12 * locks)
            return Coat(blend(cream, pearl, 0.34 - n.z * 0.35), length, flow)
        }
        ellipsoid(.bib, .zero, V(0.52, 0.588, 0.458), 36700) { n, p in
            let frontRuff = ease(n.z + 0.24)
            let wave = sin(17 * p.x + 11 * p.y - 3 * n.z) + 0.4 * cos(28 * p.x + 19 * p.y)
            let flow = V(0.577 * n.x + 0.173 * wave, -0.79, 0.69 * frontRuff - 0.26 - 0.161 * wave)
            let len = 0.155 + 0.166 * frontRuff + 0.031 * sin(13 * p.x + 4.1 * p.y) + 0.032 * wave
            return Coat(blend(cream, pearl, 0.43 - frontRuff * 0.34) * (0.974 + 0.07 * wave), len, flow)
        }
        for part in [Part.armL, .armR, .thighL, .thighR] {
            let hind = part == .thighL || part == .thighR
            // One continuous sleeve from the shoulder or pelvis to the toes.
            // The second coordinate locates a cross section along the joint chain.
            surface(part.rawValue, 36, 56, hind ? 11900 : 9320) { u, v in
                let angle = 2 * Float.pi * u
                let x = sin(angle)
                let z = cos(angle)
                let thigh = bell((v - 0.175) * 3.23)
                let forearm = bell((v - 0.482) * 6.4)
                let wrist = bell((v - 0.86) * 9.1)
                let r: Float =
                    hind ? 0.101 + 0.203 * thigh + 0.027 * forearm : 0.106 + 0.079 * thigh + 0.026 * forearm
                let depth = r + (hind ? 0.101 * thigh : 0.009 * forearm)
                let cap = sqrt(ease(v * 16) * ease((1 - v) * 19))
                let taper = 0.266 * thigh - 0.73 * ease((0.085 - v) * 14) + 0.82 * ease((v - 0.935) * 16)
                let point = V(x * r * cap, v, z * depth * cap)
                let n = norm(V(x, taper, z * r / depth))
                let fluff = hind ? 0.078 + 0.198 * thigh : 0.072 + 0.056 * thigh
                let feather = (hind ? Float(0.091) : 0.048) * ease(-z) * forearm
                let flow = V(0.12 * x, 1, -0.37 + 0.67 * wrist)
                let tone = blend(cream, V(0.72, 0.679, 0.658), 0.023 + 0.263 * ease(v) + 0.041 * sin(23 * v + z))
                return (point, n, Coat(tone, fluff + feather - 0.026 * wrist, flow))
            }
        }
        for part in [Part.pawL, .pawR, .footL, .footR] {
            let mitt = V(0.762, 0.718, 0.696)
            ellipsoid(part, .zero, V(0.147, 0.12, 0.171), 2290) { n, _ in
                Coat(blend(mitt, cream, 0.468 + n.y * 0.32), 0.05, front - up * 0.23)
            }
            for i in 0..<4 {
                let x = Float(i) - 1.5
                let p = V(x * 0.065, -0.016, 0.11 - 0.034 * abs(x))
                ellipsoid(part, p, V(0.052, 0.089, 0.088), 384) { n, _ in
                    Coat(blend(mitt, pearl, 0.254), 0.037, front - up * 0.4)
                }
                solid(part, p + V(0, -0.08, 0.022), V(0.034, 0.019, 0.044), V(0.591, 0.437, 0.432))
            }
            solid(part, V(0, -0.122, -0.022), V(0.091, 0.023, 0.066), V(0.66, 0.47, 0.454))
        }
        for i in 0..<tailCount {
            let t = Float(i) / Float(tailCount)
            let r = 0.102 + 0.029 * sin(.pi * t) - 0.034 * ease(5 * t - 4)
            surface(tailIndex + i, 18, 10, 1210) { u, v in
                let a = u * 6.2832
                let y = v * 2 - 1
                let w = sqrt(max(0, 1 - y * y))
                let n = V(cos(a) * w, y, sin(a) * w)
                let band = 0.129 * sin(36 * (t + v / 17) + 0.81 * n.x)
                let tone = blend(V(0.825, 0.790, 0.753), V(0.42, 0.379, 0.352), 0.29 + 0.54 * t + band)
                let plume = 0.173 + 0.085 * sin(.pi * t) - 0.055 * ease((t - 0.78) * 5)
                return (n * V(r, 0.13, r), n, Coat(tone, plume, up * 0.93))
            }
        }
    }

    private func accessories() {
        // Match the clumps visible in the desktop mark after landing.
        for center in [
            V(-0.104, 0.12, 0), V(0.115, 0.116, 0), V(0.01, 0.23, 0), V(-0.086, 0.316, 0), V(-0.03, 0.11, 0.12),
        ] {
            let r: Float = center.y > 0.3 ? 0.093 : 0.136
            ellipsoid(.poop, center, V(1.13 * r, 0.82 * r, r), 0) { n, _ in
                let fleck = sin(46 * n.x + 15 * n.z) * cos(39 * n.y - 16 * n.z)
                return Coat(V(0.321, 0.185, 0.109) * (1 + 0.18 * fleck))
            }
        }
        for side in [Part.scratchL, .scratchR] {
            for i: Float in [-1, 0, 1] {
                let start = V(i * 0.079, 0.047 * cos(2 * i), 0)
                let mid = start + V(-0.015, -0.493, 0)
                let end = start + V(-0.159, -1.056 + 0.095 * i * i, 0)
                strand(side, start, mid, end, width: 0.014, color: V(0.148, 0.329, 0.388), mat: 3)
                let highlight = V(0.011, 0, 0.014)
                strand(
                    side, start + highlight, mid + highlight, end + highlight, width: 0.009, color: white, mat: 3)
            }
        }
        let coral = V(0.68, 0.249, 0.224)
        ellipsoid(.ball, .zero, V(repeating: 0.225), 1600) { n, _ in
            let a = sin(n.x * 34 + 7 * n.y)
            let b = cos(n.z * 44 + 9 * n.x)
            return Coat(blend(coral, pink, 0.43 + 0.2 * a + 0.2 * b), 0.016)
        }
        for i in 0...6 {
            let f = Float(i) * 0.047 - 0.145
            strand(
                .ball, V(-0.215, f, 0.06), V(-0.06, f + 0.18, 0.405),
                V(0.203, f + 0.082, 0.04), width: 0.016, color: coral)
        }
        strand(
            .string, V(-0.17, -0.058, 0.094), V(-0.32, -0.27, 0.142), V(-0.58, -0.195, 0.19), width: 0.018,
            color: coral)
        for dir: Float in [-1, 1] {
            let wing: Part = dir > 0 ? .butterflyR : .butterflyL
            for upper in [true, false] {
                surface(wing.rawValue, 44, 24, 0) { u, v in
                    let a = u * 6.283185
                    let ray = V(dir * cos(a), sin(a), 0)
                    let c = upper ? V(dir * 0.148, 0.097, 0) : V(dir * 0.113, -0.074, 0)
                    let span: Float = upper ? 0.153 : 0.112
                    let radius = span * v * (1 + 0.044 * cos(13 * a) + 0.085 * sin(3 * a))
                    let pt = c + radius * ray + V(0, 0, 0.024 * (1 - v * v))
                    let vein = abs(sin(26 * atan2(pt.y, abs(pt.x) + 0.001)))
                    let tint = blend(V(0.03, 0.19, 0.41), V(0.25, 0.71, 0.96), vein * 0.69 + 0.21 * cos(a * 3))
                    var ink = blend(tint, dark, ease((v - 0.68) * 6))
                    if v > 0.79 && v < 0.9 && cos(13 * a) > 0.68 { ink = biscuit }
                    return (pt, norm(front + ray * v * 0.33), Coat(ink))
                }
            }
            strand(wing, .zero, V(dir * 0.029, 0.2, 0.053), V(dir * 0.094, 0.222, 0), width: 0.011, color: dark)
        }
        solid(.light, .zero, V(repeating: 0.095), V(1, 0.06, 0.02), 5)
        ellipsoid(.treat, .zero, V(0.182, 0.091, 0.067), 0) { n, _ in
            let crumb = 0.5 + 0.4 * cos(31 * n.x + 39 * n.y) * sin(22 * n.z)
            return Coat(blend(V(0.56, 0.28, 0.095), V(1, 0.73, 0.38), crumb))
        }
        solid(.treat, V(0.175, 0, 0), V(0.061, 0.099, 0.039), V(0.84, 0.32, 0.12))
        solid(.treat, V(-0.084, 0.02, 0.057), V(repeating: 0.016), dark)
        strand(.feather, V(0, -0.34, 0), V(0.094, 0.19, 0), V(-0.027, 0.44, 0), width: 0.017, color: biscuit)
        for i in 0..<44 {
            let a = Float(i) / 44
            for d: Float in [-1, 1] {
                strand(
                    .feather, V(0.03, a * 0.51 - 0.16, 0), V(d * 0.13, a * 0.51 - 0.09, 0),
                    V(d * (0.129 + 0.011 * cos(87 * a)) * sin(3 * a + 0.34), a * 0.51 + 0.04, 0), width: 0.011,
                    color: blend(V(0.23, 0.16, 0.11), biscuit, 0.48 + 0.41 * cos(24 * a)))
            }
        }
    }
}
