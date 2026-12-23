import Cocoa

// What the player throws. `id` is stored and sent to others: never rename one. `impact` is when it lands, in seconds.
struct Lancer {
  let id: String, nom: String
  let impact: Double
  var mot = ""  // shouted where it lands
}
var lancers: [Lancer] {
  [
    Lancer(id: "fouet", nom: L("Fouet"), impact: 0.15, mot: L("CRACK !")),
    Lancer(id: "neige", nom: L("Boule de neige"), impact: 0.4, mot: L("PAF !")),
    Lancer(id: "burger", nom: L("Burger"), impact: 0.42, mot: L("SPROUTCH !")),
    Lancer(id: "baguette", nom: L("Baguette"), impact: 0.36, mot: L("CROC !")),
    Lancer(id: "soda", nom: L("Soda"), impact: 0.42, mot: L("SPLASH !")),
    Lancer(id: "tomate", nom: L("Tomate"), impact: 0.34, mot: L("SPLATCH !")),
    Lancer(id: "pizza", nom: L("Pizza"), impact: 0.42, mot: L("FLAP !")),
    Lancer(id: "sushi", nom: L("Sushi"), impact: 0.4, mot: L("PLOP !")),
    Lancer(id: "taco", nom: L("Taco"), impact: 0.4, mot: L("CRONCH !")),
    Lancer(id: "bretzel", nom: L("Bretzel"), impact: 0.38, mot: L("TOC !")),
    Lancer(id: "the", nom: L("Tasse de thé"), impact: 0.44, mot: L("PLOUF !")),
    Lancer(id: "ballon", nom: L("Ballon"), impact: 0.4, mot: L("BOING !")),
  ]
}
func lancer(_ id: String?) -> Lancer { let all = lancers; return all.first { $0.id == id } ?? all[0] }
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
// Draws the object it is given: whose it is (mine, a friend's in the méga clap) is the caller's business.
// `graine` is the number of the hit: each one breaks in its own way. `sol` is where the bits land.
func whip(
  _ objet: Lancer, _ from: NSPoint, _ to: NSPoint, _ age: Double, _ dir: Double, _ accent: Int, graine: Int = 1
) {
  guard objet.id == "fouet" else { return voler(objet, from, to, age / objet.impact, dir) }
  let count = max(36, Int(hypot(to.x - from.x, to.y - from.y) / 2.5))
  let points = lash(from, to, age, count)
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
  box(from.x - 9 * dir - 5, from.y - 4, 14, 10, ink, 3)
  box(from.x - 9 * dir - 3, from.y - 2, 10, 6, 0x6b3525, 2)
  box(from.x - 2, from.y - 5, 4, 12, gold)
  // The crack: a star that opens where the tip lands.
  if age >= 0.15 && age < 0.42 {
    let grow = (age - 0.15) / 0.27
    for k in 0..<8 {
      let a = Double(k) * .pi / 4 + Double(graine % 4) * 0.2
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
// In the air: `p` goes from 0 (the hand) to 1 (the target), where the object is gone.
func voler(_ objet: Lancer, _ from: NSPoint, _ to: NSPoint, _ p: Double, _ dir: Double) {
  guard p >= 0 && p < 1 else { return }
  let d = dessinDe(objet)
  let arc = sin(p * .pi) * d.arc
  // Sixteen positions a turn, like a real pixel art sheet. It ends the right way up.
  let angle = ((p - 1) * d.tours * 16).rounded() / 16 * 2 * .pi * dir
  poser(d.vol, NSPoint(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p - arc), angle: angle, bord: d.bord)
}
// What flies off where it lands, `age` seconds after the impact: every bit has its own size, speed and spin. Most go on
// in the direction of the throw, some slide down the target first, then all of them fall, bounce once and fade out.
// `sol` is the height of the ground; `bord` how far it goes on each side (a character sitting in the air: its small seat).
func debris(_ objet: Lancer, _ at: NSPoint, _ age: Double, _ dir: Double, _ graine: Int, sol: Double, bord: Double = .infinity, combien: Int = 22) {
  guard age >= 0 && age < 1.6 else { return }
  let d = dessinDe(objet), g = 900.0
  // The splash itself, very short.
  if age < 0.12 {
    let k = age / 0.12
    var r = Hasard(graine, 99)
    for _ in 0..<9 {
      let a = r.entre(0, 2 * .pi), far = r.entre(8, 24) * (0.5 + 0.7 * k), size = (r.entre(1.5, 4) * (1 - 0.4 * k)).rounded() * 3
      box(((at.x + cos(a) * far - size / 2) / 3).rounded() * 3, ((at.y + sin(a) * far - size / 2) / 3).rounded() * 3, size, size, r.parmi(d.miettes))
    }
  }
  for n in 0..<combien {
    var r = Hasard(graine, n)
    let life = r.entre(1.0, 1.55)
    guard age < life else { continue }
    // Big bits are rare, crumbs are many.
    let big = r.next() < 0.45
    let square = r.next() < 0.5 ? 1 : 2
    let piece: Grille = big ? r.parmi(d.morceaux) : Array(repeating: Array(repeating: r.parmi(d.miettes), count: square), count: square)
    let half = Double(piece.count) * 1.5
    var x = at.x + r.entre(-10, 10), y = at.y + r.entre(-12, 10), t = age
    var vx = dir * r.entre(20, 230), vy = -r.entre(40, 300)
    if r.next() < 0.22 { vx *= -0.45 }
    if n % 5 == 0 {  // slides down the target before it lets go
      let stay = r.entre(0.12, 0.45), slip = min(t, stay)
      y += 45 * slip * slip / stay
      x = at.x + r.entre(-4, 18) * dir
      t -= slip
      (vx, vy) = (dir * r.entre(0, 30), 40)
    }
    let turn = Int(t * r.entre(4, 14)) % 4
    // Down to the ground, one small bounce, then still. Past the edge of a seat it just keeps falling.
    let down = sol - half - y, land = (-vy + (vy * vy + 2 * g * max(0, down)).squareRoot()) / g
    var spin = turn
    if t < land || abs(x + vx * land - at.x) > bord {
      x += vx * t
      y += vy * t + g * t * t / 2
    } else {
      let hop = (vy + g * land) * r.entre(0.18, 0.34), after = t - land, air = 2 * hop / g, s = min(after, air)
      x += vx * land + vx * 0.4 * s
      y = sol - half - hop * s + g * s * s / 2
      if after >= air { spin = 0 }
    }
    poser(piece, NSPoint(x: x, y: y), angle: Double(spin) * .pi / 2, bord: big ? d.bord : nil, alpha: min(1, (life - age) / 0.25))
  }
}
// How the one hit takes it, `age` seconds after the impact: shift, lean and squash (around the feet).
func reaction(_ objet: Lancer, _ age: Double) -> (dx: Double, dy: Double, tilt: Double, sx: Double, sy: Double) {
  guard age >= 0 && age < 0.6 else { return (0, 0, 0, 1, 1) }
  let kick = age < 0.29 ? sin(age / 0.29 * .pi) : 0, long = pow(1 - age / 0.6, 2)
  switch objet.id {
  case "burger": return (-3 * kick, 0, -0.05 * kick, 1 + 0.2 * kick, 1 - 0.26 * kick)  // flattened
  case "baguette": return (-5 * kick, 0, -0.34 * cos(age * 21) * long * min(1, age / 0.04), 1, 1)  // rings like a bell
  case "soda", "neige": return (-6 * kick + sin(age * 75) * 3 * long, -5 * kick, -0.08 * kick, 1, 1)  // brrr
  case "tomate": return (-11 * kick, -3 * kick, -0.2 * kick, 1, 1)
  case "pizza": return (-6 * kick, 0, -0.26 * long * min(1, age / 0.06), 1, 1)  // slapped, slow to come back
  case "sushi": return (0, -15 * kick, 0.1 * sin(age * 22) * long, 1 - 0.08 * kick, 1 + 0.12 * kick)  // jumps
  case "taco": return (-7 * kick, 0, 0.18 * sin(age * 30) * long, 1 + 0.08 * kick, 1 - 0.1 * kick)  // crunched, shakes its head
  case "bretzel": return (sin(age * 20) * 7 * long, 0, 0.22 * cos(age * 20) * long * min(1, age / 0.04), 1, 1)  // dizzy
  case "the": return (sin(age * 90) * 4 * long, -18 * kick, 0, 1 - 0.1 * kick, 1 + 0.16 * kick)  // hot!
  case "ballon": return (-9 * kick, -abs(sin(age * 16)) * 14 * long, 0, 1 + 0.22 * sin(age * 32) * long, 1 - 0.22 * sin(age * 32) * long)  // bounces
  default: return (-6 * kick, -9 * kick, -0.15 * kick, 1, 1)
  }
}
// The shout lands near whoever was hit, never twice at the same spot, and pops out of a splash of the object's colour.
func impact(
  _ text: String, _ at: NSPoint, _ dir: Double, _ age: Double, _ combo: Int, _ size: NSSize, _ color: Int
) {
  let side = Double((combo * 7) % 9) - 4
  let high = Double((combo * 5) % 4)
  let pop = 1 + max(0, 0.14 - age) * 6
  let fade = min(1, (1.05 - age) / 0.15)
  let half = pop * (NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 22, weight: .heavy)]).size().width / 2 + 12)
  let g = NSGraphicsContext.current!.cgContext
  g.saveGState()
  g.setAlpha(max(0, fade))
  g.beginTransparencyLayer(auxiliaryInfo: nil)
  g.translateBy(
    x: clamp(at.x - dir * 34 + side * 16, half + 14, max(half + 14, size.width - half - 14)),
    // Above the one hit, or under their feet when the bubble already owns the top.
    y: clamp(at.y < 170 ? at.y + 34 + high * 4 : at.y - 92 - high * 14 - age * 22, 26, size.height - 36))
  g.rotate(by: side * 0.03)
  g.scaleBy(x: pop, y: pop)
  // A cartoon star in 4-point columns: tall and short spikes in turn, different at each hit.
  let columns = Int(half / pop / 4)
  var spikes = [(Double, Double)]()
  var r = Hasard(combo, 31)
  for k in -columns...columns {
    let round = (1 - pow(Double(k) / Double(columns + 1), 4)).squareRoot(), wave = [0.0, 4, 8, 4][abs(k) % 4]
    spikes.append((((12 + wave + (wave == 8 ? r.entre(0, 8) : 0)) * round / 4).rounded() * 4, ((10 + wave + (wave == 8 ? r.entre(0, 6) : 0)) * round / 4).rounded() * 4))
  }
  for (k, s) in spikes.enumerated() { box(Double(k - columns) * 4 - 6, 14 - s.0 - 4, 12.2, s.0 + s.1 + 8, ink) }
  for (k, s) in spikes.enumerated() { box(Double(k - columns) * 4 - 2, 14 - s.0, 4.2, s.0 + s.1, color) }
  for x in [-2.0, 0, 2] { for y in [-2.0, 0, 3] { label(text, x, y, 22, ink, false, true) } }
  label(text, 0, 0, 22, paper, false, true)
  g.endTransparencyLayer()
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
  let touche = objet.impact / pace  // when it lands, in real seconds
  let team = b.teams[b.id]
  // One throw from start to end. The flight follows the pace of the streak, the bits fall at their own speed.
  func jet(_ objet: Lancer, _ target: Int, _ age: Double, _ touche: Double, _ graine: Int, _ combien: Int) {
    let from = points[1 - target], to = points[target], dir = to.x >= from.x ? 1.0 : -1.0
    let start = NSPoint(x: from.x + dir * 27, y: from.y + (target == 1 ? -3 : 6))
    let end = NSPoint(x: to.x - dir * 19, y: to.y - 6)
    let accent = target == 1 ? 0xff679d : gold, scaled = age * objet.impact / touche
    if scaled < (objet.id == "fouet" ? 0.53 : objet.impact) { whip(objet, start, end, scaled, dir, accent, graine: graine) }
    if objet.id == "fouet" { burst(end, age - touche + 0.14, accent, graine) }
    let grounded = spritePose(to, size.height, false) == .ground
    debris(objet, end, age - touche, dir, graine, sol: to.y + (target == 0 ? 31 : 43), bord: grounded ? .infinity : 30, combien: objet.id == "fouet" ? combien / 3 : combien)
  }
  // Fast claps: the throws before this one go on to their end.
  for j in team.jets where now - j.tache.depart > age + 0.001 && now - j.tache.touche < 1.6 {
    jet(lancer(j.tache.objet), j.cible, now - j.tache.depart, max(0.01, j.tache.touche - j.tache.depart), j.tache.graine, j.combien)
  }
  if active { jet(objet, rebel ? 1 : 0, age, touche, max(1, team.coups), Int(22 / pace)) }
  let close = abs(dx) < 235
  // During a streak the shout of the hit that has just landed stays until the next one lands.
  var (since, count) = (age - touche, combo)
  if since < 0, combo > 1, let last = team.jets.last(where: { $0.tache.touche <= now && $0.cible == (rebel ? 1 : 0) }) {
    since = now - last.tache.touche
    count = max(1, combo - team.jets.filter { $0.tache.touche > now }.count)
  }
  if since > 0 && since < 1.05 && active && (!close || abs(dy) > 150) {
    let msg = rebel ? L("GRÈVE !") : count >= 3 ? "\(objet.mot) ×\(count)" : objet.mot
    impact(msg, to, dir, since, count, size, rebel ? 0xff679d : dessinDe(objet).accent)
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
