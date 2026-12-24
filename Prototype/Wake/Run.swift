import Foundation

struct Fixture {
    let file, profile, label: String

    static func read(_ split: String) throws -> [Self] {
        try String(contentsOfFile: split + ".tsv", encoding: .utf8).split(separator: "\n").map {
            let fields = $0.components(separatedBy: "\t")
            return Fixture(file: fields[0], profile: fields[1], label: fields[2])
        }
    }

    func stream(realtime: Bool, segment: (Pattern) -> Bool) throws -> (Int, Double) {
        let detector = FrontEnd()
        var start = 0.0, elapsed = 0.0, processing = 0.0
        var hit = false
        func time() -> Double { ProcessInfo.processInfo.systemUptime }
        let reference = try Signal.play(file, profile) { pcm, count, _ in
            if start == 0 { start = time() }
            let due = Double(count)/48000
            if realtime { Thread.sleep(forTimeInterval: max(0, start + due - time())) }
            let before = time()
            detector.consume(UnsafeBufferPointer(start: pcm, count: Signal.step)) {
                if !hit { hit = segment($0) }
            }
            let after = time()
            processing += after - before
            if hit { elapsed = realtime ? after - start : due + (after - before) }
            return hit
        }
        let ms = hit ? Int(((elapsed - Double(reference)/48000)*1000).rounded()) : -1
        return (ms, processing * 1000)
    }
}

@main enum Run {
    static func main() throws {
        var model = Keyword()
        for sample in try Fixture.read("train") {
            _ = try sample.stream(realtime: false) { x in
                if sample.label == "voice" { model.wake.append(x) }
                else { model.reject.append(x) }
                return true
            }
        }
        precondition(!model.wake.isEmpty && !model.reject.isEmpty)
        let args = CommandLine.arguments
        let threshold = Float(args[2])!
        let liveClock = args.contains("--pace")
        let contrast = args.contains("--contrast")
        let personal = contrast || args.contains("--personal")
        var speaker = ""
        for sample in try Fixture.read(args[1]) {
            if sample.file.hasSuffix("-145") { continue } // excluded in both comparisons
            if personal {
                // One simulated user per run of clips. Never search a gallery
                // or infer an identity from audio. Each gets one reference.
                let voice = String(sample.file.split(separator: "-")[0])
                if voice != speaker {
                    speaker = voice
                    model.wake.removeAll()
                    for profile in ["normal", "reduced", "reducedNoise", "hiss"] {
                        let ref = Fixture(file: voice + "-145", profile: profile, label: "voice")
                        _ = try ref.stream(realtime: false) { model.wake.append($0); return true }
                    }
                    precondition(model.wake.count == 4)
                    if contrast {
                        model.reject.removeAll()
                        for i in 1...6 {
                            for profile in ["normal", "reducedNoise"] {
                                let other = Fixture(file: voice + "-ref" + String(i), profile: profile, label: "ignore")
                                _ = try other.stream(realtime: false) { model.reject.append($0); return true }
                            }
                        }
                        precondition(model.reject.count == 12)
                    }
                }
            }
            var best: Float = -10
            let result = try sample.stream(realtime: liveClock) { x in
                let score = model.score(x)
                best = max(best, score)
                return score >= threshold
            }
            print([sample.file, sample.profile, sample.label, best >= threshold ? "voice" : "ignore",
                   String(result.0), String(best), String(format: "%.3f", result.1)].joined(separator: "\t"))
            fflush(stdout)
        }
    }
}
