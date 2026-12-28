import AppKit

// Render the live poses at the entry, contact, follow-through and exit of each trick.
@main struct DuckReview {
    static func main() throws {
        let renderer = try GridRenderer<DuckPose>(device: MTLCreateSystemDefaultDevice()!)
        let frame = CGRect(x: 0, y: 0, width: 1300, height: 640)
        let dir = URL(fileURLWithPath: ".build")
        var clips = 0
        var count = 0
        for (index, action) in DuckTrick.allCases.enumerated() {
            var bird = Ducky()
            let moments = times(action)
            var next = 0
            let name = "\(index)-\(action)"
            let image = raster(moments.count * 187, 165) { c in
                c.setFillColor(CGColor(red: 0.19, green: 0.25, blue: 0.31, alpha: 1))
                c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
                for i in 0...Int((moments.last! + 0.2) * 30) {
                    if i == 1 { bird.request(action) }
                    let t = Double(i) / 30
                    bird.step(now: t, frame: frame, scale: 1, pointer: CGPoint(x: 215, y: 74),
                              touched: false, caldas: CGPoint(x: 482, y: 6), amelia: nil,
                              fish: CGPoint(x: 633, y: 298), canChase: true, reduced: false, finSpread: 0.84)
                    let show = next < moments.count && t >= moments[next]
                    if !show && i % 3 != 0 { continue }
                    autoreleasepool {
                        let side = show ? 3 : 2
                        let shot = renderer.snapshot(bird.pose, width: side * 154, height: side * 136)
                        count += 1
                        let raw = shot.dataProvider!.data!
                        let bytes = CFDataGetBytePtr(raw)!
                        let last = shot.height - 1
                        let cropped = withExtendedLifetime(raw) {
                            (0..<shot.width).contains { x in
                                bytes[4 * x + 3] > 90 || bytes[last * shot.bytesPerRow + 4 * x + 3] > 90
                            } || (0..<shot.height).contains { y in
                                bytes[y * shot.bytesPerRow + 3] > 90 ||
                                bytes[y * shot.bytesPerRow + 4 * shot.width - 1] > 90
                            }
                        }
                        if cropped {
                            print("Edge contact in \(name), frame \(i)")
                            clips += 1
                        }
                        if show {
                            c.draw(shot, in: CGRect(x: next * 187, y: 0, width: 187, height: 165))
                            next += 1
                        }
                    }
                }
            }
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(
                to: dir.appendingPathComponent("ducky-\(index).png"))
            print(name)
        }
        print("Checked \(count) Ducky frames, \(clips) with edge contact")
        if clips > 0 { exit(1) }
    }

    private static func times(_ action: DuckTrick) -> [Double] {
        switch action {
        case .hop: return [0.23, 0.52, 0.77, 1.21, 1.88, 2.2]
        case .pea: return [0.6, 1, 1.38, 1.75, 1.94, 2.15]
        case .ball: return [0.4, 0.85, 1.2, 1.78, 2.7, 3.7]
        case .squeak, .sneeze: return [0.3, 0.67, 0.93, 1.18, 1.51, 1.96]
        case .waddle, .parade: return [0.3, 0.93, 1, 1.07, 1.15, 1.24]
        case .twirl: return [0.53, 0.98, 1.32, 1.64, 2.07, 2.66]
        case .fish, .line, .kittens, .echo: return [0.45, 0.93, 1.43, 2.3, 3.25, 4.6]
        default: return [0.28, 0.73, 1.18, 1.55, 2.03, 2.67]
        }
    }
}
