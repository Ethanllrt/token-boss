import Cocoa

// A clap heard by several Macs at once: each one tells the server, then asks who else did.
var megaSent = -10.0, megaShown = -10.0
var megaWindow: NSWindow?
var megaOffset = 0.0  // server clock minus mine
var megaDelay = 2.0  // time for the slower Macs to report in

struct Ally: Decodable {
  var pseudo: String
  var avatar: Perso?
  var id: String?  // who it is, for the players hidden on this Mac
  var t0: String?  // when the coalition's first clap reached the server
}
extension Ally {
  enum Keys: String, CodingKey { case pseudo, avatar, id, t0 }
  // Someone else wrote these: one unreadable drawing must not cancel everyone's show.
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: Keys.self)
    self.init(pseudo: try c.decode(String.self, forKey: .pseudo), avatar: try? c.decode(Perso.self, forKey: .avatar), id: try? c.decode(String.self, forKey: .id), t0: try? c.decode(String.self, forKey: .t0))
  }
}

// Only ranking members take part: joining is what allows anything to be sent.
func megaClap(_ page: ScorePage) {
  guard page.pseudo != nil, page.drawing != nil, let room = clapRoom, activeFight == nil, now - megaSent > 1 else { return }
  megaSent = now
  let sentAt = Date().timeIntervalSince1970
  boardCall("clap", ["p_owner": page.owner, "p_room": room]) { code, data in
    guard (200..<300).contains(code),
      let at = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? String else { return }
    if let server = serverTime(at) { megaOffset = server - (sentAt + Date().timeIntervalSince1970) / 2 }
    DispatchQueue.main.asyncAfter(deadline: .now() + megaDelay) {
      boardCall("coalition", ["p_at": at]) { code, data in
        guard code == 200, var allies = try? JSONDecoder().decode([Ally].self, from: data),
          allies.count > 1, activeFight == nil, now - megaShown > 8 else { return }
        megaShown = now + 32  // no second show while the fight runs
        for i in allies.indices where hiddenPlayers.contains(allies[i].id ?? "") {
          (allies[i].pseudo, allies[i].avatar) = (L("Joueur masqué"), nil)
        }
        showMega(allies)
      }
    }
  }
}

final class MegaView: NSView {
  override var isFlipped: Bool { true }
  var age = 0.0, length = 4.5
  let names: [String], faces: [NSImage], objets: [Lancer]
  let calm = effetsReduits
  init(_ frame: NSRect, _ allies: [Ally]) {
    names = allies.map { cleanPseudo($0.pseudo) }
    faces = allies.prefix(8).map { avatarImage($0.avatar ?? Perso(), backdrop: false) }
    objets = allies.prefix(8).map { lancer($0.avatar?.lancer) }
    super.init(frame: frame)
  }
  required init?(coder: NSCoder) { fatalError() }

  // Again and again, one after the other: the first ones land together, 0.55 s after the start.
  lazy var envois: [(i: Int, graine: Int, depart: Double, touche: Double)] = objets.enumerated().flatMap { i, objet in
    (0..<5).map { k in
      let touche = 0.55 + Double(i) * 0.04 + Double(k) * 0.75
      return (i, i * 100 + k + 1, touche - objet.impact, touche)
    }.filter { $0.1 % 100 == 1 || $0.2 < 3.6 }
  }

