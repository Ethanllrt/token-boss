import Cocoa

private let gris = 0xbab6ce, sombre = 0x512d58

// Text on several lines, cut where each language allows it.
func enLignes(_ text: String, _ size: Double, _ width: Double) -> [String] {
  let all = text as NSString
  let setter = CTTypesetterCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: police(size)]))
  var lines = [String](), i = 0
  while i < all.length {
    let n = max(1, CTTypesetterSuggestLineBreak(setter, i, width))
    lines.append(all.substring(with: NSRange(location: i, length: n)).trimmingCharacters(in: .whitespaces))
    i += n
  }
  return lines
}
private func aDroite(_ text: String, _ x: Double, _ y: Double, _ size: Double, _ color: Int) {
  label(text, x - largeur(text, size, mono: true), y, size, color)
}
// The same little blocks as the microphone's meter, over the whole width.
private func jauge(_ x: Double, _ y: Double, _ w: Double, _ share: Double, _ color: Int) {
  let n = Int(w / 7), pleins = max(1, Int((Double(n) * share).rounded()))
  for i in 0..<n { box(x + Double(i) * 7, y, 5, 6, i < pleins ? color : sombre, 1) }
}
private func pourcent(_ share: Double) -> String {
  let texte = share > 0 && share < 0.01 ? "<1 %" : "\(Int((share * 100).rounded())) %"
  return rtl ? "\u{200e}" + texte + "\u{200e}" : texte  // inside Arabic, "<1" would turn into "1>"
}
// "14 h", "2 PM": as people say it.
private func heureRonde(_ h: Int) -> String {
  let f = DateFormatter()
  f.locale = Locale.current.identifier.hasPrefix(langue) ? .current : Locale(identifier: monPays.map { langue + "_" + $0 } ?? langue)
  f.setLocalizedDateFormatFromTemplate("j")
  return f.string(from: Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: Date()) ?? Date())
}

// What Claude says of its day. It is his meal: never a reproach.
func phraseTokens(_ rows: [ProjetJour]) -> String {
  guard let first = rows.first else { return L("Rien au menu aujourd’hui. Je fais la sieste.") }
  func court(_ p: ProjetJour) -> String { fit(p.name, 12, 130, false).text }
  let total = rows.reduce(0) { $0 + $1.used }
  if total < 100_000 { return L("Un petit café et je suis à toi.") }
  if rows.count > 1, Double(rows[1].used) > Double(first.used) * 0.85 { return L("{0} ou {1} ? J’ai repris des deux.", court(first), court(rows[1])) }
  if rows.count > 1, Double(first.used) > Double(total) * 0.8 { return L("Il n’y en a que pour {0}. J’adore.", court(first)) }
  if total < 1_000_000 { return L("{0} m’a ouvert l’appétit.", court(first)) }
  return total < 5_000_000 ? L("{0}, c’est mon plat du jour !", court(first)) : L("{0} m’a régalé. Je desserre la ceinture.", court(first))
}

