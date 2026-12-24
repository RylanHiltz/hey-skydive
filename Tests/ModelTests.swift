// Compile the real Model against these in-memory stand-ins instead of linking
// the app's microphone, Accessibility and Skydive integration. Never sends keys.
import Foundation

@MainActor final class Listener {
    static weak var current: Listener?
    var onPartial: (String?) -> Void = { _ in }
    var onCommand: (LocalPhrase) -> Void = { _ in }
    var onWake: (Handoff) -> Void = { _ in }
    nonisolated static let authorized = true
    var onInterruption: ((String) -> Void)?
    func interrupt() { stop(); onInterruption?("Input changed.") }
    var onError: (String) -> Void = { _ in }
    var onLevel: (Double) -> Void = { _ in }
    var onSpeech: (String) -> Void = { _ in }
    var starts = 0
    var running = false
    init() { Self.current = self }
    func start() { running = true; starts += 1 }
    func stop() { running = false }
}

@MainActor enum ControlAccess {
    static var allowed = true
    static let scoped = true
    static let pane = ""
    static func check() -> Bool { allowed }
    static var requests = 0
    static func openSettings() -> Bool { requests += 1; return true }
}
@MainActor struct Skydive {
    static var trusted: Bool { ControlAccess.allowed }
    static let help = "mock"
    static var events: [Handoff] = []
    static var busy = false
    static var panelOpens = 0
    static func openPanel() async -> String? { panelOpens += 1; return nil }
    static var slowLaunch = false
    static func connect() async throws -> Skydive {
        if slowLaunch { try? await Task.sleep(for: .seconds(2)) }
        guard let target = Skydive() else { throw CancellationError() }
        return target
    }
    static var remote = SessionState.live
    static var runningPID: Int32? = 1
    static var actions: [SessionAction] = []
    static var applyChanges = true
    static var unmuteRequests = 0
    static var result = MicRequest.sent
    static var canPress = true
    var showsUnmuted: Bool { Self.applyChanges }
    func requestUnmute() -> MicRequest {
        Self.unmuteRequests += 1
        return Self.result
    }
    var state: SessionState { Self.remote }
    let pid: Int32
    init?() {
        guard ControlAccess.allowed, let running = Self.runningPID else { return nil }
        pid = running
    }
    func perform(_ action: SessionAction) -> Bool {
        guard Self.canPress else { return false }
        Self.actions.append(action)
        if Self.applyChanges { Self.remote = action.expected }
        return true
    }
    func open(_ action: Handoff) async -> String? {
        Self.events.append(action)
        return Self.busy ? "Active session" : nil
    }
    func stop() -> Bool { precondition(Self.slowLaunch); return false }
}

