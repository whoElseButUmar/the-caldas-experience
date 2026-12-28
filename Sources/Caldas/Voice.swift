#if WINDOWS_PORT
import Foundation
#else
import AppKit
#endif

enum Voice: CaseIterable {
    case purr, chirrup, quack

    // Synthesize a mono PCM clip locally. The purr uses a low pulse train
    // filtered through two resonances, with a slower breathing envelope.
    func wave() -> Data {
        let rate = 24000
        let length = self == .purr ? 4.0 : 0.47
        let count = Int(Double(rate) * length)
        var data = Data()
        func tag(_ text: String) { data.append(contentsOf: text.utf8) }
        func word(_ value: Int) {
            data.append(UInt8(truncatingIfNeeded: value))
            data.append(UInt8(truncatingIfNeeded: value >> 8))
        }
        func long(_ value: Int) {
            word(value)
            word(value >> 16)
        }
        tag("RIFF")
        long(36 + count * 2)
        tag("WAVEfmt ")
        long(16)
        word(1)
        word(1)
        long(rate)
        long(rate * 2)
        word(2)
        word(16)
        tag("data")
        long(count * 2)
        var phase = 0.0
        var seed: UInt32 = 17
        var low = 0.0
        var prior = 0.0
        var high = 0.0
        var older = 0.0
        let tau = 2 * Double.pi
        let f1 = 1.952 * cos(tau * 161 / Double(rate))
        let f2 = 1.895 * cos(tau * 545 / Double(rate))
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let noise = 2 * Double(seed) / Double(UInt32.max) - 1
            let sample: Double
            switch self {
            case .purr:
                let breath = sin(Double.pi * t)
                phase += (25.1 + 1.7 * breath + 0.3 * sin(25 * t) + noise * 1.3) / Double(rate)
                let x = phase - floor(phase)
                let pulse = exp(-x * 19) * (0.8 + 0.2 * noise) - exp(-x * 9) * 0.46
                let airflow = pulse + noise * 0.009
                let a = f1 * low - 0.953 * prior + airflow
                let b = f2 * high - 0.9 * older + airflow
                prior = low
                low = a
                older = high
                high = b
                let gain = min(1, t * 6, (length - t) * 6) * (0.28 + 0.72 * abs(breath))
                sample = tanh((a * 0.025 + b * 0.068) * gain) * 0.44
            case .quack:
                let u = min(1, t / 0.26)
                let pitch = 510 + 144 * sin(.pi * pow(u, 0.46)) - 118 * u
                phase += tau * (pitch + 16 * noise) / Double(rate)
                let reed = sin(phase) + 0.82 * sin(2 * phase) + 0.47 * sin(3 * phase) + 0.28 * sin(4 * phase)
                let envelope = min(1, t * 60) * pow(1 - u, 0.72)
                sample = (reed + noise * 0.14) * envelope * (0.11 + 0.019 * sin(tau * 51 * t))
            case .chirrup:
                let u = t / length
                let pitch = 360 + 310 * exp(-pow((u - 0.62) * 4.7, 2)) + 7 * sin(78 * t)
                phase += tau * pitch / Double(rate)
                let voice = sin(phase) + 0.58 * sin(2 * phase) + 0.32 * sin(3 * phase) + 0.24 * sin(5 * phase)
                let flutter = 0.71 + 0.29 * sin(tau * 27 * t) * (1 - u)
                sample = (voice + noise * 0.04) * flutter * pow(sin(.pi * u), 1.6) * 0.132
            }
            word(Int(sample * 32767))
        }
        return data
    }
}

#if !WINDOWS_PORT
@MainActor final class CatSounds {
    private var sounds = [Voice: NSSound]()
    private(set) var enabled = UserDefaults.standard.bool(forKey: "catSounds")
    private var lastTrill: Double = -10
    private var lastPurr: Double = -10

    func toggle() {
        enabled.toggle()
        UserDefaults.standard.set(enabled, forKey: "catSounds")
        if !enabled { stop() }
    }
    func stop() {
        for clip in sounds.values { clip.stop() }
    }
    func respond(_ state: Behavior, action: Play?, time: Double) {
        guard enabled else { return }
        if (state == .petting || action == .pet) && time - lastPurr > 4 {
            play(.purr)
            lastPurr = time
        } else if (state == .doubleTap || action == .highFive || action == .snack) && time - lastTrill > 5 {
            play(.chirrup)
            lastTrill = time
        }
    }
    private func play(_ voice: Voice) {
        if sounds[voice] == nil { sounds[voice] = NSSound(data: voice.wave()) }
        sounds[voice]?.play()
    }
}
#endif
