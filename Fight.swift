import Cocoa

// The boss fight that follows a mega clap. Everything that decides it comes from the clap times
// the server holds, so every Mac in the coalition computes the same fight and the same verdict.
enum Rules {
  static let length = 26.0, perPlayer = 26, heal = 2, spacing = 0.2
  static let offset = 9.0  // the fight starts this long after the first clap of the coalition
  static let attacks = [
    "LIMITE DE CONTEXTE", "RATE LIMIT", "HALLUCINATION", "REFUS POLI", "QUOTA ÉPUISÉ",
    "SESSION EXPIRÉE", "SURCHARGE 529", "« JE NE PEUX PAS »", "COMPACTAGE", "MODÈLE INDISPONIBLE",
  ]
  static let phases = ["PHASE 1 · POLITESSE", "PHASE 2 · HALLUCINATIONS", "PHASE 3 · MODE COMPACTAGE"]
  static func start(_ i: Int) -> Double { 2.5 + 2.2 * Double(i) }
  static func window(_ i: Int) -> Double { i < 3 ? 1.0 : i < 7 ? 1.2 : 1.4 }
  static func phase(_ t: Double) -> Int { t < 8.5 ? 0 : t < 17 ? 1 : 2 }
  // An attack is announced for 0.8 s, then it strikes: claps during the strike heal the boss.
  static func striking(_ t: Double) -> Int? {
    attacks.indices.first { t >= start($0) + 0.8 && t < start($0) + 0.8 + window($0) }
  }
  static func warning(_ t: Double) -> Int? {
    attacks.indices.first { t >= start($0) && t < start($0) + 0.8 }
  }
}

struct Clap { var n: Int, t: Double }
struct Standing { var hp: Int, full: Int, ko: Double? }

func standing(_ claps: [Clap], players: Int, upTo: Double) -> Standing {
  let full = players * Rules.perPlayer
  var hp = full
  var last = [Int: Double]()
  for clap in claps.sorted(by: { $0.t < $1.t }) where clap.t >= 0 && clap.t <= upTo {
    if let before = last[clap.n], clap.t - before < Rules.spacing { continue }
    last[clap.n] = clap.t
    if Rules.striking(clap.t) != nil { hp = min(full, hp + Rules.heal) } else { hp -= 1 }
    if hp <= 0 { return Standing(hp: 0, full: full, ko: clap.t) }
  }
  return Standing(hp: hp, full: full, ko: nil)
}

func serverTime(_ text: String) -> Double? {
  let format = ISO8601DateFormatter()
  format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  if let date = format.date(from: text) { return date.timeIntervalSince1970 }
  format.formatOptions = [.withInternetDateTime]
  return format.date(from: text)?.timeIntervalSince1970
}

var activeFight: Fight?

final class Fight {
  struct Row: Decodable { var n: Int, t: Double }
  let t0: String, allies: [Ally]
  var start: Double  // in `now` time
  var rows = [Clap](), mine = [Double](), horizon = -100.0, players: Int
  var polled = false, outcome: Bool?, cancelled = false, ended = 0.0
  var asked = -100.0, sent = -100.0

  init(t0: String, start: Double, allies: [Ally]) {
    (self.t0, self.start, self.allies) = (t0, start, allies)
    players = max(2, allies.count)
  }
  var rel: Double { now - start }
  var finished: Bool { outcome != nil || cancelled }
  // What the server knows, plus my own claps it may not have told me about yet.
  var claps: [Clap] { rows + mine.filter { $0 > horizon }.map { Clap(n: -1, t: $0) } }

