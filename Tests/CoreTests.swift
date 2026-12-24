import Foundation
import Speech

@main struct TestSuite {
    static func main() {
        var count = 0
        func expect(_ value: Bool, _ label: String) {
            precondition(value, label)
            count += 1
        }
        expect(Listener.interruption(running: true, bufferAge: 0.1) == nil, "quiet buffers are healthy")
        expect(Listener.interruption(running: true, bufferAge: 4.1) != nil, "missing buffers")
        expect(Listener.interruption(running: false, bufferAge: 0) != nil, "engine stopped")
        expect(Wake.request(in: "Hey, sky dive!") == "", "pause")
        expect(Wake.request(in: "HEY SKYDIVE, can you write this prompt for Raven?") ==
               "can you write this prompt for Raven?", "continuous request")
        expect(Wake.request(in: "background words. Hey Sky-Dive — ask Nova to fix A/B") ==
               "ask Nova to fix A/B", "exclude background")
        expect(Wake.request(in: "Hay Sky Dive") == "", "homophone")
        expect(Wake.request(in: "Hey Sky, dive. Ask Jo") == "Ask Jo", "punctuation in wake")
        for text in ["Play Skydive", "hey sky diving", "Hey sky drive", "Skydive", "they skydive", "Hey skydiver", "Hey Skylar", "Play Sky", "They Sky", "Sky", "Hey Skyline", "okay Skydive", "hey sky diver"] {
            expect(Wake.request(in: text) == nil, "reject " + text)
        }
        for phrase in LocalPhrase.allCases {
            expect(LocalPhrase.match(phrase.rawValue.uppercased() + "!") == phrase, "exact command")
            expect(LocalPhrase.match("Hey " + phrase.rawValue) == nil, "keep wake separate")
            expect(LocalPhrase.match(phrase.rawValue + " please") == nil, "no partial commands")
        }
        expect(LocalPhrase.match("Sky dive, mute.") == .mute, "split name")
        expect(LocalPhrase.match("Sky dive, un-mute.") == .unmute, "split unmute")
        expect(LocalPhrase.clearUnmute(confidences: [0.82], alternatives: []), "clear unmute")
        expect(!LocalPhrase.clearUnmute(confidences: [], alternatives: []), "missing confidence")
        expect(!LocalPhrase.clearUnmute(confidences: [0.91, 0.57], alternatives: []), "uncertain unmute")
        expect(!LocalPhrase.clearUnmute(confidences: [0.82], alternatives: ["Sky dive mute"]), "opposing mute")
        for other in ["unmute", "Skydive on mute", "Skydive is muted", "Skydive unmuted",
                      "Don't Skydive unmute", "Skydive unmute the mic", "Hey Skydive unmute"] {
            expect(LocalPhrase.match(other) == nil, "reject unmute near miss")
        }
        expect(LocalPhrase.match("Sky–Dive — mute!") == .mute, "dictated dash")
        expect(!LocalPhrase.end.allowedAfterPause && !LocalPhrase.confirm.allowedAfterPause &&
               !LocalPhrase.askEnd.allowedAfterPause, "no end from short boundary")
        for text in ["hey", "hay sky", "Skydive", "Skydive show", "do not", "don't", "please say",
                     "repeat", "the phrase", "end the", "I never said", "quote"] {
            var boundary = SpeechBoundary()
            boundary.heard(text)
            _ = boundary.startsNewUtterance(sound: false, duration: 1.0)
            expect(!boundary.startsNewUtterance(sound: true, duration: 0.04), "keep prefix " + text)
        }
        var boundary = SpeechBoundary()
        boundary.heard("can you write this prompt")
        for _ in 0..<20 { _ = boundary.startsNewUtterance(sound: false, duration: 0.04) }
        expect(!boundary.startsNewUtterance(sound: true, duration: 0.04), "short pause")
        for _ in 0..<24 { _ = boundary.startsNewUtterance(sound: false, duration: 0.04) }
        expect(boundary.startsNewUtterance(sound: true, duration: 0.04), "new utterance after silence")
        expect(!boundary.startsNewUtterance(sound: true, duration: 0.04), "one split per onset")
        expect(LocalPhrase.match("end the call") == .askEnd, "conversational variant")
        for phrase in ["do not end a call", "Skydive mute the video", "Skydive call",
                       "mute", "Skydive confirmed", "Skydive end call?", "“Skydive mute”",
                       "Hey Skydive, can you write Skydive resume", "Skydive end call for me"] {
            expect(LocalPhrase.match(phrase) == nil, "reject " + phrase)
        }
        let request = "Can you write this prompt for Atlas?"
        var state = Utterance()
        state.heard("Hey", at: 0)
        expect(state.resolve(at: 2) == nil, "incomplete")
        state.heard("Hey Sky", at: 2)
        expect(state.resolve(at: 2.1) == nil, "allow full name to follow")
        state.heard("Hey Skydive", at: 2.15)
        state.sound(at: 3.3)
        expect(state.resolve(at: 3.6) == nil, "keep listening during decoder lag")
        state.heard("Hey Skydive Can you right", at: 3.8)
        state.heard("Hey Skydive " + request, at: 4.5)
        expect(state.resolve(at: 5) == nil, "pause inside request")
        expect(state.resolve(at: 6.4) == .draft(request), "partial revisions")
        expect(state.resolve(at: 8, final: true) == nil, "no duplicate")
        var sky = Utterance()
        sky.sound(at: 1)
        sky.heard("Hey, SKY!", at: 1.08)
        expect(sky.resolve(at: 1.54) == nil, "short wake waits for quiet")
        expect(sky.resolve(at: 1.56) == .voice, "short wake on pause")
        expect(sky.resolve(at: 2, final: true) == nil, "short wake only once")
        var skyDraft = Utterance()
        skyDraft.heard("Hey Sky", at: 1)
        skyDraft.heard("Hey Sky — Skydive mute", at: 1.1)
        expect(skyDraft.resolve(at: 1.2, final: true) == .draft("Skydive mute"), "wake tail stays a draft")
        var revision = Utterance()
        revision.heard("Hey Sky", at: 1)
        revision.heard("Hey Skylar", at: 1.1)
        expect(revision.resolve(at: 2, final: true) == nil, "cancel revised short wake")
        var bare = Utterance()
        bare.sound(at: 1)
        bare.heard("Hey Skydive", at: 1.08)
        expect(bare.resolve(at: 1.54) == nil, "wait for possible suffix")
        expect(bare.resolve(at: 1.56) == .voice, "voice on pause")
        var delayed = Utterance()
        delayed.sound(at: 1)
        delayed.heard("Hey Skydive", at: 1.7)
        expect(delayed.resolve(at: 1.86) == nil, "allow partial correction")
        expect(delayed.resolve(at: 1.89) == .voice, "count silence during recognition")
        var short = Utterance()
        short.sound(at: 1)
        short.heard("Hey Skydive", at: 1.1)
        short.sound(at: 1.47)
        expect(short.resolve(at: 2.19) == nil, "hold while new word decodes")
        short.heard("Hey Skydive stop", at: 2.21)
        expect(short.resolve(at: 3.85) == nil, "unchanged draft delay")
        expect(short.resolve(at: 4.02) == .draft("stop"), "preserve short suffix")
        var noiseTail = Utterance()
        noiseTail.heard("Hey Skydive", at: 1)
        noiseTail.sound(at: 4.9)
        expect(noiseTail.resolve(at: 5) == .voice, "bounded in background noise")
        var corrected = Utterance()
        corrected.sound(at: 1)
        corrected.heard("Hey Skydive", at: 1)
        expect(corrected.resolve(at: 1.19) == nil, "early match may retract")
        corrected.heard("Hey skydiver", at: 1.2)
        expect(corrected.resolve(at: 5) == nil, "retracted match")
        corrected.heard("Hey Skydive, ask Atlas", at: 5.1)
        expect(corrected.resolve(at: 5.2, final: true) == .draft("ask Atlas"), "final")
        expect(Prompt.compose(request, endSession: true) == request + "\n\n" + Prompt.instruction, "default")
        expect(Prompt.compose(request, endSession: false) == request, "disabled")
        expect(Prompt.compose("  ", endSession: true).isEmpty, "no standalone instruction")
        var noise = NoiseGate()
        for _ in 0..<100 { expect(!noise.isSound(0.0003), "quiet room") }
        expect(noise.isSound(0.009), "speech onset")
        var soft = NoiseGate()
        for _ in 0..<12 { _ = soft.isSound(0.00003) }
        expect(soft.isSound(0.00030), "quiet room soft onset")
        for duration in [0.02, 2048.0 / 48000, 0.10] {
            var room = NoiseGate()
            let frames = Int(ceil(0.24 / duration))
            for i in 0..<frames {
                _ = room.isSound(i % 2 == 0 ? 0.0042 : 0.0044, duration: duration)
            }
            expect(!room.isSound(0.0043, duration: duration), "steady background settles")
            for rms in [0.018, 0.012, 0.021, 0.015, 0.010, 0.019] {
                expect(room.isSound(rms, duration: duration), "varying speech above background")
            }
            expect(!room.isSound(0.0044, duration: duration), "speech ends on return to background")
            for _ in 0..<frames { _ = room.isSound(0.00002, duration: duration) }
            expect(room.isSound(0.0003, duration: duration), "quiet speech after background stops")
        }
        var gain = VoiceGain()
        expect(gain.multiplier(rms: 0, duration: 0.04) == 48, "bounded gain")
        expect(gain.multiplier(rms: 0.00032, duration: 0.04) > 10, "boost faint speech")
        expect(gain.multiplier(rms: 0.04, duration: 0.04) == 1, "loud speech resets gain immediately")
        expect(gain.multiplier(rms: 0.0002, duration: 0.25) == 1, "keep noise low between syllables")
        expect(gain.multiplier(rms: 0.0002, duration: 3) > 5, "recover after a quiet period")
        var roll = PreRoll<Int>()
        for n in 0..<200 { roll.append(n, duration: 0.1) }
        expect(roll.length >= 1.29 && roll.length < 1.41, "bounded ring")
        expect(roll.elements.last == 199 && roll.elements.contains(188), "pre-roll order")
        roll.retainLast(0.40)
        expect(roll.elements.last == 199 && !roll.elements.contains(190) && roll.length >= 0.40,
               "keep only quiet lead-in")
        let audio = SFSpeechAudioBufferRecognitionRequest()
        Listener.configure(audio)
        expect(audio.requiresOnDeviceRecognition && audio.shouldReportPartialResults, "on device only")
        expect(["Hey Sky", "Hey Skydive"].allSatisfy(audio.contextualStrings.contains), "both wake hints")
        print("Passed \(count) checks.")
    }
}