// Claude sits on the day's pile of tokens, with the name of the hungriest project planted in it.
private final class Vitrine: NSView {
  override var isFlipped: Bool { true }
  var rows = [ProjetJour]() {
    didSet {
      needsDisplay = true
      setAccessibilityLabel(phraseTokens(rows) + " " + L("{0} TOKENS AUJOURD’HUI", exact(rows.reduce(0) { $0 + $1.used })))
    }
  }
  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
  override func draw(_ rect: NSRect) {
    miroir = rtl ? bounds.width : nil
    defer { miroir = nil }
    let total = rows.reduce(0) { $0 + $1.used }, sol = 130.0, milieu = 88.0
    glass(0, 0, 348, 140)
    for x in stride(from: 12.0, to: 340, by: 16) { for y in stride(from: 12.0, to: 132, by: 16) { box(x, y, 2, 2, 0x593060, 0, 0.6) } }
    box(12, sol, 324, 2, 0x494958)
    // The pile: more rows of coins as the day goes.
    let rangs = total == 0 ? 0 : total < 100_000 ? 5 : total < 1_000_000 ? 7 : total < 5_000_000 ? 9 : 11
    for r in 0..<rangs {
      let n = 5 + (rangs - r)
      for i in 0..<n {
        let x = milieu - Double(n) * 5 + Double(i) * 10, y = sol - Double(r + 1) * 5
        box(x, y, 10, 5, 0xa86a14)
        box(x, y, 9, 4, (i * 7 + r * 3) % 5 == 0 ? 0xffe08a : gold)
        box(x + 1, y, 3, 1, 0xfff3c4)
      }
    }
    let g = NSGraphicsContext.current!.cgContext, sens = miroir
    g.saveGState()
    miroir = nil  // the characters never turn around
    let x = rtl ? 348 - milieu : milieu, kept = b.teams[0]
    b.teams[0] = Team()  // well fed, whatever happens in the game
    let pieds = NSPoint(x: x, y: sol - (total == 0 ? 31 : Double(rangs) * 5 + 28))
    sprite(0, 0, pieds, !rtl, total == 0 ? .ground : .hang, 1, 10, 0, total == 0, false, reverse: false, tas: [])
    if total == 0 { snore(x + 34, pieds.y - 34) }
    b.teams[0] = kept
    miroir = sens
    g.restoreGState()
    if let first = rows.first {
      let nom = fit(first.name, 11, 118, false), w = largeur(nom.text, nom.size) + 18
      box(milieu - w / 2 - 2, sol - 24, w + 4, 22, ink)
      box(milieu - w / 2, sol - 22, w, 18, 0x8a5a2b)
      box(milieu - w / 2, sol - 22, w, 3, 0xb47a3f)
      label(nom.text, milieu, sol - 20, nom.size, paper, false, true)
    }
    // The bubble, as tall as what is said.
    let lignes = enLignes(phraseTokens(rows), 12, 138), h = Double(lignes.count) * 16 + 16
    let y = max(8, 56 - h / 2)
    box(170, y, 162, h, ink)
    box(168, y + 2, 166, h - 4, ink)
    box(170, y + 2, 162, h - 4, paper)
    box(162, y + h / 2 - 3, 8, 8, ink)
    box(164, y + h / 2 - 1, 8, 4, paper)
    for (i, l) in lignes.enumerated() { label(l, 251, y + 8 + Double(i) * 16, 12, ink, false, true) }
  }
}

// One project of the list: a real button, that lights up under the mouse or the keyboard.
private final class Ligne: NSButton {
  var projet: ProjetJour, part = 0.0, rang = 0
  private var survol = false { didSet { needsDisplay = true } }
  private let run: (ProjetJour) -> Void
  init(_ projet: ProjetJour, _ run: @escaping (ProjetJour) -> Void) {
    (self.projet, self.run) = (projet, run)
    super.init(frame: .zero)
    isBordered = false
    focusRingType = .none
    target = self
    action = #selector(go)
  }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  @objc func go() { run(projet) }
  func montrer(_ p: ProjetJour, _ share: Double, _ n: Int) {
    (projet, part, rang) = (p, share, n)
    title = p.name
    setAccessibilityLabel("\(p.name), \(exact(p.used)), \(pourcent(share))")
    needsDisplay = true
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }
  override func mouseEntered(with event: NSEvent) { survol = true }
  override func mouseExited(with event: NSEvent) { survol = false }
  override func viewDidHide() { survol = false }
  override func becomeFirstResponder() -> Bool {
    needsDisplay = true
    scrollToVisible(bounds)
    return super.becomeFirstResponder()
  }
  override func resignFirstResponder() -> Bool {
    needsDisplay = true
    return super.resignFirstResponder()
  }
  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case 36, 49, 76: performClick(nil)
    case 125, 126:
      let all = superview!.subviews, i = all.firstIndex(of: self)! + (event.keyCode == 125 ? 1 : -1)
      if all.indices.contains(i) { window?.makeFirstResponder(all[i]) }
    default: nextResponder?.keyDown(with: event)  // Escape goes back, in the page
    }
  }
  override func draw(_ rect: NSRect) {
    miroir = rtl ? bounds.width : nil
    defer { miroir = nil }
    let vif = survol || isHighlighted || window?.firstResponder === self, color = rang == 0 ? gold : lime
    glass(0, 0, 348, 50, 9, vif ? 0.18 : 0.07)
    if vif { box(0, 9, 3, 32, color) }
    let nombre = exact(projet.used), nom = fit(projet.name, 13, 300 - largeur(nombre, 12, mono: true), false)
    label(nom.text, 12, 7, nom.size, paper, false)
    aDroite(nombre, 322, 8, 12, color)
    jauge(12, 26, 312, part, color)
    label(L("{0}  ·  dernier échange à {1}", pourcent(part), heure(projet.fin)), 12, 35, 9, gris)
    pixel(["#  ", " # ", "  #", " # ", "#  "], 330, 20, 2, ["#": vif ? paper : gris])
  }
}
private final class Pile: NSView {
  override var isFlipped: Bool { true }
}

