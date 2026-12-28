import Foundation

// Windows Swift has the standard SIMD types. These are the small subset
// of Apple's simd operations used by the skeleton and movement code.
func dot(_ a: V, _ b: V) -> Float { (a*b).sum() }
func dot(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { (a*b).sum() }
func cross(_ a: V, _ b: V) -> V {
    V(a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x)
}
func length_squared(_ a: V) -> Float { dot(a,a) }
func length(_ a: V) -> Float { dot(a,a).squareRoot() }
func length(_ a: SIMD2<Float>) -> Float { dot(a,a).squareRoot() }
func simd_length(_ a: SIMD2<Float>) -> Float { length(a) }
func simd_min(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> SIMD2<Float> {
    SIMD2(min(a.x,b.x),min(a.y,b.y))
}
func simd_clamp(_ a: SIMD2<Float>, _ lo: SIMD2<Float>, _ hi: SIMD2<Float>) -> SIMD2<Float> {
    simd_min(-simd_min(-a,-lo),hi)
}

struct simd_quatf {
    let v: V
    let w: Float
    init(angle: Float, axis: V) {
        v = axis * sin(angle*0.5)
        w = cos(angle*0.5)
    }
    init(from: V, to: V) {
        let axis = cross(from,to)
        let d = 1 + dot(from,to)
        let magnitude = sqrt(dot(axis,axis) + d*d)
        // Both shortest-arc call sites start at the positive Y axis.
        v = magnitude < 1e-6 ? right : axis / magnitude
        w = magnitude < 1e-6 ? 0 : d / magnitude
    }
}

let matrix_identity_float4x4 = M(diagonal: Q(repeating: 1))
struct simd_float4x4 {
    var columns: (Q,Q,Q,Q)
    init(columns: (Q,Q,Q,Q) = (.zero,.zero,.zero,.zero)) { self.columns = columns }
    init(diagonal d: Q) {
        columns = (Q(d.x,0,0,0),Q(0,d.y,0,0),Q(0,0,d.z,0),Q(0,0,0,d.w))
    }
    init(_ q: simd_quatf) {
        func rotated(_ p: V) -> Q {
            let t = 2 * cross(q.v,p)
            return Q(p + q.w*t + cross(q.v,t),0)
        }
        columns = (rotated(right),rotated(up),rotated(front),Q(0,0,0,1))
    }
    static func * (a: M, v: Q) -> Q {
        let (x,y,z,t) = a.columns
        return (x*v.x + y*v.y) + (z*v.z + t*v.w)
    }
    static func * (a: M, b: M) -> M {
        let (x,y,z,t) = b.columns
        return M(columns: (a*x,a*y,a*z,a*t))
    }
    var inverse: M {
        func xyz(_ q: Q) -> V { V(q.x,q.y,q.z) }
        let a = xyz(columns.0), b = xyz(columns.1), c = xyz(columns.2)
        let det = dot(a,cross(b,c))
        let x = cross(b,c)/det, y = cross(c,a)/det, z = cross(a,b)/det
        let d = -xyz(columns.3)
        return M(columns: (Q(x.x,y.x,z.x,0), Q(x.y,y.y,z.y,0), Q(x.z,y.z,z.z,0),
                           Q(dot(x,d),dot(y,d),dot(z,d),1)))
    }
}
func floor(_ p: V) -> V { p.rounded(.down) }

@_cdecl("pet_bones")
public func petBones() -> Int32 { Int32(boneCount) }
enum PrankArt: Int { case pointer, bite, sneeze, paw, bubble, chip }
