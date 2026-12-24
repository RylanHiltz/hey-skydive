import AVFoundation
import Foundation

// Trim the generated voices so that file padding doesn't lengthen the
// requested gap. No real microphone audio or Skydive session is used.
func trimmed(_ name: String) throws -> (AVAudioFormat, [Float]) {
    let input = try AVAudioFile(forReading: URL(fileURLWithPath: ".build/" + name + ".aiff"))
    let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: AVAudioFrameCount(input.length))!
    try input.read(into: buffer)
    let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
    let first = samples.firstIndex { abs($0) > 0.002 }!
    let last = samples.lastIndex { abs($0) > 0.002 }!
    return (input.processingFormat, Array(samples[first...last]))
}

let (format, wake) = try trimmed("voice")
let (second, suffix) = try trimmed("ignore")
precondition(format == second && format.channelCount == 1)
for gap in [350, 500] {
    let silence = [Float](repeating: 0, count: Int(format.sampleRate * Double(gap) / 1000))
    let samples = wake + silence + suffix
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
    buffer.frameLength = buffer.frameCapacity
    buffer.floatChannelData![0].update(from: samples, count: samples.count)
    let output = try AVAudioFile(forWriting: URL(fileURLWithPath: ".build/draft\(gap).caf"), settings: format.settings)
    try output.write(from: buffer)
}
