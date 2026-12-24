// Test-only extension compiled alongside Listener in the same source file, so
// fixtures can exercise the private tap consumer without exposing any audio
// injection interface in the app. This never opens a microphone or Skydive.

extension Listener {
    func simulate() throws {
        guard let local = Self.makeRecognizer() else { exit(2) }
        recognizer = local
        let expected = CommandLine.arguments[1]
        let scenario = CommandLine.arguments.dropFirst(2).first ?? "normal"
        print("Testing", expected, scenario)
        onSpeech = { print("  local:", $0) }
        let ext = expected.hasPrefix("draft") && expected != "draft" ? ".caf" : ".aiff"
        let clip = try AVAudioFile(forReading: URL(fileURLWithPath: ".build/" + expected + ext))
        let format = clip.processingFormat
        let rate = format.sampleRate
        onError = { print($0); exit(2) }
        onCommand = { phrase in
            print(expected, "-> command", phrase.rawValue)
            exit(expected == phrase.rawValue ? 0 : 1)
        }
        onWake = { action in
            print(expected, "->", action)
            switch (expected, action) {
            case (let name, .draft(let text)) where name.hasPrefix("draft") && text.lowercased().hasPrefix("can you write this prompt for"): exit(0)
            case ("voice", .voice), ("voice48", .voice): exit(0)
            default: exit(1)
            }
        }
        let capacity = AVAudioFrameCount(rate / 10)
        let stereo = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
        func send(_ input: AVAudioPCMBuffer) {
            let frame = AVAudioPCMBuffer(pcmFormat: stereo, frameCapacity: input.frameLength)!
            frame.frameLength = input.frameLength
            let n = vDSP_Length(input.frameLength)
            let voiceChannel = scenario == "right" ? 1 : 0
            vDSP_vclr(frame.floatChannelData![1 - voiceChannel], 1, n)
            var gain: Float = scenario == "quiet" ? 0.002 : 1
            vDSP_vsmul(input.floatChannelData![0], 1, &gain, frame.floatChannelData![voiceChannel], 1, n)
            let (mono, rms) = Self.mono(frame, format: format)!
            consume(mono, level: rms)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: Double(input.frameLength) / rate))
        }
        let quiet = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity)!
        quiet.frameLength = capacity
        quiet.floatChannelData![0].initialize(repeating: 0, count: Int(capacity))
        for _ in 0..<(scenario == "immediate" ? 0 : 16) { send(quiet) }
        guard task == nil else { print("Gate opened in silence"); exit(1) }
        while clip.framePosition < clip.length {
            let chunk = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity)!
            try clip.read(into: chunk)
            send(chunk)
        }
        for _ in 0..<38 { send(quiet) }
        print(expected, "-> no activation")
        exit(expected == "ignore" ? 0 : 1)
    }
}
@main enum StreamCheck {
    static func main() throws {
        let listener = Listener()
        try withExtendedLifetime(listener) { try listener.simulate() }
    }
}
