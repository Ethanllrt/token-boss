import AVFoundation
import Cocoa

func save(_ name: String, _ w: Int, _ h: Int, _ draw: () -> Void) {
  let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: w * 2, pixelsHigh: h * 2, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
    bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  let ctx = NSGraphicsContext(bitmapImageRep: rep)!
  let g = ctx.cgContext
  NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
  g.translateBy(x: 0, y: Double(h) * 2)
  g.scaleBy(x: 2, y: -2)
  draw()
  NSGraphicsContext.restoreGraphicsState()
  try! rep.representation(using: .png, properties: [:])!.write(
    to: URL(fileURLWithPath: name + ".png"))
}
// The app is built with -O, which silently drops Swift's own assert: the tests need one that runs.
func assert(_ ok: @autoclosure () -> Bool, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
  guard !ok() else { return }
  print("Assert KO \(("\(file)" as NSString).lastPathComponent):\(line) \(message())")
  exit(1)
}

// Each part is a process of its own, all started together by `--test`; `--test objets` runs just one.
let testParts: [(name: String, run: () -> Void)] = [
  ("base", testBase), ("veille", { testClaudeFinished(); testSleepEndToEnd() }), ("suivi", testMonitor),
  ("maj", testUpdate), ("accueil", testAccueil), ("langues", testLangues), ("objets", testObjets),
  ("persos", testPersos), ("classement", testClassement), ("danses", testDanses),
]
func test() {
  if let part = testParts.first(where: { CommandLine.arguments.contains($0.name) }) { return part.run() }
  if CommandLine.arguments.contains("repos") { return measureIdle() }  // the battery, alone
  var ok = true
  let runs = testParts.map { part -> (String, Process, FileHandle) in
    let p = Process(), log = FileManager.default.temporaryDirectory.appendingPathComponent("tb-test-\(UUID().uuidString)")
    FileManager.default.createFile(atPath: log.path, contents: nil)
    let file = try! FileHandle(forUpdating: log)
    try? FileManager.default.removeItem(at: log)  // stays readable through the open file
    p.executableURL = Bundle.main.executableURL
    p.arguments = ["--test", part.name]
    (p.standardOutput, p.standardError) = (file, file)
    try! p.run()
    return (part.name, p, file)
  }
  for (name, p, file) in runs {
    p.waitUntilExit()
    try? file.seek(toOffset: 0)
    print("—", name, p.terminationStatus == 0 ? "OK" : "KO")
    print(String(decoding: file.readDataToEndOfFile(), as: UTF8.self), terminator: "")
    if p.terminationStatus != 0 { ok = false }
    forgetTestSettings(p.processIdentifier)
  }
  if ok { measureIdle() }  // alone, once the others are done
  forgetTestSettings(ProcessInfo.processInfo.processIdentifier)
  sweepTestSettings()
  print(ok ? "OK" : "KO")
  if !ok { exit(1) }
}
func forgetTestSettings(_ pid: Int32) {
  UserDefaults.standard.removePersistentDomain(forName: testSuite(pid))
}
// macOS writes an empty file back a few seconds after a removal: those of finished tests go here.
func sweepTestSettings() {
  let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences")
  let start = "local.tokenboss.tests."
  for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where name.hasPrefix(start) {
    guard let pid = Int32(name.dropFirst(start.count).dropLast(".plist".count)), kill(pid, 0) != 0 else { continue }
    try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
  }
}
// What the app costs when nothing happens: the battery comes first.
func measureIdle() {
  func measure(_ label: String) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.4))
    let start = clock()
    let t = now
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 8))
    print(
      label,
      String(
        format: "%.3f %% CPU", 100 * Double(clock() - start) / Double(CLOCKS_PER_SEC) / (now - t)),
      "animationTimer", b.timer != nil)
  }
  b.mode = 1
  b.detect()
  assert(b.panel.isVisible)
  b.when = now - 60
  b.animate()
  measure("visible idle / mic off")
  b.hideShow()
  measure("hidden")
}

