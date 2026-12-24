// Offline prototype. Input is mono Float PCM at 48 kHz. No transcription or I/O.
import Accelerate
import Foundation

// 24 mel-spaced bands between 190 Hz and 8 kHz. Preserve the relative energy
// contour as well as spectral shape. Frames arrive every 10 ms.
typealias Bands = SIMD32<Float>
typealias Pattern = [Bands]

final class FrontEnd {
    private let plan = vDSP_DFT_zop_CreateSetup(nil, 1024, .FORWARD)!
    private let zeros = [Float](repeating: 0, count: 1024)
    private var window = [Float](repeating: 0, count: 1024)
    private var real = [Float](repeating: 0, count: 1024)
    private var imag = [Float](repeating: 0, count: 1024)
    private var input = [Float](repeating: 0, count: 1024)
    private var filters: [[(Int,Float)]] = []
    private var pending = [Float]()
    private var noise = Bands.zero
    private var frames = 0
    private var current = Pattern()
    private var quiet = 0
    private var overflow = false

    init() {
        vDSP_hann_window(&window, 1024, Int32(vDSP_HANN_NORM))
        let bins = (0...25).map { i in
            (890 * pow(8700.0 / 890, Double(i) / 25) - 700) * 1024 / 48000
        }
        for i in 0..<24 {
            let (a,b,c) = (bins[i],bins[i+1],bins[i+2])
            var weights = [(Int,Float)]()
            for k in Int(ceil(a))...Int(c) {
                let w = min((Double(k)-a)/(b-a), (c-Double(k))/(c-b))
                weights.append((k, Float(w)))
            }
            filters.append(weights)
        }
    }
    deinit { vDSP_DFT_DestroySetup(plan) }

    // The endpoint is chosen from the stream alone. There is no file-end flush.
    func consume(_ samples: UnsafeBufferPointer<Float>, segment: (Pattern) -> Void) {
        pending.append(contentsOf: samples)
        var at = 0
        while at + 1024 <= pending.count {
            pending.withUnsafeBufferPointer {
                vDSP_vmul($0.baseAddress! + at, 1, window, 1, &input, 1, 1024)
            }
            vDSP_DFT_Execute(plan, input, zeros, &real, &imag)
            var power = Bands.zero
            for (i, weights) in filters.enumerated() {
                for (k,w) in weights {
                    power[i] += w * (real[k]*real[k] + imag[k]*imag[k])
                }
            }
            frame(power, segment)
            at += 480
        }
        pending.removeFirst(at)
    }

    private func frame(_ power: Bands, _ emit: (Pattern) -> Void) {
        frames += 1
        if frames <= 16 {
            noise += (power - noise) / Float(frames)
            return
        }
        let voiced = power.sum() > max(0.00014, noise.sum() * 2.25)
        if !voiced && current.isEmpty && !overflow {
            noise += (power - noise) * 0.03
            return
        }
        if !overflow {
            current.append((power - noise).replacing(with: Float.zero, where: power .< noise))
            if current.count > 190 { current.removeAll(); overflow = true }
        }
        quiet = voiced ? 0 : quiet + 1
        if quiet == 24 {
            if !overflow && current.count >= 24 + 38 {
                current.removeLast(24)
                emit(Self.features(current))
            }
            quiet = 0
            overflow = false
            current.removeAll(keepingCapacity: true)
        }
    }

    private static func features(_ p: Pattern) -> Pattern {
        let peak = p.map { $0.sum() }.max()!
        var values = Pattern()
        for k in stride(from: 0, to: p.count, by: 2) {
            let bands = (p[k] + p[min(k+1,p.count-1)]) * (0.5 / peak)
            var x = Bands.zero
            for j in 0..<24 { x[j] = logf(0.0001 + bands[j]) }
            let mean = x.sum()/24
            for j in 0..<24 { x[j] -= mean }
            x /= sqrtf(1 + (x*x).sum())
            x[24] = 0.13 * logf(0.002 + bands.sum())
            values.append(x)
        }
        return values
    }
}

// Normalized dynamic time warping. Limit time stretch, penalize repeats,
// and compare against competing templates such as “Hey skydiver”.
struct Keyword {
    var wake = [Pattern]()
    var reject = [Pattern]()

    static func distance(_ a: Pattern, _ b: Pattern) -> Float {
        let m = a.count, n = b.count
        guard min(m,n)*2 >= max(m,n) else { return 9 }
        var previous = [Float](repeating: 1000, count: n+1)
        var row = previous
        previous[0] = 0
        for i in 1...m {
            let mid = i*n/m
            let radius = max(4,n/5)
            let lo = max(1,mid-radius), hi = min(n,mid+radius)
            row[lo-1] = 1000
            for j in lo...hi {
                let delta = a[i-1] - b[j-1]
                let d = (delta * delta).sum()
                let diagonal = previous[j-1] + 2*d
                row[j] = min(diagonal, min(previous[j], row[j-1]) + d + 0.075)
            }
            if hi < n { row[hi+1] = 1000 }
            swap(&previous, &row)
        }
        return previous[n] / Float(m+n)
    }
    func score(_ x: Pattern) -> Float {
        let yes = wake.map { Self.distance(x, $0) }.min()!
        let no = reject.map { Self.distance(x, $0) }.min()!
        // A bounded absolute distance prevents a mismatch with every negative
        // from looking like a good match to the positive templates.
        return min(0.56 - yes, no - yes)
    }
}
