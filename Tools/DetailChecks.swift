import AppKit
import Metal

@main struct DetailChecks {
    static func main() throws {
        let cat = try Renderer()
        let fish = try FinRenderer(device: cat.gpu)
        let duck = try GridRenderer<DuckPose>(device: cat.gpu)
        print(cat.gpu.name, "GPU, median and 95th percentile in milliseconds")
        for scale: Double in [0.625, 1, 1.5, 2] {
            func target(_ width: Double, _ height: Double) -> MTLTexture {
                let d = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: .bgra8Unorm, width: Int(width.rounded()), height: Int(height.rounded()),
                    mipmapped: false)
                d.storageMode = .private
                d.usage = .renderTarget
                return cat.gpu.makeTexture(descriptor: d)!
            }
            let density = min(4, 1488 / (304 * scale))
            let kitten = target(304 * scale * density, 168 * scale * density)
            let betta = target(158 * scale * 3, 127.6 * scale * 3)
            let duckling = target(154 * scale * 3, 136 * scale * 3)
            let level = cat.coatDetail(panelWidth: 304 * scale)
            let fur = level.count(cat.hairCount) * level.triangles
            let fins = fish.detail(width: betta.width).count / 3
            let down = duck.detail(width: duckling.width).count / 3
            print(scale, "scale,", fur, "fur triangles,", fins, "fish triangles,", down, "duck triangles")
            var samples = Array(repeating: [Double](), count: 6)
            for i in 0..<210 {
                autoreleasepool {
                    let t = Float(i) / 30
                    let pose = Pose(t: t, yaw: 1.3 * sin(t), turn: 0.23 * cos(t))
                    let fin = FinPose(
                        time: t, phase: t * 6, effort: 0.5, yaw: -1.55 + 1.55 * cos(t), pitch: -0.21,
                        bank: sin(t) * 0.48)
                    // Alternate the order so neither renderer always runs first.
                    for j in 0...1 {
                        let k = (i + j) % 2
                        let x = cat.draw(pose, to: kitten, panelWidth: k == 0 ? 304 * scale : 608)!
                        let y = fish.draw(fin, to: betta, fullDetail: k == 1)!
                        let z = duck.draw(DuckPose(time: t, yaw: sin(t), step: t * 12, stride: 1, carry: 1),
                                          to: duckling, fullDetail: k == 1)!
                        precondition(x.status == .completed && y.status == .completed && z.status == .completed)
                        if i >= 30 {
                            samples[k].append((x.gpuEndTime - x.gpuStartTime) * 1000)
                            samples[k + 4].append((z.gpuEndTime - z.gpuStartTime) * 1000)
                            samples[k + 2].append((y.gpuEndTime - y.gpuStartTime) * 1000)
                        }
                    }
                }
            }
            for (i, label) in ["Cat sized", "Cat full", "Fish sized", "Fish full", "Duck sized", "Duck full"].enumerated() {
                let times = samples[i].sorted()
                print(label, String(format: "%.3f / %.3f", times[90], times[171]))
            }
        }
    }
}
