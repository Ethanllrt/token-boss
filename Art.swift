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
// Arabic reads from the right: while a page draws with this set to its width, what it draws changes sides.
// The characters are drawn elsewhere and never turn around.
var miroir: Double?
func box(
  _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Int, _ r: Double = 0, _ a: Double = 1
) {
  let x = miroir.map { $0 - x - w } ?? x
  c(color, a).setFill()
  // Thousands of square pixels per frame: a plain fill is far cheaper than a path.
  if r == 0 { return NSRect(x: x, y: y, width: w, height: h).fill(using: .sourceOver) }
  NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
}
// A frosted card: a light veil and a bright edge over the blurred glass.
func glass(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double = 12, _ veil: Double = 0.07) {
  box(x, y, w, h, 0xffffff, r, veil)
  let x = miroir.map { $0 - x - w } ?? x
  c(0xffffff, 0.16).setStroke()
  NSBezierPath(roundedRect: NSRect(x: x + 0.5, y: y + 0.5, width: w - 1, height: h - 1), xRadius: r, yRadius: r).stroke()
}
var surTexte: ((String, NSRect) -> Void)?  // the tests listen here to find texts that are cut or overlap
func label(
  _ str: String, _ x: Double, _ y: Double, _ size: Double, _ color: Int, _ mono: Bool = true,
  _ centered: Bool = false
) {
  let sens = NSMutableParagraphStyle(), arabe = rtl && str.contains { "\u{600}"..."\u{6ff}" ~= $0 }
  sens.baseWritingDirection = arabe ? .rightToLeft : .natural  // even when it starts with a Latin name
  let attrs: [NSAttributedString.Key: Any] = [
    .paragraphStyle: sens,
    .font: mono && !arabe  // there is no fixed-width Arabic: its letters come out stretched
      ? NSFont.monospacedSystemFont(ofSize: size, weight: .bold)
      : NSFont.systemFont(ofSize: size, weight: .heavy), .foregroundColor: c(color),
  ]
  let s = NSAttributedString(string: str, attributes: attrs)
  let w = s.size().width, left = x - (centered ? w / 2 : 0)
  let at = NSPoint(x: miroir.map { $0 - left - w } ?? left, y: y)
  s.draw(at: at)
  surTexte?(str, NSRect(origin: at, size: s.size()))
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
  reverse: Bool? = nil, dance: Int = -1, danceT: Double = 0, amp: Double = 1,
  objet: Lancer = monLancer
) {
  let g = NSGraphicsContext.current!.cgContext
  g.saveGState()
  defer { g.restoreGState() }
  let human = index == 1
  let rebel = reverse ?? (combo >= 8)
  let hs = objet.impact  // the target only flinches (and gets its snow) when it lands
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
    box(-29, y, 58, 2, human ? lime : ias[id].couleur)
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
    snowCover(objet, true, shownSnow, curled: true)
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
    snowCover(objet, true, shownSnow)
  } else {
    let color = ias[id].couleur, shadow = ias[id].ombre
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
    snowCover(objet, false, shownSnow)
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
func stage(
  _ id: Int, _ t: Double, _ age: Double, _ combo: Int, _ phrase: String, _ sleepy: Bool,
  _ activity: String = "", reverse: Bool? = nil, objet: Lancer = monLancer
) {
  let points = [NSPoint(x: 59, y: 130), NSPoint(x: 360, y: 118)]
  for i in 0...1 {
    sprite(
      i, id, points[i], i == 0, .ground, t, age, combo, sleepy, activity == "work", reverse: reverse,
      objet: objet)
  }
  effects(
    points, NSSize(width: 420, height: 180), age, combo, phrase, sleepy, activity, reverse: reverse, objet: objet)
}
