import AVFoundation
import Accelerate
import Speech

// All mutable state lives on the main queue. The tap makes an owned copy before
// returning to Core Audio. Old callbacks cannot resurrect a disabled microphone.
final class Listener {
    var onPartial: (String?) -> Void = { _ in }
    var onCommand: (LocalPhrase) -> Void = { _ in }
    private var commandCandidate = false
    private var heardWake = false
    private var allowCommands = true
    private var boundary = SpeechBoundary()
    private var afterPause = false
    var onWake: (Handoff) -> Void = { _ in }
    var onLevel: (Double) -> Void = { _ in }
    var onSpeech: (String) -> Void = { _ in }
    var onInterruption: ((String) -> Void)?
    var onError: (String) -> Void = { _ in }
    private var engine: AVAudioEngine?
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var observer: NSObjectProtocol?
    private var preRoll = PreRoll<AVAudioPCMBuffer>()
    private var gate = NoiseGate()
    private var gain = VoiceGain()
    private var utterance = Utterance()
    private var started = 0.0
    private var lastSound = 0.0
    private var retryAfter = 0.0
    private var failures = 0
    private var generation = 0
    private var endingAt: Double?
    private var watchdog: Timer?
    private var lastBuffer = 0.0
    private var lastMeter = 0.0
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    static func makeRecognizer() -> SFSpeechRecognizer? {
        guard let local = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              local.supportsOnDeviceRecognition else { return nil }
        return local
    }

    static func configure(_ request: SFSpeechRecognitionRequest) {
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        // Give the recognizer a non-command spelling for the "on mute"
        // near miss. Only "unmute" can authorize opening a microphone.
        request.contextualStrings = ["Hey Skydive", "Hey Sky", "Skydive", "Codex", "Skydive on mute"] + LocalPhrase.allCases.map(\.rawValue)
        request.taskHint = .dictation
    }

    // Real input devices can deliver interleaved stereo or a silent first
    // channel. Copy the strongest channel into owned mono PCM for Speech.
    static func mono(_ source: AVAudioPCMBuffer, format: AVAudioFormat) -> (AVAudioPCMBuffer, Double)? {
        let count = source.frameLength
        guard count > 0, let input = source.floatChannelData,
              let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
              let output = copy.floatChannelData else { return nil }
        copy.frameLength = count
        var rms: Float = 0
        var channel = input[0]
        for c in 0..<Int(source.format.channelCount) {
            let samples = source.format.isInterleaved ? input[0] + c : input[c]
            var level: Float = 0
            vDSP_rmsqv(samples, source.stride, &level, vDSP_Length(count))
            if level > rms { rms = level; channel = samples }
        }
        if source.stride == 1 {
            output[0].update(from: channel, count: Int(count))
        } else {
            for i in 0..<Int(count) { output[0][i] = channel[i * source.stride] }
        }
        return (copy, Double(rms))
    }

    static var authorized: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized &&
            SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    static func interruption(running: Bool, bufferAge: Double) -> String? {
        if !running { return "Audio engine stopped." }
        if bufferAge > 4 { return "No microphone buffers received for over four seconds." }
        return nil
    }

