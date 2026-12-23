import Carbon
import Cocoa

// The boss fight that follows a mega clap. Everything that decides it comes from the clap times
// the server holds, so every Mac in the coalition computes the same fight and the same verdict.
enum Rules {
  static let length = 26.0, perPlayer = 45, heal = 2, spacing = 0.08, chain = 0.45
  // Everyone has 100 life, and Claude only hits those who stop hitting him: a player who has not
  // clapped for a second and a half loses 18 a second. The time of a shield does not count, and a
  // clap during a shield costs nothing but heals Claude.
  static let drain = 18.0, grace = 1.0
  // Speed decides: a hit that follows the last one within `chain` seconds builds a combo, and each
  // three hits in a row add one point of damage, up to 5. About 3 hits a second wins, 2 never does.
  static func damage(_ streak: Int) -> Int { 1 + min(4, streak / 3) }
  static let offset = 9.0  // the fight starts this long after the first clap of the coalition
  static let attacks = 0..<10
  static func attackName(_ i: Int) -> String {
    [
      L("LIMITE DE CONTEXTE"), L("RATE LIMIT"), L("HALLUCINATION"), L("REFUS POLI"), L("QUOTA ÉPUISÉ"),
      L("SESSION EXPIRÉE"), L("SURCHARGE 529"), L("« JE NE PEUX PAS »"), L("COMPACTAGE"), L("MODÈLE INDISPONIBLE"),
    ][i]
  }
  static func phaseName(_ i: Int) -> String {
    [L("PHASE 1 · POLITESSE"), L("PHASE 2 · HALLUCINATIONS"), L("PHASE 3 · MODE COMPACTAGE")][i]
  }
  static func start(_ i: Int) -> Double { 2.5 + 2.2 * Double(i) }
  static func window(_ i: Int) -> Double { i < 3 ? 1.0 : i < 7 ? 1.2 : 1.4 }
  static func phase(_ t: Double) -> Int { t < 8.5 ? 0 : t < 17 ? 1 : 2 }
  // An attack is announced for 0.8 s, then it strikes: claps during the strike heal the boss.
  static func striking(_ t: Double) -> Int? {
    attacks.first { t >= start($0) + 0.8 && t < start($0) + 0.8 + window($0) }
  }
  static func warning(_ t: Double) -> Int? {
    attacks.first { t >= start($0) && t < start($0) + 0.8 }
  }
}

struct Clap { var n: Int, t: Double }
struct Standing {
  var hp: Int, full: Int, ko: Double?, wipe: Double?
  var lives: [Int: Double]
  var combos: [Int: Int]  // the damage of the next hit, for those who are on a roll
  var idle: Set<Int>
}

