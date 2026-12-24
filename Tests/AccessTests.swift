import Foundation

// Verify option construction without prompting, opening Settings or reading
// any target UI. Permission grants are tested only by the person using the app.
final class FakeItem: SessionMenuItem {
    let title: String
    let menuEnabled: Bool?
    var presses = 0
    init(_ title: String, _ enabled: Bool? = true) {
        self.title = title
        self.menuEnabled = enabled
    }
    func press() -> Bool { presses += 1; return menuEnabled == true }
}

@main enum AccessTests {
    @MainActor static func main() async throws {
        precondition(Skydive.panelLink.absoluteString == "codex://skydive")
        precondition(Skydive.hostID == "com.openai.codex" && Skydive.id == "com.openai.sky.dive")
        let warm = try await Skydive.resolveProcess(current: { 123 }, request: {
            fatalError("Existing Skydive must not receive a second launch request")
        })
        precondition(warm == 123)
        var requests = 0
        var probesForProcess = 0
        let cold = try await Skydive.resolveProcess(current: { () -> Int? in
            probesForProcess += 1
            return probesForProcess == 3 ? 456 : nil
        }, request: { requests += 1 })
        precondition(cold == 456 && requests == 1)
        do {
            let _: Int = try await Skydive.resolveProcess(timeout: .zero, current: { nil },
                                                         request: { requests += 1 })
            fatalError("Expected host timeout")
        } catch Skydive.LaunchFailure.timeout { precondition(requests == 2) }
        do {
            let _: Int = try await Skydive.resolveProcess(current: { nil },
                                        request: { throw Skydive.LaunchFailure.rejected })
            fatalError("Expected launch rejection")
        } catch Skydive.LaunchFailure.rejected {}
        let pendingHost = Task { @MainActor in
            try await Skydive.resolveProcess(current: { nil as Int? },
                                             request: { fatalError("Cancelled launch sent link") })
        }
        pendingHost.cancel()
        do { _ = try await pendingHost.value; fatalError("Expected cancellation") }
        catch is CancellationError {}
        print("Host launch, reuse, delayed process, rejection, timeout and cancellation passed.")
        var micPresses = 0
        var names = ["Microphone muted", "Unmute microphone"]
        var available = true
        let button = MicrophoneButton(labels: { names }, enabled: { available }, press: {
            micPresses += 1
            names = ["Mute microphone"]
            return true
        })
        let mic = MicrophoneControls(buttons: [button])
        precondition(mic.unmute { false } == .unavailable)
        precondition(MicrophoneControls(buttons: [button, button]).unmute { true } == .unavailable)
        precondition(MicrophoneControls(buttons: []).unmute { true } == .unavailable)
        available = false
        precondition(mic.unmute { true } == .unavailable)
        available = true
        precondition(mic.unmute { true } == .sent && mic.showsUnmuted)
        precondition(mic.unmute { true } == .alreadyOn && micPresses == 1)
        for labels in [["Microphone"], ["Microphone muted"], ["Unmute Remote Playback"],
                       ["Start Voice"], ["Unmute microphone", "Mute microphone"]] {
            names = labels
            precondition(mic.unmute { true } == .unavailable)
        }
        names = ["Unmute microphone"]
        let changed = mic.unmute { names = ["Mute microphone"]; return true }
        precondition(changed == .alreadyOn && micPresses == 1)
        print("Mic-only button checked for changed, missing, disabled and conflicting labels.")
        let start = FakeItem("Start Voice")
        let stop = FakeItem("Stop Voice")
        let end = FakeItem("Stop Skydive")
        let live = SessionMenu(items: [end, stop])
        let muted = SessionMenu(items: [end, start])
        let idle = SessionMenu(items: [FakeItem("Stop Skydive", false), start])
        precondition(live.state == .live && live.perform(.mute) && !live.perform(.resume))
        precondition(muted.state == .muted && muted.perform(.resume) && !muted.perform(.mute))
        precondition(live.perform(.end) && muted.perform(.end))
        for menu in [idle, SessionMenu(items: [start]), SessionMenu(items: [start, stop, end]),
                     SessionMenu(items: [stop, stop, end]), SessionMenu(items: [end, end, start]),
                     SessionMenu(items: [end, start, FakeItem("Stop Voice", nil)]),
                     SessionMenu(items: [end, FakeItem("Stop Voice", false)])] {
            for action in [SessionAction.mute, .resume, .end] { precondition(!menu.perform(action)) }
        }
        precondition(!SessionMenu(items: [stop, stop, end]).perform(.mute))
        precondition(start.presses == 1 && stop.presses == 1 && end.presses == 2)
        let show = FakeItem("Show Composer")
        let inactive = FakeItem("Stop Skydive", false)
        for menu in [[show, end, start], [show, end, stop], [show], [show, show, inactive, start]] {
            precondition(!SessionMenu(items: menu).showComposer())
        }
        precondition(SessionMenu(items: [show, inactive, start]).showComposer())
        precondition(show.presses == 1 && start.presses == 1 && stop.presses == 1 && end.presses == 2)
        var pending: [SessionState] = [.unknown, .unknown, .idle]
        let readyAfterLaunch = await Skydive.waitForSession { pending.removeFirst() }
        precondition(readyAfterLaunch && pending.isEmpty)
        let timedOut = await Skydive.waitForSession(timeout: .zero) { .unknown }
        let terminated = await Skydive.waitForSession { nil }
        precondition(!timedOut && !terminated)
        let cancelledLaunch = Task { @MainActor in
            await Skydive.waitForSession { fatalError("cancelled launch probed session") }
        }
        cancelledLaunch.cancel()
        let didLaunch = await cancelledLaunch.value
        precondition(!didLaunch)
        print("Verified delayed startup, timeout, cancellation and idle-only Show Composer.")
        let key = "testTarget"
        for prompt in [false, true] {
            let scoped = ControlAccess.options(prompt: prompt, scoped: true, key: key)!
            precondition(scoped[key] as? String == "com.openai.sky.dive")
            precondition(scoped[ControlAccess.promptKey] as? Bool == prompt)
            precondition(scoped.count == 2)
            precondition(ControlAccess.options(prompt: prompt, scoped: true, key: nil) == nil)
            let legacy = ControlAccess.options(prompt: prompt, scoped: false, key: nil)!
            precondition(legacy.count == 1 && legacy[ControlAccess.promptKey] as? Bool == prompt)
        }
        if #available(macOS 27.3, *) {
            precondition(ControlAccess.scoped && ControlAccess.targetKey != nil)
            precondition(ControlAccess.steps.contains("System & App Protection Override"))
            precondition(ControlAccess.steps.contains("At Any Time"))
            print("Resolved scoped AX option:", ControlAccess.targetKey!)
        }
        print("Control permission checks passed.")
        let clock = ContinuousClock()
        let begin = clock.now
        var probes = 0
        await Skydive.waitForActivation { probes += 1; return true }
        precondition(probes == 1)
        let ready = clock.now
        await Skydive.waitForActivation { false }
        let fallback = clock.now
        precondition(ready.duration(to: fallback) >= .milliseconds(180))
        var delayedChecks = 0
        await Skydive.waitForActivation {
            delayedChecks += 1
            return delayedChecks >= 3
        }
        let delayed = clock.now
        precondition(delayedChecks == 3)
        let cancelled = Task { @MainActor in
            await Skydive.waitForActivation { fatalError("cancelled task probed activation") }
        }
        cancelled.cancel()
        await cancelled.value
        print("Simulated activation waits: ready", begin.duration(to: ready),
              "inactive", ready.duration(to: fallback), "ready on third check", fallback.duration(to: delayed))
    }
}
