// Offline file replay. This executable never calls Listener.start() or links the GUI.
extension Listener {
    func replay(_ name: String, _ profile: String) throws -> (String, Int, String) {
        guard let local = Self.makeRecognizer() else { fatalError("On-device speech unavailable") }
        recognizer = local
        defer { stop() }
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1)!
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
        var zero = 0.0
        let reference = try Signal.play(name, profile) { pcm, count, end in
            if zero == 0 { zero = now }
            data.update(from: pcm, count: step)
            let due = zero + Double(count) / format.sampleRate
            RunLoop.main.run(until: Date(timeIntervalSinceNow: max(0, due - now)))
            if event != nil { return true }
            let (copy, level) = Self.mono(input, format: format)!
            consume(copy, level: level)
            return event != nil || (count-step > end + 48000 * 2 && task == nil)
        }
        let ms = Int(((delivered - zero - Double(reference) / format.sampleRate) * 1000).rounded())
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
