import Foundation

// Exercise the same calls that the Win32 window thread makes, without a GPU.
@main
struct WindowsChecks {
    static func main() {
        var time = 0.0
        var frame = [Double](repeating: 0, count: 336)
        var uniforms = [Float](repeating: 0, count: 1024)
        var label = [UInt8](repeating: 0, count: 512)
        var frames = 0, shared = 0
        let counts: [Int32] = [11, 11, 32, 32, 39, 30, 22, 8, 4, 4, 2]
        for (group, count) in counts.enumerated() {
            let id = Int32(group)
            precondition(petCall(4, id, -1, nil) == count)
            for command in 0..<count {
                let bytes = petCall(4, id, command, nil)
                precondition(bytes > 1 && bytes <= label.count)
                precondition(petCall(4, id, command, &label) == bytes)
                precondition(petCall(5, id, command, nil) == 0)
                for step in 0..<(group == 4 ? 990 : 330) {
                    time += 1.0 / 30
                    // Four visible pets, one available ledge, pointer carrying disabled.
                    let input = [time, 1280, 768, 635, 72, 0, 15, 0, 0, 1, 0]
                    frame.replaceSubrange(input.indices, with: input)
                    frame.replaceSubrange(16...20, with: [12, 140, 40, 890, 330])
                    precondition(petCall(2, 0, 0, &frame) == 0)
                    precondition(frame.prefix(16).allSatisfy { $0.isFinite } && frame[10] < 0)
                    if frame[8] > 0 { shared += 1 }
                    if step % 17 == 0 {
                        for pet: Int32 in 0...3 {
                            uniforms[0] = 400
                            uniforms[1] = 230
                            let size = petCall(3, pet, Int32(step % 4), &uniforms)
                            precondition(size > 0 && size <= 4096 && size % 4 == 0)
                            precondition(uniforms.prefix(Int(size) / 4).allSatisfy { $0.isFinite })
                        }
                    }
                    frames += 1
                }
            }
        }
        precondition(shared > 0)
        print("Evaluated \(frames) frames, including \(shared) with both kittens in one render target.")
    }
}
