import Cocoa

// What the player throws. `id` is stored and sent to others: never rename one. `impact` is when it lands, in seconds.
struct Lancer {
  let id: String, nom: String
  let impact: Double
}
var lancers: [Lancer] {
  [Lancer(id: "fouet", nom: L("Fouet"), impact: 0.15), Lancer(id: "neige", nom: L("Boule de neige"), impact: 0.4)]
}
func lancer(_ id: String?) -> Lancer { lancers.first { $0.id == id } ?? lancers[0] }
// The player's choice; before "lancer" it was "throw" (0 lash, 1 snowball). Until they choose, winter means snowballs.
var monLancer: Lancer {
  get {
    if let id = prefs.string(forKey: "lancer") { return lancer(id) }
    if let id = perso.lancer { return lancer(id) }
    if prefs.object(forKey: "throw") != nil { return lancer(prefs.integer(forKey: "throw") == 1 ? "neige" : "fouet") }
    return lancer(season() == "noel" ? "neige" : "fouet")
  }
  set { prefs.set(newValue.id, forKey: "lancer") }
}

var reglagesLancer: [Reglage] {
  [Reglage(section: L("Objet"), titre: L("Ce que tu lances"), valeur: { monLancer.nom },
    choix: { lancers.map { objet in (objet.nom, { monLancer = objet }) } })]
}
// A leather lash, thick at the hand and thin at the tip, with a wave running out to the crack.
func lash(_ from: NSPoint, _ to: NSPoint, _ age: Double, _ count: Int) -> [NSPoint] {
  let out = min(1, max(0, age / 0.17))
  let reach = (1 - pow(1 - out, 3)) * (1 - min(1, max(0, (age - 0.3) / 0.23)))
  let span = hypot(to.x - from.x, to.y - from.y)
  let arc = min(90, span * 0.25 + 24) * (1 - out * 0.7) * (from.y < 140 ? -1 : 1)
  return (0...count).map { i in
    let p = Double(i) / Double(count)
    let wave = sin(p * .pi * 3 - age * 38) * 14 * (1 - out * 0.85) * p
    return NSPoint(
      x: from.x + (to.x - from.x) * reach * p,
      y: from.y + (to.y - from.y) * reach * p - sin(p * .pi) * arc + wave)
  }
}
// Snow that stays on whoever was hit: small random clumps on the head, shoulders and body, more at the top, never outside.
// The spread is fixed (seeded), so it does not flicker between frames; each hit adds more and healing melts it.
func snowCover(_ objet: Lancer, _ human: Bool, _ snow: Int, curled: Bool = false) {
  guard objet.id == "neige" else { return }
  let n = min(snow, Team.snowMax) * 2
  var seed: UInt64 = human ? 11 : 29
  func rnd() -> Double {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return Double(seed >> 33) / Double(1 << 31)
  }
  for _ in 0..<n {
    let r = rnd(), q = rnd(), size = 3 + (rnd() * 3).rounded(.down)
    let x: Double, y: Double
    if curled {  // knees up, head down: the whole lump is lower
      x = -24 + q * 48
      y = -12 + r * r * 50
    } else if human {
      if rnd() < 0.55 {  // hair and shoulders
        x = -24 + q * 48
        y = -43 + r * r * 30
      } else {  // jacket
        x = -20 + q * 40
        y = 4 + r * 20
      }
    } else {
      x = -23 + q * 44
      y = -16 + r * r * 32
    }
    box(x, y, size + 1, size - 1, paper)
    box(x + 1, y + size - 2, size - 1, 1, 0xbcd9ff)
    if rnd() < 0.4 { box(x + size - 1, y + 1, 2, 2, paper) }
  }
  snowMound(human, snow, curled)
}
// Past about ten snowballs the clumps merge into a heap that grows until the character is nearly buried.
func snowMound(_ human: Bool, _ snow: Int, _ curled: Bool = false) {
  let level = clamp(Double(snow - 8) / 20, 0, 1)
  guard level > 0 else { return }
  let bottom = human ? 42.0 : 28.0, top = curled ? -12.0 : human ? -42.0 : -20.0
  let h = (bottom - top) * level, w = (human ? 33.0 : 31.0) * (0.55 + 0.45 * level)
  var seed: UInt64 = human ? 5 : 17
  var y = bottom
  while y > bottom - h {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    let bump = Double(seed >> 60) / 15 * 3 - 1.5
    let up = (bottom - y) / h
    let half = (w * (1 - up * up).squareRoot() + bump).rounded()
    box(-half, y - 3, half * 2, 3.5, paper)
    box(half - 5, y - 3, 5, 3.5, 0xbcd9ff)
    y -= 3
  }
}
// A round pixel snowball with a blue shadow side.
func snowball(_ c: NSPoint) {
  let u: Double = 4
  for dy in -2...2 {
    for dx in -2...2 where abs(dx) + abs(dy) <= 3 {
      let shade = dx + dy > 0 ? 0xbcd9ff : paper
      box(c.x + Double(dx) * u - u / 2, c.y + Double(dy) * u - u / 2, u, u, shade)
    }
  }
}
// Draws the object it is given: whose it is (mine, a friend's in the méga clap) is the caller's business.
func whip(
  _ objet: Lancer, _ from: NSPoint, _ to: NSPoint, _ age: Double, _ dir: Double, _ accent: Int
) {
  let snow = objet.id == "neige"  // thrown in an arc instead of the lash
  let count = max(36, Int(hypot(to.x - from.x, to.y - from.y) / 2.5))
  let points = snow ? [] : lash(from, to, age, count)
  func block(_ p: NSPoint, _ size: Double, _ color: Int) {
    let s = (size / 2).rounded() * 2
    box((p.x - s / 2).rounded(), (p.y - s / 2).rounded(), s, s, color)
  }
  let width = { (i: Int) in 8 - 5.5 * Double(i) / Double(count) }
  // Outline first, then leather: overlapping blocks never draw lines across the lash.
  for (i, p) in points.enumerated() { block(p, width(i) + 4, ink) }
  for (i, p) in points.enumerated() {
    block(p, width(i), i > count * 4 / 5 ? accent : (i / 4) % 2 == 0 ? 0x9a5433 : 0xc47a48)
  }
  if snow {
    let p = clamp(age / objet.impact, 0, 1)
    if p < 1 {
      let arc = sin(p * .pi) * 46
      snowball(NSPoint(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p - arc))
    } else {
      // Splat: flakes fly out of the spot where it landed.
      let s = clamp((age - objet.impact) / 0.13, 0, 1)
      for k in 0..<10 {
        let a = Double(k) / 10 * 2 * .pi
        let r = 8 + 26 * s * (k % 2 == 0 ? 1 : 0.6)
        box(to.x + cos(a) * r - 3, to.y + sin(a) * r - 3, 6, 6, k % 3 == 0 ? 0xbcd9ff : paper)
      }
    }
  }
  box(from.x - 9 * dir - 5, from.y - 4, 14, 10, ink, 3)
  box(from.x - 9 * dir - 3, from.y - 2, 10, 6, 0x6b3525, 2)
  box(from.x - 2, from.y - 5, 4, 12, gold)
  // The crack: a star that opens where the tip lands.
  if age >= 0.15 && age < 0.42 {
    let grow = (age - 0.15) / 0.27
    for k in 0..<8 {
      let a = Double(k) * .pi / 4
      let near = 8 + grow * 22
      for step in 0..<3 {
        let r = near + Double(step) * 5
        block(
          NSPoint(x: to.x + cos(a) * r, y: to.y + sin(a) * r),
          (k % 2 == 0 ? 7 : 5) - Double(step) - grow * 2, step == 2 ? accent : paper)
      }
    }
  }
}
// The shout lands near whoever was hit, never twice at the same spot, and pops.
func impact(
  _ text: String, _ at: NSPoint, _ dir: Double, _ age: Double, _ combo: Int, _ size: NSSize
) {
  let side = Double((combo * 7) % 9) - 4
  let high = Double((combo * 5) % 4)
  let pop = 1 + max(0, 0.28 - age) * 4
  let color = [lime, gold, 0x53ebc1, 0xff679d][combo % 4]
  let g = NSGraphicsContext.current!.cgContext
  g.saveGState()
  g.translateBy(
    x: clamp(at.x - dir * 34 + side * 16, 80, size.width - 80),
    // Above the one hit, or under their feet when the bubble already owns the top.
    y: clamp(at.y < 170 ? at.y + 34 + high * 4 : at.y - 92 - high * 14 - age * 22, 20, size.height - 30))
  g.rotate(by: side * 0.05)
  g.scaleBy(x: pop, y: pop)
  for x in [-2.0, 0, 2] { for y in [-2.0, 0, 3] { label(text, x, y, 22, ink, false, true) } }
  label(text, 0, 0, 22, color, false, true)
  g.restoreGState()
}
func effects(
  _ points: [NSPoint], _ size: NSSize, _ age: Double, _ combo: Int, _ phrase: String,
  _ sleepy: Bool, _ activity: String, reverse: Bool? = nil, pace: Double = 1, objet: Lancer = monLancer
) {
  let rebel = reverse ?? (combo >= 8)
  let active = age < 2.55 && combo > 0
  let from = points[active && !rebel ? 1 : 0]
  let to = points[active && !rebel ? 0 : 1]
  let dx = to.x - from.x
  let dy = to.y - from.y
  let dir = dx >= 0 ? 1.0 : -1.0
  let accent = rebel ? 0xff679d : gold
  let throwAge = age * pace
  let snow = objet.id == "neige"
  let lag = objet.impact - lancer("fouet").impact  // a snowball lands later than the lash cracks
  if throwAge < 0.53 + lag && active {
    let start = NSPoint(x: from.x + dir * 27, y: from.y + (rebel ? -3 : 6))
    let end = NSPoint(x: to.x - dir * 19, y: to.y - 6)
    if throwAge < 0.53 { whip(objet, start, end, throwAge, dir, accent) }
    burst(end, throwAge - lag, snow ? 0xbcd9ff : accent, combo)
  }
  let close = abs(dx) < 235
  if age > 0.14 + lag / pace && age < 1.2 && active && (!close || abs(dy) > 150) {
    let msg = rebel ? L("GRÈVE !") : (combo >= 3 ? L("TURBO ×{0}", combo) : snow ? L("PAF !") : L("CRACK !"))
    impact(msg, to, dir, age - lag / pace, combo, size)
  }
  healthBars(points, age, combo, rebel)
  guard active || !activity.isEmpty else { return }
  let line =
    active
    ? phrase
    : perso.status(activity)
  let w = largeur(line, 13, mono: true) + 24
  let x = clamp(from.x - w / 2, 8, size.width - w - 8)
  var y = from.y >= 101 ? from.y - 96 : from.y + 53
  if abs(to.x - from.x) < w / 2 + 45 && abs(to.y - y - 16) < 61 {
    let other = from.y >= 101 ? from.y + 53 : from.y - 96
    if other > 6 && other < size.height - 40 { y = other }
  }
  y = clamp(y, 6, size.height - 40)
  box(x - 3, y - 3, w + 6, 38, ink, 9)
  box(x, y, w, 30, paper, 6)
  let tail = clamp(from.x, x + 14, x + w - 14)
  box(tail - 5, y < from.y ? y + 29 : y - 6, 10, 7, paper)
  label(line, x + w / 2, y + 6, 13, ink, true, true)
}
