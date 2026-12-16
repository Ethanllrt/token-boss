import Cocoa

// Five quick hits in a row on the same side give the one being whipped a short turbo.
extension Boss {
  var turbo: Bool { now < turboUntil }
  // Each hit of a streak plays faster than the one before, up to three times.
  var pace: Double { min(3, 1 + Double(max(0, combo - 2)) * 0.25) }
  func countWhip(_ target: Int) {
    if target != turboTarget {
      whips = 0
      turboUntil = 0
    }
    whips = now - lastWhip < 1.6 ? whips + 1 : 1
    turboTarget = target
    lastWhip = now
    if whips >= 5 { turboUntil = now + 8 }
  }
}
