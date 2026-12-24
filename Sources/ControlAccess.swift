import AppKit
import ApplicationServices

enum ControlAccess {
    // The installed SDK predates 27.3. Resolve Apple's exported option at
    // runtime so older systems still get their original trust check.
    private static func option(_ name: String) -> String? {
        guard let handle = dlopen(nil, RTLD_LAZY) else { return nil }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, name) else { return nil }
        return symbol.assumingMemoryBound(to: CFString.self).pointee as String
    }
    static let targetKey = option("kAXTrustedCheckOptionTargetBundleIdentifier")
    static let allTargets = option("kAXTrustedCheckTargetAllApplications")
    static let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    static var scoped: Bool {
        if #available(macOS 27.3, *) { return true }
        return false
    }

    static func options(prompt: Bool, scoped: Bool, key: String?) -> [String: Any]? {
        var options: [String: Any] = [promptKey: prompt]
        if scoped {
            // Never substitute a system-wide request for a missing target.
            guard let key else { return nil }
            options[key] = Skydive.id
        }
        return options
    }

    // Read-only. Some systems have an existing all-apps grant. Never
    // request that scope or assume another app's scoped grant covers Skydive.
    static func check() -> Bool {
        guard let query = options(prompt: false, scoped: scoped, key: targetKey) else { return false }
        if AXIsProcessTrustedWithOptions(query as CFDictionary) { return true }
        guard scoped, let key = targetKey else { return false }
        if let allTargets {
            let existing: [String: Any] = [promptKey: false, key: allTargets]
            if AXIsProcessTrustedWithOptions(existing as CFDictionary) { return true }
        }
        // A general trust result alone is ambiguous. Require a successful
        // read from this exact running target. Do not activate or press it.
        guard AXIsProcessTrusted(), let target = Skydive.running else { return false }
        let app = AXUIElementCreateApplication(target.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var menu: CFTypeRef?
        return AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &menu) == .success
            && menu != nil
    }

    private static func registerRequest() {
        guard !check(), let query = options(prompt: true, scoped: scoped, key: targetKey) else { return }
        _ = AXIsProcessTrustedWithOptions(query as CFDictionary)
    }

    static var pane: String {
        if scoped { return "System & App Protection Override" }
        if #available(macOS 27, *) { return "Device Control and Data Access" }
        return "Accessibility"
    }
    static var steps: String {
        if scoped {
            return "In \(pane), choose Hey Skydive → Choose Apps → Skydive → At Any Time for ongoing access to Skydive alone."
        }
        return "In Privacy & Security → \(pane), enable Hey Skydive. If missing, use + to add the app."
    }

    // Prompting can silently register a recent request. Navigate explicitly
    // even on subsequent clicks, without treating a URL open as permission.
    static func openSettings() -> Bool {
        registerRequest()
        let base = "x-apple.systempreferences:com.apple.preference.security"
        return [base + "?Privacy_Accessibility", base].contains { route in
            guard let url = URL(string: route) else { return false }
            return NSWorkspace.shared.open(url)
        }
    }
}