func testBase() {
  let d = Detector()
  assert(!d.check(0.03, 0.01, 0, 0.14))
  assert(d.check(0.65, 0.15, 1, 0.14))
  assert(!d.check(0.7, 0.15, 1.1, 0.14))
  assert(d.check(0.6, 0.12, 1.5, 0.14))
  print("Hotkeys", b.refs.count)
  print(bindings.map { ($0.0, keyCode($0.0, $0.1)) })
  assert(b.refs.count == 5)
  b.mode = 1
  b.detect()
  assert(b.panel.isVisible)
  b.hideShow()
  assert(!b.panel.isVisible)
  b.hideShow()
  assert(b.players.count == 2 && b.panel.ignoresMouseEvents)
  assert(b.hint.text.isVisible && b.hint.close.isVisible)
  b.hint.dismiss()
  b.update()
  assert(!b.hint.text.isVisible && !b.hint.close.isVisible)
  b.hideShow()
  b.hideShow()
  assert(b.hint.text.isVisible && b.hint.close.isVisible)
  assert(!b.listening && b.hint.text.ignoresMouseEvents && !b.hint.close.ignoresMouseEvents)
  b.activity = "work"
  b.until = now + 800
  b.command(1)
  assert(!b.visible && b.timer == nil && !b.requesting)
  b.command(1)
  b.activity = ""
  b.when = now - 45
  b.animate()
  assert(b.timer == nil)
  b.sound = false
  var seen = Set<String>()
  for _ in b.replies {
    b.hit(target: 1)
    seen.insert(b.line)
  }
  assert(seen.count == b.replies.count)
  b.hit(target: 1)
  assert(b.line == b.replies[0])
  print("AI reply rotation OK")
  if let front = NSWorkspace.shared.frontmostApplication,
    let rect = frontWindowRect(front.processIdentifier)
  {
    print("Front window:", front.localizedName ?? "", rect)
  }
  let original = b.points
  for i in 0...1 {
    let win = b.players[i]

    assert(!win.ignoresMouseEvents && win.isVisible)
    let target = NSPoint(x: 150 + 260 * i, y: 260)
    let other = b.points[1 - i]
    func mouse(_ type: NSEvent.EventType, _ p: NSPoint) -> NSEvent {
      let q = win.convertPoint(fromScreen: NSPoint(x: b.area.minX + p.x, y: b.area.maxY - p.y))
      return NSEvent.mouseEvent(
        with: type, location: q, modifierFlags: [], timestamp: now, windowNumber: win.windowNumber,
        context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
    }
    let saved = b.points[i]
    b.combo = 8
    b.when = now
    win.sendEvent(mouse(.leftMouseDown, saved))
    win.sendEvent(mouse(.leftMouseDragged, NSPoint(x: saved.x + 2, y: saved.y)))
    win.sendEvent(mouse(.leftMouseUp, saved))
    assert(b.reverse == (i == 1) && b.points[i] == saved && b.combo == 9)
    let before = b.when
    win.sendEvent(mouse(.leftMouseDown, b.points[i]))
    win.sendEvent(mouse(.leftMouseDragged, target))
    win.sendEvent(mouse(.leftMouseUp, target))
    assert(before == b.when)
    assert(b.points[i] == target && b.points[1 - i] == other)
    assert(abs(win.frame.midX - b.area.minX - target.x) < 1)
  }
  b.clickTarget = nil
  print("Clicks, no hit on drag, idle timers OK")
  b.restore()
  assert(b.points[0].x == 150 && b.points[1].x == 410)
  b.move(0, b.points[1], true)
  assert(abs(b.points[0].x - b.points[1].x) >= 82)
  for i in 0...1 {
    b.move(i, NSPoint(x: 240 + 350 * i, y: Int(b.area.height) + 250), true)
    assert(abs(b.points[i].y - b.lowest(b.points[i].x, i)) <= 1)
  }
  b.bottomKey.performClick(nil)
  for i in 0...1 {
    assert(abs(b.points[i].y - min(b.lowest(b.points[i].x, i), b.floorY - b.foot(i))) <= 1)
  }
  assert(b.hint.text.frame.width == 246)
  print("Bottom snap OK", b.area.height, b.floorY, b.points)
  let sound = b.sound
  b.command(5)
  assert(b.sound != sound)
  b.command(5)
  assert(b.sound == sound)
  b.sound = true
  for combo in [1, 8] {
    b.combo = combo
    b.playEffect()
    assert(b.fx?.isPlaying == true)
    b.fx?.stop()
  }
  b.sound = sound
  print("Sound switch + playback OK")
  b.points = original
  b.layoutPlayers()
  b.storePlacement()
  assert(spritePose(.init(x: 100, y: 51), 800, false) == .hang)
  assert(spritePose(.init(x: 100, y: 380), 800, false) == .seat)
  assert(spritePose(.init(x: 100, y: 750), 800, false) == .ground)
  var signal = [Float](repeating: 0, count: 4800)
  for i in 0..<4800 { signal[i] = Float(0.13 * sin(2 * Double.pi * 220 * Double(i) / 48000)) }
  let detector = Detector()
  assert(!detector.analyze(signal, signal.count, 48000, 0, 0.075).0)
  signal = [Float](repeating: 0, count: 4800)
  for i in 0..<160 { signal[i + 960] = Float(sin(Double(i * i)) * exp(-Double(i) / 45)) }
  assert(detector.analyze(signal, signal.count, 48000, 0.2, 0.075).0)
  assert(!detector.analyze(signal, signal.count, 48000, 0.31, 0.075).0)
  assert(detector.analyze(signal, signal.count, 48000, 0.65, 0.075).0)
  print("Drag, persistence, placement, audio OK")
  save("Micro", 380, 174) {
    box(0, 0, 380, 174, 0x20182a)
    for i in 0...1 {
      let x = Double(97 + i * 186)
      sprite(1, 0, .init(x: x, y: 57), i == 0, .ground, 2, 12, 0, false, false, muted: i == 0)
      label(i == 0 ? "MICRO OFF" : "MICRO ON", x, 110, 12, i == 0 ? lime : 0x7fdfc7, true, true)
    }
    let g = NSGraphicsContext.current!.cgContext
    g.translateBy(x: 58, y: 140)
    b.hint.text.contentView!.draw(.zero)
    g.translateBy(x: 249, y: 0)
    b.hint.close.contentView!.draw(.zero)
  }
  save("Duo", 420, 150) {
    box(0, 0, 420, 150, 0x23152f)
    for i in 0...2 {
      let x = Double(70 + 140 * i)
      sprite(
        0, 0, .init(x: x - 33, y: 78), true, [.ground, .seat, .hang][i], 2.1, 10, 0, false, false)
      sprite(
        1, 0, .init(x: x + 35, y: 66), false, [.ground, .seat, .hang][i], 2.1, 10, 0, false, false)
      label(["DEBOUT", "ASSIS", "SUSPENDUS"][i], x, 124, 11, lime, true, true)
    }
  }
  b.line = "PRENDS MOINS DE TOKENS GROS DEH !"
  b.combo = 1
  b.when = now - 0.21
  save("Apercu", 380, 566) {
    b.ui.draw(b.ui.bounds)
    let g = NSGraphicsContext.current!.cgContext
    for v in b.ui.subviews {
      g.saveGState()
      g.translateBy(x: v.frame.minX, y: v.frame.minY)
      v.draw(v.bounds)
      g.restoreGState()
    }
  }
  save("Icon", 512, 512) { appIcon() }
  save("Eveil", 380, 576) {
    b.choose(3)
    b.showTab(1)
    let root = b.awakePage.superview!
    let g = NSGraphicsContext.current!.cgContext
    box(0, 0, 380, 576, 0x170e20)
    for v in root.subviews where !v.isHidden {
      g.saveGState()
      g.translateBy(x: v.frame.minX, y: v.frame.minY)
      v.draw(v.bounds)
      for k in v.subviews where !k.isHidden {
        g.saveGState()
        g.translateBy(x: k.frame.minX, y: k.frame.minY)
        k.draw(k.bounds)
        g.restoreGState()
      }
      g.restoreGState()
    }
    b.setAwake(nil)
  }
  save("Dodo", 100, 100) {
    box(0, 0, 100, 100, 0x23152f)
    b.teams[0] = Team()
    sprite(0, 0, .init(x: 46, y: 58), true, .ground, 2.1, 100, 0, true, false)
    snore(73, 33)
  }
  save("Menubar", 90, 24) {
    box(0, 0, 90, 24, 0x000000)
    for (i, state) in [(false, false), (true, false), (false, true)].enumerated() {
      menuIcon(mic: state.0, awake: state.1).draw(
        in: NSRect(x: 4 + i * 30, y: 3, width: 22, height: 18), from: .zero,
        operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
  }
  save("Scenes", 420, 540) {
    for i in 0..<3 {
      box(0, 0, 420, 180, 0x242230)
      stage(i, 2, [0.1, 0.26, 0.35][i], [1, 4, 8][i], "ALLEZ PLUS VITE NEH !", false)
      NSGraphicsContext.current!.cgContext.translateBy(x: 0, y: 180)
    }
  }
  let narrow = NSRect(x: 20, y: 80, width: 720, height: 600)
  for i in 0...1 {
    b.applyWindow(narrow, i)
    b.move(1, .init(x: 350, y: 180), true)
    b.move(0, .init(x: i == 0 ? 100 : 620, y: 500), true)
    b.storePlacement()
  }
  for frame in [narrow, NSScreen.main!.frame, narrow] {
    for i in 0...1 {
      b.applyWindow(frame, i)
      assert(abs(b.points[0].x / frame.width - (i == 0 ? 100.0 : 620.0) / 720) < 0.003)
    }
  }
  let teamBefore = b.teams
  b.id = 0
  b.teams[0] = Team()
  for _ in 0..<4 { b.hit(target: 1) }
  assert(b.teams[0].energy == [6, 2] && b.teams[0].trust == 0)
  for _ in 0..<4 { b.hit(target: 0) }
  assert(b.teams[0].energy == [2, 6])  // the attacker takes the life back
  b.event(Notification(name: .init("local.tokenboss.prompt")))
  assert(
    b.teams[0].energy == [4, 6] && b.teams[0].trust == 2
      && b.teams[1].energy == teamBefore[1].energy)
  print("Placement and recovery OK")
  var duel = Team(energy: [6, 0], trust: 6)
  duel.strike(1)  // nothing left to take
  assert(duel.energy == [6, 0])
  duel.strike(0)
  assert(duel.energy == [5, 1])
  print("Life steal OK")
  b.teams[0] = Team(energy: [6, 6], trust: 6)
  assert(!b.teams[0].hurt)
  b.teams[0].strike(0)
  assert(b.teams[0].hurt)
  for _ in 0..<3 { b.work(true) }
  b.work(false)
  assert(b.teams[0].energy[0] == 5)
  b.work(true)
  assert(!b.teams[0].hurt)
  print("Work healing OK, mic busy now:", micBusy())
  save("Poses", 420, 360) {
    box(0, 0, 420, 360, 0x23152f)
    for (row, energy) in [6, 1].enumerated() {
      b.teams[0].energy = [energy, energy]
      for ai in 0...1 {
        let x = Double(105 + ai * 210)
        let y = Double(90 + row * 180)
        b.teams[ai] = b.teams[0]
        b.id = ai
        sprite(0, ai, .init(x: x - 42, y: y + 12), true, .ground, 2.1, 10, 0, false, false)
        sprite(1, ai, .init(x: x + 42, y: y), false, .ground, 2.1, 10, 0, false, false)
      }
      label(row == 0 ? "EN FORME" : "ÉPUISÉS", 210, Double(148 + row * 180), 11, lime, true, true)
    }
  }
  b.mode = 1
  b.detect()
  b.sound = false
  b.when = now - 10
  b.lastWhip = -100
  b.turboUntil = 0
  for _ in 0..<4 { b.hit(target: 0) }
  assert(!b.turbo)
  b.hit(target: 1)
  for _ in 0..<4 { b.hit(target: 0) }
  assert(!b.turbo)
  b.hit(target: 0)
  assert(b.turbo)
  assert(b.turboTarget == 0)
  b.turboUntil = 0
  b.lastWhip = -100
  for _ in 0..<5 { b.hit(target: 1) }
  assert(b.turbo && b.turboTarget == 1)  // the AI whipping boosts you the same way
  save("Fouet", 640, 620) {
    box(0, 0, 640, 620, 0x23152f)
    let team = b.teams[b.id]
    b.teams[b.id] = Team(energy: [4, 2], trust: 2)
    for (row, age) in [0.07, 0.2, 0.34].enumerated() {
      let y = 150 + Double(row) * 200
      let pts = [NSPoint(x: 90, y: y), NSPoint(x: 550, y: y)]
      for i in 0...1 { sprite(i, b.id, pts[i], i == 0, .ground, 2, 10, 0, false, false) }
      effects(pts, NSSize(width: 640, height: 620), age, 3 + row, "", false, "", reverse: row == 2)
    }
    b.teams[b.id] = team
  }
  do {  // snow keeps piling up even at zero life, and melts with care
    var team = Team(energy: [0, 6], trust: 6)
    for _ in 0..<40 { team.strike(0) }
    assert(team.energy[0] == 0 && team.snow[0] == Team.snowMax)
    team.cooperate()
    assert(team.snow[0] == Team.snowMax - 8)
    var e = Team()
    e.strike(1)
    e.strike(1)
    assert(e.snow[1] == 2 && e.snow[0] == 0)
    save("Neige", 700, 300) {
      box(0, 0, 700, 300, 0x23152f)
      let saved = b.teams[b.id]
      for (k, level) in [0, 6, 11, 16, 22, 30].enumerated() {
        b.teams[b.id].snow = [level, level]
        sprite(1, b.id, NSPoint(x: 60 + Double(k) * 112, y: 200), true, .ground, 2, 10, 0, false, false)
        sprite(0, b.id, NSPoint(x: 60 + Double(k) * 112, y: 80), true, .ground, 2, 10, 0, false, false)
      }
      b.teams[b.id] = saved
    }
  }
  for (reverse, snow) in [(false, false), (true, false), (false, true), (true, true)] {  // every sound has a body and never clips
    let d = effectData(reverse, lancer(snow ? "neige" : "fouet"))
    let peak = d.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }.map { abs(Int($0)) }.max() ?? 0
    assert(peak > 6000 && peak < 32000)
    assert(snow ? d.count > 30000 : d.count < 10000)
  }
  var last = 0.0
  for n in 1...14 {
    b.combo = n
    assert(b.pace >= last && b.pace <= 3)
    last = b.pace
  }
  b.combo = 2
  assert(b.pace == 1)
  b.combo = 6
  assert(b.pace == 2)
  b.hideShow()
  assert(!b.turbo && b.timer == nil)
  b.hideShow()
  b.id = 0
  print("Turbo speeds up OK")
  b.choose(2)
  assert(b.awakeChoice == 2 && b.awakeAssertion != 0)
  assert(abs(b.awakeEnd!.timeIntervalSinceNow - 3600) < 2)
  b.choose(2)
  assert(b.awakeEnd == nil && b.awakeAssertion == 0 && b.awakeTimer == nil)
  b.choose(6)
  assert(b.awakeEnd == .distantFuture && b.awakeTimer == nil)
  b.setAwake(nil)
  b.stayUntil(Date() - 60)
  assert(b.awakeEnd!.timeIntervalSinceNow > 23 * 3600 && b.awakeChoice == awakeChoices.count)
  b.setAwake(nil)
  print("Awake durations OK")
  let page = b.awakePage
  b.showTab(1)
  assert(b.ui.isHidden && !page.isHidden)
  for (i, chip) in page.chips.enumerated() {
    chip.performClick(nil)
    assert(b.awakeChoice == i && b.awakeAssertion != 0)
  }
  page.master.performClick(nil)
  assert(b.awakeEnd == nil)
  page.until.performClick(nil)
  assert(!page.picker.isHidden && !page.confirm.isHidden)
  page.confirm.performClick(nil)
  assert(b.awakeChoice == awakeChoices.count && page.picker.isHidden)
  b.setAwake(nil)
  let floorBefore = b.batteryFloor
  for _ in 0..<4 { page.floor.performClick(nil) }
  assert(b.batteryFloor == floorBefore)
  page.display.performClick(nil)
  page.display.performClick(nil)
  page.lid.performClick(nil)
  assert(b.awakeChoice == 4 && prefs.bool(forKey: "lidMode"))
  b.setAwake(nil)
  prefs.set(false, forKey: "lidMode")
  b.tabs[0].performClick(nil)
  assert(!b.ui.isHidden && page.isHidden)
  print("Every Éveil button OK")
  // The cog: the update button lives inside, a dot on the cog says when something is ready.
  assert(b.settings.isHidden)
  b.showSettings(true)
  assert(b.updateKey.isDescendant(of: b.settings))
  b.showUpdate("Nouvelle version : installer", ready: true)
  assert(!b.settings.isHidden && b.gearKey.active && b.gearKey.badge)
  assert(b.tabs.allSatisfy { !$0.active })  // no tab looks selected while the cog is open
  // The legend can be hidden while the shortcuts keep their state.
  prefs.set(true, forKey: "hintHidden")
  assert(!showHints && b.shift == 28)
  b.toggleHint()
  assert(!prefs.bool(forKey: "hintHidden"))
  // Christmas from 1 Dec to 6 Jan, by this Mac's calendar.
  func day(_ m: Int, _ d: Int) -> Date { Calendar.current.date(from: DateComponents(year: 2026, month: m, day: d))! }
  assert(season(day(12, 24)) == "noel" && season(day(1, 6)) == "noel" && season(day(1, 7)) == nil && season(day(7, 14)) == nil)
  // Every line of the settings, drawn at full height, then used.
  let page2 = b.settings!, size = page2.frame.size
  b.settings.rebuild()
  page2.setFrameSize(NSSize(width: 380, height: page2.scroll.documentView!.frame.height + 88))
  page2.scroll.setFrameSize(NSSize(width: 380, height: page2.frame.height - 88))
  let sheet = page2.bitmapImageRepForCachingDisplay(in: page2.bounds)!
  page2.cacheDisplay(in: page2.bounds, to: sheet)
  try! sheet.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Reglages.png"))
  page2.setFrameSize(size)
  page2.scroll.setFrameSize(NSSize(width: 380, height: size.height - 88))
  func press(_ titre: String) -> String {
    let i = page2.rows.firstIndex { $0.reglage.titre == titre }!
    page2.rows[i].key.performClick(nil)
    return page2.rows[i].key.title
  }
  let sounded = b.sound
  assert(press("Son") == (sounded ? "OFF" : "ON") && press("Son") == (sounded ? "ON" : "OFF") && b.sound == sounded)
  assert(press("Décor de saison") == "OFF" && !christmas && press("Décor de saison") == "ON")
  if !macReducesMotion {
    assert(press("Effets réduits") == "ON" && effetsReduits && press("Effets réduits") == "OFF" && !effetsReduits)
  }
  assert(press("Barre des raccourcis") == "OFF" && !showHints && press("Barre des raccourcis") == "ON" && showHints)
  let throwRow = page2.rows.first { $0.reglage.titre == "Ce que tu lances" }!
  throwRow.reglage.choix()[0].1()
  page2.refresh()
  assert(monLancer.id == "fouet" && throwRow.key.title == "Fouet  ▾")
  throwRow.reglage.choix()[1].1()
  assert(monLancer.id == "neige")
  prefs.removeObject(forKey: "lancer")
  // Auto-clickers: a steady or inhumanly fast rhythm is flagged, a human one is not.
  let steady = (0..<30).map { Double($0) * 0.1 }
  let fast = (0..<30).map { Double($0) * 0.04 }
  var human = [Double](), at = 0.0
  for i in 0..<30 { at += 0.14 + Double((i * 7) % 9) * 0.012; human.append(at) }
  assert(isRobotic(steady) && isRobotic(fast) && !isRobotic(human) && !isRobotic(Array(steady.prefix(10))))
  assert(shortcutsOn && b.refs.count == 5)
  b.toggleShortcuts()  // off: nothing is bound, no legend, the rows below move up
  assert(!shortcutsOn && b.refs.isEmpty && !b.hint.text.isVisible && b.shift == 28)
  assert(b.lower.allSatisfy { abs($0.0.frame.minY - ($0.1 - 28)) < 0.5 })
  b.toggleShortcuts()
  assert(shortcutsOn && b.refs.count == 5 && b.shift == 0)
  b.settings.ideaField.stringValue = "a"
  b.sendIdea()
  assert(b.settings.note.contains("quelques mots"))  // too short: nothing is sent
  b.showUpdate("Mettre à jour")
  b.tabs[1].performClick(nil)
  assert(b.settings.isHidden && !b.gearKey.badge)  // choosing a page closes it
  b.tabs[0].performClick(nil)
  let was = b.sleepWhenDone
  b.awakePage.finish.performClick(nil)
  assert(b.sleepWhenDone != was && b.awakePage.finish.active == b.sleepWhenDone)
  b.awakePage.finish.performClick(nil)
  testPerso()
  testBattery()
  b.teams[0] = Team()  // the pictures below start with a healthy Claude
  // Each kind of score counts once, and the third tab shows them.
  let keys = ["scoreWhips", "scoreWhipped", "scoreKind"], kept = keys.map { prefs.integer(forKey: $0) }
  tallyAllowed = true
  keys.forEach { tally($0) }
  assert(keys.map { prefs.integer(forKey: $0) } == kept.map { $0 + 1 })
  tallyAllowed = false
  for (key, value) in zip(keys, kept) { prefs.set(value, forKey: key) }
  // The ranking, with a stand-in server: nothing is sent before joining.
  let realCall = boardCall, keptName = prefs.string(forKey: "boardName"), keptOwner = prefs.string(forKey: "boardOwner")
  prefs.removeObject(forKey: "boardName")
  var calls = [String](), online = true
  boardCall = { name, _, done in
    calls.append(name)
    let rows = "[{\"pseudo\":\"Léa\\nX\",\"whips\":9,\"whipped\":1,\"kind\":2,\"streak\":3}]"
    done(online ? 200 : 0, Data(rows.replacingOccurrences(of: "}]", with: ",\"avatar\":{\"tete\":5}}]").utf8))
  }
  b.showTab(2)
  assert(calls == ["leaderboard"])  // the ranking can be read without taking part
  calls = []
  assert(b.scorePage.key.title == "Créer mon perso")
  b.scorePage.join("Sans perso")
  assert(calls.isEmpty && b.scorePage.pseudo == nil)  // no character of their own, no entry
  b.scorePage.card.couleurs = ["tenue": "#00ff00"]
  b.scorePage.join("  ")
  assert(calls.isEmpty && b.scorePage.pseudo == nil)
  b.scorePage.join("Testeur avec un nom beaucoup trop long")
  assert(calls == ["push_score", "leaderboard"] && b.scorePage.pseudo?.count == 20 && b.scorePage.ranks[0].pseudo == "Léa X")
  online = false
  b.scorePage.leave()
  assert(b.scorePage.pseudo != nil)  // not deleted online: still a participant
  online = true
  b.scorePage.leave()
  assert(b.scorePage.pseudo == nil && b.scorePage.ranks.count == 1)  // others stay visible
  // The mega clap: nothing without joining; alone, no show; two Macs at once, the show.
  megaDelay = 0
  calls = []
  megaClap(b.scorePage)
  assert(calls.isEmpty)
  prefs.set("Testeur", forKey: "boardName")
  var allies = "[{\"pseudo\":\"Léa\"}]"
  boardCall = { name, _, done in
    calls.append(name)
    done(200, Data((name == "clap" ? "\"2026-12-17T19:00:00+00:00\"" : allies).utf8))
  }
  megaSent = -10
  megaClap(b.scorePage)
  spin(0.2)
  assert(calls == ["clap", "coalition"] && megaWindow == nil)
  megaClap(b.scorePage)  // too soon after the last one
  assert(calls.count == 2)
  allies = "[{\"pseudo\":\"Léa\",\"avatar\":{\"tete\":5}},{\"pseudo\":\"Sam\"}]"
  megaSent = -10
  megaClap(b.scorePage)
  spin(0.3)
  assert(megaWindow != nil)
  megaWindow?.close()
  megaWindow = nil
  prefs.removeObject(forKey: "boardName")
  let outfits: [(String, String)] = [("Ethan", "#00aa66"), ("Léa", "#ff8800"), ("Sam", "#3366ff"), ("Nino", "#dddddd")]
  let crew: [Ally] = outfits.map { Ally(pseudo: $0.0, avatar: Perso(couleurs: ["tenue": $0.1])) }
  let show = MegaView(NSRect(x: 0, y: 0, width: 1440, height: 900), crew)
  show.age = 0.95
  save("MegaClap", 1440, 900) { show.draw(show.bounds) }
  // The boss fight: the rules first, then whole fights against a stand-in server.
  assert(Rules.attacks.count == 10 && Rules.start(9) + 0.8 + Rules.window(9) < Rules.length)
  func rhythm(_ rate: Double, through: Bool) -> [Clap] {
    var out = [Clap]()
    for n in 1...2 {
      var t = 0.0
      while t < Rules.length {
        if through || Rules.striking(t) == nil { out.append(Clap(n: n, t: t + Double(n) * 0.05)) }
        t += 1 / rate
      }
    }
    return out
  }
  func replay(_ claps: [Clap], _ upTo: Double = Rules.length) -> Standing { standing(claps, ids: [1, 2], count: 2, upTo: upTo) }
  assert(replay(rhythm(3, through: false)).ko != nil)  // a steady pace that rests during attacks wins
  assert(replay([Clap(n: 1, t: 1), Clap(n: 1, t: Rules.start(0) + 1.0)], 5).hp == Rules.perPlayer * 2)  // a clap during a shield heals Claude
  assert((replay([Clap(n: 1, t: 1), Clap(n: 1, t: Rules.start(0) + 1.0)], 5).lives[1] ?? 0) >= (replay([Clap(n: 1, t: 1)], 5).lives[1] ?? 0))  // and costs the player nothing
  // Speed decides: both players clicking at a given rate, outside the shields.
  func clicks(_ rate: Double, players: [Int] = [1, 2]) -> [Clap] {
    var out = [Clap]()
    for n in players {
      var t = 0.05 * Double(n)
      while t < Rules.length { if Rules.striking(t) == nil { out.append(Clap(n: n, t: t)) }; t += 1 / rate }
    }
    return out
  }
  assert(replay(clicks(5)).ko != nil && replay(clicks(4)).ko != nil && replay(clicks(3)).ko != nil)  // fast clicks win
  assert(replay(clicks(2)).ko == nil && replay(clicks(1)).ko == nil && replay(clicks(0.33)).ko == nil)  // slow ones never do
  assert(replay(clicks(5), 6).hp < replay(clicks(2), 6).hp)  // and the faster, the harder it hurts
  assert(replay(clicks(5, players: [1])).ko != nil && replay(clicks(3, players: [1])).ko == nil)  // a lone fast clicker can carry a silent mate
  assert(replay(clicks(0.33)).lives[1] ?? 1 <= 0)  // one click every 3 s: knocked out
  assert(replay(clicks(5), 3.2).combos[1] ?? 0 >= 4)  // on a roll: the combo shows
  let silence = replay([])
  assert(silence.hp == Rules.perPlayer * 2 && silence.wipe != nil)  // nobody clapping: Claude knocks everyone out
  assert(replay([Clap(n: 1, t: 1), Clap(n: 1, t: 1.05)], 5).hp == Rules.perPlayer * 2 - 1)  // too close together: one clap
  assert(lastMove(1, 5.0, [Clap(n: 1, t: 4.8)], 1)?.age ?? 9 < 0.3 && lastMove(1, 6.0, [Clap(n: 1, t: 4.8)], 1) == nil)
  assert(lastMove(2, 5.0, [Clap(n: 2, t: 4.1)], 1) != nil && lastMove(2, 5.0, [Clap(n: 2, t: 3.4)], 1) == nil && lastMove(2, 5.0, [Clap(n: 2, t: 4.4)], 1) == nil)  // the others come 0.8 s late
  var lone = [Clap]()
  var tc = 0.0
  while tc < Rules.length { if Rules.striking(tc) == nil { lone.append(Clap(n: 1, t: tc)) }; tc += 0.7 }
  let carried = replay(lone)
  assert(carried.ko == nil && (carried.lives[1] ?? 0) > 0 && (carried.lives[2] ?? 1) <= 0)  // the one who stays silent falls alone
  assert(abs(abs((serverTime("2026-12-17T21:49:37.500000+00:00") ?? 0) - (serverTime("2026-12-17T21:49:37+00:00") ?? 9)) - 0.5) < 0.001)
  let keptFight = ["bond", "bossWins", "bossFights"].map { prefs.integer(forKey: $0) }, keptTeam = b.teams[0]
  let smart = rhythm(3, through: false), pair = Array(crew.prefix(2))
  var fightCalls = [String]()
  var answer = ""
  boardCall = { name, _, done in
    fightCalls.append(name)
    done(answer.isEmpty ? 0 : 200, Data(answer.utf8))
  }
  answer = "[" + smart.map { "{\"n\":\($0.n),\"t\":\($0.t + Rules.offset),\"mine\":\($0.n == 1),\"pseudo\":\"\($0.n == 1 ? "Ethan" : "Léa")\"}" }.joined(separator: ",") + "]"
  let won = Fight(t0: "2026-12-17T21:49:37+00:00", start: now - 30, allies: pair, owner: "x")
  won.tick()
  assert(fightCalls == ["fight_claps"] && won.outcome == true && won.players == 2)
  assert(["bond", "bossWins", "bossFights"].map { prefs.integer(forKey: $0) } == keptFight.map { $0 + 1 })
  answer = "[]"
  let lost = Fight(t0: "2026-12-17T21:49:37+00:00", start: now - 30, allies: pair, owner: "x")
  lost.tick()
  assert(lost.outcome == false && prefs.integer(forKey: "bond") == keptFight[0] + 1)  // no reward for a defeat
  answer = ""
  let dropped = Fight(t0: "2026-12-17T21:49:37+00:00", start: now - 40, allies: pair, owner: "x")
  dropped.tick()
  assert(dropped.cancelled && dropped.outcome == nil)
  frozen = 1e7
  let live = Fight(t0: "2026-12-17T21:49:37+00:00", start: now - 8.1, allies: crew, owner: "x")
  live.rows = smart.filter { $0.t < 5 }.map { Clap(n: $0.n, t: $0.t) }  // only the first two are clapping: the others get hit
  live.nOf = ["Ethan": 1, "Léa": 2]
  live.myN = 1
  live.players = 4
  let arena = FightView(NSRect(x: 0, y: 0, width: 1440, height: 900), live)
  save("Fight1", 1440, 900) { arena.draw(arena.bounds) }
  save("Fight3", 1440, 900) { live.start = now - 9.4; arena.draw(arena.bounds) }  // a lash has just landed
  let leaver = Fight(t0: "2026-12-17T21:49:37+00:00", start: now - 5, allies: pair, owner: "x")
  leaver.leave()
  assert(leaver.left && leaver.finished && leaver.outcome == nil)
  leaver.clap(owner: "x")
  assert(leaver.mine.isEmpty)  // no more claps once out
  live.start = now - 8.1
  live.finish(true)
  save("Fight4", 1440, 900) { live.ended = now - 1.6; arena.draw(arena.bounds) }  // the final leap and the flattened Claude
  live.ended = now - 3.8
  save("Fight2", 1440, 900) { arena.draw(arena.bounds) }
  frozen = nil
  for (key, value) in zip(["bond", "bossWins", "bossFights"], keptFight) { prefs.set(value, forKey: key) }
  b.teams[0] = keptTeam
  // Flights: a long fall goes by parachute, a climb by rockets, a tiny move not at all.
  let rest = b.points[1]
  b.fly(1, from: NSPoint(x: rest.x, y: rest.y - 300))
  assert(b.glide[1]?.chute == true && abs(b.shown(1).y - (rest.y - 300)) < 1)
  b.glide[1]!.start = now - 100
  assert(abs(b.shown(1).x - rest.x) < 0.01 && abs(b.shown(1).y - rest.y) < 0.01)
  b.flightTick()
  assert(b.glide[1] == nil && now - b.landed[1] < 1)
  b.fly(1, from: NSPoint(x: rest.x, y: rest.y + 120))
  assert(b.glide[1]?.rocket == true && b.glide[1]?.chute == false)
  b.glide = [nil, nil]
  b.fly(1, from: NSPoint(x: rest.x, y: rest.y - 20))
  assert(b.glide[1] == nil)
  b.landed = [-10, -10]
  b.glideTimer?.invalidate()
  b.glideTimer = nil
  b.layoutPlayers()
  save("Vol", 440, 330) {
    box(0, 0, 440, 330, 0x23152f)
    sprite(1, 0, NSPoint(x: 80, y: 130), true, .held, 1, 10, 0, false, false, muted: false)
    parachute(80, 130 - 44, 4)
    sprite(0, 0, NSPoint(x: 220, y: 130), true, .held, 1, 10, 0, false, false, muted: false)
    for x in [211.0, 229] { flames(x, 159, 1, 1) }
    sprite(1, 0, NSPoint(x: 360, y: 130), true, .seat, 1, 10, 0, false, false, muted: false)
    sprite(1, 0, NSPoint(x: 80, y: 250), true, .ground, 1, 10, 0, false, false, muted: false)
    dust(80, 293, 0.2)
    sprite(0, 0, NSPoint(x: 280, y: 250), true, .ground, 1, 0.3, 1, false, false, muted: false, reverse: false)
    burst(NSPoint(x: 280, y: 250), 0.3, gold, 8)
  }
  boardCall = realCall
  b.scorePage.card = Perso()
  prefs.set(keptName, forKey: "boardName")
  prefs.set(keptOwner, forKey: "boardOwner")
  b.scorePage.category = 0
  b.scorePage.weekly = false
  b.scorePage.ranks = [("Léa", 120, 4, "#00ff00"), ("Sam", 12, 44, "#ff8800"), ("Nino", 40, 7, "#3366ff"), ("Zoé", 1, 1, "#ffffff")].map {
    Rank(pseudo: $0.0, whips: $0.1, whipped: $0.2, kind: 2, streak: 9, avatar: Perso(couleurs: ["tenue": $0.3]))
  }
  assert(b.scorePage.standing.map(\.pseudo) == ["Léa", "Nino", "Sam", "Zoé"])
  b.scorePage.bar[1].performClick(nil)
  assert(b.scorePage.standing.first?.pseudo == "Sam")
  b.scorePage.pick(0)
  // Someone still at zero is listed too; a heal with nothing to heal does not count.
  b.scorePage.ranks.append(Rank(pseudo: "Nul", whips: 0, whipped: 0, kind: 0, streak: 0))
  assert(b.scorePage.standing.last?.pseudo == "Nul")
  b.scorePage.ranks.removeLast()
  // Monday starts a new week; last week's scores count as nothing.
  let day = ISO8601DateFormatter()
  assert(currentWeek(day.date(from: "2026-12-20T22:59:00Z")!) == "2026-W51")  // Sunday 23:59 in Paris
  assert(currentWeek(day.date(from: "2026-12-20T23:00:00Z")!) == "2026-W52")
  var old = Rank(pseudo: "Vieux", whips: 500, whipped: 0, kind: 0, streak: 0, week: Week(id: "2026-W01", whips: 9, whipped: 0, kind: 0, streak: 0))
  assert(old.thisWeek.whips == 0)
  old.week?.id = currentWeek()
  assert(old.thisWeek.whips == 9)
  b.scorePage.spans[0].performClick(nil)
  assert(b.scorePage.weekly)
  b.scorePage.ranks = b.scorePage.ranks.map { var r = $0; r.week = Week(id: currentWeek(), whips: r.whips / 2, whipped: 1, kind: 1, streak: 3); return r }
  let cares = prefs.integer(forKey: "scoreKind")
  tallyAllowed = true
  var full = Team()
  full.cooperate()
  tallyCare(full, visible: true)
  assert(prefs.integer(forKey: "scoreKind") == cares)
  var hurt = Team()
  hurt.strike(0)
  tallyCare(hurt, visible: true)
  assert(prefs.integer(forKey: "scoreKind") == cares + 1)
  tallyAllowed = false
  prefs.set(cares, forKey: "scoreKind")
  assert(!b.scorePage.isHidden && b.ui.isHidden && b.awakePage.isHidden && b.tabs.count == 3)
  frozen = 1e7
  b.scorePage.emoteStart = now - 0.9
  b.scorePage.danceVariant = 0
  let board = b.scorePage.bitmapImageRepForCachingDisplay(in: b.scorePage.bounds)!
  b.scorePage.cacheDisplay(in: b.scorePage.bounds, to: board)
  try! board.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Score.png"))
  // A newcomer takes a place on the podium: found once, animated for a few seconds.
  let top3: [String] = b.scorePage.standing.prefix(3).map(\.pseudo)
  let podKey = "podium.\(b.scorePage.category).\(b.scorePage.weekly)"
  prefs.set([top3[0], top3[1], "Ancien"], forKey: podKey)
  b.scorePage.show("x")
  assert(b.scorePage.usurp?.newcomer == top3[2] && b.scorePage.usurp?.fallen == "Ancien" && b.scorePage.usurp?.place == 2)
  b.scorePage.usurp = nil
  b.scorePage.show("x")
  assert(b.scorePage.usurp == nil)  // the new podium is now the reference: nothing to announce
  b.scorePage.usurp = Usurp(place: 0, newcomer: top3[0], fallen: top3[2], start: now - 1.0)
  b.scorePage.emoteStart = now - 0.3
  let stage2 = b.scorePage.bitmapImageRepForCachingDisplay(in: b.scorePage.bounds)!
  b.scorePage.cacheDisplay(in: b.scorePage.bounds, to: stage2)
  try! stage2.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Podium.png"))
  b.scorePage.usurp = nil
  for (n, delay, variant) in [("Danse1", 0.8, 0), ("Danse2", 1.0, 1), ("Danse3", 1.35, 0), ("Danse4", 1.5, 1)] {
    b.scorePage.danceVariant = variant
    b.scorePage.emoteStart = now - delay
    let frame = b.scorePage.bitmapImageRepForCachingDisplay(in: b.scorePage.bounds)!
    b.scorePage.cacheDisplay(in: b.scorePage.bounds, to: frame)
    try! frame.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: n + ".png"))
  }
  b.scorePage.emoteStart = -100
  frozen = nil
  print("Scores OK")
  b.showTab(1)
  b.toggle()
  b.toggle()
  b.toggle()
  assert(!b.awakePage.isHidden && b.ui.isHidden)
  b.toggle()
  b.showTab(0)
  print("Menu reopens on the last tab OK")
  b.visible = true
  b.detect()
  let before = b.points
  for (name, value) in [("Petit", 0.5), ("Moyen", 1.0), ("Grand", 1.6)] {
    b.sizer.doubleValue = value
    b.sizer.sendAction(b.sizer.action, to: b.sizer.target)
    let size = (name, value)
    assert(abs(zoom - value) < 0.001)
    for n in 0...1 {
      let w = b.players[n]
      assert(abs(w.frame.width - 84 * size.1) < 1.5)
      assert(abs(w.contentView!.bounds.width - 84) < 1.5)
      assert(abs(w.frame.midX - b.area.minX - b.points[n].x) < 1.5)
    }
    frozen = 1e7
    defer { frozen = nil }
    save("Taille-" + size.0, 420, 240) {
      box(0, 0, 420, 240, 0x23152f)
      let g = NSGraphicsContext.current!.cgContext
      g.scaleBy(x: zoom, y: zoom)
      effects(
        [NSPoint(x: 70 / zoom, y: 190 / zoom), NSPoint(x: 340 / zoom, y: 190 / zoom)],
        NSSize(width: 420 / zoom, height: 240 / zoom), 10, 0, "", false, "work")
      let v = b.players[0].contentView!
      g.saveGState()
      g.translateBy(x: 70 / zoom - 42, y: 190 / zoom - 47)
      v.draw(v.bounds)
      g.restoreGState()
    }
  }
  b.sizer.doubleValue = 1.27
  assert(abs(b.sizer.doubleValue - 1.3) < 0.001)  // snaps to a notch
  b.setSize(1)
  assert(before.count == b.points.count)
  print("Character size OK")
  b.hint.dismissed = false
  let bar = NSPoint(x: b.area.maxX - 271, y: b.area.maxY - b.floorY + 3)
  for x in [40.0, 600, b.area.width - 250, b.area.width - 40] {
    b.move(0, NSPoint(x: x, y: b.area.height), true)
    assert(b.hint.text.frame.origin == bar)
    let w = b.players[0].frame
    assert(!w.intersects(b.hint.text.frame) && !w.intersects(b.hint.close.frame))
  }
  print("Shortcut bar fixed bottom-right OK")
  b.move(1, NSPoint(x: b.area.width - 60, y: b.area.height), true)
  let lifted = b.points[1].y
  assert(lifted < b.floorY - b.foot(1) - 10)
  b.hint.dismiss()
  assert(abs(b.points[1].y - (b.floorY - b.foot(1))) <= 1)  // drops to the floor
  b.settle { b.hint.dismissed = false }
  assert(abs(b.points[1].y - lifted) <= 1)  // and back on top of the bar
  print("Character follows the bar OK")
  b.visible = true
  for mode in 0...3 {
    b.mode = mode
    for outside in ["safari com.apple.safari", "finder"] {
      testFront = outside
      b.activity = "work"
      b.until = now + 60
      b.detect()
      assert(!b.panel.isVisible && b.players.allSatisfy { !$0.isVisible } && b.watch == nil)
      assert(!b.hint.text.isVisible)
    }
  }
  b.activity = ""
  testFront = "claude"
  b.mode = 1
  b.detect()
  assert(b.panel.isVisible && b.panel.alphaValue == 0)
  print("Hidden outside AI apps OK")
  // Run the root script unprivileged with a fake pmset: sleep must be restored in every exit case.
  let me = ProcessInfo.processInfo.processIdentifier
  let log = NSTemporaryDirectory() + "tokenboss.pmset.\(me).log"
  defer { try? FileManager.default.removeItem(atPath: log) }
  let flag = NSTemporaryDirectory() + "tokenboss.lid.test.\(me)"
  func runWatch(_ pid: Int32, _ seconds: Int, _ battery: String, flagPresent: Bool) -> [String] {
    try? FileManager.default.removeItem(atPath: log)
    if flagPresent {
      let end = Int(Date().timeIntervalSince1970) + seconds
      try! "\(end) 20\n".write(toFile: flag, atomically: true, encoding: .utf8)
    } else {
      try? FileManager.default.removeItem(atPath: flag)
    }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    // $5 is the value in: sudo -n /usr/bin/pmset -a disablesleep N
    let fake = "pmset() { echo '\(battery)'; }\nsudo() { echo $5 >> \(log); }\n"
    p.arguments = ["-c", fake + lidWatch, "x", "\(pid)", flag]
    try! p.run()
    p.waitUntilExit()
    assert(!FileManager.default.fileExists(atPath: flag))
    return ((try? String(contentsOfFile: log, encoding: .utf8)) ?? "").split(separator: "\n").map(
      String.init)
  }
  let ac = "AC Power; 80%; charging"
  assert(runWatch(me, 600, ac, flagPresent: false) == ["1", "0"])
  assert(runWatch(999_999, 600, ac, flagPresent: true) == ["1", "0"])
  assert(runWatch(me, 1, ac, flagPresent: true) == ["1", "0"])
  assert(runWatch(me, 600, "Battery; 15%; discharging;", flagPresent: true) == ["1", "0"])
  // Without the rule, sudo refuses: the watchdog must say so and leave nothing behind.
  let refused = Process()
  refused.executableURL = URL(fileURLWithPath: "/bin/sh")
  FileManager.default.createFile(atPath: flag, contents: nil)
  refused.arguments = ["-c", "sudo() { return 1; }\n" + lidWatch, "x", "\(me)", flag]
  try! refused.run()
  refused.waitUntilExit()
  assert(refused.terminationStatus == 3 && !FileManager.default.fileExists(atPath: flag))
  assert(sudoersRule("a b") == nil && sudoersRule("x\nALL") == nil && sudoersRule("") == nil)
  assert(sudoersRule("alice")!.hasPrefix("alice ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0,"))
  print("Lid mode restores sleep OK")
}

