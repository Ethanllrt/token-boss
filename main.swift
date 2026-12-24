import AVFoundation
import Carbon
import Cocoa

let testing = CommandLine.arguments.contains("--test")
// Every test process has its own settings, so several sessions can test at the same time.
func testSuite(_ pid: Int32) -> String { "local.tokenboss.tests.\(pid)" }
let prefs = testing ? UserDefaults(suiteName: testSuite(ProcessInfo.processInfo.processIdentifier))! : UserDefaults.standard
var testFront = "claude"
// The only apps the characters may appear over.
func frontApp() -> String {
  if testing { return testFront }
  let app = NSWorkspace.shared.frontmostApplication
  return ((app?.localizedName ?? "") + " " + (app?.bundleIdentifier ?? "")).lowercased()
}
func aiIndex(_ app: String, extra: [String] = perso.apps ?? []) -> Int? {
  knownAI(app)
    ?? (extra.contains { !$0.isEmpty && app.contains($0.lowercased()) } ? autreIA : nil)
}
let ownerName =
  (perso.nom ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? L("toi")).uppercased()
var frozen: Double?  // tests stop the clock here to draw one exact instant
var now: Double { frozen ?? ProcessInfo.processInfo.systemUptime }
final class Scene: NSView {
  override var isFlipped: Bool { true }
  override func mouseUp(with event: NSEvent) {
    guard self === b.demo else { return }
    let p = convert(event.locationInWindow, from: nil)
    if p.y > 55 && (p.x < 87 || p.x > 260) { b.hit(target: p.x < 87 ? 0 : 1) }
  }
  override func draw(_ dirty: NSRect) {
    if self === b.scene {
      NSColor.clear.setFill()
      bounds.fill(using: .copy)
      let ctx = NSGraphicsContext.current!.cgContext
      ctx.translateBy(x: -b.offset.x, y: -b.offset.y)
      // Bubbles, hearts and throws grow with the characters.
      let s = zoom
      ctx.scaleBy(x: s, y: s)
      effects(
        b.points.map { NSPoint(x: $0.x / s, y: $0.y / s) },
        NSSize(width: b.area.width / s, height: b.area.height / s), now - b.when, b.combo, b.line,
        b.asleep, b.activity, reverse: b.reverse, pace: b.pace, objet: monLancer)
      b.flightFX(s)
      return
    }
    let g = NSGraphicsContext.current!.cgContext
    g.scaleBy(x: bounds.width / 420, y: bounds.height / 180)
    stage(
      b.id, now, now - b.when, b.combo, b.line, b.asleep, b.activity, reverse: b.reverse,
      objet: monLancer)
  }
}
class Console: NSView {
  override var isFlipped: Bool { true }
  override func draw(_ rect: NSRect) {
    miroir = rtl ? 380 : nil
    defer { miroir = nil }
    box(0, 0, 380, 566, 0x170e20, 0, 0.3)
    label("TOKEN BOSS", 20, 16, 24, paper, false)
    box(228, 20, 131, 22, lime, 6)
    label(b.tokenText, 293, 24, 11, ink, true, true)
    label(b.tokenNote, 293, 44, 8, lime, true, true)
    glass(16, 56, 348, 152)
    for x in stride(from: 28, to: 360, by: 16) {
      for y in stride(from: 68, to: 204, by: 16) { box(Double(x), Double(y), 2, 2, 0x593060) }
    }
    box(28, 186, 324, 2, 0x494958)
    if (b.combo == 0 || now - b.when > 2.55) && b.activity.isEmpty && !b.asleep {
      label(ownerName + "   /   TOKEN BOSS", 190, 60, 11, lime, true, true)  // clear of the bonnets and the life bars
      label(L("Glisse chaque perso sur ton écran"), 190, 73, 12, paper, false, true)
    }
    let live = b.listening
    let heard = live && now - b.heard < 1.4
    let meter =
      live
      ? (heard ? L("CLAP DÉTECTÉ  ×{0}", b.claps) : L("ÉCOUTE  ·  {0} CLAPS", b.claps))
      : L("MICRO COUPÉ")
    label(meter, 20, 390, 11, heard ? 0x53ebc1 : lime)
    for i in 0..<22 {
      let on = live && b.meter > Float(i) / 22
      box(205 + Double(i) * 7, 391, 5, 11, on ? (heard ? 0x53ebc1 : lime) : 0x512d58, 1)
    }

    let best = L("BEST ×{0}", b.best)
    label(best, 360 - largeur(best, 11, mono: true), 224, 11, 0xc0bcd0)
    label(L("ÉQUIPE · {0}", b.teams[b.id].mood.uppercased()), 20, 224, 11, lime)
    label(
      b.notice.isEmpty
        ? (b.visible
          ? (b.mode == 0 && !b.detected
            ? L("En attente de ton IA") : L("Écran actif  ·  {0}", ias[b.id].nom))
          : L("Masqué  ·  Micro coupé")) : b.notice, 20, 279, 12, paper, false)
    if showHints { label(L("⌃⌥B ON/OFF   ⌃⌥X Clap   ⌃⌥M Micro   ⌃⌥S Son   ⌃⌥T Menu"), 20, 421, 10, 0xbab6ce) }
    box(20, 444 - b.shift, 340, 1, 0x593060)
    label(L("TAILLE"), 20, 533 - b.shift, 11, lime)
    label("\(Int((zoom * 100).rounded())) %", 336, 533 - b.shift, 11, paper, false, true)
  }
}
class Key: NSButton {
  var actionBlock: () -> Void = {}
  var active = false
  var dim = false  // greyed out: the setting it controls has no effect right now
  var accent = lime
  init(_ title: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ block: @escaping () -> Void) {
    super.init(frame: NSRect(x: x, y: y, width: w, height: h))
    self.title = title
    actionBlock = block
    isBordered = false
    target = self
    action = #selector(go)
  }
  required init?(coder: NSCoder) { fatalError() }
  // Seen only by who moves with the keyboard.
  override var focusRingMaskBounds: NSRect { bounds }
  override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill() }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  @objc func go() { if !dim { actionBlock() } }
  override func draw(_ rect: NSRect) {
    let on = !dim && active != isHighlighted
    if on { box(0, 0, bounds.width, bounds.height, accent, 7) } else { glass(0, 0, bounds.width, bounds.height, 7, 0.11) }
    label(title, bounds.midX, bounds.midY - 8, 12, dim ? 0x8a86a0 : on ? ink : paper, false, true)
  }
}
// A native menu under a button: the keyboard, VoiceOver and long lists work by themselves.
final class MenuAction: NSObject {
  let run: () -> Void
  init(_ run: @escaping () -> Void) { self.run = run }
  @objc func go() { run() }
}
func choiceMenu(_ choices: [(String, () -> Void)], current: String) -> NSMenu {
  let menu = NSMenu()
  for (title, run) in choices {
    let item = NSMenuItem(title: title, action: #selector(MenuAction.go), keyEquivalent: ""), action = MenuAction(run)
    item.target = action
    item.representedObject = action  // the target alone would not keep it alive
    item.state = title == current ? .on : .off
    menu.addItem(item)
  }
  return menu
}
func popMenu(_ choices: [(String, () -> Void)], current: String, under view: NSView) {
  choiceMenu(choices, current: current).popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.height + 4), in: view)
}
class Boss: NSObject, NSApplicationDelegate {
  var panel: NSPanel!, status: NSStatusItem!, pop = NSPopover(),
    ui = Console(frame: NSRect(x: 0, y: 0, width: 380, height: 566))
  let scene = Scene(), demo = Scene(frame: NSRect(x: 17, y: 56, width: 346, height: 148))
  var visible = true, detected = false, id = 0, mode = prefs.integer(forKey: "mode"),
    best = prefs.integer(forKey: "best"), combo = 0
  var sound = prefs.bool(forKey: "sound"), when = -100.0, line = "", notice = "", activity = "",
    until = 0.0
  var placementID: Int?
  var teams = Array(repeating: Team(), count: ias.count)
  var returnMonitor: Any?
  var lastCare = -100.0, voiced = 0.0, lastVoice = -100.0
  var following = false
  var whips = 0, lastWhip = -100.0, turboUntil = 0.0, turboTarget = 0
  var awakeEnd: Date?, awakeChoice: Int?, awakeAssertion: UInt32 = 0, workAssertion: UInt32 = 0, awakeTimer: Timer?
  var lidFlag = "", tabs = [TabKey]()
  let details = TokenDetails(frame: NSRect(x: 0, y: 0, width: 380, height: 566))
  var countKey: NSButton!
  let scorePage = ScorePage(frame: NSRect(x: 0, y: 0, width: 380, height: 566))
  var gearKey: TabKey!, settings: SettingsPage!
  var lower = [(NSView, CGFloat)]()
  var updateKey: Key!, pending: String?, updating = false, updateChecked = Date.distantPast
  let sizer = NSSlider()
  var claudeTimer: Timer?, claudeBusy = false, sawBusy = false, armedAt = Date()
  var finishedAt: Date?, lastCheck: Date?
  lazy var awakePage = AwakePage(frame: NSRect(x: 0, y: 0, width: 380, height: 530))
  var watch: Timer?, workSeconds = 0
  var followJob: DispatchWorkItem?
  var mouseMonitor: Any?
  var replyIndex = 0
  var replies: [String] { perso.replies }
  var clickTarget: Int?
  var reverse: Bool { clickTarget.map { $0 == 1 } ?? (combo >= 8) }
  var micGeneration = 0
  var muteUntil = 0.0
  var sons = [String: AVAudioPlayer]()
  var fx: AVAudioPlayer?
  var meltTimer: Timer?, melted = 0.0
  var mic: AVAudioEngine?, level = prefs.integer(forKey: "level"), requesting = false
  var keys = [Key]()  // all of the menu's, to redraw them
  var autoKey, iaKey, clapKey, hideKey, micKey, levelKey, soundKey, bottomKey, returnKey: Key!
  var refs = [EventHotKeyRef](), timer: Timer?, effectsVisible = false
  lazy var hint = Hint()
  var accueil: Accueil?
  let monitor = ClaudeMonitor(), counter = TokenCounter()
  var tokenText = L("TOKENS"), tokenNote = ""
  var listening: Bool { mic?.isRunning == true }
  var glide: [Glide?] = [nil, nil], landed = [-10.0, -10.0], liftUntil = [0.0, 0.0], glideTimer: Timer?, lastHidden = -1000.0,
    traps: [Double?] = [nil, nil], shownAI: Int?, leftAI: Int?
  var area = NSRect.zero, offset = NSPoint.zero, points = [NSPoint.zero, NSPoint.zero],
    players = [NSPanel](), drag: Int?
  var heard = -100.0, meter: Float = 0, claps = 0, phraseIndex = 0, meterTime = 0.0
  var selectedScreen: NSScreen {
    NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main!
  }
  func applicationDidFinishLaunching(_ n: Notification) {
    panel = FloatPanel(
      contentRect: .init(x: 0, y: 0, width: 420, height: 180),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .floating
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.contentView = scene
    makePlayers()
    if prefs.object(forKey: "duo") == nil && prefs.object(forKey: "mode") == nil {  // 0 is a choice too: Auto
      mode = 1
      prefs.set(mode, forKey: "mode")
    }
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    status.isVisible = !testing
    let button = status.button!
    button.target = self
    button.action = #selector(toggle)
    let vc = NSViewController()
    vc.view = makeRoot()
    pop.contentViewController = vc
    pop.behavior = .transient
    NotificationCenter.default.addObserver(
      self, selector: #selector(popClosed), name: NSPopover.didCloseNotification, object: pop)
    pop.appearance = NSAppearance(named: .darkAqua)
    ui.addSubview(demo)
    // Invisible, over the day's count.
    countKey = NSButton(frame: NSRect(x: 228, y: 18, width: 132, height: 36))
    countKey.isTransparent = true
    countKey.toolTip = L("Voir le détail par projet")
    countKey.setAccessibilityLabel(L("Détail des tokens par projet"))
    countKey.target = self
    countKey.action = #selector(openDetails)
    ui.addSubview(countKey)
    autoKey = add(L("Auto"), 20, 242, 81, 30) { self.pick(0) }
    iaKey = add("", 106, 242, 254, 30) {
      popMenu(self.modeChoices, current: self.mode > 0 ? ias[self.mode - 1].nom : "", under: self.iaKey)
    }
    clapKey = add(L("CLAP !"), 20, 307, 164, 37) { self.hit() }
    clapKey.active = true
    hideKey = add("", 192, 307, 168, 37) { self.hideShow() }
    micKey = add("", 20, 353, 112, 29) { self.micro() }
    levelKey = add("", 138, 353, 116, 29) {
      self.level = (self.level + 1) % 3
      prefs.set(self.level, forKey: "level")
      if self.mic != nil {
        self.stop()
        self.micro()
      }
      self.update()
    }
    soundKey = add("", 260, 353, 100, 29) {
      self.toggleSound()
    }
    bottomKey = add(L("Tout en bas"), 20, 491, 132, 28) { self.dockAtBottom() }
    add(L("Recentrer"), 157, 491, 96, 28) {
      if !self.following { self.area = self.selectedScreen.frame }
      let x = self.area.width / 2
      let y = self.area.height / 2
      self.points = [.init(x: x - 145, y: y), .init(x: x + 145, y: y - 12)]
      self.layoutPlayers()
      self.storePlacement()
    }
    add(L("Quitter"), 262, 491, 98, 28) { NSApp.terminate(nil) }
    add(L("Soigner l’équipe"), 20, 452, 155, 28) {
      tallyCare(self.teams[self.id], visible: self.visible)
      self.cooperate(self.id)
    }
    returnKey = add(L("Soin par Entrée"), 182, 452, 178, 28) {
      if prefs.bool(forKey: "returnHealing") && self.returnMonitor != nil {
        prefs.set(false, forKey: "returnHealing")
        self.stopReturn()
      } else {
        self.configureReturn()
      }
      self.update()
    }
    // Graduated from 50 % to 160 %, one notch every 10 %.
    sizer.frame = NSRect(x: 88, y: 526, width: 214, height: 32)
    sizer.minValue = sizeRange.lowerBound
    sizer.maxValue = sizeRange.upperBound
    sizer.numberOfTickMarks = 12
    sizer.allowsTickMarkValuesOnly = true
    sizer.doubleValue = zoom
    sizer.trackFillColor = c(lime)
    sizer.setAccessibilityLabel(L("TAILLE"))
    sizer.target = self
    sizer.action = #selector(resize)
    ui.addSubview(sizer)
    lower = ui.subviews.filter { $0.frame.minY >= 440 }.map { ($0, $0.frame.minY) }
    layoutLower()
    register()
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(detect), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(restore), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    for s in ["prompt", "work", "done", "wait", "off"] {
      DistributedNotificationCenter.default().addObserver(
        self, selector: #selector(event(_:)), name: .init("local.tokenboss." + s), object: nil)
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(refreshSpace), name: NSWorkspace.activeSpaceDidChangeNotification,
      object: nil)
    mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
      self?.scheduleFollow()
    }
    restore()
    detect()
    when = now
    details.isHidden = true
    details.close = { [weak self] in self?.showDetails(false) }
    ui.addSubview(details)  // last: it covers the menu while open
    [ui, details].forEach { $0.retourner() }
    if CommandLine.arguments.contains("--test") {
      test()
      exit(0)
    }
    if CommandLine.arguments.contains("--audio-check") {
      audioCheck()
      return
    }
    if !testing { startMonitor() }
    // No answers yet: the welcome comes first, and nothing else until it is filled.
    if !testing && (CommandLine.arguments.contains("--accueil") || !FileManager.default.fileExists(atPath: persoFile.path)) {
      startWelcome()
      return
    }
    if !testing && proposeNews() { return }
    // The menu opens by itself only the very first time.
    if !prefs.bool(forKey: "welcomed") {
      prefs.set(true, forKey: "welcomed")
      toggle()
    } else if Bundle.main.bundlePath.hasPrefix("/Applications/") {
      // Launched from Applications: show something, the characters only live on AI apps.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
        if self?.pop.isShown == false { self?.toggle() }
      }
    }
  }
  @objc func event(_ n: Notification) {
    let kind = String(n.name.rawValue.split(separator: ".").last!)
    if kind == "prompt" || kind == "done" { cooperate(0) }
    activity = kind == "prompt" ? "work" : kind == "off" ? "" : kind
    until = now + (kind == "done" ? 5 : 900)
    detect()
  }
  @objc func toggle() {
    if let accueil { return accueil.show() }
    if pop.isShown {
      // Fade out, then close.
      guard let content = pop.contentViewController?.view, !testing else { return pop.performClose(nil) }
      NSAnimationContext.runAnimationGroup({ c in
        c.duration = 0.12
        content.animator().alphaValue = 0
      }, completionHandler: { [weak self] in self?.pop.performClose(nil) })
    } else {
      refreshAwake()
      refreshTokens()
      if !testing { checkUpdate(asked: false) }
      // Back where it was closed, the settings included.
      settings.isHidden ? showTab(prefs.integer(forKey: "tab")) : showSettings(true)
      if !testing { scorePage.syncQuietly() }
      pop.animates = true
      let content = pop.contentViewController?.view
      if !testing { content?.alphaValue = 0 }
      pop.show(relativeTo: status.button!.bounds, of: status.button!, preferredEdge: .minY)
      content?.window?.makeKey()  // for Escape and the keyboard
      if !testing {
        NSAnimationContext.runAnimationGroup { c in
          c.duration = 0.24
          c.timingFunction = CAMediaTimingFunction(name: .easeOut)
          content?.animator().alphaValue = 1
        }
      }
    }
    animate()
  }
  func showDetails(_ on: Bool) {
    ui.subviews.forEach { $0.isHidden = ($0 === details) != on }  // the menu under it is out of reach too
    animate()
  }
  // Nothing is redrawn for a page nobody sees.
  var menuSeen: Bool { pop.isShown && !demo.isHiddenOrHasHiddenAncestor }
  @objc func openDetails() { showDetails(true) }
  @objc func resize() {
    setSize((sizer.doubleValue * 10).rounded() / 10)
    ui.needsDisplay = true
  }
  @discardableResult
  func add(_ s: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ action: @escaping () -> Void) -> Key {
    let k = Key(s, x, y, w, h, action)
    keys.append(k)
    ui.addSubview(k)
    return k
  }
  // 0 follows whichever AI is in front; n shows the n-th one.
  func pick(_ choice: Int) {
    mode = choice
    prefs.set(choice, forKey: "mode")
    visible = true
    notice = ""
    detect()
  }
  var modeChoices: [(String, () -> Void)] {
    ias.indices.filter { mesIAs.contains($0) || mode == $0 + 1 }.map { i in (ias[i].nom, { self.pick(i + 1) }) }
  }
  @objc func popClosed() { animate() }
  // After the short animation, wake only at a visible state change.
  func animate() {
    timer?.invalidate()
    timer = nil
    guard visible && (panel.isVisible || menuSeen) else { return }
    if !activity.isEmpty && now >= until {
      activity = ""
      detect()
      return
    }
    if let engine = mic, !engine.isRunning {
      stop()
      notice = L("Micro interrompu. Relance avec ⌃⌥M.")
      update()
      return
    }
    let age = now - when
    let moving = combo > 0 && age < 2.0  // until the last crumb is gone
    let overlay = (combo > 0 && age < 2.55) || !activity.isEmpty || asleep
    if panel.isVisible {
      players.forEach { $0.contentView?.needsDisplay = true }
      if moving || overlay != effectsVisible || (combo > 0 && age < 2.8) {
        scene.needsDisplay = true
      }
      effectsVisible = overlay
    }
    if menuSeen {
      ui.needsDisplay = true
      demo.needsDisplay = true
    }
    var delay = Double.infinity
    if now - lastCare < 1.6 { delay = min(delay, 1.61 - (now - lastCare)) }
    if moving {
      delay = 1.0 / 40
    } else if combo > 0 && age < 1.6 {
      delay = min(0.13, 1.61 - age)
    } else if combo > 0 && age < 2.55 {
      delay = 2.56 - age
    } else if activity == "work" {
      delay = 0.25
    } else if age < 40 && activity.isEmpty {
      delay = min(delay, 40.01 - age)
    }
    if !activity.isEmpty { delay = min(delay, max(0.01, until - now)) }
    if mic != nil { delay = min(delay, menuSeen ? 0.1 : 2.0) }
    if turbo { delay = min(delay, 1.0 / 20) }
    // One more wake-up right after the turbo ends, to redraw normally.
    if now - turboUntil < 0.1 && turboUntil > 0 { delay = min(delay, 0.11) }
    guard delay.isFinite else { return }
    let tick = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.animate() }
    tick.tolerance = min(0.5, delay * 0.08)
    timer = tick
    RunLoop.main.add(tick, forMode: .common)
  }
  @objc func detect() {
    if !visible { return }
    if !activity.isEmpty && now >= until { activity = "" }
    if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier
      || requesting
    {
      update()
      return
    }
    let found = aiIndex(frontApp())
    detected = found != nil
    id = mode == 0 ? found ?? 0 : mode - 1
    update()
  }
  func update() {
    scene.needsDisplay = true
    let show = visible && detected && accueil == nil
    if show {
      if !panel.isVisible || shownAI != id { arrive() }
      players.forEach { $0.orderFrontRegardless() }
      panel.orderFrontRegardless()
    } else {
      if panel.isVisible { leave() }
      players.forEach {
        ($0.contentView as? Player)?.cancelPress()
        $0.orderOut(nil)
      }
      panel.orderOut(nil)
      stop()
    }
    if show {
      followWindow()
      scheduleFollow()
      startWatch()
    } else {
      followJob?.cancel()
      stopWatch()
    }
    if show && detected { startReturn() } else { stopReturn() }
    returnKey.active = returnMonitor != nil
    sizer.doubleValue = zoom
    hint.display(show)
    facteur.passe(show)  // the weekly letter
    autoKey.active = mode == 0
    iaKey.active = mode > 0
    iaKey.title = (mode > 0 ? ias[mode - 1].nom : L("Choisir une IA")) + "  ▾"
    if mode > 0 { iaKey.accent = ias[mode - 1].couleur }
    hideKey.title = visible ? L("Masquer  ·  OFF") : L("Afficher  ·  ON")
    micKey.title =
      requesting
      ? L("Autorisation…")
      : mic == nil
        ? (AVCaptureDevice.authorizationStatus(for: .audio) == .denied
          ? L("Accès micro ↗") : L("Activer micro")) : L("Couper micro")
    micKey.active = mic != nil
    levelKey.title = [L("Seuil normal"), L("Seuil haut"), L("Seuil bas")][level]
    soundKey.title = sound ? L("Son ON") : L("Son OFF")
    soundKey.active = sound
    refreshAwake()
    if !settings.isHidden { settings.refresh() }
    keys.forEach { $0.needsDisplay = true }
    ui.needsDisplay = true
    animate()
  }
  func hit(target: Int? = nil) {
    let fair = countsForRanking()
    if target == nil && fair { activeFight?.clap(owner: scorePage.owner) }
    guard visible && (panel.isVisible || pop.isShown) else { return }
    lastCare = -100
    clickTarget = target
    combo = now - when < 1.6 ? combo + 1 : 1
    when = now
    scene.needsDisplay = true
    teams[id].strike(reverse ? 1 : 0)
    startMelt()
    countWhip(reverse ? 1 : 0)
    if fair { tally(reverse ? "scoreWhipped" : "scoreWhips") }
    let lines = perso.shouts
    line = lines[phraseIndex % lines.count]
    if reverse {
      line = replies[replyIndex]
      replyIndex = (replyIndex + 1) % replies.count
    } else {
      phraseIndex += 1
    }
    if fair { tallyStreak(combo) }
    if combo > best && combo > 1 && !CommandLine.arguments.contains("--test") {
      best = combo
      prefs.set(best, forKey: "best")
    }
    playEffect()
    if target == nil && activeFight == nil { megaClap(scorePage) }  // a clap, not a click on a character
    ui.needsDisplay = true
    animate()
  }
  func hideShow() {
    visible.toggle()
    if visible {
      settle { hint.dismissed = false }
    } else {
      stop()
      fx?.stop()
      combo = 0
      whips = 0
      turboUntil = 0
      clickTarget = nil
      pop.performClose(nil)
      timer?.invalidate()
      timer = nil
      update()
      return
    }
    notice = ""
    detect()
  }
  func stop() {
    micGeneration &+= 1
    voiced = 0
    lastVoice = -100
    requesting = false
    meter = 0
    heard = -100
    if let e = mic {
      e.stop()
      e.inputNode.removeTap(onBus: 0)
      mic = nil
    }
  }
  func micro() {
    notice = ""
    if mic != nil || requesting {
      stop()
      update()
      return
    }
    if !visible || !detected {
      notice = L("Ouvre ton IA, puis réessaie ⌃⌥M.")
      update()
      return
    }
    let auth = AVCaptureDevice.authorizationStatus(for: .audio)
    if auth == .denied || auth == .restricted {
      micIssue(L("Autorise Token Boss, puis réessaie ⌃⌥M."))
      NSWorkspace.shared.open(
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
      return
    }
    requesting = true
    let token = micGeneration
    update()
    AVCaptureDevice.requestAccess(for: .audio) { ok in
      DispatchQueue.main.async { [self] in
        guard token == micGeneration && requesting && visible else { return }
        requesting = false
        guard ok else {
          micIssue(L("Accès refusé. Clique sur Accès micro ↗."))
          return
        }
        let engine = AVAudioEngine()
        let node = engine.inputNode
        let fmt = node.outputFormat(forBus: 0)
        guard fmt.channelCount > 0 && fmt.sampleRate > 0 else {
          micIssue(L("Aucune entrée. Vérifie Réglages > Son."))
          return
        }
        let detector = Detector()
        let limit: [Float] = [0.075, 0.18, 0.026]
        let threshold = limit[level]
        let rate = fmt.sampleRate
        node.installTap(onBus: 0, bufferSize: 512, format: fmt) { [weak engine] buf, time in
          guard let p = buf.floatChannelData?[0], buf.frameLength > 0 else { return }
          let (hit, peak) = detector.analyze(
            p, Int(buf.frameLength), rate,
            time.isSampleTimeValid ? Double(time.sampleTime) / rate : now, threshold)
          DispatchQueue.main.async { [weak engine] in
            guard let engine = engine, self.mic === engine else { return }
            self.meter = max(
              peak / threshold * 0.72, self.meter * Float(exp(-10 * (now - self.meterTime))))
            let elapsed = min(0.1, max(0, now - self.meterTime))
            if hit {
              self.voiced = 0
            } else if peak > 0.025 && now > self.muteUntil {
              if now - self.lastVoice > 0.3 { self.voiced = 0 }
              self.lastVoice = now
              self.voiced += elapsed
              if self.voiced >= 1.6 {
                self.cooperate(self.id)
                self.voiced = 0
              }
            }
            self.meterTime = now
            if hit && now > self.muteUntil {
              self.claps += 1
              self.heard = now
              self.hit()
            }
          }
        }
        do {
          try engine.start()
          mic = engine
        } catch {
          node.removeTap(onBus: 0)
          micIssue(L("Erreur audio {0}. Vérifie l’entrée son.", (error as NSError).code))
          return
        }
        update()
      }
    }
  }
  func register() {
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        var k = EventHotKeyID()
        GetEventParameter(
          event, UInt32(kEventParamDirectObject), UInt32(typeEventHotKeyID), nil,
          MemoryLayout<EventHotKeyID>.size, nil, &k)
        b.command(k.id)
        return noErr
      }, 1,
      [
        EventTypeSpec(
          eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      ], nil, nil)
    bindKeys()
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(bindKeys),
      name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil)
  }
  func applicationWillTerminate(_ n: Notification) {
    stopLid()
    stop()
    refs.forEach { UnregisterEventHotKey($0) }
  }
}
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--signal" {
  let name = CommandLine.arguments[2]
  guard ["prompt", "work", "done", "wait", "off"].contains(name) else { exit(1) }
  DistributedNotificationCenter.default().postNotificationName(
    .init("local.tokenboss." + name), object: nil, userInfo: nil, deliverImmediately: true)
  exit(0)
}
let app = NSApplication.shared
if testing { prefs.set(true, forKey: "shortcuts") }  // the tests exercise the shortcuts
let b = Boss()
if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--apercu" {
  preview(CommandLine.arguments[2])
  exit(0)
}
app.setActivationPolicy(.accessory)
app.delegate = b
app.run()
