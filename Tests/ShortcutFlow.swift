// Compiled into an offline copy of Listener with the mic start method removed.
// Feed consecutive utterances through the same listener, recognizer and model.
extension Listener {
    static weak var current: Listener?
    func start() {
        stop()
        recognizer = Self.makeRecognizer()
        Self.current = self
    }

    @MainActor func speak(_ phrase: String) async throws {
        print("Replay:", phrase)
        let clip = try AVAudioFile(forReading: URL(fileURLWithPath: ".build/\(phrase).aiff"))
        let format = clip.processingFormat
        let size = AVAudioFrameCount(format.sampleRate / 20)
        let frame = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: size)!
        for _ in 0..<74 {
            if clip.framePosition < clip.length {
                try clip.read(into: frame)
            } else {
                frame.frameLength = size
                vDSP_vclr(frame.floatChannelData![0], 1, vDSP_Length(size))
            }
            let (buffer, level) = Self.mono(frame, format: format)!
            consume(buffer, level: level)
            // Keep feeding audio until local shutdown.
            if recognizer == nil { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        try await Task.sleep(nanoseconds: 650_000_000)
    }
}

struct Item: SessionMenuItem {
    let title: String
    let menuEnabled: Bool?
    var command: () -> Void
    func press() -> Bool { command(); return true }
}

@MainActor struct Skydive {
    static let trusted = true
    static let help = ""
    static let runningPID: Int32? = 1
    let pid: Int32 = 1
    static var voice = true
    static var microphoneMuted = true
    var showsUnmuted: Bool { !Self.microphoneMuted }
    func requestUnmute() -> MicRequest {
        let button = MicrophoneButton(
            labels: { [Self.microphoneMuted ? "Unmute microphone" : "Mute microphone"] },
            enabled: { true },
            press: {
                Self.presses.append("Unmute microphone")
                Self.microphoneMuted.toggle()
                return true
            })
        return MicrophoneControls(buttons: [button]).unmute { Self.active }
    }
    static var active = true
    static var presses: [String] = []
    static func openPanel() async -> String? { fatalError("Unexpected panel request") }
    static func connect() async throws -> Skydive { fatalError("Unexpected launch") }
    init?() {}
    func open(_ action: Handoff) async -> String? { fatalError("Unexpected handoff") }
    func stop() -> Bool { fatalError("Unexpected manual stop") }

    var menu: SessionMenu<Item> {
        let voiceTitle = Self.voice ? "Stop Voice" : "Start Voice"
        return SessionMenu(items: [
            Item(title: voiceTitle, menuEnabled: true) {
                Self.presses.append(voiceTitle)
                Self.voice.toggle()
            },
            Item(title: "Stop Skydive", menuEnabled: Self.active) {
                Self.presses.append("Stop Skydive")
                Self.active = false
                Self.voice = false
            }
        ])
    }
    var state: SessionState { menu.state }
    func perform(_ action: SessionAction) -> Bool { menu.perform(action) }
}

@main enum Flow {
    @MainActor static func main() async throws {
        let model = Model(requestAccess: { nil }, authorized: { true })
        var shown = 0
        model.show = { shown += 1 }
        model.toggle()
        try await Task.sleep(nanoseconds: 100_000_000)
        let mic = Listener.current!
        try await mic.speak("Skydive mute")
        precondition(model.session == .muted && model.listening)
        let initialPanels = shown
        model.draft = "Keep this draft"
        try await mic.speak("Skydive resume")
        precondition(model.session == .live && model.listening && Skydive.microphoneMuted)
        try await mic.speak("Skydive unmute")
        precondition(!Skydive.microphoneMuted && model.session == .live)
        try await mic.speak("Skydive unmute")
        precondition(!Skydive.microphoneMuted && model.draft == "Keep this draft")
        precondition(initialPanels == shown && model.listening)
        try await mic.speak("End a call")
        precondition(model.awaitingEnd && Skydive.active)
        try await mic.speak("Skydive confirm")
        precondition(!model.awaitingEnd && model.session == .idle)
        let prior = shown
        try await mic.speak("Skydive show controls")
        precondition(shown == prior + 1)
        try await mic.speak("Skydive stop listening")
        precondition(!model.listening && !model.wake.enabled)
        precondition(Skydive.presses == ["Stop Voice", "Start Voice", "Unmute microphone", "Stop Skydive"])
        print("Verified simulated presses", Skydive.presses, "then panel shown and local mic off.")
    }
}
