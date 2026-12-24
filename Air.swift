import AVFoundation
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

// A steel hatch in the floor, seen from slightly above: the hole lies just behind the feet, the lid is hinged
// at the back. `floor` is where the feet rest, `lift` how far the lid is open, `width` shrinks when it leaves.
func hatch(_ floor: Double, _ lift: Double, _ width: Double) {
  let half: Double = (32 * width / 4).rounded() * 4
  guard half > 0 else { return }
  let back: Double = floor - 11, tall: Double = (28 * lift / 4).rounded() * 4
  let steel = 0x9a9fb8, dark = 0x565a74
  box(-half - 2, back - 2, half * 2 + 4, 17, ink)
  box(-half, back, half * 2, 13, steel)
  if tall == 0 {
    // Shut: a grille, slats across.
    var x = -half + 4
    while x < half - 4 {
      box(x, back + 3, 4, 7, dark)
      x += 8
    }
  } else {
    box(-half + 4, back + 3, half * 2 - 8, 10, 0x05040c)
    box(-half - 2, back - tall - 2, half * 2 + 4, tall + 2, ink)
    box(-half, back - tall, half * 2, tall, steel)
    var y = back - tall + 4
    while y < back - 2 {
      box(-half + 4, y, half * 2 - 8, 4, dark)
      y += 8
    }
  }
}
// Its front edge, over whoever is still coming up.
func hatchLip(_ floor: Double, _ width: Double) {
  let half: Double = (32 * width / 4).rounded() * 4
  guard half > 0 else { return }
  box(-half - 2, floor, half * 2 + 4, 6, ink)
  box(-half, floor, half * 2, 3, 0xd3d7ea)
}
// The hatch opens (0.12 s), someone springs out, goes a little too high and lands (0.35 s), the lid slams and leaves (0.15 s).
enum Trappe {
  static let open = 0.12, land = 0.47, end = 0.62
  static func lift(_ age: Double) -> Double {
    age < land ? min(1, sin(clamp(age / open, 0, 1) * .pi / 2)) : max(0, 1 - pow((age - land) / 0.06, 2))
  }
  static func width(_ age: Double) -> Double { age < 0.04 ? 0.5 + age / 0.08 : age < land + 0.08 ? 1 : max(0, 1 - (age - land - 0.08) / (end - land - 0.08)) }
  // How far above its place: far below at first, `high` over it at the top, then 0.
  static func rise(_ age: Double, _ deep: Double, _ high: Double) -> Double {
    let k: Double = clamp((age - open) / (land - open), 0, 1), top = 0.6
    if k < top { return -deep + (deep + high) * (1 - pow(1 - k / top, 2)) }
    return high * (1 - pow((k - top) / (1 - top), 2))
  }
  // Sheet metal, all computed: the latch gives (0), a breath of air as someone springs out (0.08 to 0.3),
  // the lid slams right on the picture, both sides one after the other, and bounces once. Short bursts of noise through damped resonances: nothing rings.
  static let slam = land + 0.06
  static let sound: Data = {
    let rate = 24000.0, n = 17760
    var out = [Double](repeating: 0, count: n), seed: UInt32 = 5
    func noise() -> Double {
      seed = 1_664_525 &* seed &+ 1_013_904_223
      return Double(seed) / 2_147_483_648 - 1
    }
    // Pitch and how long it lasts (s): three for the weight, then the sheet's own, crowded and never quite regular.
    var plate: [(Double, Double)] = [(108, 0.03), (151, 0.028), (203, 0.03)]
    let sheet: [Double] = [407, 471, 515, 591, 661, 689, 763, 941, 980, 1090, 1331, 1397, 1627, 1740,
      1980, 2082, 2464, 2825, 3027, 3466, 3836, 3974, 4824, 5278, 5686, 6134]
    for (k, tone) in sheet.enumerated() { plate.append((tone, 0.05 * (1 - 0.022 * Double(k)))) }
    func bang(_ at: Double, _ loud: Double, _ pitch: Double, _ body: Double) {
      let tones = plate.map { tone, last -> (turn: Double, keep: Double) in
        let keep: Double = exp(-1 / (last * rate)), angle: Double = 2 * Double.pi * tone * pitch / rate
        return (2 * keep * cos(angle), keep)
      }
      var past = [(Double, Double)](repeating: (0, 0), count: plate.count), soft = 0.0, softer = 0.0, phase = 0.0
      let first = Int(at * rate)
      for i in first..<min(n, first + Int(0.2 * rate)) {
        let d = Double(i - first) / rate, hiss = noise(), push = hiss * (exp(-d / 0.025) + 4 * exp(-d / 0.002))
        var metal = 0.0
        for k in tones.indices {
          let (turn, keep) = tones[k], (last, older) = past[k]
          var y: Double = push * (1 - keep) * 6
          y += turn * last
          y -= keep * keep * older
          past[k] = (y, last)
          metal += y
        }
        soft += 0.35 * (hiss - soft)
        softer += 0.35 * (soft - softer)
        let deep: Double = 130 * (1 + 0.7 * exp(-d / 0.012))
        phase += 2 * Double.pi * deep / rate
        let thud: Double = sin(phase) * exp(-d / 0.03) * min(1, d / 0.0015) * body
        let snap: Double = (hiss - soft) * exp(-d / 0.005) * 0.8, dull: Double = softer * exp(-d / 0.02) * 0.3
        let hit: Double = metal * 2.4 + snap + dull + thud
        out[i] += loud * hit * min(1, d / 0.0004)
      }
    }
    bang(0, 0.28, 1.5, 0.03)
    // The air: noise through two band-passes that slide up, then down.
    var (low, band, low2, band2) = (0.0, 0.0, 0.0, 0.0)
    for i in Int(0.08 * rate)..<Int(0.3 * rate) {
      let p: Double = (Double(i) / rate - 0.08) / 0.22, pitch: Double = 450 + 1500 * sin(.pi * pow(p, 0.7)), f: Double = 2 * sin(.pi * pitch / rate)
      band += f * (noise() - low - 0.9 * band)
      low += f * band
      band2 += f * (band - low2 - 0.7 * band2)
      low2 += f * band2
      let breath: Double = sin(.pi * pow(p, 0.6))
      out[i] += 2.5 * band2 * breath * breath
    }
    bang(slam, 1, 1, 0.2)
    bang(slam + 0.013, 0.45, 1.12, 0.07)
    bang(slam + 0.075, 0.33, 1.12, 0.07)
    let peak = out.map(abs).max()!
    var data = Data()
    func number<T: FixedWidthInteger>(_ x: T) { withUnsafeBytes(of: x.littleEndian) { data.append(contentsOf: $0) } }
    data.append(contentsOf: "RIFF".utf8)
    number(UInt32(36 + n * 2))
    data.append(contentsOf: "WAVEfmt ".utf8)
    number(UInt32(16)); number(UInt16(1)); number(UInt16(1))
    number(UInt32(rate)); number(UInt32(rate * 2)); number(UInt16(2)); number(UInt16(16))
    data.append(contentsOf: "data".utf8)
    number(UInt32(n * 2))
    for i in 0..<n {
      let level: Double = tanh(1.5 * out[i] / peak) / tanh(1.5), end: Double = min(1, Double(n - i) / 300)
      number(Int16(32767 * 0.55 * level * end))
    }
    return data
  }()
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

// Sparks where a lash lands: thrown at random (`graine`: the hit), they fall and go out one by one.
func burst(_ at: NSPoint, _ age: Double, _ accent: Int, _ graine: Int) {
  guard age > 0.14 && age < 0.94 else { return }
  let t: Double = age - 0.14
  for n in 0..<18 {
    var r = Hasard(graine, 200 + n)
    let life: Double = r.entre(0.35, 0.8)
    guard t < life else { continue }
    let a: Double = r.entre(0, 2 * .pi), speed: Double = r.entre(40, 230), size: Double = r.next() < 0.35 ? 6 : 3
    let x: Double = at.x + cos(a) * speed * t, y: Double = at.y + (sin(a) * speed * 0.8 - 50) * t + 260 * t * t
    box((x / 3).rounded() * 3, (y / 3).rounded() * 3, size, size, r.parmi([accent, paper, accent, 0xffe39a]), 0, min(1, (life - t) / 0.15))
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
    startFlights(1.0 / 30)
    layoutPlayers()  // starts from where it flies from, not from where it ends
  }
  func startFlights(_ every: Double) {
    guard glideTimer == nil else { return }
    glideTimer = Timer.scheduledTimer(withTimeInterval: every, repeats: true) { [weak self] _ in self?.flightTick() }
  }
  func stopFlights() {
    glideTimer?.invalidate()
    glideTimer = nil
  }
  // nil once it is over, or before it starts.
  func trapAge(_ i: Int) -> Double? {
    guard let start = traps[i], now >= start, now < start + Trappe.end else { return nil }
    return now - start
  }
  // Again while one is still open: the lid stays up and the next one springs out.
  func trap(_ i: Int, delay: Double = 0) {
    let opened = trapAge(i).map { min($0, $0 < Trappe.land ? Trappe.open : 0) } ?? 0
    traps[i] = now + delay - opened
    glide[i] = nil
    landed[i] = -10
    startFlights(1.0 / 60)
    layoutPlayers()
  }
  func trapSound() {
    guard sound else { return }
    // A trappe.wav next to perso.json replaces it, on this Mac only (its slam belongs at Trappe.slam).
    if sons["trappe"] == nil, !testing {
      sons["trappe"] = try? AVAudioPlayer(contentsOf: persoFile.deletingLastPathComponent().appendingPathComponent("trappe.wav"))
    }
    if sons["trappe"] == nil { sons["trappe"] = try? AVAudioPlayer(data: Trappe.sound) }
    let player = sons["trappe"]
    player?.currentTime = 0
    player?.volume = testing ? 0 : 0.6
    if player?.play() == true { muteUntil = max(muteUntil, now + 0.9) }  // a clank is not a clap
  }
  // What to play when they show up: nothing after a short absence, a hatch when it is another AI.
  static func entrance(_ absent: Double, otherAI: Bool, _ style: Arrivee) -> Arrivee {
    absent > 60 && style != .aucune ? style : otherAI ? .trappe : .aucune
  }
  // Called just before they show, and when the AI in front changes.
  // Before the screen is known (area zero) the points are not placed yet: the flight would start from nowhere.
  func arrive() {
    let other = shownAI != nil && shownAI != id, absent = panel.isVisible ? 0 : now - lastHidden
    leftAI = shownAI
    shownAI = id
    guard !testing, !effetsReduits, area != .zero else { return }
    switch Boss.entrance(absent, otherAI: other, arrivee) {
    case .parachute:
      for i in 0...1 {
        let corner = NSPoint(x: (50 + Double(i) * 70) * zoom, y: topInset + 40 * zoom)
        fly(i, from: corner, delay: Double(i) * 0.15)
      }
    case .trappe:
      if absent <= 60 { lastHidden = now }
      for i in 0...(absent > 60 ? 1 : 0) { trap(i, delay: Double(i) * 0.15) }
      trapSound()
    case .aucune: break
    }
  }
  // Hidden before the entrance was over (an app still opening its window): it plays again next time.
  func leave() {
    // Out of sight: no more timer, and no dust left hanging for the next time.
    stopFlights()
    landed = [-10, -10]
    guard glide.contains(where: { $0 != nil }) || traps.contains(where: { $0 != nil }) else {
      lastHidden = now
      return
    }
    glide = [nil, nil]
    traps = [nil, nil]
    shownAI = leftAI
    sons["trappe"]?.stop()
  }
  func flightTick() {
    for i in 0...1 {
      if let g = glide[i], now >= g.start + g.dur {
        glide[i] = nil
        if !g.rocket { landed[i] = now }
      }
      if let start = traps[i] {
        if now >= start + Trappe.land && landed[i] < start { landed[i] = now }
        if now >= start + Trappe.end { traps[i] = nil }
      }
    }
    layoutPlayers()
    players.forEach { $0.contentView?.needsDisplay = true }
    scene.needsDisplay = true  // parachute, flames and dust live in the effects layer
    if glide.allSatisfy({ $0 == nil }) && traps.allSatisfy({ $0 == nil }) && landed.allSatisfy({ now - $0 > 0.5 }) {
      stopFlights()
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
