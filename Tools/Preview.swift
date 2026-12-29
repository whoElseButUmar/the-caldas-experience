import AVFoundation
import AppKit
import ImageIO
import simd

// A softly lit linen blanket and an out-of-focus navy pillow. This background
// stays outside the app bundle and is generated once per camera setup.
private enum Studio {
    static func rand(_ x: Int, _ y: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: x) &* 0xBF58_476D &+ UInt32(truncatingIfNeeded: y) &* 0xA831_C66D
        h = (h ^ (h >> 16)) &* 0x85EB_CA6B
        h = (h ^ (h >> 13)) &* 0xC2B2_AE35
        return Float(h ^ (h >> 16)) / Float(UInt32.max) - 0.5
    }
    static func noise(_ x: Float, _ y: Float) -> Float {
        let ix = Int(floor(x))
        let iy = Int(floor(y))
        let a = ease(x - Float(ix))
        let b = ease(y - Float(iy))
        let u = (1 - a) * rand(ix, iy) + a * rand(ix + 1, iy)
        let v = (1 - a) * rand(ix, iy + 1) + a * rand(ix + 1, iy + 1)
        return u + (v - u) * b
    }
    static func bell(_ x: Float) -> Float { exp(-x * x) }
    static func light(_ x: Float, _ y: Float) -> V {
        let soft = noise(x * 5 + 6, y * 4.1)
        let seam = y - 0.45 + cos(x * 6) * 0.094 + sin(x * 11) * 0.044 + soft * 0.041
        let top = ease(y * 1.2 + soft * 0.5)
        var ink = blend(V(15, 21, 28), V(70, 89, 111), top)
        ink += V(38, 44, 51) * bell((seam - 0.17) * 5)
        ink -= V(21, 24, 28) * bell(seam * 12)
        ink += V(30, 27, 19) * soft
        let crease = x + 0.22 * cos(y * 4.7) - 0.53 * y + 0.16 * soft - 0.085
        ink += V(28, 34, 41) * bell((crease - 0.085) * 5.7)
        ink -= V(24, 31, 35) * bell(crease * 10.0)
        let edge = x + y * 0.061 - 0.137
        let sun = blend(V(116, 83, 57), V(251, 206, 151), ease(y * 0.81 - 1.3 * x))
        ink = blend(ink, sun, ease(0.47 - edge * 7.9))
        ink += V(50, 38, 31) * bell((x + 0.013) * 4.7)
        let warm = V(239, 193, 147) * bell((x - 0.932) * 5) * bell((y - 1.058) * 6)
        ink += warm * 0.75
        return ink
    }
    static func linen(_ x: Float, _ y: Float) -> V {
        let depth = ease((0.36 - y) * 3)
        let broad = noise(x * 4, y * 7)
        let fold = x + 0.14 * broad + 0.065 * cos(y * 12 + x * 14)
        let arc = y + x * 0.081 + 0.04 * cos(10 * x)
        var k = 0.87 + 0.11 * depth + 0.107 * broad
        k += 0.036 * noise(fold * 24, y * 5)
        k -= 0.126 * bell((fold + 1.03 * y - 0.36) * 17)
        k += 0.065 * bell((fold + 1.03 * y - 0.398) * 21)
        k -= 0.097 * bell((x + 1.39 * y - 1.078) * 19)
        k += 0.054 * bell((x + 1.39 * y - 1.147) * 16)
        k -= 0.049 * bell((arc - 0.44) * 34)
        k += 0.055 * bell((arc - 0.38) * 20)
        k += 0.038 * bell((x - 0.22) * 3)
        let cloth = V(228, 193, 164) * k
        return blend(cloth, V(72, 54, 51), ease(0.12 - y * 0.91) * 0.73)
    }
    static func backdrop(_ width: Int, _ h: Int, portrait: Bool) -> CGImage {
        // Keep the blanket at paw speed and let the distant pillow drift slowly.
        let w = portrait ? width : width * 8
        var pixels = Data(count: w * h * 4)
        pixels.withUnsafeMutableBytes { bytes in
            let out = bytes.bindMemory(to: UInt8.self)
            for j in 0..<h {
                let y = 1 - Float(j) / Float(h)
                for i in 0..<w {
                    let x = Float(i) / Float(width)
                    let grain = rand(i, j)
                    let yy = portrait ? y * 0.661 + 0.365 : y
                    let xx = portrait ? 0.045 + x * 0.844 : 0.07 + x * 0.123
                    var c = light(xx, yy)
                    let edge = 0.397 + 0.032 * cos(7 * xx) - yy + 0.029 * noise(xx * 7, yy * 4)
                    let mix = ease(0.56 + edge * 9.8)
                    if mix > 0 {
                        let thread = noise(x * 236, yy * 526) * 5 + sin(x * 690 + 0.1 * sin(yy * 473)) * 1.1
                        let texture = V(repeating: thread * bell((yy - 0.185) * 7))
                        c = blend(c, linen(x, yy) + texture, mix)
                    }
                    let corners = pow((xx - 0.5) * (xx - 0.5) + (y - 0.5) * (y - 0.5), 1.5)
                    c *= 1 - 0.49 * corners
                    c += V(repeating: grain * 2.8)
                    let p = 4 * (j * w + i)
                    out[p] = UInt8(clamping: Int(c.x))
                    out[p + 1] = UInt8(clamping: Int(c.y))
                    out[p + 2] = UInt8(clamping: Int(c.z))
                    out[p + 3] = 255
                }
            }
        }
        return CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: CGDataProvider(data: pixels as CFData)!, decode: nil, shouldInterpolate: true,
            intent: .defaultIntent)!
    }

    static func shade(_ context: CGContext, units: CGFloat, jump: Float) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        func patch(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat, _ opacity: CGFloat) {
            let colors = [color(0x301c1b, opacity), color(0x392322, opacity * 0.42), color(0x3b2020, 0)]
            let grad = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 0.46, 1])!
            context.saveGState()
            context.translateBy(x: x * units, y: y * units)
            context.scaleBy(x: a * units, y: b * units)
            context.drawRadialGradient(
                grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
            context.restoreGState()
        }
        let opacity = 1 - CGFloat(jump) * 0.57
        patch(0.27, -0.026, 1.99, 0.41, 0.24 * opacity)
    }
}

