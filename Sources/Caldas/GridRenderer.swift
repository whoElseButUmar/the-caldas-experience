#if WINDOWS_PORT
import Foundation
#else
import Metal
import QuartzCore
#endif

protocol GridPose {
    static var size: CGSize { get }
    static var shader: String { get }
    static var vertex: String { get }
    static var fragment: String { get }
    static var parts: Int { get }
    static func fibers(_ tier: Int) -> Int
    // Both dimensions divide 960 so the vertex shader gets exact endpoints.
    static func resolution(_ part: Int, _ tier: Int) -> (Int, Int)
}

extension GridPose {
    static func fibers(_ tier: Int) -> Int { 0 }
}

#if !WINDOWS_PORT
final class GridRenderer<Frame: GridPose> {
    let gpu: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let state: MTLDepthStencilState
    private let grid: MTLBuffer
    private let levels: [Range<Int>]
    func detail(width: Int) -> Range<Int> {
        levels[width < 370 ? 0 : width < 600 ? 1 : width < 810 ? 2 : 3]
    }
    private var depth: MTLTexture?

    init(device: MTLDevice) throws {
        gpu = device
        let library = try device.makeLibrary(source: Frame.shader, options: nil)
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: Frame.vertex)
        d.fragmentFunction = library.makeFunction(name: Frame.fragment)
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        d.colorAttachments[0].isBlendingEnabled = true
        d.colorAttachments[0].sourceRGBBlendFactor = .one
        d.colorAttachments[0].sourceAlphaBlendFactor = .one
        d.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        d.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        d.depthAttachmentPixelFormat = .depth32Float
        pipeline = try device.makeRenderPipelineState(descriptor: d)
        let z = MTLDepthStencilDescriptor()
        z.depthCompareFunction = .less
        z.isDepthWriteEnabled = true
        // Encode each vertex directly in the index, eliminating a UV buffer.
        var indices = [UInt32]()
        var ranges = [Range<Int>]()
        for tier in 0..<4 {
            let start = indices.count
            for part in 0..<Frame.parts {
                let (cols, rows) = Frame.resolution(part, tier)
                let du = UInt32(960 / cols)
                let dv = UInt32(960 / rows) << 10
                for y in 0..<rows {
                    for x in 0..<cols {
                        let a = (UInt32(part) << 20) + UInt32(y) * dv + UInt32(x) * du
                        let b = a + du
                        indices += [a, b, a + dv, b, b + dv, a + dv]
                    }
                }
            }
            // Each down feather is a tapered triangle. A stable prefix keeps the
            // same roots when changing detail levels.
            let count = Frame.fibers(tier)
            for i in 0..<count {
                let base = 0x40000000 | UInt32(tier << 24) | UInt32(i << 2)
                indices += [base, base + 1, base + 2]
            }
            ranges.append(start..<indices.count)
        }
        levels = ranges
        guard let q = device.makeCommandQueue(), let s = device.makeDepthStencilState(descriptor: z),
            let b = device.makeBuffer(bytes: indices, length: indices.count * 4, options: [])
        else {
            throw CocoaError(.fileReadUnknown)
        }
        queue = q
        state = s
        grid = b
    }

    @discardableResult
    func draw(_ pose: Frame, to texture: MTLTexture, fullDetail: Bool = false, drawable: CAMetalDrawable? = nil)
        -> MTLCommandBuffer?
    {
        if depth?.width != texture.width || depth?.height != texture.height {
            let d = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .depth32Float, width: texture.width, height: texture.height, mipmapped: false)
            d.storageMode = gpu.supportsFamily(.apple1) ? .memoryless : .private
            d.usage = .renderTarget
            depth = gpu.makeTexture(descriptor: d)
        }
        guard let depth, let cmd = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        guard let e = cmd.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        withUnsafeBytes(of: pose) { bytes in
            e.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        let range = detail(width: fullDetail ? Int.max : texture.width)
        e.setRenderPipelineState(pipeline)
        e.setDepthStencilState(state)
        e.drawIndexedPrimitives(
            type: .triangle, indexCount: range.count, indexType: .uint32, indexBuffer: grid,
            indexBufferOffset: range.lowerBound * 4)
        e.endEncoding()
        if let drawable { cmd.present(drawable) }
        cmd.commit()
        if drawable == nil {
            cmd.waitUntilCompleted()
            precondition(cmd.status == .completed)
        }
        return cmd
    }

    #if OFFLINE_RENDER
        private var output: MTLTexture?
        func snapshot(_ pose: Frame, width: Int, height: Int, fullDetail: Bool = false) -> CGImage {
            if output?.width != width || output?.height != height {
                let d = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
                d.storageMode = .shared
                d.usage = [.renderTarget, .shaderRead]
                output = gpu.makeTexture(descriptor: d)!
            }
            precondition(draw(pose, to: output!, fullDetail: fullDetail) != nil)
            var pixels = Data(count: width * height * 4)
            pixels.withUnsafeMutableBytes {
                output!.getBytes(
                    $0.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height),
                    mipmapLevel: 0)
            }
            return CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: [
                    .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
                ],
                provider: CGDataProvider(data: pixels as CFData)!, decode: nil, shouldInterpolate: true,
                intent: .defaultIntent)!
        }
    #endif
}

#if !OFFLINE_RENDER
    import AppKit

    @MainActor
    final class GridView<Frame: GridPose>: NSView {
        private let engine: GridRenderer<Frame>
        private let canvas = CAMetalLayer()
        init(_ gpu: MTLDevice) throws {
            engine = try GridRenderer<Frame>(device: gpu)
            super.init(frame: CGRect(x: 0, y: 0, width: Frame.size.width, height: Frame.size.height))
            wantsLayer = true
            canvas.device = gpu
            canvas.isOpaque = false
            canvas.pixelFormat = .bgra8Unorm
            canvas.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            canvas.maximumDrawableCount = 2
            canvas.minificationFilter = .linear
            layer?.addSublayer(canvas)
        }
        required init?(coder: NSCoder) { nil }
        func render(_ pose: Frame) {
            if canvas.frame != bounds {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                canvas.frame = bounds
                canvas.contentsScale = 3
                canvas.drawableSize = CGSize(width: round(bounds.width * 3), height: round(bounds.height * 3))
                CATransaction.commit()
            }
            guard let target = canvas.nextDrawable() else { return }
            engine.draw(pose, to: target.texture, drawable: target)
        }
    }
#endif
#endif
