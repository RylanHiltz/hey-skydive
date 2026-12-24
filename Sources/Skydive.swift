import AppKit
import ApplicationServices

// These are visible UI commands, not a public Skydive API. Scope every action
// to the installed Skydive process. No global shortcuts or synthetic typing.
protocol SessionMenuItem {
    var title: String { get }
    var menuEnabled: Bool? { get }
    func press() -> Bool
}

// Read only the Session submenu of the target process. Tests provide
// in-memory items to exercise the identical validation and press path.
struct SessionMenu<Item: SessionMenuItem> {
    let items: [Item]

    private func snapshot() -> (state: SessionState, enabled: [SessionAction: Item]) {
        var seen = Set<SessionAction>()
        var enabled = [SessionAction: Item]()
        for item in items {
            guard let action = SessionAction(rawValue: item.title) else { continue }
            guard seen.insert(action).inserted, let available = item.menuEnabled else {
                return (.unknown, [:])
            }
            if available { enabled[action] = item }
        }
        guard seen.contains(.end) else { return (.unknown, [:]) }
        let state = SessionState(startVoice: enabled[.resume] != nil,
                                 stopVoice: enabled[.mute] != nil, stopTask: enabled[.end] != nil)
        return (state, enabled)
    }

    var state: SessionState { snapshot().state }

    func showComposer() -> Bool {
        let matches = items.filter { $0.title == "Show Composer" }
        guard matches.count == 1, let show = matches.first, show.menuEnabled == true,
              state == .idle, show.title == "Show Composer" else { return false }
        return show.press()
    }

    func perform(_ action: SessionAction) -> Bool {
        let menu = snapshot()
        guard menu.state.permits(action), let item = menu.enabled[action],
              item.title == action.rawValue else { return false }
        return item.press()
    }
}

extension AXUIElement: SessionMenuItem {
    func read<T>(_ attribute: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value as? T
    }
    var children: [AXUIElement] { read(kAXChildrenAttribute) ?? [] }
    var title: String { read(kAXTitleAttribute) ?? "" }
    var menuEnabled: Bool? { read(kAXEnabledAttribute) }
    var enabled: Bool { menuEnabled == true }
    func press() -> Bool {
        enabled && AXUIElementPerformAction(self, kAXPressAction as CFString) == .success
    }
    var isDraftField: Bool {
        guard let role: String = read(kAXRoleAttribute),
              [kAXTextAreaRole, kAXTextFieldRole].contains(role),
              let subrole: String = read(kAXSubroleAttribute) ?? "plain",
              subrole != kAXSecureTextFieldSubrole, enabled else { return false }
        var writable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(self, kAXValueAttribute as CFString, &writable) == .success
            && writable.boolValue
    }
}

