// Joined to Listener.swift in an isolated executable. No live mic, AX or app.
extension Listener {
    func measure(_ name: String) throws -> (Double, Double) {
        guard let local = Self.makeRecognizer() else {
            fatalError("Local English speech required")
        }
        recognizer = local
        let clip = try AVAudioFile(forReading: URL(fileURLWithPath: ".build/\(name).aiff"))
        let format = clip.processingFormat
        let rate = format.sampleRate
        let chunk = AVAudioFrameCount((rate * 0.04).rounded())
        let full = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(clip.length))!
        try clip.read(into: full)
        let samples = full.floatChannelData![0]
        // Reference the last sample above -54 dBFS, not the file's trailing silence.
        let end = (0..<Int(full.frameLength)).last { abs(samples[$0]) > 0.002 }! + 1
        var match: Double?
        var result: (Handoff, Double)?
        onPartial = { [weak self] tail in
            if tail != nil, match == nil { match = self?.now }
        }
        onWake = { event in result = (event, ProcessInfo.processInfo.systemUptime) }
        onError = { fatalError($0) }
        let zero = now
        let lead = Int((1.4 * rate).rounded())
        let endTime = Double(lead + end) / rate
        for offset in stride(from: 0, to: lead + Int(full.frameLength) + Int(rate * 5), by: Int(chunk)) {
            let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk)!
            input.frameLength = chunk
            let data = input.floatChannelData![0]
            vDSP_vclr(data, 1, vDSP_Length(chunk))
            let first = max(0, offset - lead)
            let last = min(Int(full.frameLength), offset + Int(chunk) - lead)
            if last > first {
                (data + max(0, lead - offset)).update(from: samples + first, count: last - first)
            }
            // Deliver each buffer at its end, as a microphone tap would.
            let due = zero + Double(offset + Int(chunk)) / rate
            RunLoop.main.run(until: Date(timeIntervalSinceNow: max(0, due - now)))
            if result != nil { break }
            let (copy, level) = Self.mono(input, format: format)!
            consume(copy, level: level)
            if result != nil { break }
        }
        guard let (event, delivered) = result, let match else { fatalError("Missed \(name)") }
        if name.hasPrefix("draft") {
            guard case .draft(let text) = event, text.lowercased().hasPrefix("can you write this prompt for")
            else { fatalError("Truncated request: \(event)") }
        } else { precondition(event == .voice) }
        let decisionMS = (delivered - zero - endTime) * 1000
        let afterMatchMS = (delivered - match) * 1000
        print(String(format: "%@  last speech → callback %.0f ms  match → callback %.0f ms", name, decisionMS, afterMatchMS))
        fflush(stdout)
        return (decisionMS, afterMatchMS)
    }
}

@main enum LatencyTests {
    static func main() throws {
        var samples: [Double] = []
        for name in CommandLine.arguments.dropFirst() {
            let listener = Listener()
            let measurement = try listener.measure(name)
            if !name.hasPrefix("draft") { samples.append(measurement.0) }
        }
        guard !samples.isEmpty else { return }
        samples.sort()
        let median = (samples[samples.count / 2] + samples[(samples.count - 1) / 2]) / 2
        print(String(format: "voice n=%d median %.0f ms, range %.0f–%.0f ms", samples.count, median, samples.first!, samples.last!))
    }
}
