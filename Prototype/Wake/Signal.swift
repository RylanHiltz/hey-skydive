import AVFoundation
import Accelerate

// Identical samples and chunk boundaries for both runners. Only the timing
// harness sees the reference endpoint. Receivers return true to end replay.
enum Signal {
    static let step = 2048
    static func play(_ name: String, _ profile: String,
                     receive: (UnsafeMutablePointer<Float>, Int, Int) -> Bool) throws -> Int {
        let clip = try AVAudioFile(forReading: URL(fileURLWithPath: ".build/corpus/\(name).aiff"))
        let format = clip.processingFormat
        precondition(format.channelCount == 1 && format.sampleRate == 48000)
        let full = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(clip.length))!
        try clip.read(into: full)
        let samples = full.floatChannelData![0]
        let end = (0..<Int(full.frameLength)).last { abs(samples[$0]) > 0.002 }! + 1
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(end))
        let lead = 6 * step
        var data = [Float](repeating: 0, count: step)
        let scale: Float
        switch profile {
        case "reduced", "reducedNoise", "normal": scale = 0.015 / rms
        case "soft": scale = 0.00032 / rms
        case "hiss", "fan": scale = 0.014 / rms
        default: scale = 1
        }
        var seed: UInt32 = 4782
        // Attenuate unvoiced/fricative-rich 10 ms blocks. Crossfade the gain
        // at changes, preserve voiced vowels. No timing changes.
        if profile == "reduced" || profile == "reducedNoise" {
            var gain: Float = 1
            for at in stride(from: 0, to: end, by: 480) {
                let until = min(end, at + 480)
                var energy: Float = 0
                var detail: Float = 0
                for j in at..<until {
                    let delta = samples[j] - samples[max(0,j-1)]
                    detail += delta * delta
                    energy += samples[j] * samples[j]
                }
                let target: Float = detail > 0.065 * energy ? 0.16 : 1
                let change = (target - gain) / Float(until - at)
                for j in at..<until {
                    gain += change
                    samples[j] *= gain
                }
                gain = target
            }
        }
        for offset in stride(from: 0, to: lead + end + 48000 * 5, by: step) {
            for n in 0..<step {
                let i = offset + n - lead
                var value: Float = i >= 0 && i < full.frameLength ? samples[i] * scale : 0
                seed = 1664525 &* seed &+ 1013904223
                let noise = Float(seed) / Float(UInt32.max) * 2 - 1
                if profile.hasSuffix("Noise") { value += 0.00138 * noise }
                if profile == "hiss" { value += 0.00346 * noise }
                if profile == "fan" {
                    value += 0.006 * sin(Float(i) * 2 * .pi * 110 / 48000) + 0.0008 * noise
                }
                data[n] = value
            }
            if data.withUnsafeMutableBufferPointer({ receive($0.baseAddress!, offset + step, lead + end) }) { break }
        }
        return lead + end
    }
}