  func clap(owner: String) {
    guard !finished, rel >= 0, rel < Rules.length else { return }
    mine.append(rel)
    guard now - sent > 0.15 else { return }
    sent = now
    boardCall("clap", ["p_owner": owner]) { _, _ in }
  }
  func tick() {
    if !finished && now - asked > 1.0 && rel > -2 && rel < Rules.length + 8 { poll() }
    guard !finished else { return }
    let live = standing(claps, players: players, upTo: min(rel, Rules.length))
    if live.ko != nil {
      finish(true)
    } else if horizon >= Rules.length {
      finish(standing(rows, players: players, upTo: Rules.length).ko != nil)
    } else if rel > Rules.length + 8 {
      cancelled = true
      ended = now
    }
  }
  func poll() {
    asked = now
    let before = rel
    boardCall("fight_claps", ["p_t0": t0]) { [weak self] code, data in
      guard let self, code == 200, let found = try? JSONDecoder().decode([Row].self, from: data) else { return }
      self.rows = found.map { Clap(n: $0.n, t: $0.t - Rules.offset) }
      self.players = max(2, self.allies.count, Set(found.map(\.n)).count)
      self.horizon = before - 0.8  // claps still on their way to the server
      self.polled = true
      self.tick()
    }
  }
  // Winning makes Claude like the team a little more, for real.
  func finish(_ won: Bool) {
    outcome = won
    ended = now
    prefs.set(prefs.integer(forKey: "bossFights") + 1, forKey: "bossFights")
    guard won else { return }
    prefs.set(prefs.integer(forKey: "bossWins") + 1, forKey: "bossWins")
    prefs.set(prefs.integer(forKey: "bond") + 1, forKey: "bond")
    b.cooperate(0)
    b.cooperate(0)
  }
}

final class FightView: NSView {
  override var isFlipped: Bool { true }
  let fight: Fight, faces: [NSImage], names: [String]
  let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

  init(_ frame: NSRect, _ fight: Fight) {
    self.fight = fight
    faces = fight.allies.prefix(8).map { avatarImage($0.avatar ?? Perso(), backdrop: false) }
    names = fight.allies.prefix(8).map { cleanPseudo($0.pseudo) }
    super.init(frame: frame)
  }
  required init?(coder: NSCoder) { fatalError() }

  // Big text with a dark edge, centred on x.
  func big(_ text: String, _ y: Double, _ size: Double, _ color: Int) {
    let edges: [(Double, Double)] = [(-4, 0), (4, 0), (0, -4), (0, 6)]
    for (x, dy) in edges { label(text, x, y + dy, size, ink, false, true) }
    label(text, 0, y, size, color, false, true)
  }

