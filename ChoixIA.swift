import Cocoa

// The apps that show an AI is on this Mac: the first three of `ias` only know pieces of names.
func installee(_ i: Int) -> Bool {
  let known = ["claude": ["com.anthropic.claudefordesktop"], "chatgpt": ["com.openai.chat", "com.openai.codex"], "codex": ["com.openai.codex"]]
  return (known[ias[i].id] ?? ias[i].apps).contains { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }
}
// Those the player uses (and the one chosen), the installed ones first, each group in its usual order.
func ordreIAs(_ current: Int?, _ here: (Int) -> Bool = installee) -> [Int] {
  let shown = ias.indices.filter { mesIAs.contains($0) || $0 == current }, first = shown.filter(here)
  return first + shown.filter { !first.contains($0) }
}

// Every mascot at a glance, over the menu. Built when it opens and thrown away when it closes: nothing moves, nothing runs.
final class ChoixIA: NSView {
  // A real button: VoiceOver works by itself, the arrows go from one to the next.
  final class Case: NSButton {
    let ia: Int, mine: Bool
    init(_ ia: Int, _ mine: Bool, _ frame: NSRect) {
      (self.ia, self.mine) = (ia, mine)
      super.init(frame: frame)
      isBordered = false
      focusRingType = .none
      title = ias[ia].nom
      setAccessibilityLabel(ias[ia].nom + (mine ? ", " + L("choisi") : ""))
      target = self
      action = #selector(go)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    @objc func go() { (superview as? ChoixIA)?.prendre(ia) }
    override func keyDown(with event: NSEvent) {
      guard let page = superview as? ChoixIA else { return }
      switch event.keyCode {
      case 123: page.bouger(rtl ? 1 : -1)
      case 124: page.bouger(rtl ? -1 : 1)
      case 125: page.bouger(ChoixIA.columns)
      case 126: page.bouger(-ChoixIA.columns)
      case 36, 49, 76: go()
      case 53: page.fermer()
      default: super.keyDown(with: event)
      }
    }
    override func draw(_ rect: NSRect) {
      let w = bounds.width, focused = window?.firstResponder === self
      glass(0, 0, w, bounds.height, 9, isHighlighted ? 0.24 : focused ? 0.18 : 0.08)
      if mine || focused {
        c(mine ? lime : paper).setStroke()
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 8, yRadius: 8)
        edge.lineWidth = mine ? 3 : 2
        edge.stroke()
      }
      // Rested and clean, whatever the match has done to it.
      let kept = b.teams[ia]
      b.teams[ia] = Team()
      sprite(0, ia, NSPoint(x: w / 2, y: 50), true, .ground, 2.1, 10, 0, false, false, muted: false, reverse: false, tas: [])
      b.teams[ia] = kept
      let nom = fit(ias[ia].nom, 12, w - 8, false)
      label(nom.text, w / 2, 90, nom.size, mine ? lime : paper, false, true)
    }
  }
  static let columns = 3
  static weak var ouvert: ChoixIA?
  override var isFlipped: Bool { true }
  let cases: [Case], covered: [NSView]

  static func ouvrir() {
    guard ouvert == nil else { return }
    let page = ChoixIA(b.ui)
    ouvert = page
    b.ui.addSubview(page)
    page.window?.makeFirstResponder(page.cases.first { $0.mine } ?? page.cases.first)
  }
  init(_ menu: NSView) {
    let current = b.mode > 0 ? b.mode - 1 : nil
    cases = ordreIAs(current).enumerated().map { n, ia in
      Case(ia, ia == current, NSRect(x: 17 + Double(n % Self.columns) * 118, y: 58 + Double(n / Self.columns) * 120, width: 110, height: 112))
    }
    covered = menu.subviews.filter { !$0.isHidden }
    super.init(frame: menu.bounds)
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityLabel(L("Choisir une IA"))
    addSubview(Key(L("‹ Retour"), 16, 14, 90, 30) { [weak self] in self?.fermer() })
    cases.forEach(addSubview)
    retourner()
    // What it covers must not answer to Tab or VoiceOver.
    covered.forEach { $0.isHidden = true }
    NotificationCenter.default.addObserver(self, selector: #selector(fermer), name: NSPopover.didCloseNotification, object: b.pop)
  }
  required init?(coder: NSCoder) { fatalError() }
  @objc func fermer() {
    guard superview != nil else { return }
    let window = window
    covered.forEach { $0.isHidden = false }
    removeFromSuperview()
    window?.makeFirstResponder(b.iaKey)
  }
  func prendre(_ ia: Int) {
    fermer()
    b.pick(ia + 1)
  }
  func bouger(_ step: Int) {
    guard let from = cases.firstIndex(where: { $0 === window?.firstResponder }), cases.indices.contains(from + step) else { return }
    window?.makeFirstResponder(cases[from + step])
  }
  override func cancelOperation(_ sender: Any?) { fermer() }
  override func mouseDown(with event: NSEvent) {}  // nothing behind it answers
  override func draw(_ rect: NSRect) {
    miroir = rtl ? bounds.width : nil
    defer { miroir = nil }
    box(0, 0, bounds.width, bounds.height, 0x170e20)
    let titre = fit(L("Choisir une IA"), 16, 240, false)
    label(titre.text, 120, 20, titre.size, paper, false)
  }
}
