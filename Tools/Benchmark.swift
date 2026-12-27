import Foundation
import Metal

@main struct Benchmark {
    static func main() throws {
        let r = try Renderer()
        let bytes = [r.mesh, r.indices, r.strands, r.ribbons].reduce(0) { $0 + $1.length }
        print(r.gpu.name, r.hairCount, "strands,", bytes, "geometry bytes,", r.samples, "samples per pixel")
        let frame = CGRect(x: 0, y: 0, width: 4800, height: 1080)
        for speed in [0.0, 68, 196, 468] {
            var m = Motion(spontaneous: false)
            let d = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: 1216, height: 672, mipmapped: false)
            d.storageMode = .private
            d.usage = .renderTarget
            let target = r.gpu.makeTexture(descriptor: d)!
            var times = [Double]()
            for i in 0..<300 {
                autoreleasepool {
                    let t = Double(i) / 60
                    m.update(
                        pointer: CGPoint(x: 670 + t * speed, y: 500), frame: frame, scale: 1, time: t,
                        reduced: false)
                    guard let cmd = r.draw(m.pose, to: target) else { fatalError("Metal submission failed") }
                    if i >= 60 { times.append((cmd.gpuEndTime - cmd.gpuStartTime) * 1000) }
                }
            }
            times.sort()
            print(speed, "pt/s", String(format: "median %.3f ms, p95 %.3f ms GPU", times[120], times[228]))
        }
    }
}