// Launch through Launch Services to inspect authorization under the actual bundle identity.
func audioCheck() {
  let state = AVCaptureDevice.authorizationStatus(for: .audio)
  if state == .notDetermined && CommandLine.arguments.contains("--ask-mic") {
    NSApp.activate(ignoringOtherApps: true)
    AVCaptureDevice.requestAccess(for: .audio) { _ in DispatchQueue.main.async { audioCheck() } }
    return
  }
  func finish(_ result: String) {
    b.stop()
    let report = "authorization=\(state.rawValue) \(result)\n"
    try? report.write(
      to: Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(
        "audio-test.txt"), atomically: true, encoding: .utf8)
    NSApp.terminate(nil)
  }
  guard state == .authorized else {
    finish("mic not started")
    return
  }
  b.mode = 1
  b.sound = false
  b.update()
  b.micro()
  let cpu = clock()
  let started = now
  DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
    let load = 100 * Double(clock() - cpu) / Double(CLOCKS_PER_SEC) / (now - started)
    let engine = b.mic
    let captured = b.listening && b.meterTime > 0
    b.activity = "work"
    b.until = now + 90
    b.command(1)
    let off = b.mic == nil && engine?.isRunning == false && b.timer == nil
    b.command(1)
    finish("CPU=\(load) capture=\(captured) stoppedAndIdle=\(off) remainsOff=\(!b.listening)")
  }
}