private struct Shot {
    var pose: Pose
    var portrait: Bool
    var offset: CGFloat
    var zoom: CGFloat
    var focus: Float
    var tilt: Float
    var marker: CGPoint? = nil
    var pan: CGFloat = 0
    var mark: Mark?
    var tool: Cleaning?

    func photo(_ renderer: Renderer, _ background: CGImage) -> CGImage {
        let h = background.height
        let w = portrait ? background.width : background.width / 8
        var cam = Camera()
        cam.halfHeight = Float(zoom)
        cam.halfWidth = cam.halfHeight * Float(w) / Float(h)
        cam.tilt = tilt
        cam.center = focus
        let unit = CGFloat(h) / (2 * zoom)
        let x = CGFloat(w) * 0.5 + offset * unit
        let y = CGFloat(h) * 0.5 - CGFloat(focus) * unit
        let overscan: CGFloat = portrait ? 1.2 : 1
        cam.halfWidth *= Float(overscan)
        let density: CGFloat = portrait ? 2 : 1.4
        let renderWidth = Int(CGFloat(w) * overscan * density)
        let renderHeight = Int(CGFloat(h) * density)
        let cat = renderer.snapshot(pose, width: renderWidth, height: renderHeight, camera: cam)
        return raster(w, h) { c in
            let bounds = CGRect(x: 0, y: 0, width: w, height: h)
            c.draw(
                background, in: CGRect(x: -pan * unit, y: 0, width: CGFloat(background.width), height: CGFloat(h)))
            if !portrait {
                c.saveGState()
                c.translateBy(x: x, y: y)
                Studio.shade(c, units: unit, jump: pose.jump)
                c.restoreGState()
            }
            c.interpolationQuality = .high
            let framing = bounds.insetBy(dx: CGFloat(w) * (1 - overscan) / 2, dy: 0)
            c.draw(cat, in: framing.offsetBy(dx: offset * unit, dy: 0))
            if let mark {
                c.saveGState()
                c.translateBy(x: x + mark.center.x * unit / 40, y: y + mark.center.y * unit / 40)
                c.scaleBy(x: unit / 40, y: unit / 40)
                CleanupArt(c: c).draw(mark, tool)
                c.restoreGState()
            }
            if let marker {
                let u = x + marker.x * unit
                let v = y + marker.y * unit
                let r = CGFloat(h) * 0.023
                c.setShadow(
                    offset: CGSize(width: 0, height: -0.06 * r), blur: r * 0.23, color: color(0x2b1914, 0.4))
                c.paint(oval(u, v, r, r), color(0xfffbef))
                c.setShadow(offset: .zero, blur: 0, color: nil)
                c.paint(oval(u, v, r * 0.71, r * 0.71), color(0x5e3933))
            }
        }
    }
}

private struct Performance {
    var motion = Motion(spontaneous: false)
    var next = 0
    var cursor = CGPoint(x: 729, y: 410)
    var distance: CGFloat = 0
    var mark: Mark?
    var tool: Cleaning?
    var deposited: UInt?

    mutating func clean(_ t: Float) {
        if deposited != motion.playID, let (kind, offset) = Mess.deposit(motion) {
            deposited = motion.playID
            mark = Mark(kind: kind, center: offset, scale: 1)
        }
        guard var item = mark else { return }
        var target = CGPoint.zero
        if item.kind == .scratches {
            guard t > 13.5 else { return }
            let down = CGFloat(ease((t - 13.5) / 0.49))
            let across = CGFloat(ease((t - 14.01) / 0.43))
            let up = CGFloat(ease((t - 14.45) / 0.52))
            target = CGPoint(x: -22 + 5 * down + 34 * across + 5 * up, y: 22 - 44 * down + 44 * up)
        } else {
            guard t > 24.7 else { return }
            let lift = CGFloat(ease((t - 24.7) / 1.31))
            target = CGPoint(x: -81 * lift, y: 26 * sin(.pi * lift))
        }
        var current = tool ?? Cleaning(point: target, direction: -1)
        if current.move(target, on: &item) {
            mark = nil
            tool = nil
            motion.cleanedUp()
        } else {
            tool = current
            mark = item
        }
    }
    let screen = CGRect(x: 0, y: 0, width: 4800, height: 1050)
    let size: CGFloat = 1
    let origin = CGPoint(x: 729, y: 410)
    let hz = 60