// The whole fight replayed from the clap times, in steps of 50 ms: identical on every Mac.
func standing(_ claps: [Clap], ids: [Int], count: Int, upTo: Double) -> Standing {
  let full = max(count, ids.count) * Rules.perPlayer
  var hp = full
  var life = [Int: Double](uniqueKeysWithValues: ids.map { ($0, 100.0) })
  var quiet = [Int: Double](), counted = [Int: Double](), streak = [Int: Int]()
  var idle = Set<Int>()
  let sorted = claps.sorted { $0.t < $1.t }
  var next = 0, step = 0
  func result(_ ko: Double?, _ wipe: Double?) -> Standing {
    let rolling = streak.filter { upTo - (counted[$0.key] ?? -9) <= Rules.chain && $0.value >= 3 }.mapValues { Rules.damage($0) }
    return Standing(hp: max(0, hp), full: full, ko: ko, wipe: wipe, lives: life, combos: rolling, idle: idle)
  }
  while Double(step) * 0.05 <= upTo + 1e-9 {
    let t = Double(step) * 0.05
    step += 1
    while next < sorted.count && sorted[next].t <= t {
      let clap = sorted[next]
      next += 1
      guard clap.t >= 0, let mine = life[clap.n], mine > 0 else { continue }
      _ = mine
      if let before = counted[clap.n], clap.t - before < Rules.spacing { continue }
      let gap: Double = clap.t - (counted[clap.n] ?? -9)
      counted[clap.n] = clap.t
      quiet[clap.n] = 0
      if Rules.striking(clap.t) != nil {
        hp = min(full, hp + Rules.heal)
        streak[clap.n] = 0
      } else {
        streak[clap.n] = gap <= Rules.chain ? (streak[clap.n] ?? 0) + 1 : 0
        hp -= Rules.damage(streak[clap.n] ?? 0)
      }
      if hp <= 0 { return result(clap.t, nil) }
    }
    idle = []
    // Silence is only held against you outside the strikes, when staying quiet is the right move.
    if Rules.striking(t) == nil {
      for (n, value) in life where value > 0 {
        let silent = (quiet[n] ?? 0) + 0.05
        quiet[n] = silent
        if silent > Rules.grace {
          life[n] = value - Rules.drain * 0.05
          idle.insert(n)
        }
      }
    }
    if !life.isEmpty && life.values.allSatisfy({ $0 <= 0 }) { return result(nil, t) }
  }
  return result(nil, nil)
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
  struct Row: Decodable { var n: Int, t: Double, mine: Bool? }
  static let vol = 0.2  // throws are short here, so that everyone's claps follow each other as fast as lashes
  let t0: String, allies: [Ally], owner: String
  var start: Double  // in `now` time
  var rows = [Clap](), mine = [Double](), horizon = -100.0, players: Int
  var polled = false, outcome: Bool?, cancelled = false, left = false, ended = 0.0
  var myN: Int?, distinct = 0
  var asked = -100.0, sent = -100.0

  init(t0: String, start: Double, allies: [Ally], owner: String) {
    (self.t0, self.start, self.allies, self.owner) = (t0, start, allies, owner)
    players = max(2, allies.count)
  }
  var rel: Double { now - start }
  var finished: Bool { outcome != nil || cancelled || left }
  // What the server knows, plus my own claps it may not have told me about yet.
  var claps: [Clap] { rows + mine.filter { $0 > horizon }.map { Clap(n: myN ?? -1, t: $0) } }
  // Everyone in the fight, including those who never clapped since the start.
  var ids: [Int] {
    var out = Set(rows.map(\.n))
    out.insert(myN ?? -1)
    var list = out.sorted()
    var filler = 1000
    while list.count < players { list.append(filler); filler += 1 }
    return list
  }
  func state(_ upTo: Double, serverOnly: Bool = false) -> Standing {
    standing(serverOnly ? rows : claps, ids: ids, count: players, upTo: upTo)
  }
  // Leaving only means no more claps from here: the others see me fall silent.
  var escape: EventHotKeyRef?
  func arm() {
    guard !testing, escape == nil else { return }
    RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: 0x5442_4f53, id: 6), GetApplicationEventTarget(), 0, &escape)
  }
  func disarm() {
    if let ref = escape { UnregisterEventHotKey(ref) }
    escape = nil
  }
  func leave() {
    guard !finished else { return }
    left = true
    ended = now
    disarm()
  }
  // Me, as the replay sees me: my number once the server has told it, else the stand-in -1.
  var me: Int { myN ?? -1 }

  func clap(owner: String) {
    guard !finished, rel >= 0, rel < Rules.length, now - sent > 0.1 else { return }
    sent = now
    mine.append(rel)  // my own claps show at once; the server's list replaces them on the next reading
    boardCall("clap", ["p_owner": owner]) { _, _ in }
  }
  func tick() {
    if !finished && now - asked > 0.6 && rel > -2 && rel < Rules.length + 8 { poll() }
    guard !finished else { return }
    let live = state(min(rel, Rules.length))
    if live.ko != nil {
      finish(true)
    } else if live.wipe != nil && polled {  // without a reading, silence only means no connection
      finish(false)
    } else if horizon >= Rules.length {
      finish(state(Rules.length, serverOnly: true).ko != nil)
    } else if rel > Rules.length + 8 {
      cancelled = true
      ended = now
      disarm()
    }
  }
  func poll() {
    asked = now
    let before = rel
    boardCall("fight_claps", ["p_t0": t0, "p_owner": owner]) { [weak self] code, data in
      guard let self, code == 200, let found = try? JSONDecoder().decode([Row].self, from: data) else { return }
      self.rows = found.map { Clap(n: $0.n, t: $0.t - Rules.offset) }
      self.distinct = Set(found.map(\.n)).count
      self.players = max(2, self.allies.count, self.distinct)
      self.myN = found.first { $0.mine == true }?.n ?? self.myN
      self.horizon = before - 0.8  // claps still on their way to the server
      self.polled = true
      self.tick()
    }
  }
  // Winning makes Claude like the team a little more, for real.
  func finish(_ won: Bool) {
    outcome = won
    ended = now
    disarm()
    prefs.set(prefs.integer(forKey: "bossFights") + 1, forKey: "bossFights")
    guard won else { return }
    prefs.set(prefs.integer(forKey: "bossWins") + 1, forKey: "bossWins")
    prefs.set(prefs.integer(forKey: "bond") + 1, forKey: "bond")
    b.cooperate(0)
    b.cooperate(0)
  }
}

