import Cocoa

// Settings: three objects to pick from, "⋯" for the others; a click takes one and throws it at the mascot above.
var reglagesLancer: [Reglage] {
  [Reglage(section: L("Objet"), titre: L("Ce que tu lances"), vue: { GrilleLancers.page.disposer(); return GrilleLancers.page })]
}
// The one that goes with a country, only pointed out by a star: nothing changes by itself.
func lancerDuPays(_ code: String?) -> String? {
  ["FR": "baguette", "US": "burger", "IT": "pizza", "JP": "sushi", "ES": "tomate", "CA": "neige", "CH": "neige", "FI": "neige", "NO": "neige", "SE": "neige", "MX": "taco", "DE": "bretzel", "AT": "bretzel", "GB": "the", "IE": "the", "BR": "ballon", "AR": "ballon"][code ?? ""]
}

// The country's, pizza and snowball; the chosen one is always in sight, first if it is none of these.
func troisLancers(_ pays: String?, _ choisi: String) -> [String] {
  var ids = [String]()
  for id in [lancerDuPays(pays), "pizza", "neige", "fouet"].compactMap({ $0 }) where !ids.contains(id) { ids.append(id) }
  ids = Array(ids.prefix(3))
  return ids.contains(choisi) ? ids : [choisi] + ids.dropLast()
}

