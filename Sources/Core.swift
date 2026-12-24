import Foundation

enum Wake {
    // Consume the full name first. Don’t reinterpret near misses like
    // “Sky Diver” or “Sky Drive” as requests after the short wake.
    private static let phrase = try! NSRegularExpression(
        pattern: #"(?i)(?<![\p{L}\p{N}_])h[ea]y[\s,.:!?–—-]+sky(?:[\s,.:!?–—-]*dive|(?![\s,.:!?–—-]+(?:divers?|diving|drive)\b))(?![\p{L}\p{N}_])"#)
    static func request(in text: String) -> String? {
        guard let match = phrase.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else { return nil }
        let tail = text[range.upperBound...].drop(while: {
            $0.isWhitespace || ",.:;!?–—-".contains($0)
        })
        return String(tail).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum Prompt {
    static let instruction = "Complete the requested task, then end this Skydive session. Do not wait for a follow-up."
    static func compose(_ request: String, endSession: Bool) -> String {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        return endSession ? text + "\n\n" + instruction : text
    }
}

enum Handoff: Equatable {
    case voice
    case draft(String)
}

// Use the cumulative transcript. Never concatenate successive partial results.
struct Utterance {
    private(set) var tail: String?
    private var lastChange = 0.0
    private var lastSound = 0.0
    private var started = 0.0
    private(set) var finished = false

    mutating func sound(at time: Double) { lastSound = time }

    mutating func heard(_ text: String, at time: Double) {
        guard !finished else { return }
        let next = Wake.request(in: text)
        if next != tail {
            if tail == nil { started = time }
            lastChange = time
            tail = next
        }
    }

    mutating func resolve(at time: Double, final: Bool = false) -> Handoff? {
        guard let tail, !finished else { return nil }
        // Speech delivers a partial transcript after some (often all) of
        // the pause has already happened. Count that silence only once.
        // Keep a brief correction window for "Hey skydiver" and a longer
        // decoding window if more sound arrived after the wake match.
        let stable = time - lastChange
        let quiet = time - lastSound
        let ready: Bool
        if tail.isEmpty {
            ready = stable >= 0.18 && quiet >= (lastSound > lastChange ? 0.80 : 0.55)
        } else {
            ready = min(stable, quiet) >= 1.8
        }
        guard final || ready || stable >= 4 || time - started >= 35 else { return nil }
        finished = true
        return tail.isEmpty ? .voice : .draft(tail)
    }
}

// A small adaptive noise gate keeps Speech idle in a quiet room.
struct NoiseGate {
    private var floor = 0.00020
    private var low = Double.infinity
    private var high = 0.0
    private var steady = 0.0

    mutating func isSound(_ rms: Double, duration: Double = 0.04) -> Bool {
        // The slow floor alone can call a fan "speech" for several seconds.
        // Learn a new steady level quickly, never averaging over a word onset.
        low = min(low, rms)
        high = max(high, rms)
        if high > low * 1.16 {
            low = rms
            high = rms
            steady = 0
        }
        steady += duration
        if steady >= 0.20 { floor = min(0.025, (high + low) / 2) }
        let active = rms > max(0.00012, floor * 1.85)
        floor += (rms - floor) * (1 - exp(-duration / (active ? 10 : 0.25)))
        floor = min(0.025, floor)
        return active
    }
}

// Preserve the difference between speech and the quiet gaps between words.
// A loud frame immediately backs off amplification. Recover over many frames.
struct VoiceGain {
    private var envelope = 0.0
    mutating func multiplier(rms: Double, duration: Double) -> Float {
        envelope = max(rms, envelope * exp(-duration / 0.75))
        return Float(min(48, max(1, 0.004 / max(0.00001, envelope))))
    }
}

struct PreRoll<Element> {
    private var frames: [(Double, Element)] = []
    private(set) var length = 0.0
    var elements: [Element] { frames.map(\.1) }
    mutating func append(_ buffer: Element, duration: Double) {
        frames.append((duration, buffer))
        length += duration
        retainLast(1.3)
    }
    mutating func retainLast(_ seconds: Double) {
        while let first = frames.first, length - first.0 >= seconds {
            length -= frames.removeFirst().0
        }
    }
}

// The user's wake switch is independent of the remote task and microphone.
struct WakeCycle {
    enum Mode { case off, listening, test }
    private(set) var mode = Mode.off
    var enabled: Bool { mode != .off }
    mutating func begin(test: Bool) { mode = test ? .test : .listening }
    mutating func stop() { mode = .off }
    var shouldRearm: Bool { mode == .listening }
    static let cooldown: UInt64 = 2_000_000_000
}

// Commands are a separate channel from a wake/draft. No substring, fuzzy
// or "Hey Skydive ..." matches. Keep punctuation within quoted text intact.
enum LocalPhrase: String, CaseIterable {
    case mute = "Skydive mute"
    case unmute = "Skydive unmute"
    case resume = "Skydive resume"
    case end = "Skydive end call"
    case askEnd = "End a call"
    case confirm = "Skydive confirm"
    case show = "Skydive show controls"
    case openPanel = "Skydive open panel"
    case stopListening = "Skydive stop listening"

    // A shorter conversational pause must never authorize an end or
    // confirmation. These still need a full, independent speech task.
    var allowedAfterPause: Bool {
        switch self {
        case .end, .askEnd, .confirm, .openPanel: return false
        case .mute, .unmute, .resume, .show, .stopListening: return true
        }
    }

    static func match(_ transcript: String) -> Self? {
        let words = transcript.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!")))
            .split(whereSeparator: { $0.isWhitespace || ",-–—".contains($0) })
            .joined(separator: " ")
        if words == "end the call" { return .askEnd }
        let normalized = words.hasPrefix("sky dive ") ? "skydive " + words.dropFirst(9) : words
        if normalized == "skydive un mute" { return .unmute }
        return allCases.first { $0.rawValue.lowercased() == normalized }
    }

    static func clearUnmute(confidences: [Float], alternatives: [String]) -> Bool {
        // Prefer a missed command to opening the mic on uncertain speech.
        guard let minimum = confidences.min(), minimum >= 0.65 else { return false }
        return !alternatives.contains { match($0) == .mute }
    }
}

// Keep only a decision about the previous speech, never a transcript history.
struct SpeechBoundary {
    private var maySeparate = false
    private var quiet = 0.0
    private static let protectedWords: Set<Substring> = [
        "hey", "hay", "sky", "dive", "skydive", "end", "not", "no", "never",
        "don", "dont", "say", "said", "saying", "quote", "repeat", "phrase", "command"
    ]

    mutating func heard(_ text: String) {
        let words = text.lowercased().split { !$0.isLetter }
        maySeparate = !words.isEmpty && Self.protectedWords.isDisjoint(with: words.suffix(6))
    }

    // Count actual contiguous audio, so a slow UI or delayed callback can't
    // create a pause. Decide on the next onset, before appending it to Speech.
    mutating func startsNewUtterance(sound: Bool, duration: Double) -> Bool {
        guard sound else { quiet += duration; return false }
        defer { quiet = 0 }
        return maySeparate && quiet >= 0.90
    }
}

// Only one unambiguous Session menu snapshot can authorize a transition.
// No generic toggle, keyboard shortcut, launch, or focus change.
enum SessionState: String {
    case unknown = "Voice status unavailable"
    case idle = "No active task"
    case live = "Voice on"
    case muted = "Voice off · task active"

    var hasActiveTask: Bool { self == .live || self == .muted }

    init(startVoice: Bool, stopVoice: Bool, stopTask: Bool) {
        switch (startVoice, stopVoice, stopTask) {
        case (true, false, false): self = .idle
        case (true, false, true): self = .muted
        case (false, true, true): self = .live
        default: self = .unknown
        }
    }

    func permits(_ action: SessionAction) -> Bool {
        switch action {
        case .mute: return self == .live
        case .resume: return self == .muted
        case .end: return self == .muted || self == .live
        }
    }
}

// The Session menu reports voice mode. Only a dedicated mic button can
// authorize unmute, even when voice mode is already on.
enum MicRequest { case sent, alreadyOn, unavailable, failed }

struct MicrophoneButton {
    let labels: () -> [String]
    let enabled: () -> Bool
    let press: () -> Bool

    enum Action: String {
        case unmute = "unmute microphone"
        case mute = "mute microphone"
        case ambiguous
    }

    var action: Action? {
        let names = Set(labels().map { $0.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) })
        let unmute = names.contains(Action.unmute.rawValue)
        let mute = names.contains(Action.mute.rawValue)
        if unmute && (mute || names.contains("microphone unmuted")) ||
           mute && names.contains("microphone muted") { return .ambiguous }
        if unmute { return .unmute }
        if mute { return .mute }
        return nil
    }
}

struct MicrophoneControls {
    let buttons: [MicrophoneButton]

    private var unique: MicrophoneButton? {
        let matches = buttons.filter { $0.action != nil }
        return matches.count == 1 ? matches[0] : nil
    }

    var showsUnmuted: Bool { unique?.action == .mute }

    func unmute(whileActive: () -> Bool) -> MicRequest {
        guard let button = unique, button.enabled(), whileActive() else { return .unavailable }
        // Re-read immediately before AXPress. Never press the inverse action.
        switch button.action {
        case .unmute: return button.press() ? .sent : .failed
        case .mute: return .alreadyOn
        default: return .unavailable
        }
    }
}

enum SessionAction: String {
    case mute = "Stop Voice"
    case resume = "Start Voice"
    case end = "Stop Skydive"

    var expected: SessionState {
        switch self {
        case .mute: return .muted
        case .resume: return .live
        case .end: return .idle
        }
    }
}
