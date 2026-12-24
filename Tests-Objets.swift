import Cocoa

// objets lancés : `--test objets` ne lance que cette partie.
func testObjets() {
  if let folder = ProcessInfo.processInfo.environment["TB_RENDUS"] { return filmer(folder) }
  assert(lancer("fouet").impact == 0.15 && lancer("neige").impact == 0.4 && lancer("inconnu").id == "fouet" && lancer(nil).id == "fouet")
  // The choice made before "lancer" existed is kept, and gives way to a new one.
  prefs.removeObject(forKey: "lancer")
  prefs.set(1, forKey: "throw")
  assert(monLancer.id == "neige")
  prefs.set(0, forKey: "throw")
  assert(monLancer.id == "fouet")
  monLancer = lancer("neige")
  assert(monLancer.id == "neige" && prefs.integer(forKey: "throw") == 0)
  prefs.removeObject(forKey: "throw")
  prefs.removeObject(forKey: "lancer")
  assert(monLancer.id == (season() == "noel" ? "neige" : "fouet"))
  testTas()
  testSons()
  testPlusieurs()
  testGrille()
  print("Objets OK")
}
func testTas() {
  frozen = 1e7
  defer { frozen = nil }
  let start = b.teams[0]
  b.id = 0
  for objet in lancers {
    // Nothing shows on the target, nor does it move, before the object lands.
    b.combo = 1
    var team = Team()
    team.strike(0, objet)
    let tache = team.tas[0].taches[0]
    assert(abs(tache.touche - now - objet.impact) < 1e-6 && team.tas[0].visibles.isEmpty, objet.id)
    let still = reaction(objet, -0.01), hit = reaction(objet, 0.1)
    assert(still.dx == 0 && still.dy == 0 && still.tilt == 0 && still.sy == 1 && (hit.dx != 0 || hit.dy != 0 || hit.sy != 1), objet.id)
    frozen = 1e7 + objet.impact + 0.001
    assert(team.tas[0].visibles.count == 1)
    frozen = 1e7
    // Never a square in the empty space next to the character, and never the same splash twice.
    assert(dessinDe(objet).morceaux.count >= 4 && dessins[objet.id] != nil)
    for (index, id) in ias.indices.map({ (0, $0) }) + [(1, 0)] {  // every mascot, then the human
      for curled in [false, index == 1] {
        let s = silhouette(index, id, curled: curled)
        assert(s.ancres.count > 60, "\(index) \(id) \(s.ancres.count)")
        var seen = Set<String>()
        for n in 1...6 {
          let cells = composer([Tache(objet: objet.id, graine: n)], s, "test \(objet.id) \(index) \(id) \(curled) \(n)")
          for j in 0..<s.h { for i in 0..<s.w where cells[j][i] >= 0 { assert(s.tient(i, j), "\(objet.id) \(i) \(j)") } }
          assert(cells.joined().contains { $0 >= 0 }, "\(objet.id) \(n)")
          seen.insert("\(cells)")
        }
        assert(seen.count >= 5)
      }
    }
  }
  // It all leaves by itself, then nothing runs any more.
  b.teams[0] = Team()
  (b.when, b.melted) = (now, 0)
  for _ in 0..<40 { b.teams[0].strike(0) }
  assert(b.teams[0].snow[0] == Team.snowMax && b.teams[0].jets.count == 40)
  var steps = 0
  while b.melt() && steps < 1000 { frozen! += 0.05; steps += 1 }
  assert(steps > 60 && steps < 300 && b.teams[0].tas.allSatisfy(\.vide), "\(steps)")
  // A full streak must stay light: 40 images a second leave 25 ms for each.
  b.teams[0] = Team()
  for k in 0..<20 { frozen! += 0.1; b.combo = k + 1; b.when = now; b.teams[0].strike(0, lancer("burger")) }
  frozen! += 0.05
  let clock0 = clock()
  save("Rafale", 420, 250) { for _ in 0..<20 { dessinerFilm() } }
  print(String(format: "Image de rafale : %.1f ms", Double(clock() - clock0) / Double(CLOCKS_PER_SEC) * 1000 / 20))
  (b.teams[0], b.combo, b.when) = (start, 0, -100)
}
func testSons() {  // every sound has a body, is loudest where it lands, never clips and ends in silence
  for objet in lancers {
    for reverse in [false, true] {
      let wave = effectData(reverse, objet).dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }.map { abs(Int($0)) }
      let peak = wave.max()!, name = "\(objet.id) \(reverse) \(peak)"
      assert(peak > 6000 && peak < 31100, name)
      if objet.id != "fouet" {
        let hit = Int(objet.impact * 24000)
        assert(wave.firstIndex(of: peak)! >= hit && wave.firstIndex(of: peak)! < hit + 2400 && wave.suffix(20).max()! < 600, name)
      }
    }
  }
  assert(Set(lancers.map { effectData(false, $0) }).count == lancers.count)
}
func testPlusieurs() {
  // Older versions send no object; a newer one may send an object unknown here.
  let allies = try! JSONDecoder().decode([Ally].self, from: Data(#"[{"pseudo":"A","avatar":{}},{"pseudo":"B","avatar":{"lancer":"burger"}},{"pseudo":"C","avatar":{"lancer":"enclume"}},{"pseudo":"D"}]"#.utf8))
  let show = MegaView(NSRect(x: 0, y: 0, width: 1440, height: 900), allies)
  assert(show.objets.map(\.id) == ["fouet", "burger", "fouet", "fouet"])
  assert(show.envois.filter { $0.graine % 100 == 1 }.allSatisfy { $0.depart >= 0 && $0.touche >= 0.55 && $0.touche < 0.72 })
  let claps = (0..<400).map { Clap(n: $0 % 8, t: Double($0) * 0.05) }
  let objets = [0: lancer("neige"), 1: lancer("burger"), 2: lancer("baguette")]
  let all = envois(claps, 0, objets), pile = amas(all, 20, 8)
  assert(pile.count == 24 && Set(pile.map(\.objet)) == ["neige", "burger", "baguette", "fouet"])  // a bit of everyone
  assert(amas(all, 0.1, 8).isEmpty && amas(all, 0.21, 8).count == 1)  // mine lands 0.2 s after my clap, not before
  assert(amas(envois(claps.reversed(), 0, objets), 20, 8).map(\.graine) == pile.map(\.graine))  // whatever the order they came in
}
func testGrille() {
  assert(troisLancers("FR", "pizza") == ["baguette", "pizza", "neige"] && troisLancers(nil, "neige") == ["pizza", "neige", "fouet"])
  assert(troisLancers("IT", "pizza") == ["pizza", "neige", "fouet"] && troisLancers("CA", "pizza") == ["neige", "pizza", "fouet"])
  assert(troisLancers("FR", "fouet") == ["fouet", "baguette", "pizza"] && lancerDuPays(nil) == nil)
  let grid = GrilleLancers()
  var boxes: [GrilleLancers.Case] { grid.subviews.compactMap { $0 as? GrilleLancers.Case } }
  assert(boxes.count == 3 && grid.subviews.contains(grid.plus))
  // The stage itself answers.
  grid.essai.performClick(nil)
  assert(grid.essais.last?.objet == monLancer.id)
  grid.plus.performClick(nil)
  assert(boxes.count == lancers.count && Set(boxes.map(\.objet.id)) == Set(lancers.map(\.id)))
  for cell in boxes {
    cell.performClick(nil)
    assert(monLancer.id == cell.objet.id && grid.essais.last?.objet == cell.objet.id)
  }
  // Folded again, the one just taken is still on show, in front.
  grid.plus.performClick(nil)
  assert(boxes.count == 3 && boxes[0].objet.id == monLancer.id)
  // Page hidden: folded, clean, nothing left running.
  let page = NSView(frame: grid.frame)
  page.addSubview(grid)
  grid.plus.performClick(nil)
  page.isHidden = true
  assert(!grid.deplie && grid.essais.isEmpty && grid.tas.vide && grid.timer == nil)
  page.isHidden = false
  grid.disposer()
  // In the settings themselves, "⋯" makes the card grow and the lines below move down.
  let settings = SettingsPage(frame: NSRect(x: 0, y: 0, width: 380, height: 610)), shown = GrilleLancers.page
  shown.deplie = false
  settings.rebuild()
  let short = settings.scroll.documentView!.frame.height
  shown.plus.performClick(nil)
  assert(shown.deplie && shown.isDescendant(of: settings) && settings.scroll.documentView!.frame.height == short + 3 * 80)
  shown.plus.performClick(nil)
  assert(!shown.deplie && settings.scroll.documentView!.frame.height == short)
  monPays = "FR"
  grid.disposer()
  boxes[1].performClick(nil)
  let rep = grid.bitmapImageRepForCachingDisplay(in: grid.bounds)!
  grid.cacheDisplay(in: grid.bounds, to: rep)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Objets.png"))
  grid.plus.performClick(nil)
  let tout = grid.bitmapImageRepForCachingDisplay(in: grid.bounds)!
  grid.cacheDisplay(in: grid.bounds, to: tout)
  try! tout.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Objets-tous.png"))
  prefs.removeObject(forKey: "pays")
  prefs.removeObject(forKey: "lancer")
  frozen = now
  var steps = 0
  while grid.avancer() && steps < 2000 { frozen! += 1.0 / 30; steps += 1 }
  assert(steps < 2000 && grid.tas.vide && grid.timer == nil)
  frozen = nil
}

// Three different objects against the boss, with the real rules: `--test objets combat`.
func filmerCombat(_ folder: String, joueurs: Int, pas: Int, mega: Bool) {
  let names = ["Léa", "Sam", "Nino", "Zoé", "Tom", "Ana", "Max", "Lou"], colors = ["#e23a3a", "#3366ff", "#22aa66", "#ff8800", "#aa44dd", "#ffcc00", "#00bbcc", "#ff66aa"]
  let things = ["neige", "burger", "baguette", "soda", "tomate", "pizza", "sushi", "fouet"]
  let allies = (0..<joueurs).map { Ally(pseudo: names[$0], avatar: Perso(couleurs: ["tenue": colors[$0]], lancer: things[$0])) }
  let out = folder + "/" + (mega ? "mega" : "combat") + "\(joueurs)", frame = NSRect(x: 0, y: 0, width: 1440, height: 900)
  try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
  frozen = 1e7
  b.teams[0] = Team()
  let view = MegaView(frame, allies)
  let fight = Fight(t0: "2026-12-17T21:49:37+00:00", start: now, allies: allies, owner: "x"), arena = FightView(frame, fight)
  var claps = [Clap]()
  for n in 0..<joueurs { for k in 0..<80 { claps.append(Clap(n: n + 1, t: 0.4 + Double(n) * 0.09 + Double(k) * (0.29 + Double(n % 3) * 0.02))) } }
  fight.rows = claps.filter { Rules.striking($0.t) == nil }
  (fight.players, fight.myN) = (joueurs, 1)
  monLancer = lancer(things[0])
  for k in 0..<(mega ? 135 : 540) / pas {
    let t = Double(k * pas) / 30
    frozen = 1e7 + t
    view.age = t
    if !mega && fight.outcome == nil && fight.state(t).ko != nil { (fight.outcome, fight.ended) = (true, now) }
    if fight.outcome != nil && now - fight.ended > 3 { break }
    save(out + String(format: "/%04d", k), 720, 450) {
      NSGraphicsContext.current!.cgContext.scaleBy(x: 0.5, y: 0.5)
      mega ? view.draw(frame) : arena.draw(frame)
    }
  }
  frozen = nil
}
// TB_RENDUS=dossier TokenBoss --test objets [id] : the real drawing code, frame by frame, 30 images a second.
let filmW = 420.0, filmH = 250.0
func filmFrame(_ path: String) {
  save(path, Int(filmW), Int(filmH)) { dessinerFilm() }
}
func dessinerFilm() {
  box(0, 0, filmW, filmH, 0x2b2140)
  let points = [NSPoint(x: 80, y: filmH - 45), NSPoint(x: 350, y: filmH - 57)]
  for i in 0...1 {
    sprite(i, b.id, points[i], i == 0, .ground, now, (now - b.when) * b.pace, b.combo, false, false, muted: false, reverse: b.reverse)
  }
  effects(points, NSSize(width: filmW, height: filmH), now - b.when, b.combo, "", false, "", reverse: b.reverse, pace: b.pace)
}
// One hit, the reply, a long streak, then everything leaves.
func filmer(_ folder: String) {
  for joueurs in [3, 8] where CommandLine.arguments.contains("combat\(joueurs)") { return filmerCombat(folder, joueurs: joueurs, pas: 2, mega: false) }
  if CommandLine.arguments.contains("mega8") { return filmerCombat(folder, joueurs: 8, pas: 1, mega: true) }
  let ids = lancers.map(\.id).filter { CommandLine.arguments.contains($0) }
  for id in ids.isEmpty ? lancers.map(\.id) : ids {
    monLancer = lancer(id)
    let out = folder + "/" + id
    try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
    (b.teams[0], b.id, b.combo, b.when, b.line) = (Team(), 0, 0, -100, "")
    var hits: [(Double, Int)] = [(0.3, 0), (2.2, 1)]
    for k in 0..<30 { hits.append((4 + Double(k) * 0.2, 0)) }
    var next = 0
    for frame in 0..<(20 * 30) {
      let t = Double(frame) / 30
      frozen = 1e7 + t
      while next < hits.count && hits[next].0 <= t {
        b.clickTarget = hits[next].1
        b.combo = now - b.when < 1.6 ? b.combo + 1 : 1
        b.when = now
        b.teams[0].strike(b.reverse ? 1 : 0)
        next += 1
      }
      _ = b.melt()
      filmFrame(out + String(format: "/%04d", frame))
      if next == hits.count && b.teams[0].tas.allSatisfy(\.vide) { break }
    }
  }
  frozen = nil
}
