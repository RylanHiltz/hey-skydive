import SwiftUI

struct Panel: View {
    @ObservedObject var model: Model
    @State private var details = false
    @State private var paths = false
    @State private var phrases = false
    @AppStorage("releaseRepository") private var repository = Bundle.main.object(forInfoDictionaryKey: "GitHubRepository") as? String ?? ""
    @State private var editingUpdates = false
    @State private var sourceInput = ""
    @State private var update: ReleaseSource.Status = .idle
    @State private var checkID = UUID()
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private let switchInset: CGFloat = 14
    private let accent = Color(red: 0.05, green: 0.49, blue: 0.44)

    private var title: String {
        switch model.phase {
        case .recovering: return "Retrying local mic"
        case .off: return "Wake mic off"
        case .authorizing: return "Waiting for access"
        case .armed: return model.testing ? "Testing locally" : "Listening locally"
        case .capturing: return "Wake phrase detected"
        case .opening: return "Opening Skydive"
        case .cooldown: return "Rearming wake phrase"
        }
    }
    private var subtitle: String {
        switch model.phase {
        case .recovering: return model.recoveryStatus + " Switch off to cancel."
        case .off: return "Use the switch to resume local listening."
        case .armed where model.testing:
            return model.testWords.isEmpty ? "Try “Hey Sky”, “Hey Skydive” or a shortcut. No actions for 15 seconds." : "Heard “" + model.testWords + "”"
        case .armed: return "Say “Hey Sky” or “Hey Skydive”. Pause for voice or keep talking to draft."
        case .capturing: return model.partial.isEmpty ? "Keep talking to draft, or pause for voice." : model.partial
        case .authorizing: return "Microphone and Speech Recognition"
        case .opening: return "Companion mic off"
        case .cooldown: return "Local mic resumes in two seconds."
        }
    }
    private func pathRow(_ label: String, url: URL) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label + " · " + url.lastPathComponent).font(.caption.bold())
                Text(url.path).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            Spacer()
            Button("Copy") { model.copy(url.path) }
                .accessibilityLabel("Copy " + url.lastPathComponent + " path")
        }
    }

    private var recheckButton: some View {
        Button(model.checking ? "Checking…" : "Recheck") { model.recheck() }
            .disabled(model.checking)
    }

    private var source: String { sourceInput.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var updateSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("GitHub Releases · Installed " + version).font(.callout.weight(.medium))
            Text("Enter Hey Skydive’s public GitHub repository for daily checks. Leave blank to turn checks off.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("owner/repository", text: $sourceInput)
                .accessibilityLabel("GitHub repository")
            let valid = source.isEmpty || ReleaseSource(source) != nil
            if !valid { Text("Use owner/repository without a URL.").foregroundStyle(.secondary) }
            HStack {
                let action = source.isEmpty ? "Disable checks" : (source == repository ? "Check now" : "Save and check")
                Button(action) {
                    sourceInput = source
                    repository = source
                    checkID = UUID()
                }.disabled(!valid || (source == repository && (source.isEmpty || update == .checking)))
                if source == repository {
                    switch update {
                    case .checking: ProgressView().controlSize(.small).accessibilityLabel("Checking for updates")
                    case .current: Text("Up to date")
                    case .available(let tag, _): Text(tag + " available")
                    default: EmptyView()
                    }
                }
            }
            if source == repository, case .failed(let message) = update {
                Text(message).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.font(.callout)
    }

    private func setting<Accessory: View>(_ label: String, _ binding: Binding<Bool>,
                                          @ViewBuilder accessory: () -> Accessory) -> some View {
        GridRow(alignment: .center) {
            HStack {
                Text(label).font(.callout.weight(.medium))
                Spacer()
                accessory()
            }
            Toggle(label, isOn: binding).labelsHidden().toggleStyle(.switch).padding(.trailing, switchInset)
        }
    }

    private var preferences: some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            setting("Keep listening locally", $model.keepListening) { EmptyView() }
            GridRow {
                Text("Retries interruptions on the current Mac input, even if it changes. Never unmutes Skydive. Lock or sleep stops listening.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).gridCellColumns(2)
            }
            setting("Voice shortcuts", $model.commandsEnabled) {
                Button(phrases ? "Hide phrases" : "Show phrases") {
                    phrases.toggle()
                    if phrases { details = false; paths = false }
                }.buttonStyle(.link).font(.callout)
            }
            if phrases || model.awaitingEnd { shortcutDetails }
            setting("End after task", $model.oneShot) { EmptyView() }
        }
    }

    private var shortcutDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            if phrases {
                Text("Pause for a second, say one phrase without “Hey”, then pause again. A live Skydive mic can hear it too.")
                    .foregroundStyle(.secondary)
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
                    GridRow { Text("Skydive mute"); Text("Request Stop Voice") }
                    GridRow { Text("Skydive unmute"); Text("Unmute the mic only") }
                    GridRow { Text("Skydive resume"); Text("Restart task voice") }
                    GridRow { Text("Skydive end call"); Text("End the active task") }
                    GridRow { Text("Skydive open panel"); Text("Open the app only") }
                    GridRow { Text("Skydive show controls"); Text("Open this panel") }
                    GridRow { Text("Skydive stop listening"); Text("Wake mic off only") }
                }
                Text("“End a call” or “End the call” during live voice needs “Skydive confirm” within 10 seconds.")
                    .foregroundStyle(.secondary)
                Text("Unmute needs Skydive’s mic button. Expand its text field if needed. Resume and unmute leave this panel as it is.")
                    .foregroundStyle(.secondary)
            }
            if model.awaitingEnd {
                HStack {
                    Text("End this Skydive task? Say “Skydive confirm” within 10 seconds.")
                    Button("Cancel") { model.cancelEnd() }
                }.padding(9).background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
            }
        }.font(.callout).fixedSize(horizontal: false, vertical: true)
    }

    var body: some View {
        let available = (NSScreen.main?.visibleFrame.height ?? 800) - 32
        ViewThatFits(in: .vertical) {
            content.fixedSize(horizontal: false, vertical: true)
            ScrollView { content }.frame(height: available)
        }
        .frame(width: 380).frame(maxHeight: available).tint(accent)
        .task(id: checkID) {
            update = .idle
            guard !repository.isEmpty else { return }
            guard let release = ReleaseSource(repository) else {
                update = .failed("Use owner/repository without a URL.")
                return
            }
            while !Task.isCancelled {
                update = .checking
                let result = await release.check(installed: version, session: ReleaseSource.session)
                guard !Task.isCancelled else { return }
                update = result
                do { try await Task.sleep(for: .seconds(86400)) } catch { return }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshAccess()
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("Hey Skydive " + version).font(.headline)
                if case .available(let tag, let url) = update {
                    Link("New update available", destination: url)
                        .buttonStyle(.bordered).controlSize(.small)
                        .help("Review " + tag + " on GitHub. Nothing installs automatically.")
                }
                Spacer()
                Button { model.hide() } label: { Image(systemName: "xmark.circle.fill").font(.title3) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Hide panel").accessibilityLabel("Hide panel")
            }
            HStack(spacing: 12) {
                Image(systemName: model.listening ? "waveform" : "mic.slash.fill")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(model.listening ? accent : .secondary)
                    .frame(width: 42, height: 42)
                    .background((model.listening ? accent : Color.gray).opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 16, weight: .semibold))
                    Text(subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Toggle("Wake microphone", isOn: Binding(get: {
                    model.wake.enabled
                }, set: { _ in model.toggle() }))
                    .labelsHidden().toggleStyle(.switch).disabled(model.phase == .opening)
            }.padding(switchInset).background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
            HStack(spacing: 10) {
                if model.listening {
                    ProgressView(value: model.level)
                        .accessibilityLabel("Microphone level")
                        .frame(maxWidth: .infinity)
                } else {
                    Text(model.phase == .off ? model.audioStatus : "Local mic check").foregroundStyle(.secondary)
                    Spacer()
                }
                Button(model.testing ? "End test" : "Test wake phrase") {
                    if model.testing { model.shutdown() }
                    else { model.startListening(test: true) }
                }
                .disabled(!model.testing && model.phase != .off && model.phase != .armed)
                .help("Show local speech for 15 seconds. No Skydive actions. Leaves the mic off.")
            }.font(.callout)
            VStack(alignment: .leading, spacing: 7) {
                if model.listening && !model.recoveryStatus.isEmpty {
                    Text(model.recoveryStatus).font(.caption).fixedSize(horizontal: false, vertical: true)
                }
                preferences
                Text(model.oneShot ? Prompt.instruction : "Your next draft will include only what you say.")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Text("Drafts only.").foregroundStyle(.secondary)
                    Button("Copy for Skydive Custom Instructions") { model.copy(Prompt.instruction) }
                        .buttonStyle(.link)
                }.font(.caption)
            }
            if !model.draft.isEmpty {
                Divider()
                Text("Last request").font(.headline)
                ScrollView { Text(model.prompt).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
                    .frame(height: 84)
                HStack {
                    Button("Clear") { model.draft = ""; model.notice = "" }
                    Spacer()
                    Button("Copy draft") { model.copy(model.prompt) }
                    Button("Open draft") { model.handoff(.draft(model.draft)) }.disabled(model.phase == .opening || model.testing)
                }
            }
            if !model.notice.isEmpty {
                Text(model.notice).font(.callout).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10).background(Color.orange.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
            }
            Divider()
            if !model.testing {
                HStack {
                    Button("Open Skydive") { model.openPanel() }
                        .disabled(model.phase == .opening || model.phase == .authorizing)
                        .help("Launch or bring Skydive forward without requesting voice.")
                    Spacer()
                    if model.access {
                        Label("Skydive · " + model.session.rawValue,
                              systemImage: model.session == .live ? "mic.fill" :
                                (model.session == .unknown ? "questionmark.circle" : "mic.slash"))
                            .font(.callout.weight(.medium))
                        Button { model.refreshSession() } label: { Image(systemName: "arrow.clockwise") }
                            .buttonStyle(.plain).accessibilityLabel("Refresh Skydive voice status")
                    }
                }
            }
            HStack {
                Button { model.handoff(.voice) } label: {
                    Label("Start Voice", systemImage: "waveform").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).disabled(model.phase == .opening || model.phase == .authorizing)
                Button { model.stopSkydive() } label: {
                    Label("Stop Skydive", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
            }.controlSize(.large).disabled(model.testing)
            if !model.access {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Allow control of Skydive", systemImage: "hand.raised")
                        .font(.headline)
                    Text(ControlAccess.steps)
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Open Settings") { model.openControlSettings() }
                        recheckButton
                        Button(paths ? "Hide paths" : "App paths") { paths.toggle() }
                            .buttonStyle(.link)
                    }
                    if paths {
                        Text("In a file chooser, press ⇧⌘G and paste the matching path.")
                            .font(.caption).fixedSize(horizontal: false, vertical: true)
                        pathRow("Requester", url: Bundle.main.bundleURL)
                        if let target = Skydive.controlURL {
                            pathRow("Control only", url: target)
                        }
                    }
                }
            } else {
                HStack {
                    Label("Skydive control allowed", systemImage: "checkmark.circle.fill")
                        .font(.callout).foregroundStyle(accent)
                    Spacer()
                    recheckButton
                }
            }
            if !model.accessFeedback.isEmpty {
                Text(model.accessFeedback).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if editingUpdates { updateSettings }
            if details {
                Text("On-device English (US) recognition can briefly transcribe nearby speech to find phrases. Hey Skydive saves no audio or transcript history. The last draft stays in memory until you clear it, replace it, lock, sleep or quit.\n\nA continuous request can fill an empty Skydive composer. Check it before sending. Live voice uses Skydive’s own Custom Instructions. The switch above changes future drafts only. Instructions can’t enforce a stop. Turning off this mic doesn’t stop Skydive.\n\n" + Skydive.help)
                    .fixedSize(horizontal: false, vertical: true).font(.callout)
            }
            HStack {
                Button(details ? "Less" : "How it works") { details.toggle(); if details { phrases = false } }.buttonStyle(.link)
                Spacer()
                Button(editingUpdates ? "Done" : "Updates") {
                    sourceInput = repository
                    editingUpdates.toggle()
                }.buttonStyle(.link)
                Spacer()
                Button("Quit Hey Skydive") { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(.secondary)
            }.font(.callout)
        }
        .padding(20)
    }
}
