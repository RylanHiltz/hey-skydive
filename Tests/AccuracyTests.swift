// Offline file replay. This executable never calls Listener.start() or links the GUI.
extension Listener {
    func replay(_ name: String, _ profile: String) throws -> (String, Int, String) {
        guard let local = Self.makeRecognizer() else { fatalError("On-device speech unavailable") }
        recognizer = local
        defer { stop() }
        let clip = try AVAudioFile(forReading: URL(fileURLWithPath: ".build/corpus/\(name).aiff"))
        let format = clip.processingFormat
        precondition(format.channelCount == 1 && format.sampleRate == 48000)
        let full = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(clip.length))!
        try clip.read(into: full)
        let samples = full.floatChannelData![0]
        let end = (0..<Int(full.frameLength)).last { abs(samples[$0]) > 0.002 }! + 1
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(end))
        var transcript = ""
        var event: String?
        var delivered = 0.0
        onSpeech = { transcript = $0 }
        onCommand = { phrase in event = phrase.rawValue; delivered = ProcessInfo.processInfo.systemUptime }
        onWake = { action in
            event = action == .voice ? "voice" : "draft"
            delivered = ProcessInfo.processInfo.systemUptime
        }
        onError = { fatalError($0) }
        let step = 2048
        let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(step))!
        input.frameLength = input.frameCapacity
        let data = input.floatChannelData![0]
        var prefix = [Float]()
        let contexts = ["conversation": "control-12", "shortPause": "control-12",
                        "negated": "do-not", "quoted": "please-say"]
        if let intro = contexts[profile] {
            let before = try AVAudioFile(forReading: URL(fileURLWithPath: ".build/corpus/\(intro).aiff"))
            let audio = AVAudioPCMBuffer(pcmFormat: before.processingFormat, frameCapacity: AVAudioFrameCount(before.length))!
            try before.read(into: audio)
            let bytes = UnsafeBufferPointer(start: audio.floatChannelData![0], count: Int(audio.frameLength))
            prefix = Array(bytes[...bytes.lastIndex { abs($0) > 0.002 }!])
            prefix += Array(repeating: 0, count: profile == "shortPause" ? 19200 : 48000)
        }
        let lead = (profile == "mix" ? 33 : 6) * step + prefix.count
        let scale: Float
        switch profile {
        case "soft": scale = 0.00032 / rms
        case "mix": scale = 0.012 / rms
        case "hiss", "fan": scale = 0.014 / rms
        default: scale = 1
        }
        var seed: UInt32 = 4782
        let zero = now
        for offset in stride(from: 0, to: lead + end + 48000 * 5, by: step) {
            for n in 0..<step {
                let i = offset + n - lead
                var value: Float = i >= 0 && i < full.frameLength ? samples[i] * scale : 0
                if i < 0 && i >= -prefix.count { value = prefix[i + prefix.count] }
                seed = 1664525 &* seed &+ 1013904223
                let noise = Float(seed) / Float(UInt32.max) * 2 - 1
                if profile == "hiss" { value += 0.00346 * noise }
                if profile == "fan" {
                    value += 0.006 * sin(Float(i) * 2 * .pi * 110 / 48000) + 0.0008 * noise
                }
                if profile == "mix" {
                    value += 0.002 * sin(Float(i) * 2 * .pi * 160 / 48000) + 0.00173 * noise
                }
                data[n] = value
            }
            let due = zero + Double(offset + step) / format.sampleRate
            RunLoop.main.run(until: Date(timeIntervalSinceNow: max(0, due - now)))
            if event != nil { break }
            let (copy, level) = Self.mono(input, format: format)!
            consume(copy, level: level)
            if event != nil { break }
            if offset > lead + end + 48000 * 2 && task == nil { break }
        }
        let ms = Int(((delivered - zero - Double(lead + end) / format.sampleRate) * 1000).rounded())
        return (event ?? "ignore", event == nil ? -1 : ms, transcript)
    }
}

@main enum AccuracyTests {
    static func main() throws {
        let group = CommandLine.arguments[1]
        let manifest = CommandLine.arguments.dropFirst(2).first ?? ".build/corpus.tsv"
        let rows = try String(contentsOfFile: manifest, encoding: .utf8).split(separator: "\n")
        for row in rows {
            let f = row.components(separatedBy: "\t")
            if group != "all" && !group.components(separatedBy: ",").contains(where: { f.contains($0) }) { continue }
            let listener = Listener()
            let r = try withExtendedLifetime(listener) { try listener.replay(f[0], f[1]) }
            print([f[0], f[1], f[2], r.0, String(r.1), r.2].joined(separator: "\t"))
            fflush(stdout)
        }
    }
}