// What a player's latest clap makes them do: which move, and how far into it (0.7 s long).
func lastMove(_ n: Int, _ t: Double, _ claps: [Clap], _ me: Int) -> (kind: Int, age: Double)? {
  let delay: Double = n == me ? 0 : 0.8  // the others' claps come through the server
  let times: [Double] = claps.filter { $0.n == n }.map { $0.t + delay }.sorted()
  guard let last = times.lastIndex(where: { $0 <= t }), t - times[last] < 0.7 else { return nil }
  return (last % 5, t - times[last])
}

// A throw seen by everyone: whose, which one, when it left. The others' claps come through the server.
struct Envoi { let n: Int, objet: Lancer, graine: Int, rang: Int, depart: Double, touche: Double }
func envois(_ claps: [Clap], _ me: Int, _ objets: [Int: Lancer]) -> [Envoi] {
  var count = [Int: Int]()
  let whip = lancer("fouet")
  return claps.sorted { $0.t < $1.t }.filter { $0.t >= 0 }.map { clap in
    let rang = count[clap.n, default: 0], objet = objets[clap.n] ?? whip, start = clap.t + (clap.n == me ? 0 : 0.8)
    count[clap.n] = rang + 1
    return Envoi(n: clap.n, objet: objet, graine: abs(clap.n) * 997 + rang, rang: rang, depart: start, touche: start + (objet.id == whip.id ? whip.impact : Fight.vol))
  }
}
// What the boss carries: a bit of everyone. The more players, the fewer hits count, so that he is still seen at eight.
func amas(_ envois: [Envoi], _ t: Double, _ players: Int) -> [Tache] {
  envois.filter { $0.touche <= t && $0.rang % max(1, players) == 0 }.prefix(24).map { Tache(objet: $0.objet.id, graine: $0.graine) }
}
// Bigger than on the desktop: the show is seen from afar.
func enGrand(_ k: Double, _ body: ((NSPoint) -> NSPoint) -> Void) {
  let g = NSGraphicsContext.current!.cgContext
  g.saveGState()
  g.scaleBy(x: k, y: k)
  body { NSPoint(x: $0.x / k, y: $0.y / k) }
  g.restoreGState()
}

final class FightView: NSView {
  override var isFlipped: Bool { true }
  let fight: Fight, faces: [NSImage], names: [String]
  let calm = effetsReduits