    func portrait(_ t: Float) -> Shot {
        var p = Pose()
        p.t = t + 1.49
        p.breath = sin(3.9 * t + 1) * 0.71
        p.yaw = 0.493
        p.turn = -0.405 - 0.229 * ease((t - 0.51) / 0.61) + 0.47 * ease((t - 1.86) / 0.88)
        p.tilt = 0.394 - 0.27 * ease((t - 0.67) / 0.81) - 0.22 * ease((t - 1.62) / 1.12)
        p.pitch = -0.042 - 0.084 * sin(t * 2.54) - 0.137 * ease((t - 1.16) / 0.78)
        p.lid = 0.065 + 0.935 * window(t, 1.5, 1.85, 0.151)
        p.flick = 0.12 * window(t, 0.24, 0.58, 0.16)
        p.lick = window(t, 2.171, 2.636, 0.216)
        p.lid += 0.118 * p.lick
        p.pitch -= 0.064 * p.lick
        p.gaze = V(-0.05 - 0.091 * ease((t - 0.36) / 0.19) + 0.25 * ease((t - 1.85) / 0.18), 0.019, 0)
        let z = 1.069 + 0.056 * CGFloat(ease(t / 2.8))
        return Shot(pose: p, portrait: true, offset: -0.137, zoom: z, focus: 2.294, tilt: 0.115)
    }

    mutating func profile(_ seconds: Double) -> Shot {
        let last = Int(round(seconds * Double(hz)))
        while next <= last {
            let t = Float(next) / Float(hz)
            let swivel = ease((t - 0.08) / 1.09)
            let lift = ease((t - 0.71) / 0.84) - 0.4 * ease((t - 2.37) / 0.53)
            let aim = CGPoint(
                x: origin.x + 58 + CGFloat(28 + 122.8 * swivel), y: origin.y + 49 + CGFloat(28 + 111 * lift))
            motion.update(
                pointer: next == 0 ? origin : aim, frame: screen, scale: size, time: Double(t), reduced: false,
                hold: next > 0, inspect: true)
            next += 1
        }
        return Shot(pose: motion.pose, portrait: false, offset: -0.03, zoom: 1.858, focus: 1.492, tilt: 0.06)
    }

    mutating func scene(_ seconds: Double) -> Shot {
        let last = Int(round(seconds * Double(hz)))
        while next <= last {
            let t = Float(next) / Float(hz)
            let speed = 1.71 * ease(t / 0.41) + 3.21 * ease((t - 1.86) / 0.51) + 6.69 * ease((t - 3.85) / 0.63)
            cursor.x += CGFloat(speed * (1 - ease((t - 5.88) / 0.58))) * 40 / CGFloat(hz)
            switch next {
            case 414: motion.performAntic(.nibble)
            case 606: motion.performAntic(.scratch)
            case 914: motion.performAntic(.bath)
            case 1172: motion.performAntic(.poop)
            default: break
            }
            motion.update(pointer: cursor, frame: screen, scale: size, time: Double(t), reduced: false)
            clean(t)
            if next < 414 { distance = (motion.feet.x - origin.x - 58) / 40 }
            next += 1
        }
        let t = Float(seconds)
        let drift = CGFloat(ease(t / 6.5))
        let pan = max(0, distance - 0.93 * drift) + 0.564 * CGFloat(ease((t - 9.64) / 0.65))
        let center = (motion.feet.x - origin.x - 58) / 40 - pan - 0.364 + 0.31 * CGFloat(ease((t - 18.65) / 0.83))
        let marker = CGPoint(x: (cursor.x - motion.feet.x) / 40, y: (cursor.y - motion.feet.y) / 40 - 0.01)
        let bite = t >= 6.67 && t < 9.81
        let z: CGFloat = 2.32
        var pose = motion.pose
        if deposited == motion.playID {
            pose.trails = .zero
            pose.pile = 0
        }
        return Shot(
            pose: pose, portrait: false, offset: center, zoom: z, focus: 1.422,
            tilt: 0.185, marker: bite ? marker : nil, pan: pan, mark: mark, tool: tool)
    }
}

private enum ExportError: Error { case video, buffer, encode, path }

private final class Movie {
    let writer: AVAssetWriter
    let track: AVAssetWriterInput
    let output: AVAssetWriterInputPixelBufferAdaptor
    let rate: Int
    init(_ url: URL, _ width: Int, _ height: Int, _ fps: Int) throws {
        rate = fps
        writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000, AVVideoExpectedSourceFrameRateKey: fps,
            ],
        ]
        track = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        output = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: track,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            ])
        writer.add(track)
        guard writer.startWriting() else { throw writer.error ?? ExportError.video }
        writer.startSession(atSourceTime: .zero)
    }
    func append(_ image: CGImage, index: Int) throws {
        while !track.isReadyForMoreMediaData {
            guard writer.status == .writing else { throw writer.error ?? ExportError.video }
            Thread.sleep(forTimeInterval: 0.002)
        }
        var buffer: CVPixelBuffer?
        guard let pool = output.pixelBufferPool,
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer
        else { throw ExportError.buffer }
        CVPixelBufferLockBaseAddress(buffer, [])
        do {
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            guard
                let c = CGContext(
                    data: CVPixelBufferGetBaseAddress(buffer), width: image.width, height: image.height,
                    bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: format)
            else { throw ExportError.buffer }
            c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        let time = CMTime(value: CMTimeValue(index), timescale: CMTimeScale(rate))
        guard output.append(buffer, withPresentationTime: time) else { throw writer.error ?? ExportError.encode }
    }
    func finish() throws {
        track.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        guard writer.status == .completed else { throw writer.error ?? ExportError.encode }
    }
}

