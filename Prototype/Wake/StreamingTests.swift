import Foundation

@main enum StreamingTests {
    static func main() throws {
        var clip = [Float]()
        _ = try Signal.play("Samantha-175", "normal") { data, _, _ in
            clip.append(contentsOf: UnsafeBufferPointer(start: data, count: Signal.step))
            return false
        }
        // No endpoint information or flush. Verify that chunk boundaries and
        // adjacent phrases don't change the emitted feature sequence.
        func patterns(_ pcm: [Float], chunk: Int) -> [Pattern] {
            let stream = FrontEnd()
            var found = [Pattern]()
            pcm.withUnsafeBufferPointer { samples in
                for pos in stride(from: 0, to: samples.count, by: chunk) {
                    stream.consume(UnsafeBufferPointer(rebasing: samples[pos..<min(pos+chunk,samples.count)])) {
                        found.append($0)
                    }
                }
            }
            return found
        }
        let expected = patterns(clip, chunk: 2048)
        precondition(expected.count == 1)
        precondition(Keyword.distance(expected[0], expected[0]) == 0)
        for n in [137, 480, 1024, 2048, 4096] {
            precondition(patterns(clip, chunk: n) == expected)
        }
        let silence = [Float](repeating: 0, count: 48000)
        let tone = (0..<48000).map { Float(0.05 * sin(2 * Double.pi * 650 * Double($0)/48000)) }
        let overlong = silence + tone + tone + tone + silence
        precondition(patterns(overlong, chunk: 2048).isEmpty)
        precondition(patterns(overlong + clip + clip, chunk: 2048).count == 2)
        var seed: UInt32 = 1234
        let hiss = (0..<(48000*60)).map { _ -> Float in
            seed = 1664525 &* seed &+ 1013904223
            return 0.002 * (2 * Float(seed)/Float(UInt32.max) - 1)
        }
        precondition(patterns(hiss, chunk: 2048).isEmpty)
        print("PASS • self-distance, 5 chunk sizes, silence, 60 s of hiss, long sound rejection, rearm and consecutive wakes")
    }
}
