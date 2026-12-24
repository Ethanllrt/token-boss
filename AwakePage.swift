import Cocoa

final class AwakePage: NSView {
  override var isFlipped: Bool { true }
  var chips = [Key](), alert: Key!
  var forget: Key!, finish: Key!, resume: Key!, master: Key!, lid: Key!, display: Key!, floor: Key!, until: Key!, confirm: Key!
  let picker = NSDatePicker(frame: NSRect(x: 112, y: 174, width: 90, height: 26))

  override init(frame: NSRect) {
    super.init(frame: frame)
    alert = key("", 232, 6, 128, 28) { [weak self] in
      prefs.set(!b.notifyEnd, forKey: "notifyEnd")
      b.askNotifications()
      self?.refresh()
    }
    master = key(L("OFF"), 288, 52, 60, 30) {
      if b.awakeEnd == nil { b.choose(6) } else { b.setAwake(nil) }
    }
    for (i, choice) in awakeChoices.enumerated() {
      chips.append(key(choice.0, 28 + i % 4 * 82, 96 + i / 4 * 38, 76, 30) { b.choose(i) })
    }
    until = key(L("Jusqu’à…"), 28 + 3 * 82, 134, 76, 30) { [weak self] in
      guard let self else { return }
      self.picker.isHidden.toggle()
      self.confirm.isHidden = self.picker.isHidden
      self.needsDisplay = true
      if !self.picker.isHidden { self.picker.dateValue = Date() + 3600 }
    }
    picker.datePickerElements = .hourMinute
    picker.datePickerStyle = .textFieldAndStepper
    picker.isHidden = true
    addSubview(picker)
    confirm = key(L("Valider"), 212, 173, 76, 28) { [weak self] in
      guard let self else { return }
      self.window?.makeFirstResponder(nil)
      b.stayUntil(self.picker.dateValue)
      self.picker.isHidden = true
      self.confirm.isHidden = true
    }
    confirm.isHidden = true
    finish = key("", 288, 208, 60, 30) { [weak self] in
      prefs.set(!b.sleepWhenDone, forKey: "sleepWhenDone")
      b.finishedAt = nil
      b.watchClaude()
      self?.refresh()
    }
    resume = key("", 288, 250, 60, 30) { [weak self] in
      prefs.set(!b.resumeAfterLimit, forKey: "resumeAfterLimit")
      b.monitor.evaluate()
      self?.refresh()
    }
    display = key("", 232, 323, 116, 28) {
      prefs.set(!prefs.bool(forKey: "keepDisplay"), forKey: "keepDisplay")
      // Re-create the assertion so the change applies to the running session.
      if b.awakeEnd != nil { b.setAwake(b.awakeEnd, choice: b.awakeChoice) }
      b.refreshAwake()
    }
    floor = key("", 232, 359, 116, 28) {
      prefs.set([10: 20, 20: 30, 30: 50][b.batteryFloor] ?? 10, forKey: "batteryFloor")
      if b.lidOn { b.writeLidFlag() }
      b.refreshAwake()
    }
    lid = key(L("OFF"), 288, 410, 60, 30) { b.toggleLidPreference() }
    forget = key(L("Retirer"), 278, 444, 70, 28) { b.forgetLid() }
    _ = key(L("Réglages Batterie"), 20, 524, 164, 32) {
      NSWorkspace.shared.open(
        URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
    }
    _ = key(L("Quitter"), 192, 524, 168, 32) { NSApp.terminate(nil) }
  }
  required init?(coder: NSCoder) { fatalError() }

  func key(_ t: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ action: @escaping () -> Void)
    -> Key
  {
    let k = Key(t, x, y, w, h, action)
    addSubview(k)
    return k
  }

  func refresh() {
    let on = b.awakeEnd != nil
    master.title = on ? L("ON") : L("OFF")
    master.active = on
    for (i, chip) in chips.enumerated() { chip.active = b.awakeChoice == i }
    until.active = b.awakeChoice == awakeChoices.count
    chips[6].title = b.sleepWhenDone ? L("Auto") : "∞"  // no limit, but sleeps when Claude is done
    alert.active = b.notifyEnd
    alert.title = b.notifyEnd ? L("Alerte fin ON") : L("Alerte fin OFF")
    alert.needsDisplay = true
    lid.active = b.lidOn
    finish.active = b.sleepWhenDone
    finish.title = finish.active ? L("ON") : L("OFF")
    finish.needsDisplay = true
    resume.active = b.resumeAfterLimit
    resume.title = resume.active ? L("ON") : L("OFF")
    resume.needsDisplay = true
    lid.title = !b.lidOn ? L("OFF") : sleepDisabled() ? L("ON") : "…"
    forget.isHidden = !b.lidAuthorized
    display.active = prefs.bool(forKey: "keepDisplay")
    display.title = display.active ? L("Reste allumé") : L("Peut s’éteindre")
    floor.title = "\(b.batteryFloor) %"
    ([master, lid, display, floor, until] + chips).forEach { $0.needsDisplay = true }
    needsDisplay = true
  }

  override func draw(_ rect: NSRect) {
    miroir = rtl ? 380 : nil
    defer { miroir = nil }
    box(0, 0, 380, 572, 0x170e20, 0, 0.3)
    label(L("GARDER ÉVEILLÉ"), 20, 16, 13, lime, true)
    glass(16, 40, 348, 254)
    var status = L("Le Mac suit ses règles normales")
    if let end = b.awakeEnd {
      status = end == .distantFuture ? (b.sleepWhenDone ? L("Éveillé jusqu’à la fin de Claude") : L("Éveillé sans limite")) : L("Éveillé jusqu’à {0}", heure(end))
    }
    label(status, 28, 59, 12, paper, false)
    if picker.isHidden {
      label(L("Clique une durée. Reclique pour arrêter."), 28, 176, 11, 0xbab6ce, false)
    }
    label(L("Veille quand Claude a fini"), 28, 209, 13, paper, false)
    label(b.claudeStatus, 28, 230, 11, b.claudeBusy ? gold : 0xbab6ce, false)
    label(L("Reprise après la limite"), 28, 251, 13, paper, false)
    label(b.resumeStatus, 28, 272, 11, b.resumeAt != nil ? gold : 0xbab6ce, false)
    glass(16, 308, 348, 90)
    label(L("Écran (capot ouvert)"), 28, 330, 12, paper, false)
    label(L("Arrêt sur batterie à"), 28, 366, 12, paper, false)
    glass(16, 406, 348, 70)
    label(L("Continuer écran rabattu"), 28, 416, 13, paper, false)
    label(L("S’active tout de suite (4 h si rien)."), 28, 438, 11, 0xbab6ce, false)
    label(
      b.lidAuthorized ? L("Sans mot de passe désormais.") : L("Mot de passe demandé une seule fois."), 28,
      454, 11, 0xbab6ce, false)
    if let power = battery() {
      label(
        power.plugged ? L("Batterie {0} %  ·  sur secteur", power.percent) : L("Batterie {0} %  ·  sur batterie", power.percent), 20,
        486, 11, lime)
    }
    label(
      sleepDisabled() ? L("Capot fermé : le Mac continue ✓") : L("Capot fermé : le Mac se met en veille"), 20,
      503, 11, sleepDisabled() ? gold : 0xbab6ce)
  }
}

// Pixel icons for the two tabs.
final class TabKey: Key {
  var icon = [String]()
  var badge = false
  // An icon alone says nothing to VoiceOver.
  func name(_ text: String) {
    toolTip = text
    setAccessibilityLabel(text)
  }
  override func draw(_ rect: NSRect) {
    if active { box(0, 0, bounds.width, bounds.height, lime, 8) } else { glass(0, 0, bounds.width, bounds.height, 8, 0.11) }
    let color = active ? ink : paper
    let text = (title as NSString).size(withAttributes: [.font: police(12)]).width
    // Without a title the icon sits alone in the middle.
    let width = Double(icon.first?.count ?? 9) * 2
    let x = bounds.midX - (title.isEmpty ? width / 2 : (text + 24) / 2)
    pixel(icon, x, 16 - Double(icon.count), 2, ["#": color])
    label(title, x + 24, 9, 12, color, false)
    if badge { box(bounds.width - 12, 4, 8, 8, gold, 4) }
  }
}
let bossTab = [
  " #     # ", " ## # ## ", " ####### ", "#########", "## ### ##", "#########", " # # # # ",
]
let moonTab = [
  "  ##   ####", " ##      # ", "###     #  ", "###    ####", "####       ", " #######   ", "  #####    ",
]

extension Boss {
  func makeRoot() -> NSView {
    final class Root: NSView {
      override var isFlipped: Bool { true }
      override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        guard event.keyCode == 53 else { return false }
        b.escape()
        return true
      }
    }
    let root = Root(frame: NSRect(x: 0, y: 0, width: 380, height: 652))
    root.wantsLayer = true
    let glass = glassBackground(root.bounds)
    glass.autoresizingMask = [.width, .height]
    root.addSubview(glass)
    ui.setFrameOrigin(.init(x: 0, y: 46))
    awakePage.setFrameOrigin(.init(x: 0, y: 46))
    root.addSubview(ui)
    root.addSubview(awakePage)
    scorePage.setFrameOrigin(.init(x: 0, y: 46))
    root.addSubview(scorePage)
    for (i, tab) in [("Token Boss", bossTab), (L("Éveil"), moonTab), ("", cupTab)].enumerated() {
      let key = TabKey(tab.0, [16, 148, 284][i], 10, i == 2 ? 40 : 128, 32) { [weak self] in self?.showTab(i) }
      key.icon = tab.1
      if i == 2 { key.name(L("Classement")) }
      tabs.append(key)
      root.addSubview(key)
    }
    updateKey = makeUpdateKey()
    gearKey = TabKey("", 332, 10, 32, 32) { [weak self] in
      guard let self else { return }
      self.settings.isHidden ? self.showSettings(true) : self.showTab(prefs.integer(forKey: "tab"))
    }
    gearKey.icon = cogTab
    gearKey.name(L("Réglages"))
    root.addSubview(gearKey)
    settings = makeSettings()
    root.addSubview(settings)
    [root, awakePage].forEach { $0.retourner() }
    showTab(prefs.integer(forKey: "tab"))
    return root
  }
  func showTab(_ i: Int) {
    let before = prefs.integer(forKey: "tab")
    prefs.set(i, forKey: "tab")
    showDetails(false)
    showSettings(false)
    if before != i && !testing {
      // A short cross-fade instead of a cut.
      let page: NSView = [ui, awakePage, scorePage][i]
      page.alphaValue = 0
      NSAnimationContext.runAnimationGroup { c in
        c.duration = 0.18
        c.timingFunction = CAMediaTimingFunction(name: .easeOut)
        page.animator().alphaValue = 1
      }
    }
    fitPopover()
    if i == 2 {
      scorePage.refresh()
      scorePage.opened()
    }
    if i == 1 { awakePage.refresh() }
  }
}