@main
struct Preview {
    static func main() throws {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        guard ["mp4", "png", "gif"].contains(url.pathExtension) else { throw ExportError.path }
        let renderer = try Renderer()
        if CommandLine.arguments.contains("--heist") {
            guard url.pathExtension == "mp4" else { throw ExportError.path }
            try heist(url, renderer)
            return
        }
        if CommandLine.arguments.contains("--mischief") {
            guard url.pathExtension == "mp4" else { throw ExportError.path }
            try mischief(url, renderer)
            return
        }
        if CommandLine.arguments.contains("--bill") {
            guard url.pathExtension == "mp4" else { throw ExportError.path }
            try bill(url, renderer)
            return
        }
        if CommandLine.arguments.contains("--ducky") {
            guard url.pathExtension == "mp4" else { throw ExportError.path }
            try ducky(url, renderer)
            return
        }
        if CommandLine.arguments.contains("--review") {
            guard url.pathExtension == "mp4" else { throw ExportError.path }
            try review(url, renderer)
            return
        }
        if CommandLine.arguments.contains("--kittens") {
            guard url.pathExtension == "mp4" else { throw ExportError.path }
            try kittens(url, renderer)
            return
        }
        var animation = Performance()
        let portrait = animation.portrait(0.11).photo(renderer, Studio.backdrop(1280, 1024, portrait: true))
        let png = url.deletingPathExtension().appendingPathExtension("png")
        try save(portrait, png)
        if url.pathExtension == "png" { return }

        var still = Performance()
        let side = still.profile(2.13).photo(renderer, Studio.backdrop(832, 960, portrait: false))
        let label = url.deletingPathExtension().lastPathComponent + "-Profile.png"
        try save(side, url.deletingLastPathComponent().appendingPathComponent(label))
        var sitting = Performance()
        let gif = url.pathExtension == "gif"
        let width = gif ? 640 : 1280
        let height = gif ? 400 : 800
        let fps = gif ? 20 : 60
        let first = Studio.backdrop(width, height, portrait: true)
        let second = Studio.backdrop(width, height, portrait: false)
        if !gif {
            let gait = url.deletingLastPathComponent().appendingPathComponent(
                url.deletingPathExtension().lastPathComponent + "-Gaits.mp4")
            try gaitStudy(gait, renderer, second)
        }
        let count = 32 * fps
        let raw = url.deletingLastPathComponent().appendingPathComponent(
            ".\(UUID().uuidString).\(url.pathExtension)")
        defer { try? FileManager.default.removeItem(at: raw) }
        let movie = gif ? nil : try Movie(raw, width, height, fps)
        let loop =
            gif ? CGImageDestinationCreateWithURL(raw as CFURL, "com.compuserve.gif" as CFString, count, nil) : nil
        if let loop {
            CGImageDestinationSetProperties(
                loop, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        }
        for i in 0..<count {
            try autoreleasepool {
                let elapsed = Double(i) / Double(fps)
                let close = elapsed < 2
                let shot: Shot
                if close {
                    shot = animation.portrait(Float(elapsed))
                } else if elapsed < 5 {
                    shot = sitting.profile(elapsed - 2)
                } else {
                    shot = animation.scene(elapsed - 5)
                }
                let frame = shot.photo(renderer, close ? first : second)
                if let loop {
                    CGImageDestinationAddImage(
                        loop, frame,
                        [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / Double(fps)]]
                            as CFDictionary)
                } else {
                    try movie?.append(frame, index: i)
                }
            }
        }
        if let loop { guard CGImageDestinationFinalize(loop) else { throw ExportError.encode } }
        try movie?.finish()
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: raw)
        } else {
            try FileManager.default.moveItem(at: raw, to: url)
        }
    }

    // Simulate at 120 Hz and play back at 60. Every slow-motion frame is a
    // fresh pose from the same pointer tracking and dynamics as the app.
    static func gaitStudy(_ url: URL, _ renderer: Renderer, _ background: CGImage) throws {
        let raw = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: raw) }
        let movie = try Movie(raw, 1280, 800, 60)
        var m = Motion(spontaneous: false)
        var cursor = CGPoint(x: 450, y: 500)
        let field = CGRect(x: 0, y: 0, width: 4800, height: 1080)
        for i in 0..<780 {
            try autoreleasepool {
                let t = Float(i) / 120
                let speed = 1.71 + 3.21 * ease((t - 2.3) / 0.55) + 6.69 * ease((t - 4.12) / 0.65)
                cursor.x += CGFloat(speed / 3)
                m.update(pointer: cursor, frame: field, scale: 1, time: Double(t), reduced: false)
                if i < 60 { return }
                var view = m.pose
                view.yaw -= 0.73 * (1 - ease((t - 0.86) / 1.31))
                let travel = (m.feet.x - 450) / 40
                let shot = Shot(
                    pose: view, portrait: false, offset: 0.49, zoom: 2.34, focus: 1.501,
                    tilt: 0.092, pan: travel)
                try movie.append(shot.photo(renderer, background), index: i - 60)
            }
        }
        try movie.finish()
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: raw)
        } else {
            try FileManager.default.moveItem(at: raw, to: url)
        }
    }

    static func save(_ frame: CGImage, _ path: URL) throws {
        guard let data = NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:]) else {
            throw ExportError.path
        }
        try data.write(to: path, options: .atomic)
    }
}

