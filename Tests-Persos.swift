import Cocoa

// mascottes et trappe : `--test persos` ne lance que cette partie.
func testPersos() {
  assert(ias.prefix(3).map(\.id) == ["claude", "chatgpt", "codex"] && Set(ias.map(\.id)).count == ias.count)
  assert(b.teams.count == ias.count)
  assert(knownAI("claude com.anthropic.claudefordesktop") == 0 && knownAI("chatgpt com.openai.chat") == 1 && knownAI("finder") == nil)
  // The newer ones by exact identifier: these everyday names belong to other apps too.
  for (app, id) in [("gemini com.google.geminimacos", "gemini"), ("muse com.meta.endo", "muse"), ("vibe ai.mistral.lechat.desktop", "vibe"),
    ("grok bot com.anysphere.sand", "grok"), ("grok build com.todesktop.230313mzl4w4u92", "cursor"), ("google gemini com.google.chrome.app.abcd", "gemini"),
    ("chatgpt com.openai.codex", "chatgpt"), ("deepseek harness com.deepseek.dsh", "deepseek")] {
    assert(knownAI(app).map { ias[$0].id } == id, app)
  }
  for app in ["gemini 2 com.macpaw.site.gemini2", "vibe island app.vibeisland.macos", "vibetunnel com.amantus.vibetunnel", "copilot com.copilot.production",
    "comet ai.perplexity.comet", "google chrome com.google.chrome", "muse", "bot com.google.chrome.app.abcd", ""] {
    assert(knownAI(app) == nil, app)
  }
  for ia in ias.dropFirst(3) { assert(ia.dessin.count == 13 && ia.dessin.allSatisfy { $0.count == 15 }, ia.id) }
  // A perso.json from before V7 opens as it was; the new fields are read when they are there.
  let old = try! JSONDecoder().decode(Perso.self, from: Data(#"{"nom":"Camille","ia":"Claude","tics":["a","b"],"apps":["Zed"]}"#.utf8))
  assert(old.nom == "Camille" && old.ia == "Claude" && old.apps == ["Zed"] && old.pays == nil && old.lancer == nil && old.ias == nil)
  let new = try! JSONDecoder().decode(Perso.self, from: Data(#"{"pays":"FR","lancer":"neige","ias":["claude","codex"]}"#.utf8))
  assert(new.pays == "FR" && new.lancer == "neige" && new.ias == ["claude", "codex"])
  // The menu: Auto, or one AI from the list.
  assert(b.modeChoices.map(\.0) == ias.map(\.nom))
  b.modeChoices[1].1()
  assert(b.mode == 2 && b.id == 1 && b.iaKey.active && !b.autoKey.active && b.iaKey.title.hasPrefix("ChatGPT"))
  let menu = choiceMenu(b.modeChoices, current: "ChatGPT")
  assert(menu.items.map { $0.state == .on } == ias.indices.map { $0 == 1 })
  menu.performActionForItem(at: 2)
  assert(b.mode == 3 && b.id == 2)
  let picture = b.ui.bitmapImageRepForCachingDisplay(in: b.ui.bounds)!
  b.ui.cacheDisplay(in: b.ui.bounds, to: picture)
  try! picture.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Menu.png"))
  b.autoKey.performClick(nil)
  assert(b.mode == 0 && b.autoKey.active && !b.iaKey.active)
  testArrivee()
  planche()
  if let folder = ProcessInfo.processInfo.environment["TB_RENDUS"] { filmTrappes(folder) }
}

func testArrivee() {
  assert(Boss.entrance(10, otherAI: false, .parachute) == .aucune && Boss.entrance(90, otherAI: false, .parachute) == .parachute)
  assert(Boss.entrance(10, otherAI: true, .aucune) == .trappe && Boss.entrance(90, otherAI: true, .aucune) == .trappe)
  assert(Boss.entrance(90, otherAI: false, .aucune) == .aucune && Boss.entrance(90, otherAI: true, .parachute) == .parachute)
  assert(abs(Trappe.rise(Trappe.open, 72, 14) + 72) < 0.01 && abs(Trappe.rise(Trappe.land, 72, 14)) < 0.01)
  let row = reglagesPersos[0]
  assert(row.valeur() == arrivee.nom)
  row.choix()[1].1()
  assert(arrivee == .trappe)
  prefs.removeObject(forKey: "arrivee")
  // Three switches in a row: one hatch, the lid stays up, and the timer stops by itself.
  b.pick(1)
  frozen = now
  b.trap(0)
  frozen! += 0.3
  b.trap(0)
  assert(abs(b.trapAge(0)! - Trappe.open) < 0.001 && b.traps[1] == nil && b.glideTimer != nil)
  frozen! += Trappe.land - Trappe.open + 0.001
  b.flightTick()
  assert(b.landed[0] == now && b.trapAge(0) != nil)
  frozen! += 0.6
  b.flightTick()
  assert(b.traps[0] == nil && b.glideTimer == nil)
  // Hidden before the end: it does not count as seen.
  (b.shownAI, b.leftAI, b.lastHidden) = (1, 0, now - 500)
  b.trap(0)
  b.leave()
  assert(b.shownAI == 0 && b.lastHidden == now - 500 && b.traps[0] == nil)
  b.leave()
  assert(b.lastHidden == now)
  b.flightTick()
  frozen = nil
  b.landed = [-10, -10]
  // The old places are still there under the same names.
  assert(ias.prefix(3).map { "anchors." + $0.nom } == ["anchors.Claude", "anchors.ChatGPT", "anchors.Codex"])
}

// Every mascot in every state, on the two backgrounds they meet.
func planche() {
  let states = ["normal", "touché", "fatigué", "endormi", "travail", "bonnet", "neige", "enseveli", "porté", "accroché"]
  let keptTeams = b.teams, keptDecor = prefs.object(forKey: "sansDecor")
  save("Mascottes", 100 + states.count * 96, 30 + ias.count * 100) {
    box(0, 0, 100 + 96 * Double(states.count), 30 + 100 * Double(ias.count), 0x23152f)
    box(100 + 96 * 4, 24, 96, 100 * Double(ias.count), 0xf4f2ee)
    for (k, state) in states.enumerated() { label(state, 148 + Double(k) * 96, 6, 11, lime, true, true) }
    for i in ias.indices {
      label(ias[i].nom, 8, 80 + Double(i) * 100, 12, paper, false)
      for k in states.indices {
        b.teams[i] = Team()
        if k == 2 { b.teams[i].energy = [1, 6] }
        if k == 6 { b.teams[i].snow = [9, 0] }
        if k == 7 { b.teams[i].snow = [Team.snowMax, 0] }
        prefs.set(k != 5, forKey: "sansDecor")
        sprite(0, i, NSPoint(x: 148 + Double(k) * 96, y: 86 + Double(i) * 100), true, k == 8 ? .held : k == 9 ? .hang : .ground, 2.1,
          k == 1 ? 0.55 : 10, k == 1 ? 1 : 0, k == 3, k == 4, muted: false, reverse: false, objet: lancer("neige"))
      }
    }
  }
  b.teams = keptTeams
  prefs.set(keptDecor, forKey: "sansDecor")
}

// The real windows, clipped to their real size, frame by frame. Only when asked: TB_RENDUS=folder … --test persos
func filmTrappes(_ folder: String) {
  let w = 300, h = 210, fps = 50.0
  let kept = (b.points, b.area, b.following, b.when, b.combo)
  b.following = true
  b.area = NSRect(x: 0, y: 0, width: Double(w), height: Double(h))
  b.points = [NSPoint(x: 90, y: Double(h) - 37), NSPoint(x: 220, y: Double(h) - 49)]
  b.combo = 0
  func film(_ name: String, _ seconds: Double, _ step: (Double) -> Void) {
    frozen = 5000
    b.when = 4999
    (b.glide, b.traps, b.landed) = ([nil, nil], [nil, nil], [-10, -10])
    for f in 0..<Int(seconds * fps) {
      frozen = 5000 + Double(f) / fps
      step(Double(f) / fps)
      b.flightTick()
      autoreleasepool {
        save(folder + "/" + name + String(format: "-%04d", f), w, h) {
          box(0, 0, Double(w), Double(h), 0xe9e6f0)
          let g = NSGraphicsContext.current!.cgContext
          for (i, win) in b.players.enumerated() {
            let view = win.contentView!, at = b.shown(i)
            g.saveGState()
            g.translateBy(x: at.x - view.bounds.width / 2, y: at.y - view.bounds.height / 2 - playerPad / 2)
            g.clip(to: view.bounds)
            g.beginTransparencyLayer(auxiliaryInfo: nil)
            view.draw(view.bounds)
            g.endTransparencyLayer()
            g.restoreGState()
          }
          b.flightFX(1)
          label(ias[b.id].nom, 12, 10, 12, 0x5b4a6b, false)
        }
      }
    }
  }
  var last = -1
  film("changements", Double(ias.count) * 1.1) { t in
    let k = Int(t / 1.1)
    guard k != last else { return }
    last = k
    b.id = k
    b.trap(0)
  }
  last = -1
  film("rafale", 2) { t in
    let k = min(3, Int(t / 0.22))
    guard k != last else { return }
    last = k
    b.id = [0, 1, 3, 5][k]
    b.trap(0)
  }
  b.id = 0
  for (n, name) in ["parachute", "trappe", "aucune"].enumerated() {
    film("arrivee-" + name, 2.2) { t in
      guard t == 0 else { return }
      for i in 0...1 {
        if n == 0 { b.fly(i, from: NSPoint(x: 50 + Double(i) * 70, y: 40), delay: Double(i) * 0.15) }
        if n == 1 { b.trap(i, delay: Double(i) * 0.15) }
      }
    }
  }
  try! Trappe.sound.write(to: URL(fileURLWithPath: folder + "/trappe.wav"))
  frozen = nil
  (b.points, b.area, b.following, b.when, b.combo) = kept
  (b.glide, b.traps, b.landed) = ([nil, nil], [nil, nil], [-10, -10])
}
