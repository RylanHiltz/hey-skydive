import SwiftUI
import AppKit

@MainActor
final class Companion: NSObject, NSApplicationDelegate {
    private var item: NSStatusItem!
    private var panel: NSPanel!
    private let model = Model()
    private var hosted: NSHostingController<Panel>!

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        hosted = NSHostingController(rootView: Panel(model: model))
        hosted.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 420),
                        styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.title = "Hey Skydive"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentViewController = hosted
        model.show = { [weak self] in self?.display() }
        model.panelVisible = { [weak self] in self?.panel.isVisible == true }
        model.hide = { [weak self] in self?.panel.orderOut(nil) }
        model.updateIcon = { [weak self] in self?.icon() }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(sleep),
            name: NSWorkspace.willSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(sleep),
            name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(sleep),
            name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        // Read status only while the panel is visible. Never issue a
        // command based on this display snapshot.
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.panel.isVisible else { return }
                self.model.refreshSession()
            }
        }
        icon()
        display()
    }

    @objc private func sleep() {
        model.shutdown()
        model.notice = "Local listening stopped for lock, sleep or user switching."
        model.draft = ""
        panel.orderOut(nil)
    }

    private func icon() {
        let retrying = model.phase == .recovering
        let name = retrying ? "arrow.clockwise" : (model.listening ? "waveform.circle.fill" : "mic.slash")
        let label = retrying ? "Retrying local mic" : (model.listening ? "Hey Skydive listening" : "Hey Skydive mic off")
        item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: label)
        item.button?.toolTip = label + " • Right-click to toggle"
    }

    private func display() {
        model.refreshAccess()
        let button = item.button?.window
        if let frame = (button?.screen ?? NSScreen.main)?.visibleFrame {
            let x = min(frame.maxX - 392, max(frame.minX + 12, (button?.frame.midX ?? frame.midX) - 190))
            panel.setFrameTopLeftPoint(NSPoint(x: x, y: frame.maxY - 10))
        }
        panel.orderFrontRegardless()
        model.refreshSession()
    }
    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            model.toggle()
        } else if panel.isVisible { panel.orderOut(nil) }
        else { display() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        display()
        return true
    }
    func applicationWillTerminate(_ notification: Notification) { model.shutdown() }
}

@main
enum Main {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = Companion()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
