import AppKit
import Speech
import AVFoundation

@MainActor
final class Model: ObservableObject {
    enum Phase { case off, authorizing, armed, capturing, opening, cooldown, recovering }
    @Published var phase = Phase.off { didSet { updateIcon() } }
    @Published var partial = ""
    @Published var draft = ""
    @Published var notice = ""
    @Published var access = Skydive.trusted
    @Published private(set) var accessFeedback = ""
    @Published private(set) var checking = false
    private var accessTask: Task<Void, Never>?
    private var checkNumber = 0
    @Published var keepListening = UserDefaults.standard.bool(forKey: "keepListening") {
        didSet {
            UserDefaults.standard.set(keepListening, forKey: "keepListening")
            if !keepListening && phase == .recovering { shutdown() }
        }
    }
    @Published private(set) var recoveryStatus = ""
    private let authorized: () -> Bool
    private let waitForRetry: (Int) async throws -> Void
    private var retryCount = 0
    private var firstBuffer: ContinuousClock.Instant?
    @Published var oneShot = UserDefaults.standard.object(forKey: "endAfterTask") as? Bool ?? true {
        didSet { UserDefaults.standard.set(oneShot, forKey: "endAfterTask") }
    }
    @Published var commandsEnabled = UserDefaults.standard.object(forKey: "localCommands") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(commandsEnabled, forKey: "localCommands")
            if !commandsEnabled { cancelEnd() }
        }
    }
    @Published private(set) var session = SessionState.unknown
    private var verifiedNotice: String?
    @Published private(set) var awaitingEnd = false
    private var pendingEnd: (pid: Int32, deadline: ContinuousClock.Instant)?
    private var expiry: Task<Void, Never>?
    private var verification: Task<Void, Never>?
    var show: () -> Void = {}
    var hide: () -> Void = {}
    var updateIcon: () -> Void = {}
    private let listener = Listener()
    private let requestAccess: () async -> String?
    private var panelRequest: Task<Void, Never>?
    private var operation: Task<Void, Never>?
    @Published private(set) var wake = WakeCycle()
    @Published private(set) var level = 0.0
    @Published private(set) var testWords = ""
    var audioStatus: String {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .notDetermined: return "Mic approval needed"
        case .authorized: break
        default: return "Mic access blocked"
        }
        switch SFSpeechRecognizer.authorizationStatus() {
        case .notDetermined: return "Speech approval needed"
        case .authorized: return "Mic and speech allowed"
        default: return "Speech access blocked"
        }
    }
    var testing: Bool { wake.mode == .test }
    var panelVisible: () -> Bool = { true }
    var listening: Bool { phase == .armed || phase == .capturing }
    var prompt: String { Prompt.compose(draft, endSession: oneShot) }

    private static func authorize() async -> String? {
        var mic = AVCaptureDevice.authorizationStatus(for: .audio)
        if mic == .notDetermined {
            mic = await AVCaptureDevice.requestAccess(for: .audio) ? .authorized : .denied
        }
        guard mic == .authorized else {
            return "Allow Microphone access in Privacy & Security, then try again."
        }
        guard !Task.isCancelled else { return nil }
        var speech = SFSpeechRecognizer.authorizationStatus()
        if speech == .notDetermined {
            speech = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
            }
        }
        return speech == .authorized ? nil : "Allow Speech Recognition in Privacy & Security, then try again."
    }

    init(requestAccess: (() async -> String?)? = nil,
         authorized: @escaping () -> Bool = { Listener.authorized },
         waitForRetry: @escaping (Int) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.authorized = authorized
        self.waitForRetry = waitForRetry
        self.requestAccess = requestAccess ?? Self.authorize
        listener.onLevel = { [weak self] rms in
            guard let self, self.listening else { return }
            // Count arriving buffers, even silence, while the panel is hidden.
            if self.firstBuffer == nil {
                self.firstBuffer = .now
                if self.retryCount > 0 {
                    self.recoveryStatus = "Local audio resumed. " + self.recoveryStatus
                }
            }
            if let first = self.firstBuffer, first.duration(to: .now) >= .seconds(60) {
                self.retryCount = 0
            }
            guard self.panelVisible() else { return }
            let value = min(1, max(0, (20 * log10(max(rms, 0.00001)) + 90) / 80))
            if abs(self.level - value) > 0.02 || (value == 0 && self.level != 0) {
                self.level = value
            }
        }
        listener.onSpeech = { [weak self] text in
            if let self, self.testing { self.testWords = String(text.suffix(90)) }
        }
        listener.onCommand = { [weak self] phrase in
            guard let self, self.phase == .armed else { return }
            if self.testing {
                self.shutdown("Detected “" + phrase.rawValue + "”. Test only. No action taken.")
                return
            }
            guard self.commandsEnabled, self.wake.mode == .listening else { return }
            self.handle(phrase)
        }
        listener.onPartial = { [weak self] text in
            guard let self, self.listening else { return }
            self.partial = text ?? ""
            if text != nil, self.phase != .capturing {
                self.verification?.cancel()
                self.cancelEnd()
                self.notice = ""
                self.phase = .capturing
                self.show()
            } else if text == nil, self.phase == .capturing {
                self.phase = .armed
            }
        }
        listener.onInterruption = { [weak self] reason in self?.recover(reason) }
        listener.onError = { [weak self] message in self?.shutdown(message) }
        listener.onWake = { [weak self] event in
            guard let self else { return }
            switch self.wake.mode {
            case .off: return
            case .test:
                self.shutdown(event == .voice
                    ? "Wake phrase detected. No Skydive action taken. Test mic off."
                    : "Wake phrase and request detected. Nothing sent. Test ended with the mic off.")
            case .listening: self.handoff(event)
            }
        }
    }

    func refreshSession() {
        guard !testing else { return }
        let current = access ? Skydive() : nil
        let snapshot = current?.state ?? .unknown
        if session != snapshot {
            if notice == verifiedNotice { notice = "" }
            verifiedNotice = nil
            session = snapshot
        }
        if let pendingEnd, current?.pid != pendingEnd.pid || snapshot != .live { cancelEnd() }
    }

    func cancelEnd() {
        expiry?.cancel()
        expiry = nil
        pendingEnd = nil
        awaitingEnd = false
    }

    private func handle(_ phrase: LocalPhrase) {
        let prior = pendingEnd
        cancelEnd()
        switch phrase {
        case .openPanel:
            openPanel()
            return
        case .show:
            show()
            return
        case .stopListening:
            shutdown("Local mic off. Skydive’s own voice setting is unchanged. Use the wake switch to resume.")
            return
        case .confirm where prior == nil:
            return
        default: break
        }
        verification?.cancel()
        let quiet = phrase == .resume || phrase == .unmute

        // Bind a conversational end request to an existing live voice
        // session. Idle, unknown and expired confirmations never launch it.
        guard let target = Skydive() else {
            session = .unknown
            if phrase != .askEnd && phrase != .confirm {
                notice = "Skydive unavailable. Check that it’s running and control is allowed."
                if !quiet { show() }
            }
            return
        }
        session = target.state
        let action: SessionAction
        switch phrase {
        case .askEnd:
            guard session == .live else { return }
            pendingEnd = (target.pid, .now.advanced(by: .seconds(10)))
            awaitingEnd = true
            notice = ""
            show()
            expiry = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard !Task.isCancelled else { return }
                self?.cancelEnd()
            }
            return
        case .confirm:
            guard let prior, prior.deadline > .now, prior.pid == target.pid, session == .live else { return }
            action = .end
        case .end: action = .end
        case .mute: action = .mute
        case .unmute:
            unmute(target)
            return
        case .resume: action = .resume
        case .show, .openPanel, .stopListening: return
        }
        guard session.permits(action) else {
            notice = "No change. " + session.rawValue + "."
            verifiedNotice = notice
            if !quiet { show() }
            return
        }
        guard target.perform(action) else {
            notice = "Couldn’t request “" + action.rawValue + "”. Check Skydive."
            if !quiet { show() }
            return
        }
        notice = "Requested “" + action.rawValue + "”. Checking Skydive…"
        if !quiet { show() }
        verification = Task { [weak self] in
            // Only read back state. Never retry a press.
            for _ in 0..<5 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled, let self else { return }
                self.refreshSession()
                if self.session == action.expected && Skydive.runningPID == target.pid {
                    switch action {
                    case .mute: self.notice = "Menu shows voice off. Check Skydive’s mic icon. Local mic on for “Skydive resume”."
                    case .resume: self.notice = "Skydive voice on. Local mic on."
                    case .end: self.notice = "Skydive task ended. Local wake mic still on."
                    }
                    self.verifiedNotice = self.notice
                    return
                }
            }
            self?.notice = "Couldn’t verify “" + action.rawValue + "”. Check Skydive’s own controls."
        }
    }

    // Keep panel visibility unchanged, including on failure. Do not call
    // Start Voice or infer the microphone state from the voice menu.
    private func unmute(_ target: Skydive) {
        guard session.hasActiveTask else {
            notice = "Unmute skipped. No verified active Skydive task."
            return
        }
        switch target.requestUnmute() {
        case .alreadyOn:
            notice = "Skydive’s mic already appears on."
        case .unavailable:
            notice = "Unmute unavailable. Expand Skydive’s text field and check the mic button."
        case .failed:
            notice = "Couldn’t press Unmute microphone. Check Skydive’s mic button."
        case .sent:
            notice = "Requested mic unmute. Checking Skydive…"
            verification = Task { [weak self] in
                for _ in 0..<4 {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard !Task.isCancelled, let self else { return }
                    guard Skydive.runningPID == target.pid, let current = Skydive(),
                          current.pid == target.pid, current.state.hasActiveTask else { break }
                    if current.showsUnmuted {
                        self.notice = "Skydive’s mic control showed unmuted."
                        return
                    }
                }
                self?.notice = "Unmute requested once. Check Skydive’s mic icon to confirm."
            }
        }
    }

    func refreshAccess() {
        let fresh = ControlAccess.check()
        if fresh != access {
            access = fresh
            accessFeedback = ""
        }
        if fresh && notice.contains("Skydive control is off.") { notice = "" }
    }

    func recheck() {
        checkNumber += 1
        checking = true
        accessFeedback = "Checking macOS permissions…"
        monitorAccess(manual: true)
    }

    private func monitorAccess(manual: Bool) {
        accessTask?.cancel()
        accessTask = Task { [weak self] in
            // A settings change can arrive after the initial check. The
            // nonactivating panel doesn't reliably get focus notifications.
            for attempt in 0..<(manual ? 4 : 90) {
                try? await Task.sleep(nanoseconds: manual ? 400_000_000 : 1_000_000_000)
                guard !Task.isCancelled, let self else { return }
                self.refreshAccess()
                if self.access || (manual && attempt == 3) { break }
            }
            guard !Task.isCancelled, let self else { return }
            self.checking = false
            if manual {
                let result = self.access ? "Skydive control allowed." :
                    "macOS hasn’t confirmed access for this build. If already listed, replace only the Hey Skydive entry and select Skydive."
                self.accessFeedback = "Check \(self.checkNumber) · " + result
            } else {
                self.accessFeedback = self.access ? "Permission confirmed." : "Click Recheck after approving."
            }
        }
    }

    func openControlSettings() {
        let opened = ControlAccess.openSettings()
        checking = false
        refreshAccess()
        accessFeedback = opened
            ? "Watching for approval. If missing, click + → Recently Requested → Hey Skydive."
            : "Open System Settings → Privacy & Security → " + ControlAccess.pane + " manually."
        monitorAccess(manual: false)
    }

    private func cancelPanelRequest() {
        panelRequest?.cancel()
        panelRequest = nil
    }

    // Opening the app alone must not interrupt the local listener or edit a draft.
    func openPanel() {
        guard !testing, phase != .opening, phase != .authorizing, panelRequest == nil else { return }
        cancelEnd()
        verification?.cancel()
        notice = "Opening Skydive…"
        panelRequest = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let problem = await Skydive.openPanel()
            guard !Task.isCancelled, let self else { return }
            self.panelRequest = nil
            self.notice = problem ?? "Requested the Skydive panel."
            if problem != nil { self.show() }
        }
    }

    func shutdown(_ message: String = "") {
        cancelPanelRequest()
        operation?.cancel()
        operation = nil
        cancelEnd()
        verification?.cancel()
        verification = nil
        wake.stop()
        retryCount = 0
        recoveryStatus = ""
        testWords = ""
        level = 0
        listener.stop()
        partial = ""
        phase = .off
        notice = message
        if !message.isEmpty { show() }
    }

    func toggle() {
        guard phase == .off else { return shutdown() }
        startListening(test: false)
    }

    func startListening(test: Bool) {
        guard phase == .off || (test && phase == .armed) else { return }
        shutdown()
        wake.begin(test: test)
        notice = ""
        phase = .authorizing
        operation = Task {
            let problem = await requestAccess()
            guard !Task.isCancelled else { return }
            if let problem { return shutdown(problem) }
            arm()
            if testing {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled, testing else { return }
                shutdown(testWords.isEmpty
                    ? "No speech recognized in 15 seconds. Check your Mac’s audio input. Test mic off."
                    : "Speech detected, but no wake phrase matched. Test mic off.")
            }
        }
    }

    private func recover(_ reason: String) {
        guard listening, wake.shouldRearm, keepListening else { return shutdown(reason) }
        guard authorized() else { return shutdown("Check Microphone and Speech Recognition permissions in Privacy & Security.") }
        let delays = [2, 4, 8, 16, 32, 60, 60]
        guard retryCount < delays.count else {
            return shutdown(reason + " Local retries exhausted. Check input and switch the wake mic on again.")
        }
        let delay = delays[retryCount]
        retryCount += 1
        cancelEnd()
        operation?.cancel()
        partial = ""
        level = 0
        phase = .recovering
        recoveryStatus = reason
        operation = Task { [weak self, waitForRetry] in
            do { try await waitForRetry(delay) } catch { return }
            guard !Task.isCancelled, let self, self.phase == .recovering,
                  self.keepListening, self.wake.shouldRearm else { return }
            self.arm()
        }
    }

    private func arm() {
        guard authorized() else { return shutdown("Check Microphone and Speech Recognition permissions in Privacy & Security.") }
        firstBuffer = nil
        phase = .armed
        listener.start()
    }

    func handoff(_ event: Handoff) {
        guard !testing, phase != .authorizing, phase != .opening else { return }
        cancelPanelRequest()
        cancelEnd()
        verification?.cancel()
        operation?.cancel()
        listener.stop()
        retryCount = 0
        recoveryStatus = ""
        partial = ""
        level = 0
        phase = .opening
        let action: Handoff
        switch event {
        case .draft(let text):
            draft = text
            action = .draft(prompt)
        case .voice: action = .voice
        }
        notice = ""
        refreshAccess()
        operation = Task {
            let problem: String?
            if !access {
                problem = "Skydive control is off. Click Recheck to verify access for this build."
            } else {
                hide()
                do {
                    let target = try await Skydive.connect()
                    guard !Task.isCancelled else { return }
                    problem = await target.open(action)
                } catch {
                    problem = error.localizedDescription
                }
            }
            guard !Task.isCancelled else { return }
            if let problem {
                notice = (wake.enabled ? "Wake detected. " : "") + problem
                show()
            } else {
                notice = action == .voice
                    ? "Start Voice requested. Check Skydive’s mic. Live voice uses its own instructions."
                    : "Draft placed in Skydive. Review it there and press Return to send."
            }
            // Never wait for a remote task to finish. The local switch owns
            // the listener, including when a handoff is declined or fails.
            guard wake.shouldRearm else { phase = .off; return }
            phase = .cooldown
            try? await Task.sleep(nanoseconds: WakeCycle.cooldown)
            guard !Task.isCancelled, wake.shouldRearm else { return }
            arm()
        }
    }

    func stopSkydive() {
        guard !testing else { return }
        cancelPanelRequest()
        if phase == .opening {
            // A Stop while waiting for a cold launch must cancel the pending Start Voice.
            operation?.cancel()
            if wake.shouldRearm { arm() } else { phase = .off }
        }
        cancelEnd()
        verification?.cancel()
        notice = Skydive()?.stop() == true
            ? "Requested Stop Skydive. Check its mic indicator."
            : "Stop unavailable. Use Stop inside Skydive if it’s active."
    }

    func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        notice = pasteboard.setString(text, forType: .string) ? "Copied to clipboard." : "Copy failed."
    }
}