func testClaudeFinished() {
  let now = Date()
  let f = ISO8601DateFormatter()
  f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  func line(_ type: String, _ ago: Double, _ message: String) -> String {
    "{\"type\":\"\(type)\",\"timestamp\":\"\(f.string(from: now - ago))\",\"message\":\(message)}"
  }
  let done = line("assistant", 400, "{\"stop_reason\":\"end_turn\"}")
  let tool = line("assistant", 400, "{\"stop_reason\":\"tool_use\"}")
  let prompt = line("user", 10, "{\"content\":\"salut\"}")
  let result = line("user", 10, "{\"content\":[{\"type\":\"tool_result\",\"content\":\"[Request interrupted\"}]}")
  let stopped = line("user", 400, "{\"content\":[{\"type\":\"text\",\"text\":\"[Request interrupted by user]\"}]}")
  let noise = "{\"type\":\"cost-state\"}\n{broken"
  assert(turnState(done + "\n" + noise)!.done)
  assert(!turnState(done + "\n" + prompt)!.done)
  assert(!turnState(tool)!.done && !turnState(result)!.done)
  assert(turnState(stopped)!.done && turnState(noise) == nil)
  let root = FileManager.default.temporaryDirectory.appendingPathComponent("tb-\(UUID().uuidString)")
  try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: root) }
  try! done.write(to: root.appendingPathComponent("a.jsonl"), atomically: true, encoding: .utf8)
  // A very long last line (a screenshot) must still be read.
  let huge = line("user", 10, "{\"content\":\"\(String(repeating: "x", count: 600_000))\"}")
  try! (done + "\n" + huge).write(to: root.appendingPathComponent("b.jsonl"), atomically: true, encoding: .utf8)
  let turns = claudeTurns(since: now - 3600, root: root)
  assert(turns.count == 2 && turns.filter(\.done).count == 1)
  let armed = now - 900
  let finished: [Turn] = [(true, now - 400)]
  assert(claudeFinished(finished, armed: armed, sawBusy: false, now: now))
  assert(!claudeFinished(turns, armed: armed, sawBusy: true, now: now))  // one still runs
  assert(!claudeFinished([(true, now - 30)], armed: armed, sawBusy: true, now: now))  // too fresh
  assert(!claudeFinished([(true, now - 1200)], armed: armed, sawBusy: false, now: now))  // old news
  assert(!claudeFinished([], armed: armed, sawBusy: true, now: now))
  assert(claudeFinished(finished + [(false, now - 2000)], armed: armed, sawBusy: true, now: now))
  print("Sleep when Claude is done OK")
}

