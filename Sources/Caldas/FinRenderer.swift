import Metal
import QuartzCore

// Coordinates run from the lips toward the tail. Each fin is a separate
// membrane, parameterized from its attachment to its free edge.
private let bettaSource = """
    #include <metal_stdlib>
    using namespace metal;
    struct Frame { float time,phase,effort,yaw,pitch,bank,spread,breath; };
    struct Sample {
        float4 clip [[position]];
        float3 world;
        float3 local;
        float2 uv;
        uint part [[flat]];
    };
    float2 rotate2(float2 p,float a) {
        float s=sin(a),c=cos(a);
        return float2(c*p.x-s*p.y,s*p.x+c*p.y);
    }
    float2 arc(float2 a, float2 b, float2 c, float t) {
        return mix(mix(a,b,t),mix(b,c,t),t);
    }
    float hash(float2 p) {
        float3 q=fract(p.xyx*float3(.1031,.1030,.0973));
        q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    float noise(float2 p) {
        float2 i=floor(p), f=fract(p);
        f=f*f*(3.-2.*f);
        return mix(mix(hash(i),hash(i+float2(1,0)),f.x),
                   mix(hash(i+float2(0,1)),hash(i+1.),f.x),f.y);
    }
    float3 sphere(float u,float v) {
        float a=6.283185*v, b=3.141593*u;
        return float3(-cos(b),sin(b)*cos(a),sin(b)*sin(a));
    }
    vertex Sample swim(uint vertexNumber [[vertex_id]],constant Frame &f [[buffer(0)]]) {
        uint id=vertexNumber/6305, index=vertexNumber%6305;
        float u=float(index%97)/96., v=float(index/97)/64.;
        float t=f.time, wave=f.phase;
        float3 p;
        float side=(id%2==0) ? 1. : -1.;
        if (id==0) {
            // Rounded forehead and jaw converge at the caudal peduncle.
            float a=v*6.283185;
            float x=321.+301.*u;
            float spine=-122.+143.*sin(u*1.56)+7.*sin(u*3.14);
            float h=85.*pow(max(.0,sin(3.141593*u)),.69)*(1.-.69*u)+22.*u;
            h+=7.*(1.-smoothstep(.0,.29,u))*smoothstep(.0,.042,u);
            h*=1.-smoothstep(.84,1.,u)*.97;
            float w=h*(.68-.28*u)+6.*exp(-powr(abs((u-.21)*8.),2.));
            p=float3(x,spine+h*cos(a),w*sin(a));
            p.x-=cos(a)*h*.16;
            p.y-=7.*smoothstep(.88,1.,u);
            p.y-=f.breath*5.*(1.-smoothstep(.0,.14,u))*max(.0,-cos(a));
            p.z*=1.+.045*f.breath*exp(-powr(abs((u-.33)*9.),2.));
        } else if(id<=5) {
            float2 root,mid,tip;
            float rays=1.;
            if (id==1) {
                root=float2(545.+40.*sin(3.14*v),43.-54.*v);
                mid=arc(float2(665,114),float2(794,10),float2(660,-157),v);
                tip=arc(float2(786,150),float2(1040,-43),float2(815,-178),v);
                tip.x+=18.*sin(16.*v)+9.*sin(37.*v);
                tip.y+=15.*sin(12.*v);
                rays=19.;
            } else if(id==2) {
                root=arc(float2(450,7),float2(509,45),float2(578,38),v);
                mid=arc(float2(548,180),float2(640,204),float2(690,57),v);
                tip=arc(float2(626,169),float2(736,273),float2(827,36),v);
                tip.y+=13.*cos(10.*v);
                rays=12.;
            } else if(id==3) {
                root=arc(float2(435,-87),float2(514,-55),float2(573,12),v);
                mid=arc(float2(500,-93),float2(614,-161),float2(741,-112),v);
                tip=arc(float2(653,-134),float2(861,-234),float2(867,-109),v);
                rays=14.;
            } else {
                root=float2(420.+v*25.,-90.+v*9.);
                mid=float2(522.+32.*v,-50.+14.*v);
                tip=float2(552.+side*17.+v*6.,-90.+side*12.);
                rays=3.;
            }
            float k=v*rays*6.283185;
            float ripple=sin(k*.51+u*5.-wave*.54)+.61*sin(k+u*4.+sin(16.*v)-wave*.27);
            float fringe=(sin(k*.48)+.51*sin(k*1.03)+.29*sin(k*1.59))*(id>=4 ? 2.:8.);
            float s=u+powr(u,5.)*fringe*.0022;
            float2 q=arc(root,mid,tip,s);
            q.y+=u*(ripple*5.2+6.*sin(t*2.2+v*7.-u*4.));
            q.y=mix(root.y,q.y,1.+.15*f.spread-.12*f.effort);
            float z=(id==2 ? 8.:id==3 ? -8.:id>=4 ? 27.*side:0.);
            p=float3(q,z+u*(ripple*12.+11.*sin(v*4.+wave-3.*u)));
        } else if(id<=7) {
            float stroke=sin(t*21.+side*.56+wave*.34);
            float a=.22+1.34*v+stroke*.29;
            float r=u*(53.+28.*sin(v*3.14159)+1.4*sin(74.*v));
            p=float3(428,-88,side*39.)+r*float3(cos(a)*(.78-.19*stroke),sin(a),side*(.32+.29*stroke));
            p.z+=u*3.*sin(57.*v+u*3.-wave);
        } else if(id<=9) {
            p=float3(365,-102,side*30.)+sphere(u,v)*float3(16.4,16.4,9.);
        } else {
            p=float3(331,-122.+side*(2.+1.8*f.breath),0)+sphere(u,v)*float3(11.5,3.6,10);
        }
        float3 local=p;
        float x=clamp((p.x-364.)/557.,0.,1.08);
        float tail=x*x*(3.-2.*x);
        float bend=(22.+93.*f.effort)*sin(wave-6.4*x)+101.*f.bank;
        p.z+=tail*bend;
        p.x-=tail*bend*bend*.00195;
        p.xy-=float2(615,0);
        p.xy=rotate2(p.xy,f.pitch);
        p.xz=rotate2(p.xz,f.yaw);
        p.yz=rotate2(p.yz,-f.bank*.25);
        return {float4(p.x/395.,p.y/319.,.5-p.z/930.,1),p,local,float2(u,v),id};
    }

    fragment float4 silk(Sample in [[stage_in]],constant Frame &f [[buffer(0)]]) {
        float3 p=in.local;
        float u=in.uv.x,v=in.uv.y;
        float3 N=normalize(cross(dfdx(in.world),dfdy(in.world)));
        if(N.z<0.) N=-N;
        float3 L=normalize(float3(-.43,.8,.51));
        float light=saturate(dot(N,L));
        float spec=powr(saturate(dot(N,normalize(float3(-.32,.52,1)))),14.);
        float grain=hash(floor(p.xy*1.54));
        float3 c;
        if(in.part==0) {
            float y=cos(6.283185*v);
            float2 q=float2(u*36.,acos(clamp(y,-1.,1.))*8.5);
            q+=.25*noise(q*.7);
            q.y+=.21*sin(q.x*.7);
            q.x+=.5*floor(q.y);
            float2 tile=fract(q)-.5;
            float seed=hash(floor(q));
            float d=length(tile*float2(.85,1.));
            float edge=smoothstep(.38,.53,d);
            float glint=exp(-44.*dot(tile+float2(.16,.18),tile+float2(.16,.18)));
            float silver=1.-smoothstep(.21,1.1,u-.21*y+.09*seed);
            float stain=noise(p.xy*.044)+.5*noise(p.xy*.14);
            float fade=smoothstep(.68,.84,u-.24*y+stain*.15);
            c=mix(float3(.055,.109,.204),float3(.36,.62,1.),silver);
            c=mix(c,float3(.91,.91,1.),saturate(.35+y*.83-u*.46));
            c=mix(c,float3(.116,.094,.136),fade*.84);
            c=mix(c,float3(.86,.66,.38),smoothstep(.52,1.,-y)*(.92-.9*u));
            c*=.69+.43*light+.28*seed-.33*edge+.17*tile.y;
            c+=float3(.57,.86,1.)*(glint*.32+spec*.25+seed*.14-.045);
            c+=.16*(grain-.5);
            float fold=abs(p.x-(419.-.005*(p.y+66.)*(p.y+66.)+.33*(p.y+66.)));
            c*=1.-.44*exp(-fold*.24)*(1.-smoothstep(-55.,-10.,p.y));
            c=mix(c,float3(.94,.81,.62),1.-smoothstep(324.,353.,p.x));
        } else if(in.part>=10) {
            c=float3(.97,.8,.58)*(.53+.47*light)+spec*.27+.07*grain;
        } else if(in.part>=8) {
            float r=length(p.xy-float2(365,-102))/16.4;
            c=mix(float3(.013,.023,.056),float3(.17,.34,.60),smoothstep(.56,.77,r));
            c=mix(c,float3(.88,.79,.64),smoothstep(.76,.92,r));
            c*=.63+.46*light;
            c+=float3(.65,.78,1.)*(spec*.85+powr(spec,5.)*.48+.6*exp(-.16*length(p.xy-float2(359,-95))));
        } else {
            float rays=in.part==1 ? 19. : in.part==2 ? 12.: in.part==3 ? 14.:in.part>=6 ? 13.:3.;
            float k=v*rays+.28*sin(v*31.+u*5.)+.07*sin(v*23.-u*11.)+.07*noise(float2(u*7.,v*38.));
            float streak=noise(float2(u*3.,k*8.));
            float fold=.5+.5*cos(6.283185*k+.67*sin(3.*k+u*4.));
            float line=powr(abs(cos(k*10.6+.6*sin(k*6.+u*4.))),10.);
            float bands=noise(float2(u*2.,k*.81));
            float red=smoothstep(.88,1.12,u+.45*bands-.22*streak+.14*fold-(in.part==2 ? -.04:.21));
            if(in.part==4||in.part==5) red=smoothstep(.24,.62,v);
            float3 blue=mix(float3(.018,.031,.087),float3(.09,.28,.89),saturate(.22+fold*.55+.6*streak-.45*bands));
            blue+=float3(.32,.35,.43)*line*streak;
            blue+=float3(.37,.29,.32)*smoothstep(.62,1.,u)*fold;
            c=mix(blue,mix(float3(.27,.018,.072),float3(1.,.09,.06),fold*.5+streak*.6),red);
            if(in.part>=6) c=mix(float3(.04,.044,.052),float3(.45,.72,.85),streak*fold*.9+line*.19);
            c*=.54+.66*light+.26*streak;
            c+=float3(.55,.65,.79)*(.49*spec+.1*line+.06*grain);
            c*=.64+.36*smoothstep(0.,.45,u);
            if(in.part<=3) {
                float fray=powr(abs(sin(k*5.83)),3.)*.031+.025*streak;
                if(u>1.-fray) discard_fragment();
                c+=.20*float3(.9,.79,.9)*smoothstep(.90,1.,u)*line;
            }
        }
        return float4(saturate(c),1);
    }
    """

