import AppKit

func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
        blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ angle: CGFloat = 0) -> CGPath {
    var transform = CGAffineTransform(translationX: x, y: y).rotated(by: angle)
    return CGPath(ellipseIn: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), transform: &transform)
}

func curve(_ points: [CGFloat], close: Bool = true) -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: points[0], y: points[1]))
    for i in stride(from: 2, to: points.count, by: 6) {
        path.addCurve(
            to: CGPoint(x: points[i + 4], y: points[i + 5]),
            control1: CGPoint(x: points[i], y: points[i + 1]),
            control2: CGPoint(x: points[i + 2], y: points[i + 3]))
    }
    if close { path.closeSubpath() }
    return path
}

extension CGContext {
    func paint(_ path: CGPath, _ ink: CGColor) {
        addPath(path)
        setFillColor(ink)
        fillPath()
    }

    func line(_ path: CGPath, _ ink: CGColor, _ width: CGFloat) {
        addPath(path)
        setStrokeColor(ink)
        setLineWidth(width)
        setLineCap(.round)
        setLineJoin(.round)
        strokePath()
    }

    func gradient(_ path: CGPath, _ top: CGColor, _ bottom: CGColor) {
        let rect = path.boundingBoxOfPath
        saveGState()
        addPath(path)
        clip()
        let ramp = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
            colors: [top, bottom] as CFArray, locations: nil)!
        drawLinearGradient(
            ramp, start: CGPoint(x: rect.midX, y: rect.maxY),
            end: CGPoint(x: rect.midX, y: rect.minY), options: [])
        restoreGState()
    }
}

func raster(_ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let c = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(c)
    return c.makeImage()!
}