extension Preview {
    // Rehearse selected meetings with the live rigs. Skip the long wait
    // before Amélia approaches the sleeping kitten.
    static func kittens(_ url: URL, _ r: Renderer) throws {
        let width = 960
        let height = 600
        let bg = Studio.backdrop(width, height, portrait: true)
        func photo(_ world: Rehearsal, zoom: CGFloat = 1.9, center: CGFloat? = nil) -> CGImage {
            let unit = CGFloat(height) / (2 * zoom)
            let middle = center ?? world.frame.midX
            let cam = Camera()
            return raster(width, height) { c in
                c.draw(bg, in: CGRect(x: 0, y: 0, width: width, height: height))
                let cFeet = world.cat.feet
                let aFeet = world.cats.herMotion.feet
                let dist = Float((aFeet.x - cFeet.x) / 40)
                if let m = world.cats.meeting, m.shareCanvas && abs(dist) < 2.5 {
                    let image = r.snapshot(
                        world.cat.pose, width: 1520, height: 840, camera: cam,
                        companion: CompanionDraw(pose: world.cats.herMotion.pose, separation: dist))
                    let x = CGFloat(width) / 2 + unit * ((cFeet.x + aFeet.x) / 2 - middle) / 40
                    let y = CGFloat(height) * 0.17 + unit * (cFeet.y - world.floor.y) / 40
                    c.draw(
                        image,
                        in: CGRect(x: x - unit * 3.8, y: y - unit * 0.61, width: unit * 7.6, height: unit * 4.2))
                    return
                }
                var cats = [world.cat, world.cats.herMotion]
                if world.cats.meeting?.behind == true { cats.reverse() }
                for cat in cats {
                    let x = CGFloat(width) / 2 + unit * (cat.feet.x - middle) / 40
                    let y = CGFloat(height) * 0.17 + unit * (cat.feet.y - world.floor.y) / 40
                    let u = unit * (cat.pose.amelia ? 0.923 : 1)
                    let image = r.snapshot(cat.pose, width: 1520, height: 840, camera: cam)
                    c.interpolationQuality = .high
                    c.draw(image, in: CGRect(x: x - u * 3.8, y: y - u * 0.61, width: u * 7.6, height: u * 4.2))
                }
            }
        }

        var portrait = Performance().portrait(0.11)
        portrait.pose.amelia = true
        portrait.pose.tilt = 0.282
        let base = url.deletingLastPathComponent()
        try save(
            portrait.photo(r, Studio.backdrop(1280, 1024, portrait: true)),
            base.appendingPathComponent("Amelia.png"))
        let movie = try Movie(url, width, height, 30)
        var index = 0
        let takes: [(Routine, Double)] = [
            (.kiss, 5.4), (.cheeks, 4.8), (.ears, 5.6), (.bow, 10), (.wrestle, 5.5),
            (.moonlight, 21.6), (.nest, 10.2),
        ]
        for (scene, duration) in takes {
            var w = Rehearsal()
            w.stage(scene)
            while let m = w.cats.meeting, scene == .moonlight ? m.circles == 0 : !m.settled, w.clock < 250 {
                w.advance(1 / 30)
            }
            var middle = w.frame.midX
            for j in 0..<Int(duration * 30) {
                try autoreleasepool {
                    let time = Float(j) / 30
                    let zoom: CGFloat
                    if scene == .bow {
                        middle += ((w.cat.feet.x + w.cats.herMotion.feet.x) / 2 - middle) * 0.18
                        let span = abs(w.cat.feet.x - w.cats.herMotion.feet.x) / 40
                        zoom = max(2.03 + 1.19 * CGFloat(window(time, 1.0, 9.33, 1.11)), (span + 6.4) / 3.2)
                    } else if scene == .nest {
                        zoom = 1.92 - 0.295 * CGFloat(ease((time - 0.44) / 3.04))
                    } else {
                        if scene == .moonlight { middle = w.frame.midX - 23 }
                        zoom = scene == .moonlight ? 1.95 : 1.94
                    }
                    let image = photo(w, zoom: zoom, center: middle)
                    if scene == .kiss && j == 46 {
                        try save(image, base.appendingPathComponent("Touch-Noses.png"))
                    }
                    if scene == .nest && j == 185 {
                        try save(image, base.appendingPathComponent("Caldas-and-Amelia.png"))
                    }
                    try movie.append(image, index: index)
                    index += 1
                    w.advance(1 / 30)
                }
            }
        }
        try movie.finish()
    }