// One project's day. What is drawn is also given to VoiceOver, block by block.
private final class Fiche: NSView {
  override var isFlipped: Bool { true }
  var lus = [(texte: String, zone: NSRect)]()
  var projet: ProjetJour? {
    didSet {
      setFrameSize(NSSize(width: 348, height: tracer(false)))
      needsDisplay = true
    }
  }
  var totalJour = 1
  override func draw(_ rect: NSRect) {
    miroir = rtl ? bounds.width : nil
    defer { miroir = nil }
    _ = tracer(true)
  }
  override func accessibilityChildren() -> [Any]? {
    lus.map { texte, zone in
      NSAccessibilityElement.element(
        withRole: .staticText, frame: NSAccessibility.screenRect(fromView: self, rect: zone), label: texte, parent: self)
    }
  }
  // Lays the page out from top to bottom and returns its height; draws it only when asked.
  private func tracer(_ dessine: Bool) -> Double {
    guard let p = projet else { return 0 }
    lus = []
    var y = 0.0
    func bloc(_ h: Double, _ texte: String, _ dessin: () -> Void) {
      lus.append((texte, NSRect(x: 0, y: y, width: 348, height: h)))
      if dessine { dessin() }
      y += h
    }
    func titre(_ t: String, _ note: String = "") {
      y += 14
      bloc(20, t + " " + note) {
        label(t, 2, y, 11, lime)
        if !note.isEmpty { aDroite(note, 346, y, 11, gold) }
      }
    }
    func parts(_ list: [(name: String, used: Int)]) {
      for (i, e) in list.enumerated() {
        let share = Double(e.used) / Double(max(1, p.used)), combien = pourcent(share)
        bloc(34, "\(e.name), \(combien)") {
          let nom = fit(e.name, 12, 280, false)
          label(nom.text, 2, y + 2, nom.size, paper, false)
          aDroite(combien, 346, y + 3, 11, i == 0 ? gold : lime)
          jauge(2, y + 21, 346, share, i == 0 ? gold : lime)
        }
      }
    }
    let share = pourcent(Double(p.used) / Double(max(1, totalJour))), de = L("de {0} à {1}", heure(p.debut), heure(p.fin))
    bloc(62, "\(exact(p.used)), \(de), \(share) \(L("de ta journée"))") {
      glass(0, y, 348, 62)
      label(exact(p.used), 12, y + 8, 22, lime)
      aDroite(share, 336, y + 8, 22, gold)
      label(de, 12, y + 38, 11, gris, false)
      let note = L("de ta journée")
      label(note, 336 - largeur(note, 11), y + 38, 11, gris, false)
    }
    let pic = p.heures.max()!, a = p.heures.firstIndex(of: pic)!
    titre(L("HEURE PAR HEURE"), L("pic à {0}", heureRonde(a)))
    bloc(100, p.heures.enumerated().filter { $0.1 > 0 }.map { "\(heureRonde($0.0)) : \(exact($0.1))" }.joined(separator: ", ")) {
      for (h, n) in p.heures.enumerated() {
        let blocs = n == 0 ? 0 : max(1, Int((Double(n) / Double(max(1, pic)) * 13).rounded())), x = 6 + Double(h) * 14
        box(x, y + 79, 12, 3, sombre)
        for k in 0..<blocs { box(x, y + 73 - Double(k) * 6, 12, 5, h == a ? gold : lime) }
        if h % 6 == 0 { label(heureRonde(h), x, y + 85, 10, gris, false) }
      }
    }
    titre(L("SES CONVERSATIONS"))
    parts(p.conversations)
    titre(L("MODÈLES"))
    parts(p.modeles)
    titre(L("CE QUI EST COMPTÉ"))
    for (nom, n, aide) in [
      (L("Envoyés"), p.sent, L("Ce que Claude découvre : tes messages, tes fichiers, les résultats de ses commandes.")),
      (L("Écrits"), p.written, L("Ce que Claude produit : ses réponses, son code, ses réflexions.")),
      (L("Relus"), p.cached, L("Ce qu’il avait déjà en tête et relit à chaque message. Pas dans le total.")),
    ] {
      let lignes = enLignes(aide, 10, 340)
      bloc(26 + Double(lignes.count) * 13, "\(nom), \(exact(n)). \(aide)") {
        label(nom, 2, y, 12, paper, false)
        aDroite(exact(n), 346, y, 12, nom == L("Relus") ? gris : lime)
        for (i, l) in lignes.enumerated() { label(l, 2, y + 17 + Double(i) * 13, 10, gris, false) }
      }
    }
    return y + 8
  }
}

