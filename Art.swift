import Cocoa

func c(_ n: Int, _ alpha: Double = 1) -> NSColor {
  NSColor(
    srgbRed: Double(n >> 16) / 255, green: Double((n >> 8) & 255) / 255,
    blue: Double(n & 255) / 255, alpha: alpha)
}
let ink = 0x141223
let paper = 0xfff7ff
let lime = 0xf6a9ff
let gold = 0xffc343
func box(
  _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Int, _ r: Double = 0, _ a: Double = 1
) {
  c(color, a).setFill()
  // Thousands of square pixels per frame: a plain fill is far cheaper than a path.
  if r == 0 { return NSRect(x: x, y: y, width: w, height: h).fill(using: .sourceOver) }
  NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
}
// A frosted card: a light veil and a bright edge over the blurred glass.
func glass(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double = 12, _ veil: Double = 0.07) {
  box(x, y, w, h, 0xffffff, r, veil)
  c(0xffffff, 0.16).setStroke()
  NSBezierPath(roundedRect: NSRect(x: x + 0.5, y: y + 0.5, width: w - 1, height: h - 1), xRadius: r, yRadius: r).stroke()
}
func label(
  _ str: String, _ x: Double, _ y: Double, _ size: Double, _ color: Int, _ mono: Bool = true,
  _ centered: Bool = false
) {
  let attrs: [NSAttributedString.Key: Any] = [
    .font: mono
      ? NSFont.monospacedSystemFont(ofSize: size, weight: .bold)
      : NSFont.systemFont(ofSize: size, weight: .heavy), .foregroundColor: c(color),
  ]
  let s = NSAttributedString(string: str, attributes: attrs)
  s.draw(at: NSPoint(x: x - (centered ? s.size().width / 2 : 0), y: y))
}
func pixel(_ rows: [String], _ x: Double, _ y: Double, _ u: Double, _ palette: [Character: Int]) {
  for (i, row) in rows.enumerated() {
    for (j, key) in row.enumerated() {
      if let color = palette[key] {
        box(x + Double(j) * u, y + Double(i) * u, u + 0.12, u + 0.12, color)
      }
    }
  }
}
let names = ["Claude", "ChatGPT", "Codex"]
let colors = [0xff895d, 0x53ebc1, 0x7dbaff]
let defaultHead = [
  "       ##  ###     ",
  "    ###bh##bhh##   ",
  "  ##hbbbhbbhbhbh#  ",
  " #hbhhbbb#bbhbbbh# ",
  " #bhbb#babb#bbhhb# ",
  "#bb#bbaab#abb#bbb# ",
  "#bbba#ssaaasssabb# ",
  " #baesssssssssseb# ",
  " #b######ss######b#",
  " e#wlsssl##wlsssl#e",
  " es#s#ss#ss#s#ss#se",
  "  e#ssss#ss#ssss#e ",
  "   e####ssee####e  ",
  "   #essssssssssse  ",
  "    #ess#ww#ssse#  ",
  "     #eesssssee#   ",
  "       #eeeee#     ",
]
var hair = Perso.rows(perso.tete, defaultHead)
let defaultPalette: [Character: Int] = [
  "#": ink, "s": 0xffc399, "e": 0xde876c, "w": paper, "l": 0xffe6c6, "b": 0x422532, "h": 0x754337,
  "a": 0x2a1923, "p": 0xa13293, "v": 0x672566, "m": 0xe26ad2, "t": 0x362344,
]
var palette = perso.palette(defaultPalette)
var violet = palette["p"]!
let defaultJacket = [
  "   ##mveeevm##   ",
  "  #mmppvvvppmm#  ",
  " #mpvpwpppwpvpm# ",
  " #ppvpwpppwpvpp# ",
  " #pvpppppppppvp# ",
  " #vvppwwwppppvv# ",
  " #ssvpppppppvss# ",
  "  ##vvvvvvvvv##  ",
]
var jacket = Perso.rows(perso.haut, defaultJacket)
enum Pose { case ground, seat, hang, held }
func spritePose(_ center: NSPoint, _ height: Double, _ held: Bool) -> Pose {
  if held { return .held }
  if center.y <= 66 { return .hang }
  return center.y >= height - 76 ? .ground : .seat
}
func sprite(
  _ index: Int, _ id: Int, _ pos: NSPoint, _ right: Bool, _ stance: Pose, _ t: Double,
  _ age: Double, _ combo: Int, _ sleepy: Bool, _ working: Bool, muted: Bool = !b.listening,
  reverse: Bool? = nil, dance: Int = -1, danceT: Double = 0, amp: Double = 1
) {
  let g = NSGraphicsContext.current!.cgContext
  g.saveGState()
  defer { g.restoreGState() }
  let human = index == 1
  let rebel = reverse ?? (combo >= 8)
  // A snowball takes 0.4 s to land: the target only flinches (and gets its snow) when it arrives.
  let hs = throwMode == 1 ? 0.4 : 0.15
  let hurt = combo > 0 && (human == rebel && age >= hs && age < hs + 0.29)
  let attacking = combo > 0 && human != rebel && age < 0.4
  let u = human ? 3.0 : 4.0
  let bounce = hurt ? sin((age - hs) / 0.29 * .pi) : 0
  let shownSnow = max(0, b.teams[id].snow[index] - (combo > 0 && human == rebel && age < hs ? 1 : 0))
  let wave = round(sin(t * 4 + Double(index)) * 1.4)
  let seat = stance == .seat
  let hang = stance == .hang
  let feet = human ? 43.0 : 31.0
  g.translateBy(x: round(pos.x), y: round(pos.y))
  if stance == .ground || seat {
    let y = seat ? feet - 13 : feet
    // Sitting means a little hovering seat: flames underneath.
    if seat { for x in [-20.0, 20] { flames(x, y + 6, 0.7, t) } }
    box(-34, y, 68, 5, ink, 2, 0.65)
    box(-29, y, 58, 2, human ? lime : colors[id])
  }
  if stance == .held && now < b.liftUntil[index] {
    for x in [-9.0, 9] { flames(x, feet - 2, 0.9, t) }
  }
  if !right { g.scaleBy(x: -1, y: 1) }
  g.translateBy(x: -round(6 * bounce), y: wave - round(9 * bounce))
  if stance == .held {
    g.rotate(by: sin(t * 12) * 0.14)
  } else if hurt {
    g.rotate(by: -0.15 * bounce)
  } else if attacking {
    g.rotate(by: age < 0.13 ? -0.09 : 0.08)
  }
  let tired = b.teams[id].energy[index] <= 2
  if now - b.lastCare < 1.6 {
    pixel(
      [" hh hh ", "hhhhhhh", "hhhhhhh", " hhhhh ", "  hhh  ", "   h   "], -9, christmas ? -67 : -45, 2,
      ["h": 0xff6699])
  }
  let curled = human && tired && !attacking && (stance == .ground || seat)
  if tired && stance != .held && !curled {
    g.translateBy(x: 1, y: feet * 0.32)
    g.scaleBy(x: 1.04, y: 0.68)
    g.rotate(by: human ? 0.19 : -0.12)
  }
  if curled {
    curledEthan(muted)
    if throwMode == 1 { snowCover(true, shownSnow, curled: true) }
  } else if human {
    for i in [-1.0, 1.0] {
      let x = i * 9 + (seat ? 4 : 0)
      let y = round((seat || hang || stance == .held || dance >= 0 ? sin(t * (dance >= 0 ? 9 : 6)) * i * 3 * (dance >= 0 ? amp : 1) : 0))
      box(x - 6, 23, 12, 17 + y, ink)
      box(x - 3, 26, 6, 9 + y, 0x3f3157)
      box(x - 6, 36 + y, 15, 7, ink)
      box(x - 5, 38 + y, 13, 3, paper)
    }
    // While dancing, the jacket's own painted sleeves and hands go away: the dance arms are the only ones.
    let armless = dance >= 0 && min(amp, danceT / 0.25) > 0.06
    if armless {
      let body = jacket.enumerated().map { (i, row) -> String in
        guard (2...6).contains(i) else { return row.replacingOccurrences(of: "s", with: "v") }
        return String(row.enumerated().map { ($0.offset <= 2 || $0.offset >= 14) ? " " : $0.element == "s" ? "v" : $0.element })
      }
      pixel(body, -25, 3, u, palette)
      box(-19, 9, 3, 15, ink)
      box(17, 9, 3, 15, ink)
    } else {
      pixel(jacket, -25, 3, u, palette)
    }
    for (i, row) in hair.prefix(9).enumerated() {
      if let start = row.firstIndex(where: { $0 != " " }),
        let end = row.lastIndex(where: { $0 != " " })
      {
        let left = Double(row.distance(from: row.startIndex, to: start))
        let right = Double(row.distance(from: row.startIndex, to: end))
        box(
          -30 + left * u, -43 + Double(i) * u, (right - left + 1) * u + 2, u + 1, 0xda9cdc, 0, 0.7)
      }
    }
    pixel(hair, -29, -42, u, palette)
    if christmas { pixel(santaHat, -4.5 * u, -40 - 6 * u, u, santaColors) }
    if hurt {
      box(-7, 0, 10, 5, ink)
      box(-4, 3, 6, 3, 0xf8619c)
    }
    if muted {
      box(-22, -3, 43, 5, ink)
      box(-14, -4, 28, 12, ink)
      box(-12, -2, 24, 8, 0xb73299)
      box(-12, -2, 24, 2, 0xf883db)
      for k in -1...1 {
        let h = Double(k) * 2
        box(h - 1, 1 + h, 2, 2, paper)
        box(h - 1, 1 - h, 2, 2, paper)
      }
    }
    if tired && !attacking {
      box(-17, 11, 30, 9, ink)
      box(-16, 12, 23, 5, violet)
      box(4, 12, 7, 5, 0xffbc92)
    }
    if attacking || hang || stance == .held {
      for dir in (attacking ? [1.0] : [-1.0, 1.0]) {
        let y = attacking ? 6.0 : -38
        box(dir * 27 - 5, y, 11, 16 - y, ink)
        box(dir * 27 - 3, y, 7, 14 - y, violet)
        box(dir * 27 - 6, y - 3, 13, 10, ink)
        box(dir * 27 - 4, y - 2, 9, 7, 0xffbc92)
      }
    }
    if dance >= 0 { danceArms(dance, danceT, amp) }
    if throwMode == 1 { snowCover(true, shownSnow) }
  } else {
    let color = colors[id]
    let shadow = [0xcb5039, 0x108e80, 0x3558d8][id]
    let body = hang ? -19.0 : -17.0
    for (i, x) in [-20.0, -12, 8, 16].enumerated() {
      let swing = seat || hang || working || stance == .held || age < 0.7
      let dy = swing ? round(sin(t * (working ? 22 : 5) + Double(i) * 2) * 3) : 0
      box(x, 13, 5, 15 + dy, shadow)
      box(x, 14, 4, 12 + dy, color)
      if seat || hang { box(x, 24 + dy, 7, 4, color) }
    }
    for dir in [-1.0, 1.0] {
      let raised = hang || stance == .held || hurt
      let y = raised ? -30.0 : (attacking && dir == 1 ? -5.0 : 2)
      box(dir * 30 - 5, y, 10, 10, shadow)
      box(dir * 30 - 5, y, 10, 8, color)
      if raised { box(dir * 28 - 3, y, 6, 37, color) }
    }
    box(-26, body, 52, 36, shadow)
    box(-26, body, 50, 33, color)
    box(-26, body, 50, 3, 0xffffff, 0, 0.26)
    box(-26, body, 3, 30, 0xffffff, 0, 0.14)
    if id == 1 {
      box(-21, -11, 40, 18, 0x164844, 5)
      box(-2, -24, 4, 7, shadow)
      box(-5, -28, 10, 6, color)
    }
    if id == 2 {
      box(-18, -24, 12, 8, color)
      box(6, -24, 12, 8, color)
    }
    if christmas { pixel(santaHat, -4.5 * u, body + 3 - 6 * u, u, santaColors) }
    for x in [-13.0, 13.0] {
      let eye = id == 0 ? ink : paper
      if hurt {
        for k in -1...1 {
          let h = Double(k) * 3
          box(x + h, -4 + h, 3, 3, eye)
          box(x + h, -4 - h, 3, 3, eye)
        }
      } else if tired || sleepy || t.truncatingRemainder(dividingBy: 4) < 0.14 {
        box(x - 4, 0, 9, 3, eye)
      } else if id == 2 {
        for k in -1...1 { box(x + (k == 0 ? (x > 0 ? 3 : -3) : 0), -5 + Double(k) * 4, 4, 4, eye) }
      } else {
        box(x, -9, 5, 12, eye)
      }
    }
    if sleepy { box(-2, 6, 5, 4, ink) }
    if hurt { box(-6, 7, 12, 4, ink) }
    if throwMode == 1 { snowCover(false, shownSnow) }
  }
}
// Knees up, arms around them, head down: your avatar after too many hits.
func curledEthan(_ muted: Bool) {
  let g = NSGraphicsContext.current!.cgContext
  box(-27, 6, 54, 34, ink, 14)
  box(-24, 9, 48, 30, violet, 12)
  g.saveGState()
  g.translateBy(x: 2, y: 22)
  g.rotate(by: 0.12)
  pixel(hair, -29, -42, 3, palette)
  // Eyes squeezed shut behind the glasses, and a grimace.
  for x in [-20.0, 7] {
    box(x, -16, 12, 7, 0xffe6c6)
    let dir = x < 0 ? 1.0 : -1
    for k in -1...1 { box(x + 5 - Double(abs(k)) * 3 * dir, -13.5 + Double(k) * 2.5, 3, 3, ink) }
  }
  if muted {
    box(-14, -4, 28, 11, ink)
    box(-12, -2, 24, 7, 0xb73299)
  } else {
    box(-6, -1, 12, 3, ink)
    box(-8, 1, 3, 3, ink)
    box(5, 1, 3, 3, ink)
  }
  g.restoreGState()
  for x in [-19.0, 3] {
    box(x, 24, 16, 17, ink, 6)
    box(x + 2, 26, 12, 13, 0x3f3157, 5)
    box(x - 2, 38, 19, 6, ink)
    box(x, 39, 15, 3, paper)
  }
  box(-28, 27, 56, 10, ink, 5)
  box(-26, 29, 52, 6, violet, 3)
  box(-8, 28, 16, 8, 0xffbc92, 3)
  box(25, -16, 6, 8, 0x7dbaff, 3)
  box(27, -20, 2, 5, 0x7dbaff)
}
func snore(_ x: Double, _ y: Double) {
  label("z", x, y + 7, 9, lime)
  label("z", x + 7, y, 7, lime)
}
func clamp(_ x: Double, _ lo: Double, _ hi: Double) -> Double { max(lo, min(hi, x)) }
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
func snowCover(_ human: Bool, _ snow: Int, curled: Bool = false) {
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
// Six short dances. Arms are two segments (upper arm, forearm) from the shoulder; `u` and `f` are their angles seen from the
// character: 0 down, π/2 out to the side, π straight up. `amp` brings them back to rest at the end of the dance.
let danceNames = ["Floss", "Dab", "Disco", "Raise the roof", "Robot", "Victoire"]
func danceArm(_ dir: Double, _ u: Double, _ f: Double, _ pres: Double) {
  // Small, snapped to the 3 px grid of the sprite, like the other arms. `pres` grows them out of the shoulder.
  let l1 = 13.0 * pres, l2 = 12.0 * pres
  func snap(_ p: NSPoint) -> NSPoint { NSPoint(x: (p.x / 3).rounded() * 3, y: (p.y / 3).rounded() * 3) }
  let s = NSPoint(x: dir * 23, y: 9)
  let e = NSPoint(x: s.x + dir * sin(u) * l1, y: s.y + cos(u) * l1)
  let h = NSPoint(x: e.x + dir * sin(f) * l2, y: e.y + cos(f) * l2)
  var stamps = [NSPoint]()
  for (a, b) in [(s, e), (e, h)] {
    for k in 0...6 {
      let p = Double(k) / 6
      stamps.append(snap(NSPoint(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p)))
    }
  }
  // Outline first, then the sleeve on top, so the stamps do not cut each other into stripes.
  for p in stamps { box(p.x - 5, p.y - 5, 10, 10, ink) }
  for p in stamps { box(p.x - 3, p.y - 3, 6, 6, violet) }
  let hand = snap(h)
  box(hand.x - 5, hand.y - 5, 10, 10, ink)
  box(hand.x - 3, hand.y - 3, 6, 6, 0xffbc92)
}
func danceArms(_ kind: Int, _ t: Double, _ amp: Double) {
  // The arms come out at the start and go back in at the end: nothing pops in or stays after the dance.
  let pres = min(amp, clamp(t / 0.25, 0, 1))
  guard pres > 0.06 else { return }
  for dir in [-1.0, 1.0] {
    let rest = 0.12
    var u = rest, f = rest
    let beat = t * 2.4
    switch kind {
    case 0:  // Floss: both arms swing across the body, straight
      u = 0.95 * sin(t * 12) * dir
      f = u
    case 1:  // Dab: one arm folded over the face, the other shot out on the same side, snapped on every beat
      let p = min(1, max(0, sin(beat * .pi) * 2.5))
      let (pu, pf) = dir > 0 ? (-2.0, -3.0) : (2.3, 2.3)
      u = rest + (pu - rest) * p
      f = rest + (pf - rest) * p
    case 2:  // Disco: one arm points to the sky, the other on the hip, then they swap
      let up = Int(floor(t * 2.6)) % 2 == 0
      let pointing = (dir > 0) == up
      if pointing { u = 2.55; f = 2.55 } else { u = 0.95; f = -0.5 }
    case 3:  // Raise the roof: elbows out, hands pumping to the ceiling
      u = 1.35; f = 2.6 + 0.5 * sin(t * 11 + (dir > 0 ? 0 : .pi))
    case 4:  // Robot: stiff right angles, one jerk every beat
      switch Int(floor(t * 3.4)) % 4 {
      case 0: u = 1.57; f = 1.57
      case 1: u = 1.57; f = 3.14
      case 2: u = 0.3; f = 1.57
      default: u = 1.57; f = 0
      }
    default:  // Victory: arms in a V, pumped
      u = 2.45 + 0.2 * sin(t * 9); f = u
    }
    danceArm(dir, rest + (u - rest) * pres, rest + (f - rest) * pres, pres)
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
func whip(
  _ from: NSPoint, _ to: NSPoint, _ age: Double, _ dir: Double, _ accent: Int
) {
  // The setting "throw": 1 = a snowball thrown in an arc instead of the lash.
  let snow = throwMode == 1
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
    let p = clamp(age / 0.4, 0, 1)
    if p < 1 {
      let arc = sin(p * .pi) * 46
      snowball(NSPoint(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p - arc))
    } else {
      // Splat: flakes fly out of the spot where it landed.
      let s = clamp((age - 0.4) / 0.13, 0, 1)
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
// Six life blocks over whoever is not at full health, with what was just taken and given.
func healthBars(_ points: [NSPoint], _ age: Double, _ combo: Int, _ rebel: Bool) {
  let energy = b.teams[b.id].energy
  for i in 0...1 where energy[i] < 6 {
    let x = points[i].x - 24
    let y = points[i].y - (i == 0 ? 36 : 58) - (christmas ? 22 : 0)  // above the bonnet
    let color = energy[i] > 3 ? 0x53ebc1 : energy[i] > 2 ? gold : 0xff679d
    box(x - 2, y - 2, 50, 9, ink, 2)
    for k in 0..<6 { box(x + Double(k) * 8, y, 6, 5, k < energy[i] ? color : 0x4a3556) }
  }
  guard combo > 0 && age < 0.9 else { return }
  let target = rebel ? 1 : 0
  let rise = age * 26
  label("−1", points[target].x + 34, points[target].y - 40 - rise, 13, 0xff679d, true, true)
  if energy[target] > 0 {
    label("+1", points[1 - target].x + 34, points[1 - target].y - 40 - rise, 13, 0x53ebc1, true, true)
  }
}
func effects(
  _ points: [NSPoint], _ size: NSSize, _ age: Double, _ combo: Int, _ phrase: String,
  _ sleepy: Bool, _ activity: String, reverse: Bool? = nil, pace: Double = 1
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
  let snow = throwMode == 1
  let lag = snow ? 0.25 : 0  // the snowball lands later than the lash cracks
  if throwAge < 0.53 + lag && active {
    let start = NSPoint(x: from.x + dir * 27, y: from.y + (rebel ? -3 : 6))
    let end = NSPoint(x: to.x - dir * 19, y: to.y - 6)
    if throwAge < 0.53 { whip(start, end, throwAge, dir, accent) }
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
  let w = Double(line.count) * 8.15 + 24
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
func stage(
  _ id: Int, _ t: Double, _ age: Double, _ combo: Int, _ phrase: String, _ sleepy: Bool,
  _ activity: String = "", reverse: Bool? = nil
) {
  let points = [NSPoint(x: 59, y: 130), NSPoint(x: 360, y: 118)]
  for i in 0...1 {
    sprite(
      i, id, points[i], i == 0, .ground, t, age, combo, sleepy, activity == "work", reverse: reverse
    )
  }
  effects(
    points, NSSize(width: 420, height: 180), age, combo, phrase, sleepy, activity, reverse: reverse)
}