    // Render the same two overlays used on the desktop, including their depth
    // order. Keep the ground marks stationary so sliding is easy to see.
    static func review(_ url: URL, _ renderer: Renderer) throws {
        let fish = try FinRenderer(device: renderer.gpu)
        let fps = 15
        let movie = try Movie(url, 720, 320, fps)
        let root = url.deletingPathExtension()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var index = 0
        var chapters = ""
        for (number, scene) in Routine.allCases.enumerated() {
            var w = Rehearsal()
            w.cats.automatic = false
            w.cats.request(scene)
            let start = index
            var after = 0
            var log = ""
            for frame in 0..<5400 {
                for _ in 0..<4 { w.advance(1 / 60) }
                let m = w.cats.meeting
                if m == nil { after += 1 }
                let him = w.cat
                let her = w.cats.herMotion
                let gap = Float((her.feet.x - him.feet.x) / 40)
                let t = m?.elapsed ?? -1
                let wide = [.chase, .bow, .zoom, .hide].contains(scene)
                let factor: CGFloat = wide ? 0.68 : scene.needsWindow || scene.needsFish ? 0.73 : 1.39
                let cx = w.frame.midX + (wide ? 0 : 0.025 * w.frame.width)
                let y: CGFloat = 36
                func x(_ v: CGFloat) -> CGFloat { 360 + (v - cx) * factor }
                func height(_ v: CGFloat) -> CGFloat { y + (v - w.floor.y) * factor }
                func measure(_ cat: Motion) -> [Float] {
                    let p = cat.pose
                    let size: Float = p.amelia ? 0.923 : 1
                    let joints = p.skeleton()
                    let origin = V(Float(cat.feet.x / 40), Float(cat.feet.y / 40), 0)
                    var values = [origin.x, origin.y, p.yaw, p.run, p.lie, p.sit]
                    for part in [Part.head, .bib, .hip, .pawL, .pawR, .footL, .footR] {
                        let pos = origin + size * point(joints[part.rawValue], .zero)
                        values += [pos.x, pos.y, pos.z]
                    }
                    return values
                }
                let values = [t, m?.circles ?? 0] + measure(him) + measure(her)
                log += values.map { String($0) }.joined(separator: " ") + "\n"
                try autoreleasepool {
                    let image = raster(720, 320) { c in
                        c.setFillColor(CGColor(red: 0.19, green: 0.245, blue: 0.31, alpha: 1))
                        c.fill(CGRect(x: 0, y: 0, width: 720, height: 320))
                        c.setFillColor(CGColor(gray: 0.68, alpha: 0.58))
                        for i in -16...16 {
                            c.fill(CGRect(x: x(cx + CGFloat(i) * 40), y: y - 12, width: 1, height: 7))
                        }
                        if scene.needsWindow {
                            c.fill(
                                CGRect(
                                    x: x(w.shelf.left) - 30, y: height(w.shelf.y) - 5,
                                    width: (w.shelf.right - w.shelf.left) * factor + 60, height: 4))
                        }
                        func draw(_ cat: Motion, _ partner: CompanionDraw? = nil) {
                            let u = factor * (cat.pose.amelia ? 0.923 : 1)
                            let mid = partner == nil ? cat.feet.x : (him.feet.x + her.feet.x) / 2
                            let shot = renderer.snapshot(
                                cat.pose, width: 456, height: 252, panelWidth: 304, companion: partner)
                            c.draw(
                                shot,
                                in: CGRect(
                                    x: x(mid) - 152 * u, y: height(cat.feet.y) - 24 * u, width: 304 * u,
                                    height: 168 * u))
                        }
                        if m?.shareCanvas == true && abs(gap) < 2.5 && abs(him.feet.y - her.feet.y) < 1 {
                            draw(him, CompanionDraw(pose: her.pose, separation: gap))
                        } else if m?.behind == true {
                            draw(her)
                            draw(him)
                        } else {
                            draw(him)
                            draw(her)
                        }
                        if scene.needsFish {
                            c.draw(
                                fish.snapshot(w.fish.pose, width: 237, height: 192),
                                in: CGRect(
                                    x: x(w.fish.center.x) - 79 * factor, y: height(w.fish.center.y) - 63.8 * factor,
                                    width: 158 * factor, height: 127.6 * factor))
                        }
                        let line = "\(number+1)   \(scene.title)"
                        NSGraphicsContext.saveGraphicsState()
                        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
                        (line as NSString).draw(
                            at: CGPoint(x: 18, y: 283),
                            withAttributes: [
                                .font: NSFont.systemFont(ofSize: 19, weight: .medium),
                                .foregroundColor: NSColor.white,
                            ])
                        NSGraphicsContext.restoreGraphicsState()
                    }
                    try movie.append(image, index: index)
                    index += 1
                }
                if after >= fps * 2 { break }
                if frame == 5399 { throw ExportError.encode }
            }
            try log.write(to: root.appendingPathComponent("\(number).txt"), atomically: true, encoding: .utf8)
            chapters += "\(start) \(index) \(scene.rawValue)\n"
            try chapters.write(to: root.appendingPathComponent("frames.txt"), atomically: true, encoding: .utf8)
        }
        try movie.finish()
    }
}

extension Preview {
    // Shoot the same poses from multiple angles so the tip and hinge stay visible.
    static func heist(_ url: URL, _ renderer: Renderer) throws {
        let width = 1280, height = 720
        let bg = Studio.backdrop(width, height, portrait: true)
        let movie = try Movie(url, width, height, 30)
        let frame = CGRect(x: 0, y: 0, width: 836, height: 415)
        var run = HeistRehearsal(frame: frame, scale: 1, pointer: CGPoint(x: 408, y: 246),
                                  amelia: true, chase: true)
        var index = 0
        while !run.game.finished && index < 520 {
            try autoreleasepool {
                run.step(1 / 30)
                let shot = raster(width, height) { c in
                    c.interpolationQuality = .high
                    c.draw(bg, in: CGRect(x: 0, y: 0, width: width, height: height))
                    c.translateBy(x: 640 - 1.59 * frame.midX, y: 92)
                    c.scaleBy(x: 1.59, y: 1.59)
                    for cat in [run.him, run.her] {
                        let s: Float = cat.pose.amelia ? 0.923 : 1
                        let camera = Camera(halfWidth: 3.8 / s, halfHeight: 2.1 / s, center: 1.49 / s)
                        let img = renderer.snapshot(cat.pose, width: 912, height: 504, camera: camera)
                        c.draw(img, in: CGRect(x: cat.feet.x - 152, y: cat.feet.y - 24, width: 304, height: 168))
                    }
                    c.translateBy(x: run.arrow.x, y: run.arrow.y)
                    PrankArt.pointer.draw(c, age: 0, direction: 1)
                }
                if run.game.phase == .steal && run.game.elapsed >= 0.19 && run.game.elapsed < 0.22 {
                    try save(shot, url.deletingPathExtension().appendingPathExtension("png"))
                }
                try movie.append(shot, index: index)
                index += 1
            }
        }
        try movie.finish()
        print("Rendered \(index) frames")
    }


