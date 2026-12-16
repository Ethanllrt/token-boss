import Foundation

// Short windows keep the transient separate from quiet samples in a long AVAudioEngine buffer.
final class Detector {
  var floor: Float = 0.003, last = -1.0, previous: Float = 0
  var sum: Float = 0, peak: Float = 0, diff: Float = 0, count = 0
  func check(_ peak: Float, _ rms: Float, _ time: Double, _ limit: Float, _ brightness: Float = 1)
    -> Bool
  {
    defer { floor = floor * 0.94 + min(rms, 0.12) * 0.06 }
    guard peak > limit, rms > max(0.002, floor * 2.35), peak > rms * 1.72, brightness > 0.18,
      time - last > 0.25
    else { return false }
    last = time
    return true
  }
  func analyze(
    _ samples: UnsafePointer<Float>, _ n: Int, _ rate: Double, _ start: Double, _ limit: Float
  ) -> (Bool, Float) {
    let window = max(1, Int(rate * 0.01))
    var hit = false
    var maximum: Float = 0
    for i in 0..<n {
      let x = samples[i]
      sum += x * x
      diff += (x - previous) * (x - previous)
      previous = x
      peak = max(peak, abs(x))
      maximum = max(maximum, peak)
      count += 1
      if count >= window {
        let high = sqrt(diff / max(sum, 0.000001)) * Float(rate / 48000)
        if check(peak, sqrt(sum / Float(count)), start + Double(i) / rate, limit, high) {
          hit = true
        }
        count = 0
        peak = 0
        sum = 0
        diff = 0
      }
    }
    return (hit, maximum)
  }
}