func spin(_ seconds: Double) { RunLoop.main.run(until: Date() + seconds) }
func logLine(_ type: String, _ message: String) -> String {
  let f = ISO8601DateFormatter()
  f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  return "{\"type\":\"\(type)\",\"timestamp\":\"\(f.string(from: Date()))\",\"message\":\(message)}\n"
}
// The app's own timer and decision, on a fake session; only the last "sleep" call is replaced.
func testSleepEndToEnd() {
  let shell = "/bin/zsh -c source /u/.claude/shell-snapshots/s.sh"
  assert(hasClaudeCommand("  10 1 0.0 00:12 \(shell)"))
  assert(!hasClaudeCommand("  10 1 0.0 03:10:00 \(shell)"))  // an idle server, after an hour
  assert(hasClaudeCommand("  10 1 0.0 03:10:00 \(shell)\n  11 10 180.0 03:09:00 blender -b"))  // a long render
  assert(!hasClaudeCommand("  10 1 90.0 00:12 /bin/zsh -l"))
  let realScreen = screenHeld
  screenHeld = { false }
  let real = (claudeProjects, checkEvery, quietBeforeSleep, commandRunning, userAway, putToSleep, sleepDelay, noteFile)
  let root = FileManager.default.temporaryDirectory.appendingPathComponent("tb-e2e-\(UUID().uuidString)")
  try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  noteFile = root.appendingPathComponent("log.txt")
  watchInTests = true
  defer {
    (claudeProjects, checkEvery, quietBeforeSleep, commandRunning, userAway, putToSleep, sleepDelay, noteFile) = real
    screenHeld = realScreen
    watchInTests = false
    try? FileManager.default.removeItem(at: root)
  }
  // First on this Mac's real sessions: Claude is running this very test, or was just now.
  checkEvery = 1
  putToSleep = {}
  b.choose(2)
  spin(2)
  print("Sessions réelles : Claude travaille =", b.claudeBusy, "| commande en cours =", commandRunning())
  b.setAwake(nil)

  var slept = 0, command = false, away = true
  claudeProjects = root
  quietBeforeSleep = 2
  sleepDelay = 0.2
  commandRunning = { command }
  userAway = { away }
  putToSleep = { slept += 1 }
  let file = root.appendingPathComponent("s.jsonl")
  func write(_ text: String) { try! text.write(to: file, atomically: true, encoding: .utf8) }
  let working = logLine("assistant", "{\"stop_reason\":\"tool_use\"}")
  write(working)
  b.choose(5)
  spin(3.5)
  assert(b.awakeEnd != nil && b.claudeBusy && slept == 0)  // working: stays awake
  command = true
  write(working + logLine("assistant", "{\"stop_reason\":\"end_turn\"}"))
  spin(4)
  assert(b.awakeEnd != nil && slept == 0)  // reply over but a command still runs
  command = false
  spin(2)
  assert(b.awakeEnd == nil && b.claudeTimer == nil && slept == 1 && b.finishedAt != nil)
  // Same ending with someone at the Mac: normal sleep rules return, nothing is forced.
  away = false
  write(working)
  b.choose(5)
  spin(1.5)
  write(working + logLine("assistant", "{\"stop_reason\":\"end_turn\"}"))
  spin(5)
  assert(b.awakeEnd == nil && slept == 1)
  assert((try! String(contentsOf: noteFile, encoding: .utf8)).contains("mise en veille"))
  print("Sleep end to end OK")
}