@main struct ModelTests {
    @MainActor static func main() async throws {
        var waits: [Int] = []
        var prompts = 0
        var permission = true
        let recovery = Model(requestAccess: { prompts += 1; return nil },
                             authorized: { permission }, waitForRetry: { seconds in
            waits.append(seconds)
            try await Task.sleep(for: .milliseconds(20))
        })
        let local = Listener.current!
        func pause() async throws { try await Task.sleep(for: .milliseconds(70)) }
        recovery.keepListening = false
        recovery.toggle()
        try await pause()
        local.interrupt()
        precondition(recovery.phase == .off && waits.isEmpty)
        recovery.keepListening = true
        precondition(!local.running)
        recovery.startListening(test: true)
        try await pause()
        local.interrupt()
        precondition(recovery.phase == .off && waits.isEmpty)
        recovery.draft = "Preserve me"
        Skydive.remote = .muted
        recovery.toggle()
        try await pause()
        local.onPartial("unfinished")
        local.interrupt()
        precondition(recovery.phase == .recovering && !local.running && recovery.partial.isEmpty)
        for delay in [2, 4, 8, 16, 32, 60, 60] {
            try await pause()
            precondition(waits.last == delay && recovery.listening && local.running)
            local.onLevel(0)
            precondition(recovery.recoveryStatus.contains("resumed"))
            local.interrupt()
        }
        precondition(!recovery.wake.enabled && waits.count == 7 && prompts == 3)
        for cancel in 0...3 {
            recovery.keepListening = true
            recovery.toggle()
            try await pause()
            local.interrupt()
            let starts = local.starts
            switch cancel {
            case 0: recovery.toggle()
            case 1: recovery.keepListening = false
            case 2: recovery.shutdown() // lock, sleep or switch user
            default: permission = false
            }
            try await pause()
            precondition(!local.running && local.starts == starts && recovery.phase == .off)
        }
        permission = true
        recovery.toggle()
        try await pause()
        local.onCommand(.stopListening)
        try await pause()
        precondition(!local.running && recovery.phase == .off && recovery.draft == "Preserve me")
        precondition(Skydive.remote == .muted && Skydive.actions.isEmpty &&
                     Skydive.events.isEmpty && Skydive.unmuteRequests == 0)
        Skydive.remote = .live
        print("Local recovery, backoff, cancellation, permission loss and muted session isolation passed.")
        let opener = Model(requestAccess: { nil })
        let wakeMic = Listener.current!
        opener.draft = "Existing text"
        opener.startListening(test: true)
        try await pause()
        wakeMic.onCommand(.openPanel)
        precondition(Skydive.panelOpens == 0 && opener.phase == .off)
        opener.toggle()
        try await pause()
        opener.commandsEnabled = false
        wakeMic.onCommand(.openPanel)
        precondition(Skydive.panelOpens == 0)
        opener.commandsEnabled = true
        Skydive.runningPID = nil
        wakeMic.onCommand(.openPanel)
        opener.openPanel()
        try await pause()
        precondition(Skydive.panelOpens == 1 && wakeMic.running && wakeMic.starts == 2)
        precondition(opener.draft == "Existing text" && Skydive.events.isEmpty && Skydive.actions.isEmpty)
        Skydive.runningPID = 1
        Skydive.slowLaunch = true
        wakeMic.onWake(.voice)
        try await pause()
        opener.stopSkydive()
        try await pause()
        precondition(opener.listening && Skydive.events.isEmpty)
        Skydive.slowLaunch = false
        opener.shutdown()
        print("Panel opening preserves listener and draft. Stop cancels a delayed voice launch.")
        let model = Model(requestAccess: { nil })
        let input = Listener.current!
        func settle() async throws { try await Task.sleep(nanoseconds: 100_000_000) }
        func awaitRearm() async throws {
            // A scheduled task can resume later than the cooldown under load.
            let deadline = ContinuousClock.now.advanced(by: .seconds(4))
            while !input.running && ContinuousClock.now < deadline { try await settle() }
        }
        model.toggle()
        try await settle()
        precondition(model.listening && input.running)
        input.onSpeech("Unrelated synthetic background words")
        precondition(model.testWords.isEmpty && model.partial.isEmpty && model.draft.isEmpty)
        input.onPartial("")
        precondition(model.phase == .capturing)
        input.onWake(.voice)
        try await settle()
        precondition(Skydive.events == [.voice] && model.phase == .cooldown && !input.running)
        try await awaitRearm()
        precondition(model.listening && input.running && input.starts == 2)
        Skydive.busy = true
        input.onWake(.voice)
        try await settle()
        precondition(model.notice.contains("Wake detected") && model.phase == .cooldown)
        try await awaitRearm()
        precondition(input.starts == 3 && model.listening)
        ControlAccess.allowed = false
        input.onWake(.draft("Ask Atlas"))
        try await settle()
        precondition(model.draft == "Ask Atlas" && model.phase == .cooldown)
        model.toggle()
        try await Task.sleep(nanoseconds: WakeCycle.cooldown)
        precondition(!input.running && model.phase == .off && input.starts == 3)
        precondition(model.draft == "Ask Atlas" && model.partial.isEmpty && model.testWords.isEmpty)
        ControlAccess.allowed = true
        model.startListening(test: true)
        try await settle()
        precondition(model.testing && input.running)
        input.onSpeech("Hey Sky")
        precondition(model.testWords == "Hey Sky")
        input.onSpeech(String(repeating: "x", count: 140))
        precondition(model.testWords.count == 90)
        model.handoff(.voice)
        model.stopSkydive()
        input.onWake(.voice)
        try await settle()
        precondition(model.phase == .off && !input.running && model.testWords.isEmpty)
        precondition(model.notice.contains("detected"))
        input.onWake(.voice)
        precondition(Skydive.events == [.voice, .voice])
        ControlAccess.allowed = false
        model.recheck()
        precondition(model.checking)
        try await Task.sleep(nanoseconds: 1_900_000_000)
        precondition(!model.access && !model.checking && model.accessFeedback.contains("Check 1"))
        model.notice = "Wake detected. Skydive control is off."
        model.recheck()
        try await Task.sleep(nanoseconds: 500_000_000)
        ControlAccess.allowed = true
        try await Task.sleep(nanoseconds: 600_000_000)
        precondition(model.access && !model.checking && model.accessFeedback.contains("Check 2"))
        precondition(model.notice.isEmpty)
        ControlAccess.allowed = false
        model.refreshAccess()
        precondition(!model.access && model.accessFeedback.isEmpty)
        precondition(ControlAccess.requests == 0)
        model.openControlSettings()
        precondition(ControlAccess.requests == 1 && !model.access)
        ControlAccess.allowed = true
        try await Task.sleep(nanoseconds: 1_250_000_000)
        precondition(model.access && model.accessFeedback == "Permission confirmed.")
        let reopened = Model(requestAccess: { nil })
        reopened.refreshAccess()
        precondition(reopened.access && ControlAccess.requests == 1)
        print("Delayed approval, visible recheck, revocation, automatic refresh and silent relaunch passed.")
        let denied = Model(requestAccess: { "denied" })
        denied.toggle()
        try await settle()
        precondition(denied.phase == .off && denied.notice == "denied")
        print("Wake, rearm, busy session, denial, cancellation and isolated test mode passed.")

        let controls = Model(requestAccess: { nil })
        let mic = Listener.current!
        var panels = 0
        controls.show = { panels += 1 }
        mic.onCommand(.end)
        controls.startListening(test: true)
        try await settle()
        mic.onCommand(.end)
        precondition(controls.phase == .off && Skydive.actions.isEmpty)
        controls.toggle()
        try await settle()
        controls.commandsEnabled = false
        mic.onCommand(.mute)
        mic.onCommand(.unmute)
        mic.onCommand(.stopListening)
        precondition(mic.running && Skydive.actions.isEmpty && Skydive.unmuteRequests == 0)
        controls.commandsEnabled = true
        mic.onPartial("please say Skydive end call")
        mic.onCommand(.end)
        mic.onPartial(nil)
        precondition(Skydive.actions.isEmpty)
        let before = panels
        mic.onCommand(.show)
        precondition(panels == before + 1)
        mic.onCommand(.mute)
        try await Task.sleep(nanoseconds: 400_000_000)
        precondition(controls.session == .muted && controls.listening && mic.running)
        mic.onCommand(.mute)
        let beforeResume = panels
        controls.draft = "Keep this draft"
        mic.onCommand(.resume)
        try await Task.sleep(nanoseconds: 400_000_000)
        mic.onCommand(.resume)
        precondition(controls.session == .live && Skydive.actions == [.mute, .resume])
        precondition(panels == beforeResume)
        for mode in [SessionState.idle, .unknown] {
            Skydive.remote = mode
            mic.onCommand(.unmute)
            mic.onCommand(.resume)
        }
        ControlAccess.allowed = false
        Skydive.remote = .live
        mic.onCommand(.unmute)
        mic.onCommand(.resume)
        ControlAccess.allowed = true
        precondition(Skydive.unmuteRequests == 0)
        for mode in [SessionState.live, .muted] {
            Skydive.remote = mode
            mic.onCommand(.unmute)
            try await Task.sleep(nanoseconds: 350_000_000)
            precondition(controls.notice.contains("showed unmuted") && Skydive.remote == mode)
        }
        Skydive.canPress = false
        mic.onCommand(.resume)
        Skydive.canPress = true
        for outcome in [MicRequest.alreadyOn, .unavailable, .failed] {
            Skydive.result = outcome
            mic.onCommand(.unmute)
        }
        Skydive.result = .sent
        Skydive.applyChanges = false
        mic.onCommand(.unmute)
        try await Task.sleep(nanoseconds: 1_150_000_000)
        precondition(controls.notice.contains("requested once") && Skydive.unmuteRequests == 6)
        Skydive.applyChanges = true
        Skydive.remote = .live
        precondition(panels == beforeResume && controls.draft == "Keep this draft")
        precondition(controls.listening && mic.running && Skydive.actions == [.mute, .resume])
        print("Unmute is mic-only. Resume and unmute preserve panel visibility, draft and listener.")
        mic.onCommand(.askEnd)
        precondition(controls.awaitingEnd)
        controls.commandsEnabled = false
        precondition(!controls.awaitingEnd)
        controls.commandsEnabled = true
        mic.onCommand(.confirm)
        mic.onCommand(.askEnd)
        Skydive.remote = .idle
        controls.refreshSession()
        Skydive.remote = .live
        mic.onCommand(.confirm)
        mic.onCommand(.askEnd)
        controls.cancelEnd()
        mic.onCommand(.confirm)
        mic.onCommand(.askEnd)
        Skydive.runningPID = 2
        mic.onCommand(.confirm)
        precondition(Skydive.actions.count == 2)
        mic.onCommand(.askEnd)
        mic.onCommand(.confirm)
        mic.onCommand(.confirm)
        mic.onCommand(.end)
        mic.onCommand(.resume)
        mic.onCommand(.askEnd)
        precondition(!controls.awaitingEnd && Skydive.actions == [.mute, .resume, .end])
        Skydive.remote = .muted
        mic.onCommand(.end)
        precondition(Skydive.actions.last == .end && Skydive.actions.count == 4)
        Skydive.remote = .live
        ControlAccess.allowed = false
        mic.onCommand(.end)
        ControlAccess.allowed = true
        Skydive.runningPID = nil
        mic.onCommand(.resume)
        Skydive.runningPID = 2
        mic.onCommand(.stopListening)
        mic.onCommand(.end)
        precondition(!mic.running && !controls.wake.enabled && Skydive.actions.count == 4)
        controls.toggle()
        try await settle()
        precondition(mic.running)
        Skydive.applyChanges = false
        mic.onCommand(.mute)
        try await Task.sleep(nanoseconds: 1_500_000_000)
        precondition(controls.notice.contains("Couldn’t verify") && Skydive.actions.count == 5)
        mic.onCommand(.askEnd)
        try await Task.sleep(nanoseconds: 10_200_000_000)
        mic.onCommand(.confirm)
        precondition(!controls.awaitingEnd && Skydive.actions.count == 5)
        controls.shutdown()
        precondition(Skydive.events == [.voice, .voice])
        print("Shortcut effects, session binding, expiry, no retries and mic resume passed.")
    }
}