// Opened by clicking the day's token count: where those tokens went, then one project's day.
final class TokenDetails: NSView {
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  private let vitrine = Vitrine(frame: NSRect(x: 16, y: 160, width: 348, height: 140)), pile = Pile(), fiche = Fiche()
  let liste = NSScrollView(frame: NSRect(x: 16, y: 252, width: 348, height: 284))
  let detail = NSScrollView(frame: NSRect(x: 16, y: 54, width: 348, height: 504))
  // Nothing to list yet: the scene takes the middle of the page.
  private var haut: Double { rows.isEmpty ? 160 : 52 }
  private(set) var ouvert: String?  // the key of the project on screen
  var close: () -> Void = {}
  var rows = [ProjetJour]() {
    didSet {
      vitrine.rows = rows
      vitrine.setFrameOrigin(NSPoint(x: 16, y: haut))
      let total = max(1, rows.reduce(0) { $0 + $1.used })
      while pile.subviews.count > rows.count { pile.subviews.last!.removeFromSuperview() }
      for (i, row) in rows.enumerated() {
        if i == pile.subviews.count {
          let ligne = Ligne(row) { [weak self] in self?.ouvrir($0.cle) }
          ligne.frame = NSRect(x: 0, y: Double(i) * 56, width: 348, height: 50)
          pile.addSubview(ligne)
        }
        (pile.subviews[i] as! Ligne).montrer(row, Double(row.used) / Double(total), i)
      }
      pile.setFrameSize(NSSize(width: 348, height: max(284, Double(rows.count) * 56 - 6)))
      if ouvert != nil { remplir() }
      needsDisplay = true
    }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    addSubview(Key(L("‹ Retour"), 16, 14, 90, 30) { [weak self] in self?.retour() })
    addSubview(vitrine)
    for (scroll, page) in [(liste, pile as NSView), (detail, fiche)] {
      scroll.drawsBackground = false
      scroll.hasVerticalScroller = true
      scroll.scrollerStyle = .overlay
      scroll.documentView = page
      addSubview(scroll)
    }
    detail.isHidden = true
  }
  required init?(coder: NSCoder) { fatalError() }

  // Hidden, it goes back to the list: that is what the next opening shows.
  override var isHidden: Bool {
    didSet {
      if isHidden { montrer(nil) } else { window?.makeFirstResponder(self) }
    }
  }
  func ouvrir(_ cle: String) {
    montrer(cle)
    detail.documentView!.scroll(.zero)
    window?.makeFirstResponder(self)
  }
  // From a project to the list, where it was left; from the list to the menu.
  func retour() {
    guard let cle = ouvert else { return close() }
    montrer(nil)
    window?.makeFirstResponder(pile.subviews.first { ($0 as! Ligne).projet.cle == cle } ?? self)
  }
  private func montrer(_ cle: String?) {
    guard cle != ouvert else { return }
    if window != nil, !effetsReduits, !testing {
      let fondu = CATransition()
      fondu.duration = 0.16
      layer?.add(fondu, forKey: "page")
    }
    ouvert = cle
    remplir()
  }
  // After midnight the project on screen may be gone: back to the list.
  private func remplir() {
    fiche.totalJour = rows.reduce(0) { $0 + $1.used }
    fiche.projet = rows.first { $0.cle == ouvert }
    if fiche.projet == nil { ouvert = nil }
    detail.isHidden = ouvert == nil
    [liste, vitrine].forEach { $0.isHidden = ouvert != nil }
    needsDisplay = true
  }
  override func keyDown(with event: NSEvent) {
    switch (event.keyCode, ouvert) {
    case (53, _): retour()
    case (125, nil), (126, nil): window?.makeFirstResponder(pile.subviews.first ?? self)
    case (125, _), (126, _):
      let page = detail.documentView!, y = detail.contentView.bounds.minY + (event.keyCode == 125 ? 60 : -60)
      page.scroll(NSPoint(x: 0, y: clamp(y, 0, max(0, page.frame.height - detail.frame.height))))
    default: super.keyDown(with: event)
    }
  }

  override func draw(_ rect: NSRect) {
    miroir = rtl ? bounds.width : nil
    defer { miroir = nil }
    box(0, 0, bounds.width, bounds.height, 0x170e20)
    let nom = fit(fiche.projet?.name ?? L("PAR PROJET"), 16, 240, false)
    label(nom.text, 120, 20, nom.size, paper, false)
    guard ouvert == nil else { return }
    label(L("{0} TOKENS AUJOURD’HUI", exact(rows.reduce(0) { $0 + $1.used })), 190, haut + 152, 15, lime, true, true)
    label(L("Claude Code sur ce Mac, depuis minuit"), 190, haut + 175, 10, gris, false, true)
    if !rows.isEmpty { label(L("Écrits + envoyés · cache relu non compté"), 190, 544, 10, gris, false, true) }
  }
}