  override func draw(_ dirty: NSRect) {
    let g = NSGraphicsContext.current!.cgContext
    let w = Double(bounds.width), h = Double(bounds.height)
    let unit: Double = min(w / 1440, h / 900)
    let fadeOut: Double = max(0, (length - age) / 0.5)
    let fade: Double = min(1, age / 0.15) * min(1, fadeOut)
    g.setAlpha(fade)
    box(0, 0, w, h, ink, 0, 0.82)
    // Everything below is laid out around Claude, on a 1440 × 900 canvas.
    g.translateBy(x: w / 2, y: h * 0.57)
    g.scaleBy(x: unit, y: unit)
    let hit = age - 0.55  // when the lashes land
    if hit > 0 {
      if !calm {
        let shake: Double = max(0, 1 - hit)
        let dx: Double = sin(hit * 71) * 22 * shake
        let dy: Double = cos(hit * 53) * 16 * shake
        g.translateBy(x: dx, y: dy)
        // One flash, never a strobe.
        if hit < 0.18 {
          let fw: Double = w / unit, fh: Double = h / unit
          let flash: Double = 0.7 * (1 - hit / 0.18)
          box(-fw, -fh, fw * 2, fh * 2, paper, 0, flash)
        }
      }
      for ring in 0..<4 {
        let r: Double = (hit - Double(ring) * 0.13) * 900
        guard r > 0 else { continue }
        let shade: [Int] = [lime, gold, 0x53ebc1, 0xff679d]
        c(shade[ring], max(0, 1 - r / 900)).setStroke()
        let path = NSBezierPath(ovalIn: NSRect(x: -r, y: -r * 0.6, width: r * 2, height: r * 1.2))
        path.lineWidth = 14
        path.stroke()
      }
      // Bits of everything that has just landed, thrown out of the impact.
      enGrand(2) { _ in
        for i in 0..<70 {
          var r = Hasard(i, 40)
          let d = dessinDe(objets.isEmpty ? lancer("fouet") : objets[i % objets.count])
          let a: Double = r.entre(0, 2 * .pi), far: Double = r.entre(90, 390) * min(hit, 2.2)
          let at = NSPoint(x: cos(a) * far, y: sin(a) * far * 0.65 + 80 * hit * hit)
          poser(r.parmi(d.morceaux), at, angle: Double(Int(hit * r.entre(3, 9)) % 4) * .pi / 2, bord: d.bord, alpha: max(0, 1 - hit / 2.2))
        }
      }
    }
    g.saveGState()
    g.scaleBy(x: 4, y: 4)
    let landed = envois.filter { $0.touche <= age }.sorted { $0.touche < $1.touche }
    let felt = landed.last.map { objets[$0.i] } ?? lancer("fouet"), since: Double = age - (landed.last?.touche ?? age)
    let pile = landed.map { Tache(objet: objets[$0.i].id, graine: $0.graine) }.prefix(24)
    sprite(0, 0, .zero, true, .ground, age, landed.isEmpty ? 0 : felt.impact + since, 1, false, false, muted: false, reverse: false, objet: felt, tas: Array(pile))
    g.restoreGState()
    // The coalition: their own characters around the target, each with their own object.
    let slide: Double = 1 - pow(1 - min(1, age / 0.45), 3)
    let accents: [Int] = [lime, gold, 0x53ebc1, 0xff679d]
    for (i, face) in faces.enumerated() {
      let left = i % 2 == 0
      let row = i / 2, rows = (faces.count + 1) / 2
      let y: Double = (Double(row) - Double(rows - 1) / 2) * 190
      let bend = Double(abs(row * 2 - rows + 1)) * 25
      let side: Double = left ? -1 : 1
      let x: Double = side * (470 - bend + (1 - slide) * 500)
      face.draw(in: NSRect(x: x - 77, y: y - 84, width: 154, height: 168), from: .zero, operation: .sourceOver, fraction: fade, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.none.rawValue])
      label(names[i], x, y + 76, 18, paper, false, true)
    }
    for e in envois where age >= e.depart && age - e.touche < 1.6 {
      let objet = objets[e.i], side: Double = e.i % 2 == 0 ? -1 : 1, row = e.i / 2, rows = (faces.count + 1) / 2
      let y: Double = (Double(row) - Double(rows - 1) / 2) * 190, bend = Double(abs(row * 2 - rows + 1)) * 25
      let from = NSPoint(x: side * (470 - bend) - side * 60, y: y), to = NSPoint(x: side * 30, y: Double(e.i % 3 - 1) * 45)
      if objet.id == "fouet" {
        if age - e.depart < 0.53 { whip(objet, from, to, age - e.depart, -side, accents[e.i % 4], graine: e.graine) }
        burst(to, age - e.touche + 0.14, accents[e.i % 4], e.graine)
      } else {
        enGrand(2) { p in
          voler(objet, p(from), p(to), (age - e.depart) / objet.impact, -side)
          debris(objet, p(to), age - e.touche, -side, e.graine, sol: 62, combien: max(6, 30 / objets.count))
        }
      }
    }
    if hit > 0 {
      let pop: Double = calm ? 1 : 1 + max(0, 0.35 - hit) * 5
      g.saveGState()
      g.translateBy(x: 0, y: -380)
      g.scaleBy(x: pop, y: pop)
      let edges: [(Double, Double)] = [(-6, 0), (6, 0), (0, -6), (0, 10)]
      for (x, y) in edges { label(L("MÉGA CLAP !"), x, y - 55, 104, ink, false, true) }
      label(L("MÉGA CLAP !"), 0, -55, 104, gold, false, true)
      g.restoreGState()
      label(L("COALITION ×{0} MAC", names.count), 0, -270, 34, lime, true, true)
    }
    let others = names.count - faces.count
    if others > 0 { label(L("+ {0} autres", others), 0, 320, 22, paper, false, true) }
  }
}