struct Skydive {
    static let id = "com.openai.sky.dive"
    static let help = "Open Skydive with your ChatGPT shortcut (default ⌃Space). Use ⌘D there to switch modes."
    static var running: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: id).first
    }
    static var runningPID: Int32? { running?.processIdentifier }
    static let hostID = "com.openai.codex"
    static let panelLink = URL(string: "codex://skydive")!
    static var controlURL: URL? {
        if let url = running?.bundleURL { return url }
        // Display only. ChatGPT chooses the executable when opening the panel.
        let installed = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/skydive/Skydive.app")
        return Bundle(url: installed)?.bundleIdentifier == id ? installed : nil
    }
    static var trusted: Bool { ControlAccess.check() }

    let process: NSRunningApplication
    let app: AXUIElement
    init?() {
        guard Self.trusted, let target = Self.running else { return nil }
        process = target
        app = AXUIElementCreateApplication(target.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.35)
    }
    var commands: [AXUIElement] {
        guard let bar: AXUIElement = app.read(kAXMenuBarAttribute),
              let session = bar.children.first(where: { $0.title == "Session" }) else { return [] }
        return session.children.first?.children ?? []
    }
    var pid: Int32 { process.processIdentifier }

    var state: SessionState {
        process.isTerminated ? .unknown : SessionMenu(items: commands).state
    }

    // Voice shortcuts never launch, activate, post keys or use a toggle.
    func perform(_ action: SessionAction) -> Bool {
        guard !process.isTerminated else { return false }
        return SessionMenu(items: commands).perform(action)
    }

    // Inspect only controls owned by Skydive, on demand. Never activate it,
    // expand the composer, read field values, click coordinates or send keys.
    private var microphones: MicrophoneControls {
        let empty = MicrophoneControls(buttons: [])
        guard !process.isTerminated, Self.runningPID == pid,
              let windows: [AXUIElement] = app.read(kAXWindowsAttribute) else { return empty }
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(300))
        var stack = windows.filter { $0.read(kAXMinimizedAttribute) != true }
        var seen = Set<AXUIElement>()
        var buttons: [MicrophoneButton] = []
        while let node = stack.popLast() {
            guard seen.count < 192, ContinuousClock.now < deadline else { return empty }
            guard seen.insert(node).inserted else { continue }
            var owner = pid_t()
            guard AXUIElementGetPid(node, &owner) == .success, owner == pid,
                  let role: String = node.read(kAXRoleAttribute) else { continue }
            switch role {
            case kAXButtonRole, kAXCheckBoxRole:
                guard node.read("AXHidden") != true else { continue }
                let labels = { () -> [String] in
                    [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute].compactMap {
                        node.read($0) as String?
                    }
                }
                buttons.append(MicrophoneButton(labels: labels, enabled: { node.enabled },
                    press: { node.press() }))
            case kAXWindowRole, kAXGroupRole, kAXToolbarRole, kAXSplitGroupRole, kAXScrollAreaRole:
                stack.append(contentsOf: node.children)
            default: break
            }
        }
        return MicrophoneControls(buttons: buttons)
    }

    func requestUnmute() -> MicRequest {
        microphones.unmute { Self.runningPID == pid && state.hasActiveTask }
    }

    var showsUnmuted: Bool { microphones.showsUnmuted }

    @discardableResult func stop() -> Bool {
        commands.first { $0.title == "Stop Skydive" }?.press() == true
    }

    enum LaunchFailure: String, LocalizedError {
        case missingHost = "Couldn’t locate ChatGPT on this Mac."
        case rejected = "ChatGPT couldn’t open the Skydive link. Check ChatGPT setup."
        case timeout = "ChatGPT received the request, but Skydive didn’t appear within 15 seconds."
        case exited = "Skydive opened and then quit. Check Skydive setup in ChatGPT."
        case permission = "Skydive control is off. Recheck access for the running Skydive app."
        case menu = "Skydive opened, but its Session controls weren’t ready. Check control access and finish setup."
        var errorDescription: String? { rawValue }
    }

    // Opening the URL returns ChatGPT, not the Skydive process it starts.
    // Send the link once. A second invocation could toggle an existing panel.
    @MainActor static func resolveProcess<Process>(timeout: Duration = .seconds(15),
                                                  current: () -> Process?,
                                                  request: () async throws -> Void) async throws -> Process {
        try Task.checkCancellation()
        if let existing = current() { return existing }
        try await request()
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while true {
            try Task.checkCancellation()
            if let launched = current() { return launched }
            guard ContinuousClock.now < deadline else { throw LaunchFailure.timeout }
            try await Task.sleep(for: .milliseconds(150))
        }
    }

    @MainActor private static func launch() async throws -> NSRunningApplication {
        try await resolveProcess(current: { running }) {
            let workspace = NSWorkspace.shared
            guard let host = NSRunningApplication.runningApplications(withBundleIdentifier: hostID).first?.bundleURL
                    ?? workspace.urlForApplication(withBundleIdentifier: hostID),
                  Bundle(url: host)?.bundleIdentifier == hostID else { throw LaunchFailure.missingHost }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = false
            let opened = try? await workspace.open([panelLink], withApplicationAt: host, configuration: configuration)
            guard opened?.bundleIdentifier == hostID else { throw LaunchFailure.rejected }
        }
    }

    @MainActor static func waitForSession(timeout: Duration = .seconds(10),
                                         probe: () -> SessionState?) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while !Task.isCancelled {
            guard let state = probe() else { return false }
            if state != .unknown { return true }
            guard ContinuousClock.now < deadline else { return false }
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return false }
        }
        return false
    }

    @MainActor private static func readyTarget(_ process: NSRunningApplication) async -> Skydive? {
        var target: Skydive?
        let ready = await waitForSession {
            guard !process.isTerminated, trusted else { return nil }
            guard let current = Skydive() else { return .unknown }
            guard current.pid == process.processIdentifier else { return nil }
            target = current
            return current.state
        }
        return ready && !Task.isCancelled ? target : nil
    }

    @MainActor static func openPanel() async -> String? {
        let process: NSRunningApplication
        do { process = try await launch() }
        catch { return error.localizedDescription }
        guard !Task.isCancelled, !process.isTerminated else { return LaunchFailure.exited.rawValue }
        process.unhide()
        process.activate(options: [])
        // Opening an app needs no Accessibility grant. Only use the explicit
        // Show command when control is already allowed and the task is idle.
        if trusted, let target = await readyTarget(process), !Task.isCancelled {
            _ = SessionMenu(items: target.commands).showComposer()
        }
        return process.isTerminated ? LaunchFailure.exited.rawValue : nil
    }

    @MainActor static func connect() async throws -> Skydive {
        guard trusted else { throw LaunchFailure.permission }
        let process = try await launch()
        if let target = await readyTarget(process) { return target }
        try Task.checkCancellation()
        if process.isTerminated { throw LaunchFailure.exited }
        throw trusted ? LaunchFailure.menu : LaunchFailure.permission
    }

    // Start Voice is a menu action, not a text field. It needn't wait for
    // composer focus once activation is confirmed. Non-activating windows
    // retain the previous 180 ms grace period. The caller rechecks busy state.
    @MainActor static func waitForActivation(_ active: () -> Bool) async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .milliseconds(180))
        while !Task.isCancelled && !active() && clock.now < deadline {
            try? await clock.sleep(until: min(deadline, clock.now.advanced(by: .milliseconds(15))))
        }
    }

    @MainActor func open(_ action: Handoff) async -> String? {
        guard !process.isTerminated, !Task.isCancelled else { return "Skydive unavailable." }
        guard state == .idle else { return "Skydive is busy or unavailable. It was left alone." }
        process.unhide()
        process.activate(options: [])
        if action == .voice {
            await Self.waitForActivation { process.isActive }
        } else {
            try? await Task.sleep(nanoseconds: 180_000_000)
        }
        guard !Task.isCancelled, !process.isTerminated else { return "Cancelled." }
        let items = commands
        guard SessionMenu(items: items).state == .idle else {
            return "Skydive is busy or unavailable. It was left alone."
        }
        switch action {
        case .voice:
            guard let voice = items.first(where: { $0.title == "Start Voice" }), voice.press() else {
                return "Couldn’t find an available Start Voice command. " + Self.help
            }
            try? await Task.sleep(nanoseconds: 850_000_000)
            if commands.contains(where: { $0.title == "Start Voice" && $0.enabled }) {
                return "Couldn’t verify voice. Check Skydive’s mic before speaking."
            }
            return nil
        case .draft(let text):
            _ = SessionMenu(items: items).showComposer()
            for _ in 0..<25 {
                if Task.isCancelled { return "Cancelled." }
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled, !process.isTerminated, state == .idle else { break }
                guard let field: AXUIElement = app.read(kAXFocusedUIElementAttribute),
                      field.isDraftField else { continue }
                var pid = pid_t()
                guard AXUIElementGetPid(field, &pid) == .success, pid == process.processIdentifier,
                      field.read(kAXValueAttribute) as String? == "" else {
                    return "Existing or unreadable draft left untouched. Copy your request below."
                }
                guard AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString,
                                                   text as CFString) == .success else { break }
                try? await Task.sleep(nanoseconds: 120_000_000)
                if field.read(kAXValueAttribute) as String? == text { return nil }
                break
            }
            return "Couldn’t verify an empty Skydive composer. Review and copy the draft below."
        }
    }
}
