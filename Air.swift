import Cocoa

// Little flights: a character the app moves (new window size, first appearance) comes down under a
// parachute or goes up on rockets, and lands with a puff of dust. Where people put their characters
// by hand is never touched.
struct Glide {
  var from: NSPoint
  var start: Double, dur: Double
  var chute: Bool, rocket: Bool
}

func flames(_ x: Double, _ y: Double, _ power: Double, _ t: Double) {
  let flick: Double = 0.75 + 0.25 * sin(t * 47 + x)
  let long: Double = (20 * power * flick).rounded()
  box(x - 6, y - 4, 12, 5, 0x5b4a6b)
  box(x - 5, y, 10, long, 0xff6a3d)
  box(x - 3, y, 6, long * 0.72, gold)
  box(x - 1, y, 2, long * 0.4, paper)
}

func parachute(_ x: Double, _ headTop: Double, _ sway: Double) {
  let cx: Double = x + sway, bottom: Double = headTop - 26
  func height(_ px: Double) -> Double { (sqrt(max(0, 1 - pow((px + 2) / 38, 2))) * 30).rounded() }
  var px = -36.0
  while px < 36 {
    let h = height(px)
    box(cx + px - 1, bottom - h - 2, 6, h + 4, ink)
    px += 4
  }
  px = -36
  var column = 0
  while px < 36 {
    let h = height(px)
    box(cx + px, bottom - h, 4, h, column % 2 == 0 ? 0xe2704f : 0xf6e7c8)
    column += 1
    px += 4
  }
  for k in 0..<9 {
    let f: Double = Double(k) / 8
    for side in [-1.0, 1.0] {
      let sx: Double = cx + side * 34, ex: Double = x + side * 9
      box(sx + (ex - sx) * f, bottom + (headTop + 4 - bottom) * f, 2, 2, 0x8a8497)
    }
  }
}

func dust(_ x: Double, _ y: Double, _ age: Double) {
  guard age >= 0 && age < 0.5 else { return }
  let k: Double = age / 0.5
  for dir in [-1.0, 1.0] {
    for j in 0..<4 {
      let d: Double = (12 + Double(j) * 9) * (0.4 + k)
      let size: Double = 9 - 5 * k
      box(x + dir * d - size / 2, y - 2 - Double(j) * 2 * k - size / 2, size, size, 0xd9d2e8, 0, 1 - k)
    }
  }
}

// Sparks and shock rings where a lash lands.
func burst(_ at: NSPoint, _ age: Double, _ accent: Int, _ combo: Int) {
  guard age > 0.14 && age < 0.7 else { return }
  let k: Double = (age - 0.14) / 0.56
  for i in 0..<12 {
    let a: Double = Double(i) * .pi / 6 + 0.3
    let r: Double = 10 + k * (34 + Double(i % 3) * 10)
    let s: Double = 6 - 4 * k
    box(at.x + cos(a) * r - s / 2, at.y + sin(a) * r * 0.8 - s / 2 + 14 * k * k, s, s, i % 2 == 0 ? accent : paper, 0, 1 - k)
  }
  for ring in 0..<min(3, 1 + combo / 4) {
    let rr: Double = k * 40 + Double(ring) * 14
    c(accent, (1 - k) * 0.8).setStroke()
    let path = NSBezierPath(ovalIn: NSRect(x: at.x - rr, y: at.y - rr * 0.8, width: rr * 2, height: rr * 1.6))
    path.lineWidth = 3
    path.stroke()
  }
}

extension Boss {
  // Where a character is drawn: on its way while it flies, otherwise where it stands.
  func shown(_ i: Int) -> NSPoint {
    guard let g = glide[i] else { return points[i] }
    let k: Double = clamp((now - g.start) / g.dur, 0, 1)
    let e: Double = g.chute ? 1 - pow(1 - k, 2) : 1 - pow(1 - k, 3)
    let sway: Double = g.chute ? sin(k * 9) * 9 * (1 - k) * zoom : 0
    return NSPoint(x: g.from.x + (points[i].x - g.from.x) * e + sway, y: g.from.y + (points[i].y - g.from.y) * e)
  }
  func fly(_ i: Int, from: NSPoint, delay: Double = 0) {
    let dist: Double = hypot(points[i].x - from.x, points[i].y - from.y)
    guard dist > 40 else { return }
    let falling: Bool = points[i].y > from.y + 20
    let chute: Bool = falling && dist > 90 * zoom
    let dur: Double = chute ? min(1.3, 0.6 + dist / 900) : min(0.7, 0.25 + dist / 1200)
    glide[i] = Glide(from: from, start: now + delay, dur: dur, chute: chute, rocket: !falling)
    if glideTimer == nil {
      glideTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.flightTick() }
    }
    layoutPlayers()  // starts from where it flies from, not from where it ends
  }
  // Back after alt-tab (or at launch): they drop in from the top left and settle in their spots.
  // Before the screen is known (area zero) the points are not placed yet: the flight would start from nowhere.
  func arrive() {
    guard !testing, now - lastHidden > 1.5, area != .zero else { return }
    for i in 0...1 {
      let corner = NSPoint(x: (50 + Double(i) * 70) * zoom, y: topInset + 40 * zoom)
      fly(i, from: corner, delay: Double(i) * 0.15)
    }
  }
  func flightTick() {
    for i in 0...1 {
      if let g = glide[i], now >= g.start + g.dur {
        glide[i] = nil
        if !g.rocket { landed[i] = now }
      }
    }
    layoutPlayers()
    players.forEach { $0.contentView?.needsDisplay = true }
    scene.needsDisplay = true  // parachute, flames and dust live in the effects layer
    if glide.allSatisfy({ $0 == nil }) && landed.allSatisfy({ now - $0 > 0.5 }) {
      glideTimer?.invalidate()
      glideTimer = nil
    }
  }
  // Parachutes, rocket flames and dust, drawn behind the characters.
  func flightFX(_ s: Double) {
    for i in 0...1 {
      let p = NSPoint(x: shown(i).x / s, y: shown(i).y / s)
      let feet: Double = p.y + (i == 0 ? 31 : 43), head: Double = p.y - (i == 0 ? 28 : 44)
      if let g = glide[i], now >= g.start {
        if g.chute {
          parachute(p.x, head, 0)
        } else if g.rocket {
          flames(p.x - 9, feet - 2, 1, now)
          flames(p.x + 9, feet - 2, 1, now)
        }
      }
      dust(p.x, feet, now - landed[i])
    }
  }
}