func showMega(_ allies: [Ally]) {
  guard let screen = NSScreen.main else { return }
  let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
  window.isReleasedWhenClosed = false
  window.isOpaque = false
  window.backgroundColor = .clear
  window.level = .screenSaver
  window.ignoresMouseEvents = true  // it is a show, never something in the way
  window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
  let size = NSRect(origin: .zero, size: screen.frame.size)
  let view = MegaView(size, allies)
  // The fight starts at the same server moment on every Mac, whenever each one heard about it.
  var fight: Fight?
  if let t0 = allies.compactMap(\.t0).first, let first = serverTime(t0) {
    let begins = now + (first + Rules.offset - megaOffset - Date().timeIntervalSince1970)
    if begins - now > -10 {
      fight = Fight(t0: t0, start: begins, allies: allies, owner: b.scorePage.owner)
      activeFight = fight
      view.length = max(1.5, begins - now - 2.2)
    }
  }
  window.contentView = view
  megaWindow?.close()
  megaWindow = window
  window.orderFrontRegardless()
  let start = now
  // Up to three different objects, heard as they land; the mic ignores them.
  if b.sound {
    b.muteUntil = now + 1.3
    var heard = [Lancer]()
    for objet in view.objets where !heard.contains(where: { $0.id == objet.id }) { heard.append(objet) }
    if heard.allSatisfy({ $0.id == "fouet" }) { heard = Array(repeating: lancer("fouet"), count: 3) }
    for (i, objet) in heard.prefix(3).enumerated() {
      let whoosh = objet.id == "fouet" ? 0 : objet.impact
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.55 + Double(i) * 0.13 - whoosh) {
        let fx = b.son(objet, true)
        fx?.currentTime = 0
        fx?.volume = testing ? 0 : 1
        fx?.play()
      }
    }
  }
  var arena: FightView?
  var leave: NSPanel?
  func close(_ timer: Timer) {
    timer.invalidate()
    window.close()
    if megaWindow === window { megaWindow = nil }
    fight?.disarm()
    leave?.close()
    if activeFight === fight { activeFight = nil }
    megaShown = now
  }
  Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { timer in
    guard megaWindow === window else { return close(timer) }
    guard let fight else {
      view.age = now - start
      view.needsDisplay = true
      return view.age >= view.length ? close(timer) : ()
    }
    fight.tick()
    if fight.rel > -2.2 {
      if arena == nil {
        arena = FightView(size, fight)
        window.contentView = arena
        window.ignoresMouseEvents = false  // clicks whip Claude during the fight
        leave = leaveButton(fight, on: screen)
        fight.arm()
      }
      arena?.needsDisplay = true
    } else {
      view.age = now - start
      view.needsDisplay = true
    }
    if fight.finished && now - fight.ended > (fight.left ? 2.5 : fight.outcome == true ? 10 : 7) || now - start > 90 { close(timer) }
  }
}

// A real button over the show, for whoever prefers the mouse to the Esc key.
final class Quit: NSObject {
  let fight: Fight
  init(_ fight: Fight) { self.fight = fight }
  @objc func go() { fight.leave() }
}
var quitHolder: Quit?
func leaveButton(_ fight: Fight, on screen: NSScreen) -> NSPanel {
  let panel = NSPanel(contentRect: NSRect(x: screen.frame.minX + 24, y: screen.frame.maxY - 76, width: 190, height: 40), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  panel.isReleasedWhenClosed = false
  panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
  panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
  panel.backgroundColor = .clear
  panel.isOpaque = false
  let quit = Quit(fight)
  quitHolder = quit
  let button = NSButton(title: L("Quitter le combat"), target: quit, action: #selector(Quit.go))
  button.frame = NSRect(x: 0, y: 0, width: 190, height: 40)
  button.bezelStyle = .rounded
  panel.contentView = button
  if !testing { panel.orderFrontRegardless() }
  return panel
}