func testMonitor() {
  let root = FileManager.default.temporaryDirectory.appendingPathComponent("tb-mon-\(UUID().uuidString)")
  try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  let real = (settleDelay, announceEnd)
  let realCommand = commandRunning
  var command = false
  commandRunning = { command }
  var alerts = [String]()
  settleDelay = 1
  announceEnd = { alerts.append($0) }
  defer {
    (settleDelay, announceEnd) = real
    commandRunning = realCommand
    try? FileManager.default.removeItem(at: root)
  }
  let file = root.appendingPathComponent("s.jsonl")
  func write(_ text: String) { try! text.write(to: file, atomically: false, encoding: .utf8) }
  let m = ClaudeMonitor()
  m.start(root)
  assert(m.state == .idle && m.badge.text.isEmpty)
  write(logLine("user", "{\"content\":\"salut\"}"))
  spin(8)
  assert(m.state == .working && m.badge.text.contains("min"), "\(m.state) \(m.badge.text)")
  write(logLine("assistant", "{\"stop_reason\":\"tool_use\",\"content\":[{\"type\":\"tool_use\",\"name\":\"AskUserQuestion\"}]}"))
  spin(8)
  assert(m.state == .waiting && alerts.isEmpty)
  write(logLine("assistant", "{\"stop_reason\":\"end_turn\"}"))
  spin(9)
  assert(m.state == .done && alerts.count == 1)
  spin(2)
  assert(alerts.count == 1)
  // The reply is over but a command goes on: still working, no alert yet.
  var ended = 0
  m.finished = { ended += 1 }
  command = true
  write(logLine("user", "{\"content\":\"lance le rendu\"}") + logLine("assistant", "{\"stop_reason\":\"end_turn\"}"))
  spin(8)
  assert(m.state == .working && alerts.count == 1 && m.badge.text.contains("min"))
  command = false
  m.evaluate()
  spin(3)
  assert(m.state == .done && alerts.count == 2 && ended == 1)
  m.stop()
  assert(timeLeft(120, [60, 300, 600, 900]) == 480 && timeLeft(700, [60, 300, 600, 900]) == nil)
  let asked = logLine("user", "{\"content\":\"salut\"}")
  assert(promptTime(asked + logLine("user", "{\"content\":[{\"type\":\"tool_result\"}]}")) == promptTime(asked))
  let old = "{\"type\":\"user\",\"timestamp\":\"2026-12-16T10:00:00.000Z\",\"message\":{\"content\":\"a\"}}\n{\"type\":\"assistant\",\"timestamp\":\"2026-12-16T10:05:00.000Z\",\"message\":{\"stop_reason\":\"end_turn\"}}"
  assert(taskDurations(old) == [300])

  let usage = "{\"id\":\"a\",\"usage\":{\"input_tokens\":10,\"output_tokens\":5,\"cache_creation_input_tokens\":100,\"cache_read_input_tokens\":1000}}"
  let counter = TokenCounter()
  write(logLine("assistant", usage) + logLine("assistant", usage))
  assert(counter.total(root: root) == (110, 5, 1000))  // same reply twice counts once
  write(logLine("assistant", usage) + logLine("assistant", usage)
    + logLine("assistant", usage.replacingOccurrences(of: "\"a\"", with: "\"b\"")) + "{\"half")
  assert(counter.total(root: root) == (220, 10, 2000))
  assert(short(999) == "999" && short(84_000) == "84 k" && short(1_250_000) == "1.2 M")
  assert(exact(6_312_450).filter(\.isNumber) == "6312450" && exact(6_312_450).count == 9)
  // Per project: a folder keeps its name, a chat without folder takes its title.
  assert(projectName("/Users/a/site/.claude/worktrees/x", "t") == "site")
  assert(projectName("/x/scratch-workspaces/y", "Mon titre") == "Mon titre")
  let other = root.appendingPathComponent("t")
  try! FileManager.default.createDirectory(at: other.appendingPathComponent("subagents"), withIntermediateDirectories: true)
  let split = TokenCounter()
  try! ("{\"type\":\"custom-title\",\"customTitle\":\"Mon titre\"}\n" + logLine("assistant", usage.replacingOccurrences(of: "\"a\"", with: "\"t\"")))
    .write(to: root.appendingPathComponent("t.jsonl"), atomically: true, encoding: .utf8)
  try! logLine("assistant", usage.replacingOccurrences(of: "\"a\"", with: "\"u\""))
    .write(to: other.appendingPathComponent("subagents/x.jsonl"), atomically: true, encoding: .utf8)
  _ = split.total(root: root)
  let mine = split.byProject().first { $0.name == "Mon titre" }
  assert(mine?.sent == 220 && mine?.written == 10, "\(split.byProject())")  // the helper agent counts with its chat
  let all = split.total(root: root)
  assert(split.byProject().reduce(0) { $0 + $1.sent + $1.written } == all.sent + all.written)
  // Clicking the count opens the detail, "Retour" closes it.
  b.countKey.performClick(nil)
  assert(!b.details.isHidden && b.demo.isHidden)
  b.details.close()
  assert(b.details.isHidden && !b.demo.isHidden)
  let counted = TokenCounter()
  _ = counted.total()
  b.details.rows = counted.byProject()
  print("Projets du jour :", b.details.rows.map { "\($0.name) \(short($0.sent + $0.written))" }.joined(separator: " | "))
  let shot = b.details.bitmapImageRepForCachingDisplay(in: b.details.bounds)!
  b.details.isHidden = false
  b.details.cacheDisplay(in: b.details.bounds, to: shot)
  b.details.isHidden = true
  try! shot.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Details.png"))
  let start = Date()
  let real2 = TokenCounter().total()
  print("Vrais tokens du jour : envoyés \(short(real2.sent)), écrits \(short(real2.written)), cache \(short(real2.cached)) en \(String(format: "%.2f", -start.timeIntervalSinceNow)) s")
  print("Monitor, alert and tokens OK")
}