    // This preview draws its own window and pointer and never touches the real desktop.
    static func mischief(_ url: URL, _ renderer: Renderer) throws {
        let duck = try GridRenderer<DuckPose>(device: renderer.gpu)
        let width = 1280, height = 720
        let bg = Studio.backdrop(width, height, portrait: true)
        let movie = try Movie(url, width, height, 30)
        let frame = CGRect(x: 0, y: 0, width: 832, height: 450)
        let pointer = CGPoint(x: 480, y: 237)
        let edge = WindowBite(id: 1, point: CGPoint(x: 471, y: 239), inward: 1)
        let box = CGRect(x: 471, y: 97, width: 300, height: 242)
        let sample = raster(600, 484) { c in
            c.scaleBy(x: 2, y: 2)
            let window = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 300, height: 242),
                                cornerWidth: 10, cornerHeight: 10, transform: nil)
            c.paint(window, color(0xfffbf2))
            for (i, ink) in [0xf36053, 0xffbf45, 0x63c850].enumerated() {
                c.paint(oval(CGFloat(14 + i * 12), 228, 8, 8), color(ink))
            }
            for (i, ink) in [0x5c71bb, 0xd77056, 0x379e8a, 0x9b71aa].enumerated() {
                let y = CGFloat(30 + i * 49)
                c.paint(oval(34, y, 31, 31), color(ink))
                for (line, width) in [146, 212].enumerated() {
                    c.setFillColor(color(line == 0 ? 0xddd6d4 : 0xab999b))
                    c.fill(CGRect(x: 64, y: y + CGFloat(line * 10 - 6), width: CGFloat(width), height: 5))
                }
            }
        }
        let patch = edge.crop(1)
        let piece = sample.cropping(to: CGRect(x: 0, y: 2 * (box.maxY - patch.maxY),
                                              width: patch.width * 2, height: patch.height * 2))!
        var index = 0
        for scene in 0..<3 {
            var bird = Ducky()
            var path = Errand(now: 0, frame: frame, scale: 1, pointer: pointer,
                              bite: scene == 1 ? edge : nil)
            var sneeze = CGPoint.zero
            var caught: CGPoint?
            if scene == 2 { bird.request(.sneeze) }
            for i in 0..<[273, 443, 83][scene] {
                try autoreleasepool {
                    let t = Double(i) / 30
                    let flight = scene == 2 || caught != nil ? nil : path.steer(now: t, duck: bird)
                    bird.step(now: t, frame: frame, scale: 1, pointer: pointer,
                              touched: false, caldas: nil, amelia: nil, fish: nil, canChase: false,
                              reduced: false, errand: flight)
                    let age = t - (path.contact ?? 100)
                    let grip = path.bill(bird.feet)
                    var cargo: CGPoint?
                    if scene == 1 && age >= 0 {
                        let p = edge.carry(bill: grip, feet: bird.feet, frame: frame, scale: 1, age: age)
                        if age >= 10 && caught == nil { caught = p }
                        if let caught {
                            cargo = edge.returning(from: caught, scale: 1, elapsed: age - 10)
                        } else { cargo = p }
                    }
                    if scene == 2 && i == 34 {
                        sneeze = CGPoint(x: bird.feet.x + CGFloat(sin(bird.pose.yaw + bird.pose.glance))*36,
                                         y: bird.feet.y + 25)
                    }
                    let shot = raster(width, height) { c in
                        c.interpolationQuality = .high
                        c.draw(bg, in: CGRect(x: 0, y: 0, width: width, height: height))
                        c.translateBy(x: 16, y: 22)
                        c.scaleBy(x: 1.5, y: 1.5)
                        func draw(_ art: PrankArt, _ p: CGPoint, _ time: Double) {
                            c.saveGState()
                            c.translateBy(x: p.x, y: p.y)
                            if art == .bite || art == .chip {
                                PrankArt.windowPiece(c, image: piece, side: 1, carried: art == .chip)
                            } else { art.draw(c, age: time, direction: 1) }
                            c.restoreGState()
                        }
                        if scene == 1 {
                            c.draw(sample, in: box)
                            if cargo != nil { draw(.bite, edge.point, 0) }
                        }
                        let img = duck.snapshot(bird.pose, width: 462, height: 408)
                        c.draw(img, in: CGRect(x: bird.feet.x - 77, y: bird.feet.y - 14, width: 154, height: 136))
                        if scene == 0 { draw(.pointer, age < 0 ? pointer : grip, 0) }
                        if let cargo { draw(.chip, CGPoint(x: cargo.x - 56, y: cargo.y), 0) }
                        if scene == 1 && age > 9.48 {
                            let target = caught ?? cargo ?? pointer
                            let u = CGFloat(ease(Float((age - 9.48) / 0.52)))
                            draw(.pointer, CGPoint(x: 90 + (target.x - 90) * u, y: 20 + (target.y - 20) * u), 0)
                        }
                        if scene == 2 && i >= 34 && t < 2.4 { draw(.sneeze, sneeze, t - 1.11) }
                    }
                    if scene == 1 && i == 115 {
                        try save(shot, url.deletingPathExtension().appendingPathExtension("png"))
                    }
                    try movie.append(shot, index: index)
                    index += 1
                }
            }
        }
        try movie.finish()
    }

    static func bill(_ url: URL, _ renderer: Renderer) throws {
        let duck = try GridRenderer<DuckPose>(device: renderer.gpu)
        let width = 1280, height = 720
        let bg = Studio.backdrop(width, height, portrait: true)
        let movie = try Movie(url, width, height, 30)
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 600)
        var index = 0
        let shots: [(DuckTrick, Int, Float)] = [
            (.squeak, 54, 0), (.pea, 93, 1.12), (.nibble, 70, 0.28),
            (.sneeze, 79, -0.38), (.pea, 92, 0.1), (.yawn, 120, 0.32),
        ]
        for (trick, count, angle) in shots {
            var bird = Ducky()
            bird.request(trick)
            for i in 0..<count {
                try autoreleasepool {
                    let t = Double(i) / 30
                    bird.step(now: t, frame: frame, scale: 1, pointer: CGPoint(x: 173, y: 62),
                              touched: false, caldas: nil, amelia: nil, fish: nil, canChase: false, reduced: false)
                    var pose = bird.pose
                    pose.yaw += angle
                    let shot = raster(width, height) { c in
                        c.interpolationQuality = .high
                        c.draw(bg, in: CGRect(x: 0, y: 0, width: width, height: height))
                        let img = duck.snapshot(pose, width: 1540, height: 1360)
                        let pan = CGFloat(21 * sin(angle))
                        let zoom: CGFloat = trick == .pea ? 8.2 : 8.95
                        c.translateBy(x: 640, y: 360)
                        c.scaleBy(x: zoom, y: zoom)
                        c.draw(img, in: CGRect(x: -77 - pan, y: -75, width: 154, height: 136))
                    }
                    if index == 27 {
                        try save(shot, url.deletingPathExtension().appendingPathExtension("png"))
                    }
                    try movie.append(shot, index: index)
                    index += 1
                }
            }
        }
        try movie.finish()
    }

    static func ducky(_ url: URL, _ renderer: Renderer) throws {
        let duck = try GridRenderer<DuckPose>(device: renderer.gpu)
        let fins = try FinRenderer(device: renderer.gpu)
        let width = 1280, height = 720
        let bg = Studio.backdrop(width, height, portrait: false)
        let movie = try Movie(url, width, height, 30)
        var index = 0
        let frame = CGRect(x: 0, y: 0, width: 828, height: 372)
        let pointer = CGPoint(x: 217, y: 92)
        let floor = Perch.floor(frame, 1)
        for (trick, count) in [(DuckTrick.squeak, 50), (.waddle, 96), (.shake, 82), (.pea, 85),
                               (.balance, 88), (.ball, 121), (.parade, 86), (.kittens, 117),
                               (.fish, 130), (.dance, 82), (.nap, 68)] {
            var bird = Ducky(), fish = Finnegan()
            var him = Motion(), her = Motion(amelia: true)
            var first = Wander(), second = Wander(startingFraction: 0.64, cautious: true)
            for i in 0..<count {
                try autoreleasepool {
                    let t = Double(i) / 30
                    let pair = trick == .kittens
                    if i == 1 { bird.request(trick) }
                    bird.step(now: t, frame: frame, scale: 1, pointer: pointer, touched: false,
                              caldas: pair ? him.feet : nil, amelia: pair ? her.feet : nil,
                              fish: trick == .fish ? fish.center : nil, canChase: true, reduced: false)
                    if pair {
                        let a = bird.escape(for: him.feet, other: her.feet, floor: floor)
                        let b = bird.escape(for: her.feet, other: him.feet, floor: floor)
                        let one = first.update(frame: frame, scale: 1, ledges: [], now: t, busy: false,
                                               touching: false, reduced: false, meeting: a)
                        let two = second.update(frame: frame, scale: 1, ledges: [], now: t, busy: false,
                                                touching: false, reduced: false, meeting: b)
                        him.update(pointer: pointer, frame: frame, scale: 1, time: t, reduced: false, route: one)
                        her.update(pointer: pointer, frame: frame, scale: 1, time: t, reduced: false, route: two)
                    }
                    if trick == .fish {
                        let chest = CGPoint(x: bird.feet.x, y: bird.feet.y + 52)
                        _ = fish.step(now: t, frame: frame, scale: 1, pointer: pointer, cat: nil,
                                      duck: chest, reduced: false)
                    }
                    let wide = pair || trick == .fish
                    let scale: CGFloat = wide ? 1.55 : (trick == .parade || trick == .hop ? 5.1 : 5.6)
                    let cx = wide ? frame.midX : bird.feet.x
                    let shot = raster(width, height) { c in
                        c.interpolationQuality = .high
                        let pan = wide ? 0 : cx * scale
                        c.draw(bg, in: CGRect(x: -pan, y: 0, width: CGFloat(width * 8), height: CGFloat(height)))
                        c.translateBy(x: 640 - cx * scale, y: pair ? 187 : 88)
                        c.scaleBy(x: scale, y: scale)
                        if pair {
                            for cat in [him, her] {
                                let img = renderer.snapshot(cat.pose, width: 912, height: 504)
                                c.draw(img, in: CGRect(x: cat.feet.x - 152, y: cat.feet.y - 24,
                                                      width: 304, height: 168))
                            }
                        }
                        if trick == .fish {
                            let img = fins.snapshot(fish.pose, width: 474, height: 383)
                            c.draw(img, in: CGRect(x: fish.center.x - 79, y: fish.center.y - 63.8,
                                                  width: 158, height: 127.6))
                        }
                        let image = duck.snapshot(bird.pose, width: 1232, height: 1088)
                        c.draw(image, in: CGRect(x: bird.feet.x - 77, y: bird.feet.y - 14, width: 154, height: 136))
                    }
                    if trick == .parade && i == 16 {
                        try save(shot, url.deletingPathExtension().appendingPathExtension("png"))
                    }
                    try movie.append(shot, index: index)
                    index += 1
                }
            }
        }
        try movie.finish()
    }
}