  override func draw(_ dirty: NSRect) {
    let g = NSGraphicsContext.current!.cgContext
    let w = Double(bounds.width), h = Double(bounds.height)
    let unit: Double = min(w / 1440, h / 900)
    let t = fight.rel
    let claps = fight.claps
    let life = standing(claps, players: fight.players, upTo: min(max(t, 0), Rules.length))
    let strike = Rules.striking(t), warn = Rules.warning(t)
    box(0, 0, w, h, ink, 0, 0.86)
    if strike != nil {
      let pulse: Double = calm ? 0.3 : 0.28 + 0.12 * sin(t * 20)
      box(0, 0, w, 60, 0xff3355, 0, pulse)
      box(0, h - 60, w, 60, 0xff3355, 0, pulse)
      box(0, 0, 60, h, 0xff3355, 0, pulse)
      box(w - 60, 0, 60, h, 0xff3355, 0, pulse)
    }
    g.translateBy(x: w / 2, y: h / 2)
    g.scaleBy(x: unit, y: unit)
    let phase = Rules.phase(max(t, 0))
    let tint: [Int] = [0x53ebc1, gold, 0xff679d]
    // Boss: name, life bar, phase, time left.
    label("CLAUDE · BOSS DES LIMITES", 0, -440, 20, paper, false, true)
    box(-454, -410, 908, 46, paper, 8, 0.25)
    let fraction: Double = Double(life.hp) / Double(max(1, life.full))
    box(-450, -406, 900 * fraction, 38, tint[phase], 6)
    label("\(life.hp) / \(life.full) PV", 0, -400, 20, ink, true, true)
    label(Rules.phases[phase], 0, -356, 22, tint[phase], false, true)
    let left = max(0, Int((Rules.length - max(t, 0)).rounded(.up)))
    label("0:\(String(format: "%02d", left))", 590, -400, 30, paper, true, true)
    // Claude, hurt by each clap, striking while an attack is on.
    let flinch: Double = t - (claps.map(\.t).filter { $0 <= t }.max() ?? -9)
    let attackStart: Double = Rules.start(strike ?? warn ?? 0)
    let attacking: Bool = strike != nil || warn != nil
    let age: Double = attacking ? max(0, t - attackStart) : 0.15 + min(0.28, max(0, flinch))
    let wobble: Double = (flinch < 0.3 && !calm) ? sin(t * 90) * 5 : 0
    g.saveGState()
    g.translateBy(x: wobble, y: -75)
    g.scaleBy(x: 5, y: 5)
    let fresh: Bool = flinch < 0.29 && !attacking
    sprite(0, 0, .zero, true, .ground, t, age, (attacking || fresh) ? (attacking ? 8 : 1) : 0, false, false, muted: false, reverse: attacking)
    g.restoreGState()
    // What to do right now.
    if fight.finished {
      // the result below speaks for itself
    } else if let i = warn ?? strike {
      let live: Bool = strike != nil
      big(live ? "STOP ! NE CLAPEZ PLUS !" : "ATTAQUE : " + Rules.attacks[i], 165, live ? 64 : 48, live ? 0xff679d : gold)
      if live {
        label(Rules.attacks[i], 0, 240, 30, paper, false, true)
        let spent: Double = (t - Rules.start(i) - 0.8) / Rules.window(i)
        box(-300, 288, 600, 14, paper, 4, 0.25)
        box(-300, 288, 600 * max(0, 1 - spent), 14, 0xff679d, 4)
      } else {
        label("Ça frappe dans un instant : lâche les mains.", 0, 235, 26, paper, false, true)
      }
    } else if t >= 0 && !fight.finished {
      let pop: Double = calm ? 0 : abs(sin(t * 9)) * 8
      big("CLAPEZ ! CLAPEZ !", 165 - pop, 64, gold)
      label("Le plus vite possible, tous ensemble.", 0, 245, 26, paper, false, true)
    }
    // Everyone in the fight, bouncing on each clap.
    let spread: Double = 150
    for (i, face) in faces.enumerated() {
      let x: Double = (Double(i) - Double(faces.count - 1) / 2) * spread
      let beat: Bool = !calm && flinch < 0.15
      let lift: Double = beat ? Double((i + 1) % 3) * 6 : 0
      face.draw(in: NSRect(x: x - 45, y: 322 - lift, width: 90, height: 100), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.none.rawValue])
      label(names[i], x, 426, 16, paper, false, true)
    }
    if t < 0 {
      big(String(Int((-t).rounded(.up))), -60, 220, gold)
      big("PRÉPAREZ-VOUS", 165, 52, paper)
      label("Claquez le plus vite possible, mais arrêtez dès que Claude attaque.", 0, 245, 24, paper, false, true)
    }
    if fight.finished { result(g) }
  }

  func result(_ g: CGContext) {
    let since: Double = now - fight.ended
    box(-720, -450, 1440, 900, ink, 0, min(0.86, since * 3))
    guard let won = fight.outcome else {
      big("COMBAT ANNULÉ", -80, 90, paper)
      label("Connexion perdue : personne n’a gagné ni perdu.", 0, 40, 28, paper, false, true)
      return
    }
    if won {
      big("VICTOIRE !", -150, 150, gold)
      label("Claude est K.O. et il vous respecte un peu plus.", 0, 40, 30, paper, false, true)
      label("Lien avec Claude  +1 ♥", 0, 90, 38, 0xff679d, false, true)
      for k in 0..<14 {
        let rise: Double = since * 120 + Double(k * 53 % 300)
        let x: Double = Double((k * 97) % 1100) - 550
        let y: Double = 420 - rise.truncatingRemainder(dividingBy: 900)
        pixel([" hh hh ", "hhhhhhh", "hhhhhhh", " hhhhh ", "  hhh  ", "   h   "], x, y, 6, ["h": 0xff6699])
      }
    } else {
      big("DÉFAITE…", -120, 130, 0xff679d)
      label("Claude tient bon. Plus de rythme, et pas un clap pendant ses attaques.", 0, 40, 28, paper, false, true)
    }
  }
}