func testPerso() {
  let json = "{\"nom\":\"Camille\",\"tics\":[\"wesh\",\"frr\"],\"prix\":\"9 €\",\"couleurs\":{\"tenue\":\"#1f7a5c\",\"inconnu\":\"x\"},\"tete\":[\"trop court\"]}"
  let p = try! JSONDecoder().decode(Perso.self, from: Data(json.utf8))
  assert(p.replies[0] == "Ouais, t’abuses de moi, Camille.")
  assert(p.shouts.contains("JE PAIE 9 € PAR MOIS WESH !") && p.status("done") == "C’EST LIVRÉ, FRR !")
  assert(p.palette(palette)["p"] == 0x1f7a5c && p.repliquesIA == nil)
  assert(Perso.rows(p.tete, defaultHead) == defaultHead && p.problems.count == 1)
  assert(Perso().replies.count == 8 && !Perso().replies.joined().contains("{"))
  _ = try! JSONDecoder().decode(Perso.self, from: Data(contentsOf: URL(fileURLWithPath: "perso.exemple.json")))
  assert(aiIndex("cursor com.x", extra: ["Cursor"]) == autreIA && aiIndex("cursor com.x", extra: []) == nil)
  assert(aiIndex("safari", extra: [""]) == nil && aiIndex("chatgpt", extra: ["Cursor"]) == 1)
  print("Perso OK")
}

