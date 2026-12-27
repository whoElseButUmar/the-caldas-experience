import AppKit

@main struct Art {
    static func main() throws {
        let r = try Renderer()
        print("Fur", r.hairCount, "triangles", r.indexCount / 3)
        let dir = URL(fileURLWithPath: CommandLine.arguments[1])
        func save(_ img: CGImage, _ name: String) throws {
            try NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(
                to: dir.appendingPathComponent(name + ".png"))
        }
        let close = r.snapshot(
            Pose(yaw: 0.12, turn: -0.032, pitch: -0.061, tilt: 0.346, gaze: V(-0.05, 0.015, 0), lid: 0.085),
            width: 880, height: 880, camera: Camera(halfWidth: 1.09, halfHeight: 1.09, tilt: 0.1, center: 2.28))
        try save(close, "close")
        let icons = dir.appendingPathComponent("Caldas.iconset")
        try FileManager.default.createDirectory(at: icons, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "")
                let n = size * scale
                let icon = raster(n, n) { c in
                    c.scaleBy(x: CGFloat(n) / 128, y: CGFloat(n) / 128)
                    let tile = CGPath(
                        roundedRect: CGRect(x: 12, y: 12, width: 104, height: 104), cornerWidth: 24,
                        cornerHeight: 24, transform: nil)
                    c.setShadow(offset: CGSize(width: 0, height: -1.5), blur: 3, color: color(0x273541, 0.26))
                    c.paint(tile, color(0x96c8bc))
                    c.setShadow(offset: .zero, blur: 0, color: nil)
                    c.gradient(tile, color(0xc4f1ea), color(0x729dd2))
                    c.line(tile, color(0xffffff, 0.5), 1)
                    c.addPath(tile)
                    c.clip()
                    c.interpolationQuality = .high
                    c.draw(close, in: CGRect(x: 1, y: 5, width: 126, height: 126))
                }
                try save(icon, "Caldas.iconset/" + name)
            }
        }
    }
}