    func start() {
        stop()
        guard let local = Self.makeRecognizer() else {
            return fail("On-device English (US) speech is unavailable. Cloud recognition is disabled.")
        }
        recognizer = local
        let cycle = generation
        let audio = AVAudioEngine()
        let node = audio.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              format.commonFormat == .pcmFormatFloat32 else {
            return interrupt("No usable microphone. Check the input device.")
        }
        guard let monoFormat = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1)
        else { return fail("Unsupported microphone format.") }
        engine = audio
        node.installTap(onBus: 0, bufferSize: 2048, format: nil) { [weak self] source, _ in
            guard let (copy, rms) = Listener.mono(source, format: monoFormat) else { return }
            DispatchQueue.main.async {
                guard let self, cycle == self.generation else { return }
                self.consume(copy, level: rms)
            }
        }
        do { try audio.start() }
        catch { return interrupt("Microphone could not start. " + error.localizedDescription) }
        lastBuffer = now
        watchdog = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self, cycle == self.generation else { return }
            guard Self.authorized else { return self.fail("Microphone or Speech Recognition permission lost.") }
            if let reason = Self.interruption(running: self.engine?.isRunning == true,
                                              bufferAge: self.now - self.lastBuffer) {
                self.interrupt(reason)
            }
        }
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                                           object: audio, queue: nil) { [weak self] _ in
            // Let the posting audio thread return before tearing down its engine.
            DispatchQueue.main.async {
                guard let self, cycle == self.generation else { return }
                self.interrupt("Audio input configuration changed.")
            }
        }
    }

    func stop() {
        generation += 1
        watchdog?.invalidate()
        watchdog = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        resetTask()
        recognizer = nil
        preRoll = PreRoll()
        gate = NoiseGate()
        gain = VoiceGain()
        failures = 0
        retryAfter = 0
        lastSound = 0
        lastMeter = 0
    }

    private func interrupt(_ message: String) {
        stop()
        (onInterruption ?? onError)(message)
    }

    private func fail(_ message: String) {
        stop()
        onError(message)
    }

    private func resetTask() {
        let wasEnding = endingAt != nil
        endingAt = nil
        let old = task
        task = nil
        if !wasEnding { request?.endAudio() }
        request = nil
        old?.cancel()
        commandCandidate = false
        heardWake = false
        allowCommands = true
        boundary = SpeechBoundary()
        afterPause = false
        utterance = Utterance()
        onPartial(nil)
    }

    private func consume(_ buffer: AVAudioPCMBuffer, level: Double) {
        let time = now
        lastBuffer = time
        if time - lastMeter >= 0.12 {
            onLevel(level)
            lastMeter = time
        }
        let duration = Double(buffer.frameLength) / buffer.format.sampleRate
        // Only alter the owned mono copy. The gate and meter use raw levels.
        var scale = gain.multiplier(rms: level, duration: duration)
        if scale > 1, let data = buffer.floatChannelData?[0] {
            var peak: Float = 0
            vDSP_maxmgv(data, 1, &peak, vDSP_Length(buffer.frameLength))
            if peak > 0 {
                scale = min(scale, 0.95 / peak)
                vDSP_vsmul(data, 1, &scale, data, 1, vDSP_Length(buffer.frameLength))
            }
        }
        let sound = gate.isSound(level, duration: duration)
        if boundary.startsNewUtterance(sound: sound, duration: duration),
           task != nil, endingAt == nil, allowCommands, !heardWake, !commandCandidate {
            // Separate conversation from a following shortcut. Preserve weak
            // initial consonants, but don't replay the previous sentence.
            resetTask()
            preRoll.retainLast(0.40)
            afterPause = true
        }
        preRoll.append(buffer, duration: duration)
        if sound { lastSound = time }
        if let endingAt {
            // Allow the decoder to revise its last partial. A new onset can
            // start immediately with overlapping audio from the ring.
            if !sound && time - endingAt < 1.5 { return }
            resetTask()
        }
        if task == nil {
            guard sound, time >= retryAfter else { return }
            begin(at: time)
        } else {
            request?.append(buffer)
        }
        if sound { utterance.sound(at: time) }
        if let result = utterance.resolve(at: time) { return deliver(result) }
        if task != nil, utterance.tail == nil {
            if time - lastSound > (commandCandidate ? 1.15 : 1.9) {
                endingAt = time
                request?.endAudio()
            } else if time - started > 42 {
                // Overlap the task boundary so a split wake phrase is heard.
                resetTask()
                // This task can begin halfway through a sentence. Only
                // allow new local commands after a clean pause.
                allowCommands = false
                begin(at: time)
            }
        }
    }

    private func begin(at time: Double) {
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            return fail("Local speech is unavailable. No audio was sent to a server.")
        }
        let audio = SFSpeechAudioBufferRecognitionRequest()
        Self.configure(audio)
        request = audio
        started = time
        task = recognizer.recognitionTask(with: audio) { [weak self, weak audio] result, error in
            DispatchQueue.main.async {
                guard let self, let audio, self.request === audio else { return }
                if let result {
                    self.failures = 0
                    let text = result.bestTranscription.formattedString
                    self.onSpeech(text)
                    self.boundary.heard(text)
                    self.utterance.heard(text, at: self.now)
                    if self.utterance.tail != nil { self.heardWake = true }
                    let command = self.allowCommands && !self.heardWake ? LocalPhrase.match(text).flatMap {
                        self.afterPause && !$0.allowedAfterPause ? nil : $0
                    } : nil
                    self.commandCandidate = command != nil
                    self.onPartial(self.utterance.tail)
                    if result.isFinal {
                        // A partial may still grow into "Skydive mute the
                        // video". Only an exact final can execute an action.
                        if let command, command != .unmute || LocalPhrase.clearUnmute(
                            confidences: result.bestTranscription.segments.map(\.confidence),
                            alternatives: result.transcriptions.dropFirst().map(\.formattedString)) {
                            self.resetTask()
                            self.preRoll = PreRoll()
                            self.onCommand(command)
                            return
                        }
                        if let event = self.utterance.resolve(at: self.now, final: true) {
                            return self.deliver(event)
                        }
                        return self.resetTask()
                    }
                }
                if let error {
                    self.resetTask()
                    if (error as NSError).code == 1110 { return } // No speech
                    self.failures += 1
                    self.retryAfter = self.now + 1
                    if self.failures >= 3 { self.interrupt("Local speech stopped. " + error.localizedDescription) }
                }
            }
        }
        // Give the recognizer a consistent quiet lead-in even if speech
        // starts on the very first tap. Never delay or discard real frames.
        let frames = preRoll.elements
        if let format = frames.first?.format, preRoll.length < 1.3 {
            let count = AVAudioFrameCount(((1.3 - preRoll.length) * format.sampleRate).rounded(.up))
            if let pad = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) {
                pad.frameLength = count
                vDSP_vclr(pad.floatChannelData![0], 1, vDSP_Length(count))
                audio.append(pad)
            }
        }
        for frame in frames { audio.append(frame) }
    }

    private func deliver(_ event: Handoff) {
        stop()
        onWake(event)
    }
}