final class GrilleLancers: NSView {
  // The settings keep this one: a throw or an unfolded list survives the page being laid out again.
  static let page = GrilleLancers()
  // A real button: keyboard and VoiceOver work by themselves.
  final class Case: NSButton {
    let objet: Lancer
    let run: () -> Void
    init(_ objet: Lancer, _ frame: NSRect, _ run: @escaping () -> Void) {
      (self.objet, self.run) = (objet, run)
      super.init(frame: frame)
      isBordered = false
      title = objet.nom
      target = self
      action = #selector(go)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    @objc func go() { run() }
    override func draw(_ rect: NSRect) {
      let mine = monLancer.id == objet.id, w = bounds.width, conseil = lancerDuPays(monPays) == objet.id
      setAccessibilityLabel(objet.nom + (mine ? ", " + L("choisi") : "") + (conseil ? ", " + L("va bien avec ton pays") : ""))
      glass(0, 0, w, bounds.height, 9, isHighlighted ? 0.2 : 0.08)
      if mine {
        c(lime).setStroke()
        let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 8, yRadius: 8)
        edge.lineWidth = 3
        edge.stroke()
      }
      let d = dessinDe(objet)
      poser(d.vol, NSPoint(x: w / 2, y: 28), bord: d.bord)
      let nom = fit(objet.nom, 10, w - 8, false)
      label(nom.text, w / 2, 53, nom.size, mine ? lime : paper, false, true)
      if conseil { pixel(["  y  ", " yyy ", "yyyyy", " yyy ", " y y "], w - 17, 6, 2, ["y": gold]) }
    }
  }
  // The fourth box. `ouvert` = the others are on show.
  final class Plus: NSButton {
    var ouvert = false
    override var isFlipped: Bool { true }
    override func draw(_ rect: NSRect) {
      glass(0, 0, bounds.width, bounds.height, 9, isHighlighted ? 0.2 : ouvert ? 0.14 : 0.08)
      for n in 0..<3 { box(bounds.width / 2 - 15 + Double(n) * 12, bounds.height / 2 - 3, 6, 6, ouvert ? lime : paper) }
    }
  }
  // The whole stage is the "try" button, for the mouse, the keyboard and VoiceOver.
  final class Essai: NSButton {
    var run = {}
    override func draw(_ rect: NSRect) {}
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill() }
    override var focusRingMaskBounds: NSRect { bounds }
    @objc func go() { run() }
  }
  override var isFlipped: Bool { true }
  static let scene = 116.0
  let plus = Plus(), essai = Essai()
  var deplie = false
  var tas = Tas(), essais = [Tache](), timer: Timer?, melted = 0.0

  init() {
    super.init(frame: NSRect(x: 0, y: 0, width: 324, height: Self.scene))
    essai.frame = NSRect(x: 0, y: 0, width: 324, height: Self.scene)
    essai.isBordered = false
    essai.title = ""
    (essai.target, essai.action) = (essai, #selector(Essai.go))
    essai.run = { [weak self] in self?.essayer(monLancer) }
    (plus.target, plus.action) = (self, #selector(basculer))
    plus.isBordered = false
    plus.title = ""
    disposer()
  }
  required init?(coder: NSCoder) { fatalError() }
  // Places the boxes: three and "⋯" on the first row, all the others below once unfolded.
  func disposer() {
    let w = 75.0, h = 72.0, ids = troisLancers(monPays, monLancer.id)
    let autres = lancers.filter { !ids.contains($0.id) }
    var cases: [NSView] = (ids.map { lancer($0) } + (deplie ? autres : [])).map { objet in
      Case(objet, .zero) { [weak self] in
        monLancer = objet
        self?.essayer(objet)
      }
    }
    cases.insert(plus, at: 3)
    for (n, view) in cases.enumerated() {
      view.frame = NSRect(x: Double(n % 4) * (w + 8), y: Self.scene + 8 + Double(n / 4) * (h + 8), width: w, height: h)
    }
    plus.ouvert = deplie
    plus.setAccessibilityLabel(deplie ? L("Cacher les autres objets") : L("Voir tous les objets"))
    plus.toolTip = plus.accessibilityLabel()
    essai.setAccessibilityLabel(L("Clique pour essayer"))
    subviews = [essai] + cases
    retourner()  // in Arabic the row starts from the right
    setFrameSize(NSSize(width: 324, height: Self.scene + 8 + Double((cases.count + 3) / 4) * (h + 8) - 8))
    needsDisplay = true
  }
  @objc func basculer() {
    deplie.toggle()
    let focus = window?.firstResponder === plus
    disposer()
    var view = superview
    while let v = view, !(v is SettingsPage) { view = v.superview }
    guard let page = view as? SettingsPage else { return }
    let top = page.scroll.contentView.bounds.origin
    page.rebuild()
    page.scroll.documentView?.scroll(top)
    if focus { window?.makeFirstResponder(plus) }
  }
  // Page out of sight: nothing keeps moving, and it comes back folded and clean.
  override func viewDidHide() {
    super.viewDidHide()
    timer?.invalidate()
    (timer, tas, essais, deplie) = (nil, Tas(), [], false)
  }
  // Only for show: no life lost, nothing counted.
  func essayer(_ objet: Lancer) {
    let tache = Tache(objet: objet.id, graine: (essais.last?.graine ?? 0) + 1, depart: now, touche: now + objet.impact)
    essais.removeAll { now - $0.touche > 1.6 }
    essais.append(tache)
    tas.ajouter(tache)
    subviews.forEach { $0.needsDisplay = true }
    needsDisplay = true
    guard timer == nil, !testing else { return }
    timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
      guard let self, self.window?.isVisible == true, self.avancer() else {
        timer.invalidate()
        self?.timer = nil
        return
      }
    }
  }
  // One frame; false once the mascot is clean again.
  func avancer() -> Bool {
    needsDisplay = true
    guard let last = essais.last else { return false }
    if now - last.touche > 1.6 && now - melted > 0.28 {
      melted = now
      tas.retirer(1)
    }
    return now - last.touche < 1.6 || !tas.vide
  }
  override func draw(_ rect: NSRect) {
    glass(0, 0, 324, Self.scene, 9, 0.04)
    let g = NSGraphicsContext.current!.cgContext
    g.saveGState()
    defer { g.restoreGState() }
    g.clip(to: NSRect(x: 0, y: 0, width: 324, height: Self.scene))
    let ia = NSPoint(x: 236, y: 78), moi = NSPoint(x: 62, y: 66), end = NSPoint(x: ia.x - 19, y: ia.y - 6)
    // The latest one that has landed is the one the mascot feels.
    let landed = essais.last { $0.touche <= now } ?? essais.last, objet = lancer(landed?.objet ?? monLancer.id)
    let kept = b.teams[b.id]
    b.teams[b.id] = Team()
    b.teams[b.id].tas[0] = tas
    sprite(1, b.id, moi, true, .ground, 0, essais.last.map { now - $0.depart } ?? 10, essais.isEmpty ? 0 : 1, false, false, muted: false, reverse: false, tas: [])
    sprite(0, b.id, ia, false, .ground, 0, landed.map { now - $0.depart } ?? 10, essais.isEmpty ? 0 : 1, false, false, reverse: false, objet: objet)
    b.teams[b.id] = kept
    for t in essais {
      let o = lancer(t.objet), age = now - t.depart
      if age < (o.id == "fouet" ? 0.53 : o.impact) { whip(o, NSPoint(x: moi.x + 27, y: moi.y + 6), end, age, 1, gold, graine: t.graine) }
      if o.id == "fouet" { burst(end, age - o.impact + 0.14, gold, t.graine) }
      debris(o, end, now - t.touche, 1, t.graine, sol: ia.y + 31, combien: o.id == "fouet" ? 8 : 22)
    }
    if essais.isEmpty { label(L("Clique pour essayer"), 236, 14, 10, 0xbab6ce, false, true) }
  }
}