func testBattery() {
  let realIdle = userIdle
  testFront = "claude"
  b.detect()
  userIdle = { 10 }
  b.requesting = true
  b.tick()
  assert(b.requesting)
  userIdle = { 200 }
  b.tick()
  assert(!b.requesting && b.mic == nil && b.notice.contains("Micro coupé"))
  b.notice = ""
  userIdle = realIdle
  print("Micro coupé quand tu pars OK")
  let start = Date()
  save("Bench", 320, 150) {
    for _ in 0..<300 { sprite(1, 0, NSPoint(x: 80, y: 75), true, .ground, 0, 10, 0, false, false, muted: false) }
  }
  print("Dessin : \(String(format: "%.2f", -start.timeIntervalSinceNow * 1000 / 300)) ms par image de perso")
}

func testUpdate() {
  let real = (fetch, installedVersion)
  defer { (fetch, installedVersion) = real }
  let new = String(repeating: "a", count: 40)
  var status = "ahead", codes = (200, 200), answer = new
  fetch = { address, _, done in
    address.hasSuffix("/commits/main") ? done(codes.0, Data(answer.utf8)) : done(codes.1, Data("{\"status\":\"\(status)\"}".utf8))
  }
  func found() -> String? {
    var result: String?? = .none
    findUpdate { result = $0 }
    return result!
  }
  installedVersion = "bbb"
  assert(found() == new)
  status = "behind"; assert(found() == "")
  codes.1 = 404; assert(found() == "")
  codes.0 = 0; assert(found() == nil)
  codes = (200, 200); answer = "x; rm -rf /"; assert(found() == nil)  // never reaches the shell
  answer = new; installedVersion = new; assert(found() == "")
  // The real script on the real sources: builds them, replaces a stand-in app, keeps settings.
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tb-up-\(UUID().uuidString)")
  try! FileManager.default.createDirectory(at: dir.appendingPathComponent("src/top"), withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: dir) }
  let here = FileManager.default.currentDirectoryPath
  for name in try! FileManager.default.contentsOfDirectory(atPath: here)
  where name.hasSuffix(".swift") || name.hasSuffix(".lproj") || ["build.sh", "Info.plist", "Boss.icns"].contains(name) {
    try! FileManager.default.copyItem(atPath: here + "/" + name, toPath: dir.path + "/src/top/" + name)
  }
  let tar = Process()
  tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
  tar.arguments = ["czf", dir.path + "/src.tar.gz", "-C", dir.path + "/src", "top"]
  try! tar.run()
  tar.waitUntilExit()
  let app = dir.path + "/Token Boss.app"
  try! FileManager.default.createDirectory(atPath: app + "/Contents", withIntermediateDirectories: true)
  let settings = try? Data(contentsOf: persoFile)
  func update(_ source: String) -> Int32 {
    let old = Process()
    old.executableURL = URL(fileURLWithPath: "/bin/sleep")
    old.arguments = ["600"]
    try! old.run()
    defer { old.terminate() }
    var status: Int32?
    runUpdate(source, new, app: app, pid: old.processIdentifier, reopen: "true") { status = $0 }
    while status == nil { spin(1) }
    if status == 0 { assert(!old.isRunning) } else { assert(old.isRunning) }
    return status!
  }
  assert(update("file://" + dir.path + "/absent.tar.gz") != 0)  // failed download: nothing touched
  assert(FileManager.default.fileExists(atPath: app + "/Contents") && !FileManager.default.fileExists(atPath: app + "/Contents/MacOS"))
  assert(update("file://" + dir.path + "/src.tar.gz") == 0)
  let plist = NSDictionary(contentsOfFile: app + "/Contents/Info.plist")
  assert(plist?["TBVersion"] as? String == new && FileManager.default.isExecutableFile(atPath: app + "/Contents/MacOS/TokenBoss"))
  assert(!FileManager.default.fileExists(atPath: app + ".old") && (try? Data(contentsOf: persoFile)) == settings)
  print("Update button OK")
}

func testAccueil() {
  let real = persoFile
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tb-accueil-\(UUID().uuidString)")
  persoFile = dir.appendingPathComponent("perso.json")
  defer { persoFile = real; try? FileManager.default.removeItem(at: dir) }
  let w = Accueil()
  var finished = 0
  w.done = { finished += 1 }
  let real2 = (aiCommands, openSite, NSPasteboard.general.string(forType: .string))
  var opened = [String]()
  openSite = { opened.append($0) }
  w.drawAvatar()
  assert(w.message.stringValue.contains("photo"))  // no picture yet: nothing is sent
  w.photo.image = NSImage(size: NSSize(width: 2000, height: 1000), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
  w.drawAvatar()
  assert(w.message.stringValue.contains("Choisis"))  // no AI chosen yet
  w.ai.selectItem(withTitle: "Claude")
  w.aiChanged()
  assert(w.drawButton.title == "Dessiner via Claude" && w.linesButton.title.hasSuffix("Claude"))
  w.iCall.stringValue = "Gégé"
  assert(w.linesPrompt().contains("« Gégé »"))
  aiCommands["Claude"] = "test -f photo.png && printf '%s' 'ok {\"couleurs\":{\"tenue\":\"#112233\"}}'"
  w.drawAvatar()
  spin(4)
  assert(w.drawButton.isEnabled && opened.isEmpty)
  aiCommands["Claude"] = "printf '%s' '{\"repliquesIA\":[\"Oui cheffe\"],\"cris\":[\"Vite Gégé\"]}'"
  w.writeLines()
  spin(4)
  assert(w.aiLines.string == "Oui cheffe" && w.myLines.string == "Vite Gégé")
  w.ai.selectItem(withTitle: "Gemini")  // no command line: copy and open their AI
  w.writeLines()
  assert(opened == ["https://gemini.google.com/app"] && w.message.stringValue.contains("copiée"))
  (aiCommands, openSite) = (real2.0, real2.1)
  NSPasteboard.general.clearContents()
  if let old = real2.2 { NSPasteboard.general.setString(old, forType: .string) }
  w.aiLines.string = ""
  w.myLines.string = ""
  w.iCall.stringValue = ""
  w.ai.selectItem(at: 0)
  w.finish()
  assert(finished == 0 && w.message.stringValue.contains("prénom") && !FileManager.default.fileExists(atPath: persoFile.path))
  w.name.stringValue = "Sarah"
  w.ai.selectItem(withTitle: "Gemini")
  w.paid.selectedSegment = 1
  w.finish()
  assert(finished == 0 && w.message.stringValue.contains("abonnement"))
  w.price.stringValue = "22 €"
  w.callsMe.stringValue = "cheffe"
  w.iCall.stringValue = "Gégé"
  w.answer.string = "Voici : ```json\n{\"couleurs\":{\"tenue\":\"#1f7a5c\"}}\n```"
  w.useAnswer()
  assert(palette["p"] == 0xa13293 && w.answer.string.isEmpty)  // a preview changes nothing
  let view = w.window.contentView!
  let shot = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
  view.cacheDisplay(in: view.bounds, to: shot)
  try! shot.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Accueil.png"))
  w.finish()
  let p = try! JSONDecoder().decode(Perso.self, from: Data(contentsOf: persoFile))
  assert(finished == 1 && p.nom == "Sarah" && p.apps == ["gemini"] && p.gratuit == false)
  assert(p.palette(palette)["p"] == 0x1f7a5c && p.repliquesIA == nil)
  assert(p.replies[0].contains("cheffe") && p.shouts[0].contains("GÉGÉ"))
  w.paid.selectedSegment = 0
  w.finish()
  assert(FileManager.default.fileExists(atPath: dir.appendingPathComponent("perso.avant.json").path))
  assert(try! JSONDecoder().decode(Perso.self, from: Data(contentsOf: persoFile)).shouts.joined().contains("GRATUIT"))
  print("Accueil OK")
}