  init(_ frame: NSRect, _ fight: Fight) {
    self.fight = fight
    faces = fight.allies.prefix(8).map { avatarImage($0.avatar ?? Perso(), backdrop: false) }
    names = fight.allies.prefix(8).map { cleanPseudo($0.pseudo) }
    super.init(frame: frame)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) { b.hit() }  // a click whips Claude too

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
    let life = fight.state(min(max(t, 0), Rules.length))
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
    label(L("CLAUDE · BOSS DES LIMITES"), 0, -440, 20, paper, false, true)
    box(-454, -410, 908, 46, paper, 8, 0.25)
    let fraction: Double = Double(life.hp) / Double(max(1, life.full))
    box(-450, -406, 900 * fraction, 38, tint[phase], 6)
    // Light on dark: readable on the full bar and on the empty one.
    for (x, dy) in [(-2.0, 0.0), (2, 0), (0, -2), (0, 2)] { label(L("{0} / {1} PV", life.hp, life.full), x, -400 + dy, 20, ink, true, true) }
    label(L("{0} / {1} PV", life.hp, life.full), 0, -400, 20, paper, true, true)
    label(Rules.phaseName(phase), 0, -356, 22, tint[phase], false, true)
    let left = max(0, Int((Rules.length - max(t, 0)).rounded(.up)))
    label("0:\(String(format: "%02d", left))", 590, -400, 30, paper, true, true)
    // Who is standing: each face is matched to its life in the replay.
    let mineName: String = b.scorePage.pseudo ?? ""
    var spare: [Int] = life.lives.keys.filter { $0 >= 1000 }.sorted()
    // The server lists the team in player order (1, 2, 3…); names would mix up two "Alex".
    let slots: [Int?] = fight.allies.prefix(8).enumerated().map { i, ally in
      if life.lives[i + 1] != nil { return i + 1 }
      if fight.myN == nil && ally.pseudo == mineName { return fight.me }
      return spare.isEmpty ? nil : spare.removeFirst()
    }
    // Everyone throws their own object: mine is the current choice, the others' came with their character.
    var objets = [Int: Lancer]()
    for (ally, slot) in zip(fight.allies, slots) { if let slot { objets[slot] = slot == fight.me ? monLancer : lancer(ally.avatar?.lancer) } }
    let throwing = envois(claps, fight.me, objets), landed = throwing.filter { $0.touche <= t }.max { $0.touche < $1.touche }
    // Claude, hurt by each clap, squashed flat when the team wins.
    let flinch: Double = t - (landed?.touche ?? -9), felt = landed?.objet ?? lancer("fouet")
    let attackStart: Double = Rules.start(strike ?? warn ?? 0)
    let attacking: Bool = strike != nil || warn != nil
    let age: Double = attacking ? max(0, t - attackStart) : felt.impact + min(0.6, max(0, flinch))
    let wobble: Double = (flinch < 0.3 && !calm) ? sin(t * 90) * 5 : 0
    let victory: Bool = fight.outcome == true
    let since: Double = victory ? now - fight.ended : 0
    let squash: Double = min(1, max(0, (since - 1.2) / 0.25))
    g.saveGState()
    g.translateBy(x: wobble, y: 75)
    g.scaleBy(x: 1 + 0.3 * squash, y: 1 - 0.7 * squash)
    g.translateBy(x: 0, y: -150)
    g.scaleBy(x: 5, y: 5)
    let fresh: Bool = flinch < 0.6 && !attacking
    sprite(0, 0, .zero, true, .ground, t, age, (attacking || fresh) ? (attacking ? 8 : 1) : 0, false, false, muted: false, reverse: attacking, objet: felt, tas: amas(throwing, t, fight.players))
    g.restoreGState()
    let myLife: Double = life.lives[fight.me] ?? 100
    let imIdle: Bool = life.idle.contains(fight.me)
    // What to do right now.
    if fight.finished {
      // the result below speaks for itself
    } else if myLife <= 0 {
      big(L("TU ES K.O."), 165, 64, 0xff679d)
      label(L("Ton équipe continue sans toi. Échap pour sortir."), 0, 245, 26, paper, false, true)
    } else if let i = warn ?? strike {
      let live: Bool = strike != nil
      big(live ? L("BOUCLIER ! STOP !") : L("ATTAQUE : {0}", Rules.attackName(i)), 165, live ? 64 : 48, live ? 0xff679d : gold)
      if live {
        label(L("{0} · chaque coup le soigne", Rules.attackName(i)), 0, 235, 28, paper, false, true)
        let spent: Double = (t - Rules.start(i) - 0.8) / Rules.window(i)
        box(-300, 272, 600, 14, paper, 4, 0.25)
        box(-300, 272, 600 * max(0, 1 - spent), 14, 0xff679d, 4)
      } else {
        label(L("Il va se protéger : lâche tout une seconde."), 0, 235, 26, paper, false, true)
      }
    } else if imIdle && t >= 0 {
      let pop: Double = calm ? 0 : abs(sin(t * 12)) * 8
      big(L("ATTAQUE ! CLAUDE TE FRAPPE !"), 165 - pop, 52, 0xff3355)
      label(L("Tu perds de la vie tant que tu ne le frappes pas."), 0, 240, 26, paper, false, true)
    } else if t >= 0 {
      let pop: Double = calm ? 0 : abs(sin(t * 9)) * 8
      big(L("FRAPPEZ CLAUDE !"), 165 - pop, 64, gold)
      label(L("Clique vite, n’importe où : 3 clics par seconde et plus, ça combote. Claude ne frappe que ceux qui ralentissent."), 0, 245, 20, paper, false, true)
    }
    if !fight.finished { label(L("Échap · quitter"), -610, -392, 18, paper, false, true) }
    // Everyone in the fight: each clap sends the player around Claude with a different lash.
    let spread: Double = 150
    let accents: [Int] = [gold, 0xff679d, 0x53ebc1, lime, 0xffffff]
    let hitPoint = NSPoint(x: 0, y: -45)
    var strikes = [(Int, Double, Double, Double)]()  // lashes only: the rest flies on its own below
    for (i, face) in faces.enumerated() {
      let x: Double = (Double(i) - Double(faces.count - 1) / 2) * spread
      let n: Int? = slots[i]
      let value: Double = n.flatMap { life.lives[$0] } ?? 100
      let dead: Bool = value <= 0
      let silent: Bool = n.map { life.idle.contains($0) } ?? false
      let side: Double = x >= 0 ? 1 : -1
      let base = NSPoint(x: x, y: 350)
      var spot = base, turn = 0.0, grow = 1.0
      if victory {
        // Everyone leaps onto Claude's head and flattens it.
        let u: Double = min(1, since / 1.1)
        let top: Double = 75 - 230 * (1 - 0.7 * squash)
        let goal = NSPoint(x: x * 0.25, y: top - 45)
        let e: Double = 1 - pow(1 - u, 2)
        spot = NSPoint(x: base.x + (goal.x - base.x) * e, y: base.y + (goal.y - base.y) * e - 130 * sin(Double.pi * u))
        turn = (i % 2 == 0 ? 1 : -1) * 2 * Double.pi * e
        grow = 1 + 0.3 * sin(Double.pi * u)
      } else if !dead && !calm, let n, let mv = lastMove(n, t, claps, fight.me) {
        let p: Double = mv.age / 0.7
        let u: Double = sin(Double.pi * p)
        let target: NSPoint
        switch mv.kind {
        case 0: target = NSPoint(x: side * 200, y: 120)
        case 1: target = NSPoint(x: side * 40, y: -235)
        case 2: target = NSPoint(x: side * 170, y: -80)
        case 3: target = NSPoint(x: side * 300 * cos(2 * Double.pi * p), y: 100 - 45 * sin(2 * Double.pi * p))
        default: target = NSPoint(x: side * 120, y: 200)
        }
        spot = NSPoint(x: base.x + (target.x - base.x) * u, y: base.y + (target.y - base.y) * u)
        if mv.kind == 2 { turn = side * 2 * Double.pi * p }
        if mv.kind == 3 { grow = 1 + 0.25 * sin(2 * Double.pi * p) }
        if objets[n]?.id == "fouet" { strikes.append((mv.kind, mv.age, spot.x, spot.y)) }
      }
      if silent && !dead && !calm && t.truncatingRemainder(dividingBy: 0.6) < 0.53 {
        let objet = n.flatMap { objets[$0] } ?? lancer("fouet"), beat = t.truncatingRemainder(dividingBy: 0.6)
        if objet.id == "fouet" { whip(objet, NSPoint(x: 0, y: 30), base, beat, side, 0xff3355) } else {
          enGrand(2) { p in voler(objet, p(NSPoint(x: 0, y: 30)), p(base), beat / 0.5, side) }
        }
      }
      if spot != base { box(x - 30, 388, 60, 5, ink, 2, 0.4) }  // its shadow stays behind
      g.saveGState()
      g.translateBy(x: spot.x, y: spot.y)
      g.rotate(by: turn)
      g.scaleBy(x: grow, y: grow)
      face.draw(in: NSRect(x: -41, y: -45, width: 82, height: 91), from: .zero, operation: .sourceOver, fraction: dead ? 0.28 : 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.none.rawValue])
      if silent && !dead { box(-41, -45, 82, 91, 0xff3355, 0, 0.22 + (calm ? 0 : 0.1 * sin(t * 18))) }
      g.restoreGState()
      if dead { label(L("K.O."), x, 332, 26, 0xff679d, true, true) }
      if !dead, let n, let m = life.combos[n], m >= 2 { label(L("COMBO ×{0}", m), x, 292 + (calm ? 0 : sin(t * 30) * 2), 18, m >= 4 ? 0xff679d : gold, true, true) }
      let myFace: Bool = n == fight.me && (n != nil)
      label(names[i], x, 400, 16, myFace ? gold : paper, false, true)
      box(x - 41, 426, 82, 8, paper, 3, 0.25)
      let fill: Double = max(0, min(1, value / 100))
      box(x - 41, 426, 82 * fill, 8, fill > 0.5 ? 0x53ebc1 : fill > 0.25 ? gold : 0xff679d, 3)
    }
    if !calm {
      for e in throwing where t >= e.depart && t - e.touche < 1.6 {
        guard let i = slots.firstIndex(of: e.n) else { continue }
        let x: Double = (Double(i) - Double(faces.count - 1) / 2) * spread, dir: Double = x >= 0 ? -1 : 1
        let to = NSPoint(x: hitPoint.x - dir * 50, y: hitPoint.y)
        if e.objet.id == "fouet" {
          burst(to, t - e.touche + 0.14, accents[e.rang % accents.count], e.graine)
        } else {
          enGrand(2) { p in
            voler(e.objet, p(NSPoint(x: x, y: 330)), p(to), (t - e.depart) / Fight.vol, dir)
            debris(e.objet, p(to), t - e.touche, dir, e.graine, sol: 40, combien: max(4, 20 / fight.players))
          }
        }
      }
    }
    // The lashes themselves, over everything: a different one for each kind of move.
    for (kind, lashAge, sx, sy) in strikes {
      let accent: Int = accents[kind % accents.count]
      let dir: Double = sx >= 0 ? 1 : -1
      let from = NSPoint(x: sx + dir * 30, y: sy + 20)
      let to = NSPoint(x: hitPoint.x + dir * 50, y: hitPoint.y)
      if lashAge < 0.53 { whip(lancer("fouet"), from, to, lashAge, -dir, accent) }
      if kind == 4 && lashAge > 0.25 && lashAge < 0.7 { whip(lancer("fouet"), from, NSPoint(x: hitPoint.x - dir * 50, y: hitPoint.y + 30), lashAge - 0.25, -dir, accents[0]) }
      if kind == 3 && lashAge > 0.1 && lashAge < 0.63 { whip(lancer("fouet"), NSPoint(x: -dir * 200, y: 80), to, lashAge - 0.1, dir, accents[3]) }
    }
    if victory && squash > 0 {
      burst(NSPoint(x: 0, y: -20), since - 1.3, gold, 12)
      if since > 1.3 && since < 2.3 { big(L("ÉCRASÉ !"), 90, 90, gold) }
    }
    if t < 0 {
      big(String(Int((-t).rounded(.up))), -60, 220, gold)
      big(L("PRÉPAREZ-VOUS"), 165, 52, paper)
      label(L("Claquez le plus vite possible, mais arrêtez dès que Claude attaque."), 0, 245, 24, paper, false, true)
    }
    if fight.finished { result(g) }
  }

  func result(_ g: CGContext) {
    let wait: Double = fight.outcome == true ? 2.3 : 0  // first they flatten Claude
    let since: Double = now - fight.ended - wait
    guard since > 0 else { return }
    box(-720, -450, 1440, 900, ink, 0, min(0.86, since * 3))
    if fight.left {
      big(L("COMBAT QUITTÉ"), -80, 90, paper)
      label(L("Tes potes continuent sans toi, tu ne gagnes ni ne perds rien."), 0, 40, 28, paper, false, true)
      return
    }
    guard let won = fight.outcome else {
      big(L("COMBAT ANNULÉ"), -80, 90, paper)
      label(L("Connexion perdue : personne n’a gagné ni perdu."), 0, 40, 28, paper, false, true)
      return
    }
    if won {
      big(L("VICTOIRE !"), -150, 150, gold)
      label(L("Claude est K.O. et il vous respecte un peu plus."), 0, 40, 30, paper, false, true)
      label(L("Lien avec Claude  +1 ♥"), 0, 90, 38, 0xff679d, false, true)
      for k in 0..<14 {
        let rise: Double = since * 120 + Double(k * 53 % 300)
        let x: Double = Double((k * 97) % 1100) - 550
        let y: Double = 420 - rise.truncatingRemainder(dividingBy: 900)
        pixel([" hh hh ", "hhhhhhh", "hhhhhhh", " hhhhh ", "  hhh  ", "   h   "], x, y, 6, ["h": 0xff6699])
      }
    } else {
      big(L("DÉFAITE…"), -120, 130, 0xff679d)
      let wiped: Bool = fight.state(Rules.length).wipe != nil
      label(wiped ? L("Plus personne debout. Claquez en rythme, sauf pendant ses attaques.") : L("Claude tient bon. Plus de rythme, et pas un clap pendant ses attaques."), 0, 40, 28, paper, false, true)
    }
  }
}