final class FinRenderer {
    let gpu: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let state: MTLDepthStencilState
    private let grid: MTLBuffer
    private var depth: MTLTexture?

    init(device: MTLDevice) throws {
        gpu = device
        let library = try device.makeLibrary(source: bettaSource, options: nil)
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "swim")
        d.fragmentFunction = library.makeFunction(name: "silk")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        d.depthAttachmentPixelFormat = .depth32Float
        pipeline = try device.makeRenderPipelineState(descriptor: d)
        let z = MTLDepthStencilDescriptor()
        z.depthCompareFunction = .less
        z.isDepthWriteEnabled = true
        // Dense folds need more rows than the eyes and lips. All parts
        // share one draw. The vertex number encodes the part and its UV.
        var indices = [UInt32]()
        for part in 0..<12 {
            let step = part < 4 ? 1 : (part < 10 ? 2 : 4)
            for y in stride(from: 0, to: 64, by: step) {
                for x in stride(from: 0, to: 96, by: step) {
                    let a = UInt32(part * 6305 + y * 97 + x)
                    let b = a + UInt32(step)
                    let row = UInt32(97 * step)
                    indices += [a, b, a + row, b, b + row, a + row]
                }
            }
        }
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
    func draw(_ pose: FinPose, to texture: MTLTexture, drawable: CAMetalDrawable? = nil) -> Bool {
        if depth?.width != texture.width || depth?.height != texture.height {
            let d = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .depth32Float, width: texture.width, height: texture.height, mipmapped: false)
            d.storageMode = gpu.supportsFamily(.apple1) ? .memoryless : .private
            d.usage = .renderTarget
            depth = gpu.makeTexture(descriptor: d)
        }
        guard let depth, let cmd = queue.makeCommandBuffer() else { return false }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        guard let e = cmd.makeRenderCommandEncoder(descriptor: pass) else { return false }
        var frame = pose
        e.setVertexBytes(&frame, length: MemoryLayout<FinPose>.stride, index: 0)
        e.setFragmentBytes(&frame, length: MemoryLayout<FinPose>.stride, index: 0)
        e.setRenderPipelineState(pipeline)
        e.setDepthStencilState(state)
        e.drawIndexedPrimitives(
            type: .triangle, indexCount: grid.length / 4, indexType: .uint32, indexBuffer: grid,
            indexBufferOffset: 0)
        e.endEncoding()
        if let drawable { cmd.present(drawable) }
        cmd.commit()
        if drawable == nil {
            cmd.waitUntilCompleted()
            return cmd.status == .completed
        }
        return true
    }

    #if OFFLINE_RENDER
        private var output: MTLTexture?
        func snapshot(_ pose: FinPose, width: Int, height: Int) -> CGImage {
            if output?.width != width || output?.height != height {
                let d = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
                d.storageMode = .shared
                d.usage = [.renderTarget, .shaderRead]
                output = gpu.makeTexture(descriptor: d)!
            }
            precondition(draw(pose, to: output!))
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
    final class FishView: NSView {
        private let engine: FinRenderer
        private let canvas = CAMetalLayer()
        init(_ gpu: MTLDevice) throws {
            engine = try FinRenderer(device: gpu)
            super.init(frame: CGRect(x: 0, y: 0, width: 158, height: 127.6))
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
        func render(_ pose: FinPose) {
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
