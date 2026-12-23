import Cocoa
import UniformTypeIdentifiers

// First launch: nothing runs until the person has said who they are and which AI they use.
// The answers become perso.json, then the app restarts with them.
// Works with any AI that reads images: they paste this with their photo, then paste the answer back.
func avatarPrompt() -> String {
  L("""
  Dessine mon avatar en pixel art d'après la photo que je joins (ou ma description).
  Réponds uniquement avec un JSON : {"couleurs": {...}, "tete": [...], "haut": [...]}
  - couleurs : cheveux, reflets, peau, ombrePeau, tenue, ombreTenue, detailTenue, lunettes, en "#rrggbb".
  - tete : exactement {0} lignes de {1} caractères maximum.
  - haut : exactement {2} lignes de {3} caractères maximum.
  Adapte la coiffure, les lunettes, la barbe et la tenue à la photo, avec les mêmes lettres que ce modèle (espace = transparent).
  tete = {4}
  haut = {5}
  """, defaultHead.count, defaultHead[0].count, defaultJacket.count, defaultJacket[0].count, defaultHead, defaultJacket)
}

// The AI often wraps its JSON in sentences or code fences.
func readAvatar(_ answer: String) -> Perso? {
  guard let a = answer.firstIndex(of: "{"), let z = answer.lastIndex(of: "}"), a < z else { return nil }
  return try? JSONDecoder().decode(Perso.self, from: Data(answer[a...z].utf8))
}

// Runs `body` with this player's drawing and colours on a fresh team (not curled up), then puts everything back.
func withAvatar(_ avatar: Perso, _ body: () -> Void) {
  let saved = (hair, jacket, palette, violet)
  let team = b.teams[0]
  b.teams[0] = Team()
  palette = avatar.palette(defaultPalette)
  hair = Perso.rows(avatar.tete, defaultHead)
  jacket = Perso.rows(avatar.haut, defaultJacket)
  violet = palette["p"]!
  body()
  (hair, jacket, palette, violet) = saved
  b.teams[0] = team
}
func avatarImage(_ avatar: Perso, backdrop: Bool = true) -> NSImage {
  let image = NSImage(size: NSSize(width: 110, height: 120), flipped: true) { _ in true }
  image.lockFocusFlipped(true)
  withAvatar(avatar) {
    if backdrop { box(0, 0, 110, 120, 0x23152f, 10) }
    sprite(1, 0, NSPoint(x: 55, y: 62), true, .ground, 0, 10, 0, false, false, muted: false)
  }
  image.unlockFocus()
  return image
}

// "Ask my AI": only on their click, with their own account. These AIs have a command line tool
// that can answer the app directly; for the others (or without the tool) they copy and paste.
private let codexCommand =
  "if [ -f photo.png ]; then exec codex exec --skip-git-repo-check -i photo.png -- \"$1\"; else exec codex exec --skip-git-repo-check -- \"$1\"; fi"
// By id (IAs.swift).
var aiCommands = [
  "claude": "exec claude -p \"$1\" --allowedTools Read",
  // shortcut: written from Codex's documentation, never run here; any failure falls back to copy/paste.
  "chatgpt": codexCommand, "codex": codexCommand,
]
let aiSites = [
  "claude": "https://claude.ai/new", "chatgpt": "https://chatgpt.com/", "codex": "https://chatgpt.com/",
  "gemini": "https://gemini.google.com/app", "muse": "https://www.meta.ai/", "vibe": "https://chat.mistral.ai/chat",
  "grok": "https://grok.com/", "perplexity": "https://www.perplexity.ai/", "copilot": "https://copilot.microsoft.com/",
  "deepseek": "https://chat.deepseek.com/",
]
var openSite: (String) -> Void = { if let url = URL(string: $0) { NSWorkspace.shared.open(url) } }

func askAI(_ ai: String, _ prompt: String, photo: NSImage?, done: @escaping (String?) -> Void) {
  guard let command = aiCommands[ai] else { return done(nil) }
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tb-ia-\(UUID().uuidString)")
  guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil
  else { return done(nil) }
  if let photo {
    // 768 px is plenty for a 19 pixel wide head, and costs far fewer tokens than the original.
    let scale = min(1, 768 / max(photo.size.width, photo.size.height, 1))
    let size = NSSize(width: photo.size.width * scale, height: photo.size.height * scale)
    let small = NSImage(size: size, flipped: false) { photo.draw(in: $0); return true }
    guard let tiff = small.tiffRepresentation,
      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
      (try? png.write(to: folder.appendingPathComponent("photo.png"))) != nil
    else { return done(nil) }
  }
  let run = Process()
  let out = Pipe()
  run.executableURL = URL(fileURLWithPath: "/bin/zsh")
  run.arguments = ["-lc", "PATH=\"$HOME/.local/bin:/opt/homebrew/bin:$PATH\"; " + command, "tokenboss", prompt]
  run.currentDirectoryURL = folder
  run.standardInput = FileHandle.nullDevice
  run.standardOutput = out
  run.standardError = FileHandle.nullDevice
  DispatchQueue.global(qos: .userInitiated).async {
    var answer: String?
    if (try? run.run()) != nil {
      DispatchQueue.global().asyncAfter(deadline: .now() + 240) { if run.isRunning { run.terminate() } }
      let data = out.fileHandleForReading.readDataToEndOfFile()
      run.waitUntilExit()
      if run.terminationStatus == 0 { answer = String(decoding: data, as: UTF8.self) }
    }
    try? FileManager.default.removeItem(at: folder)
    DispatchQueue.main.async { done(answer) }
  }
}

// Real glass behind a window or panel: whatever is behind shows through, blurred.
func glassBackground(_ frame: NSRect) -> NSVisualEffectView {
  let glass = NSVisualEffectView(frame: frame)
  glass.material = .hudWindow
  glass.blendingMode = .behindWindow
  glass.state = .active
  glass.autoresizingMask = [.width, .height]
  return glass
}

// A choice with a picture above its name.
final class Tuile: Key {
  var dessin: () -> Void = {}
  override func draw(_ rect: NSRect) {
    box(0, 0, bounds.width, bounds.height, active ? lime : 0xffffff, 10, active ? 0.28 : 0.07)
    if active {
      c(lime).setStroke()
      let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10)
      edge.lineWidth = 2
      edge.stroke()
    }
    dessin()
    label(title, bounds.midX, bounds.height - 22, 12, paper, false, true)
  }
}
// Both characters and the chosen object: a click throws it. Nothing moves once the throw is over.
final class Essai: NSView {
  override var isFlipped: Bool { true }
  var ia = 0, avatar = Perso(), objet = monLancer, when = -100.0, coups = 0
  private var timer: Timer?
  func lancer() {
    coups += 1
    when = now
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] t in
      guard let self, self.window != nil, now - self.when < 2.7 else { t.invalidate(); self?.needsDisplay = true; return }
      self.needsDisplay = true
    }
    if b.sound, let bruit = b.son(objet, false) {
      bruit.currentTime = 0
      bruit.play()
    }
    needsDisplay = true
  }
  override func mouseDown(with event: NSEvent) { lancer() }
  override func draw(_ rect: NSRect) {
    glass(0, 0, bounds.width, bounds.height)
    let g = NSGraphicsContext.current!.cgContext
    g.saveGState()
    g.translateBy(x: (bounds.width - 420) / 2, y: 4)
    let lines = avatar.shouts
    // Never the eighth blow in a row: the mascot would strike back.
    withAvatar(avatar) { stage(ia, now, now - when, coups == 0 ? 0 : (coups - 1) % 6 + 1, lines[coups % lines.count], false, objet: objet) }
    g.restoreGState()
  }
}

// The welcome, one short question at a time. It is also used to redo the character, and once to offer the
// country and the object to people who already had the app.
final class Accueil: NSObject {
  enum Etape { case langue, ias, toi, perso, objet }
  final class Fond: NSView { override var isFlipped: Bool { true } }
  static let taille = NSSize(width: 680, height: 580)
  let etapes: [Etape]
  private(set) var etape = 0
  let window = NSWindow(
    contentRect: NSRect(origin: .zero, size: Accueil.taille), styleMask: [.titled, .fullSizeContentView],
    backing: .buffered, defer: false)
  let fond = Fond(frame: NSRect(origin: .zero, size: Accueil.taille))
  private var page = Fond()
  let name = NSTextField(), other = NSTextField()
  let plan = NSComboBox(), price = NSComboBox(), words = NSComboBox(), callsMe = NSComboBox(), iCall = NSComboBox()
  let photo = NSImageView(), avatar = NSImageView(), essai = Essai(frame: NSRect(x: 0, y: 0, width: 600, height: 190))
  let aiLines = NSTextView(), myLines = NSTextView(), answer = NSTextView()
  let message = NSTextField(wrappingLabelWithString: "")
  let pays = NSPopUpButton(), principale = NSPopUpButton()
  private(set) var next = Key("", 0, 0, 0, 0) {}, back = Key("", 0, 0, 0, 0) {}
  private(set) var drawButton = Key("", 0, 0, 0, 0) {}, linesButton = Key("", 0, 0, 0, 0) {}
  var choisies = [String]()  // ids of their AIs, and "autre"
  var main: String?  // the one they use most
  var gratuit = true
  var objet = monLancer
  private var drawn: Perso?
  private let avant = (langue, prefs.string(forKey: "langue"))
  var done: () -> Void = {}
  var cancel: (() -> Void)?  // set when there is a way back: the first button then closes the window instead of quitting

  init(_ etapes: [Etape] = [.langue, .ias, .toi, .perso, .objet]) {
    self.etapes = etapes
    super.init()
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .darkAqua)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.isMovableByWindowBackground = true
    let root = window.contentView!
    root.addSubview(glassBackground(root.bounds))
    root.addSubview(fond)
    photo.isEditable = true  // accepts a dragged picture
    photo.imageFrameStyle = .grayBezel
    photo.imageScaling = .scaleProportionallyUpOrDown
    for t in [answer, aiLines, myLines] {
      t.isRichText = false
      t.font = .systemFont(ofSize: 12)
      t.autoresizingMask = .width
    }
    message.textColor = .systemOrange
    message.font = .systemFont(ofSize: 12, weight: .semibold)
    message.maximumNumberOfLines = 2
    // Redoing it starts from the last answers.
    choisies = perso.ias ?? [perso.iaID].compactMap { $0 }
    if let typed = perso.ia, perso.iaID == nil {
      choisies.append("autre")
      other.stringValue = typed
      main = "autre"
    } else {
      main = perso.iaID
    }
    name.stringValue = perso.nom ?? ""
    callsMe.stringValue = perso.surnom ?? ""
    iCall.stringValue = perso.surnomIA ?? ""
    words.stringValue = perso.tics?.joined(separator: ", ") ?? ""
    price.stringValue = perso.prix ?? ""
    plan.stringValue = perso.abonnement ?? ""
    gratuit = perso.gratuit ?? (perso.prix == nil)
    aiLines.string = perso.repliquesIA?.joined(separator: "\n") ?? ""
    myLines.string = perso.cris?.joined(separator: "\n") ?? ""
    build()
  }

  // MARK: The page being shown

  // Everything is placed from the left; Arabic mirrors the whole page, the characters stay as they are.
  private func put(_ view: NSView, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
    view.frame = NSRect(x: rtl ? page.bounds.width - x - w : x, y: y, width: w, height: h)
    if let field = view as? NSTextField { field.alignment = rtl ? .right : .left; field.baseWritingDirection = rtl ? .rightToLeft : .leftToRight }
    view.userInterfaceLayoutDirection = rtl ? .rightToLeft : .leftToRight
    page.addSubview(view)
  }
  // Returns the height used.
  @discardableResult
  private func text(_ s: String, _ x: Double, _ y: Double, _ w: Double, size: Double = 12, weight: NSFont.Weight = .bold, color: Int = paper) -> Double {
    let t = NSTextField(wrappingLabelWithString: s)
    t.font = .systemFont(ofSize: size, weight: weight)
    t.textColor = c(color)
    t.isSelectable = false
    let h = t.sizeThatFits(NSSize(width: w, height: 300)).height
    put(t, x, y, w, h)
    return h
  }
  private func field(_ f: NSTextField, _ hint: String, _ x: Double, _ y: Double, _ w: Double = 290, _ choices: [String]? = nil) {
    f.placeholderString = hint
    if let choices, let box = f as? NSComboBox {
      box.removeAllItems()
      box.addItems(withObjectValues: choices)
    }
    put(f, x, y, w, 25)
  }
  private func area(_ t: NSTextView, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.borderType = .bezelBorder
    t.frame = NSRect(x: 0, y: 0, width: w - 15, height: h)
    t.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
    scroll.documentView = t
    put(scroll, x, y, w, h)
  }
  @discardableResult
  private func button(_ title: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double = 30, on: Bool = false, _ action: @escaping () -> Void) -> Key {
    let key = Key(title, 0, 0, 0, 0, action)
    key.active = on
    put(key, x, y, w, h)
    return key
  }
  // The language can change on the first step: every text is asked again each time.
  func build() {
    window.makeFirstResponder(nil)
    fond.subviews.forEach { $0.removeFromSuperview() }
    window.title = L("Bienvenue dans Token Boss")
    page = fond
    let step = etapes[etape]
    for i in etapes.indices {
      let dot = NSBox()
      dot.boxType = .custom
      dot.borderWidth = 0
      dot.fillColor = c(i <= etape ? lime : 0x5a4a66)
      put(dot, 40 + Double(i) * 26, 40, 20, 6)
    }
    let (title, hint) = headline(step)
    let h = text(title, 40, 56, 600, size: 22, weight: .heavy)
    text(hint, 40, 58 + h, 600, size: 13, weight: .regular, color: 0xc9c3d6)
    page = Fond(frame: NSRect(x: 40, y: 126, width: 600, height: 384))
    fond.addSubview(page)
    switch step {
    case .langue: pageLangue()
    case .ias: pageIAs()
    case .toi: pageToi()
    case .perso: pagePerso()
    case .objet: pageObjet()
    }
    page = fond
    back = button(etape > 0 ? L("‹ Retour") : etapes.count < 5 ? L("Plus tard") : cancel == nil ? L("Quitter") : L("Annuler"), 40, 528, 110, 34) { [weak self] in self?.previous() }
    next = button("", 480, 528, 160, 34, on: true) { [weak self] in self?.forward() }
    next.keyEquivalent = "\r"
    refreshNext()
    put(message, 162, 528, 306, 34)
  }
  private func headline(_ step: Etape) -> (String, String) {
    switch step {
    case .langue where etapes.count < 5: (L("Du nouveau dans Token Boss"), L("Choisis ton pays et ton objet. Le reste ne change pas."))
    case .langue: (L("Bienvenue dans Token Boss"), L("Ton IA te répond n’importe quoi ? Ici, tu peux te venger. 5 petites étapes et c’est prêt."))
    case .ias: (L("Tes IA"), L("Choisis toutes celles que tu utilises."))
    case .toi: (L("Toi"), L("Pour que vos disputes sonnent vrai. Seul le prénom est obligatoire."))
    case .perso: (L("Ton perso"), L("Facultatif : ton IA te dessine en pixel art d’après une photo."))
    case .objet: (L("Ton objet"), L("Choisis ce que tu lances, et essaie-le tout de suite."))
    }
  }
  // An optional step left empty is skipped with the same single click.
  private func refreshNext() {
    let empty = etapes[etape] == .perso && photo.image == nil && drawn == nil && [answer, aiLines, myLines].allSatisfy { $0.string.isEmpty }
    next.title = etape == etapes.count - 1 ? L("C’est parti !") : empty ? L("Passer") : L("Suivant")
    next.needsDisplay = true
  }

  // MARK: 1. Language and country

  private func pageLangue() {
    text(L("Langue"), 0, 0, 600)
    for (i, (code, nom)) in langues.enumerated() {
      button(nom, Double(i % 3) * 204, 22 + Double(i / 3) * 44, 192, 36, on: code == langue) { [weak self] in
        langue = code
        self?.message.stringValue = ""
        self?.build()
      }
    }
    let y = 22 + Double((langues.count + 2) / 3) * 44 + 18
    text(L("Pays (facultatif)"), 0, y, 600)
    let codes = tousPays
    pays.removeAllItems()
    pays.addItems(withTitles: [L("Aucun")])
    for code in codes {
      // Added one by one: a menu refuses two items of the same name.
      pays.menu?.addItem(withTitle: paysEcrit(code), action: nil, keyEquivalent: "")
    }
    pays.selectItem(at: monPays.flatMap(codes.firstIndex).map { $0 + 1 } ?? 0)
    pays.target = self
    pays.action = #selector(countryChosen)
    put(pays, 0, y + 22, 300, 28)
    text(L("Ton drapeau au classement. Jamais deviné : c’est toi qui choisis."), 0, y + 58, 600, weight: .regular, color: 0xc9c3d6)
  }
  @objc func countryChosen() {
    let i = pays.indexOfSelectedItem - 1
    monPays = i < 0 ? nil : tousPays[i]
  }

  // MARK: 2. Their AIs

  private func pageIAs() {
    let all = ias.indices.filter { ias[$0].id != "autre" }.map { (ias[$0].id, ias[$0].nom, $0) } + [("autre", L("Autre"), -1)]
    let columns = 4, w = 144.0, rows = (all.count + columns - 1) / columns, h = min(100, 288 / Double(rows) - 8)
    for (n, (id, nom, i)) in all.enumerated() {
      let tile = Tuile(nom, 0, 0, 0, 0) { [weak self] in self?.toggle(id) }
      tile.active = choisies.contains(id)
      tile.setAccessibilityLabel(nom + (tile.active ? " ✓" : ""))
      let size = (h - 30) / 66
      tile.dessin = {
        guard i >= 0 else { return label("+", w / 2, h / 2 - 27, 26, paper, false, true) }
        let g = NSGraphicsContext.current!.cgContext
        g.saveGState()
        g.translateBy(x: w / 2, y: 7 + 33 * size)
        g.scaleBy(x: size, y: size)
        sprite(0, i, .zero, true, .ground, 0, 10, 0, false, false, muted: false)
        g.restoreGState()
      }
      put(tile, Double(n % columns) * (w + 8), Double(n / columns) * (h + 8), w, h)
    }
    var y = Double(rows) * (h + 8) + 6
    if choisies.contains("autre") {
      field(other, L("Le nom de ton application d’IA"), 304, y, 296)
    }
    if choisies.count > 1 {
      text(L("La principale"), 0, y + 5, 110)
      principale.removeAllItems()
      choisies.forEach { principale.menu?.addItem(withTitle: nomIA($0), action: nil, keyEquivalent: "") }
      principale.selectItem(at: choisies.firstIndex(of: main ?? "") ?? 0)
      principale.target = self
      principale.action = #selector(mainChosen)
      put(principale, 112, y, 180, 26)
    }
    y += 36
    if !choisies.isEmpty && !choisies.contains("claude") {
      text(L("Le compteur de tokens et la veille automatique marchent seulement avec Claude Code. Tout le reste marche avec ton IA."), 0, y, 600, size: 11, weight: .regular, color: 0xc9c3d6)
    }
  }
  func toggle(_ id: String) {
    if let i = choisies.firstIndex(of: id) { choisies.remove(at: i) } else { choisies.append(id) }
    if main == nil || !choisies.contains(main!) { main = choisies.first }
    message.stringValue = ""
    build()
  }
  @objc func mainChosen() { main = choisies[principale.indexOfSelectedItem] }
  private func nomIA(_ id: String) -> String {
    let typed = other.stringValue.trimmingCharacters(in: .whitespaces)
    return ias.first { $0.id == id }?.nom ?? (typed.isEmpty ? L("Autre") : typed)
  }
  // The name of the main AI, nil until there is one.
  private var chosenAI: String? { main.map(nomIA) }

  // MARK: 3. Them

  private func pageToi() {
    text(L("Ton prénom *"), 0, 0, 290)
    field(name, L("Camille"), 0, 20)
    text(L("Comment ton IA t’appelle"), 0, 60, 290)
    field(callsMe, L("Choisis ou écris"), 0, 80, 290, [L("chef"), L("bro"), L("patron"), L("cheffe"), L("poto"), L("champion")])
    text(L("Comment tu appelles ton IA"), 0, 120, 290)
    field(iCall, L("Choisis ou écris"), 0, 140, 290, [L("mon reuf"), L("frérot"), L("stagiaire"), L("la machine"), L("boss"), L("ma star")])
    text(L("Deux expressions à toi"), 0, 180, 290)
    field(words, L("Choisis ou écris"), 0, 200, 290, [L("wesh, frr"), L("neh, deh"), L("hein, oh"), L("tranquille, carré"), L("bref, voilà")])
    text(L("Ton abonnement à cette IA"), 310, 0, 290)
    button(L("Gratuit"), 310, 20, 141, 34, on: gratuit) { [weak self] in self?.pay(false) }
    button(L("Abonnement"), 459, 20, 141, 34, on: !gratuit) { [weak self] in self?.pay(true) }
    if !gratuit {
      text(L("Lequel"), 310, 68, 290)
      field(plan, L("Choisis ou écris"), 310, 88, 290, ["Pro", "Plus", "Max 5x", "Max 20x", "Team", L("Étudiant")])
      text(L("Prix par mois *"), 310, 128, 290)
      field(price, L("Choisis ou écris"), 310, 148, 290, prixProposes)
    }
    text(L("Token Boss est gratuit. Ça sert seulement aux blagues."), 310, gratuit ? 66 : 186, 290, weight: .regular, color: 0xc9c3d6)
    // A sample of what they will read, so the choices above mean something.
    glass(in: NSRect(x: 0, y: 250, width: 600, height: 92))
    text(L("Exemple"), 14, 260, 570, size: 11, color: lime)
    let p = brouillon
    text(p.replies[0], 14, 280, 570, size: 13)
    text(p.shouts[1], 14, 306, 570, size: 13, color: gold)
    for f in [name, callsMe, iCall, words] as [NSTextField] { f.target = self; f.action = #selector(retyped) }
  }
  private func glass(in frame: NSRect) {
    let card = SettingsPage.Card()
    put(card, frame.minX, frame.minY, frame.width, frame.height)
  }
  @objc private func retyped() { if etapes[etape] == .toi { build() } }
  func pay(_ paid: Bool) {
    gratuit = !paid
    message.stringValue = ""
    build()
  }

  // MARK: 4. Their character

  private func pagePerso() {
    put(photo, 0, 0, 118, 128)
    avatar.image = avatarImage(drawn ?? perso)
    put(avatar, 134, 0, 118, 128)
    text(L("← ta photo"), 0, 132, 118, size: 11, weight: .regular)
    text(L("ton perso"), 134, 132, 118, size: 11, weight: .regular)
    let who = main == nil || (main == "autre" && other.stringValue.isEmpty) ? L("mon IA") : chosenAI!
    button(L("Choisir ma photo…"), 268, 0, 332) { [weak self] in self?.choosePhoto() }
    drawButton = button(L("Dessiner via {0}", who), 268, 36, 332, on: true) { [weak self] in self?.drawAvatar() }
    button(L("Copier la demande"), 268, 72, 332) { [weak self] in self?.copyDrawing() }
    text(L("Si l’app l’a copié : colle chez ton IA, puis sa réponse ici."), 268, 110, 332, size: 11, weight: .regular, color: 0xc9c3d6)
    area(answer, 0, 156, 420, 48)
    button(L("Utiliser la réponse"), 430, 156, 170, 48) { [weak self] in self?.useAnswer() }
    text(L("Répliques (facultatif, une par ligne)"), 0, 224, 330)
    linesButton = button(L("Répliques écrites par {0}", who), 340, 216, 260) { [weak self] in self?.writeLines() }
    text(L("Ce que ton IA te répond :"), 0, 256, 292, size: 11, weight: .regular)
    area(aiLines, 0, 274, 294, 104)
    text(L("Ce que tu lui lances :"), 306, 256, 292, size: 11, weight: .regular)
    area(myLines, 306, 274, 294, 104)
  }

  // MARK: 5. Their object

  private func pageObjet() {
    essai.ia = ias.firstIndex { $0.id == main } ?? 0
    essai.avatar = brouillon
    essai.objet = objet
    put(essai, 0, 0, 600, 190)
    let all = lancers, columns = 4, w = 144.0
    for (n, l) in all.enumerated() {
      button(l.nom, Double(n % columns) * (w + 8), 204 + Double(n / columns) * 42, w, 34, on: l.id == objet.id) { [weak self] in
        guard let self else { return }
        objet = l
        build()
        essai.lancer()
      }
    }
    text(L("Tu pourras changer quand tu veux dans les réglages (l’écrou)."), 0, 204 + Double((all.count + columns - 1) / columns) * 42 + 4, 600, size: 11, weight: .regular, color: 0xc9c3d6)
  }

  // MARK: Moving between the steps

  func forward() {
    message.stringValue = ""
    guard complete(etapes[etape]) else { return }
    if etape == etapes.count - 1 { return finish() }
    etape += 1
    build()
  }
  func previous() {
    message.stringValue = ""
    guard etape == 0 else {
      etape -= 1
      return build()
    }
    guard let cancel else { return NSApp.terminate(nil) }
    // Leaving changes nothing, not even the language tried on the first page.
    if etapes.count == 5 && langue != avant.0 {
      langue = avant.0
      if avant.1 == nil { prefs.removeObject(forKey: "langue") }
    }
    window.orderOut(nil)
    cancel()
  }
  private func typed(_ f: NSTextField) -> String? {
    let t = f.stringValue.trimmingCharacters(in: .whitespaces)
    return t.isEmpty ? nil : t
  }
  // Says what is missing on this step.
  private func complete(_ step: Etape) -> Bool {
    var missing = [String]()
    switch step {
    case .ias:
      if choisies.isEmpty { missing.append(L("ton IA")) }
      if choisies.contains("autre") && typed(other) == nil { missing.append(L("le nom de ton IA")) }
    case .toi:
      if typed(name) == nil { missing.append(L("ton prénom")) }
      if !gratuit && typed(price) == nil { missing.append(L("le prix de ton abonnement")) }
    case .perso:
      // A pasted answer they did not click on still counts.
      if !answer.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        if apply(answer.string) { answer.string = "" } else { missing.append(L("une réponse d’IA lisible (ou vide la case)")) }
      }
    default: break
    }
    if !missing.isEmpty { message.stringValue = L("Il manque : {0}.", missing.joined(separator: ", ")) }
    return missing.isEmpty
  }

  func choosePhoto() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.message = L("Choisis la photo à transformer en perso")
    if panel.runModal() == .OK, let url = panel.url { photo.image = NSImage(contentsOf: url) }
    refreshNext()
  }

  // The lines follow the nicknames and expressions typed so far.
  func linesPrompt() -> String {
    let value = { (f: NSTextField, empty: String) in f.stringValue.isEmpty ? empty : f.stringValue }
    return L("""
      Écris des répliques drôles et courtes pour une petite app : mon IA et moi, en personnages, on se taquine.
      Moi : prénom {0}. Mon IA m’appelle « {1} ».
      Mon IA : {2}. Je l’appelle « {3} ».
      Mes expressions : {4}. Abonnement : {5}.
      Utilise ces surnoms et ces expressions. 45 caractères maximum par réplique.
      Réponds uniquement avec ce JSON :
      {"repliquesIA": [8 répliques que mon IA me dit], "cris": [6 répliques que je lance à mon IA]}
      """, value(name, L("non donné")), value(callsMe, value(name, L("toi"))), chosenAI ?? L("une IA"),
      value(iCall, chosenAI ?? L("l’IA")), value(words, L("aucune")),
      gratuit ? L("gratuit") : L("{0} par mois", value(price, L("inconnu"))))
  }

  private func ask(_ prompt: String, photo picture: NSImage?, button: Key) {
    guard let main, let who = chosenAI else {
      message.stringValue = L("Choisis d’abord ton IA (étape 2).")
      return
    }
    button.dim = true
    button.needsDisplay = true
    message.stringValue = L("{0} travaille… (envoyé à ton compte, sur ton abonnement)", who)
    askAI(main, prompt, photo: picture) { [weak self] reply in
      guard let self else { return }
      button.dim = false
      button.needsDisplay = true
      if let reply, self.apply(reply) { return }
      // No answer possible from here: hand them the request and open their AI.
      self.copy(prompt)
      if let site = aiSites[main] { openSite(site) }
      self.message.stringValue = picture == nil
        ? L("Demande copiée : colle-la dans {0}, puis sa réponse ici.", who)
        : L("Demande copiée : colle-la dans {0} avec ta photo, puis sa réponse ici.", who)
    }
  }
  func drawAvatar() {
    guard let picture = photo.image else {
      message.stringValue = L("Mets d’abord ta photo dans le cadre.")
      return
    }
    ask(avatarPrompt() + "\n" + L("La photo est jointe, ou dans le fichier photo.png du dossier courant."), photo: picture, button: drawButton)
  }
  func writeLines() { ask(linesPrompt(), photo: nil, button: linesButton) }

  // A drawing, lines, or both: whatever the answer holds is used.
  @discardableResult func apply(_ reply: String) -> Bool {
    guard let found = readAvatar(reply) else { return false }
    var used = false
    if found.couleurs != nil || found.tete != nil || found.haut != nil {
      drawn = found
      avatar.image = avatarImage(found)
      used = true
    }
    if let lines = found.repliquesIA, !lines.isEmpty {
      aiLines.string = lines.joined(separator: "\n")
      used = true
    }
    if let lines = found.cris, !lines.isEmpty {
      myLines.string = lines.joined(separator: "\n")
      used = true
    }
    if used { message.stringValue = found.problems.joined(separator: " · ") }
    refreshNext()
    return used
  }
  func useAnswer() {
    if apply(answer.string) {
      answer.string = ""
    } else {
      message.stringValue = L("Je ne trouve ni dessin ni répliques dans cette réponse.")
    }
  }

  func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.center()
    window.makeKeyAndOrderFront(nil)
  }

  private func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }
  func copyDrawing() {
    copy(avatarPrompt())
    message.stringValue = L("Copié. Colle-le dans ton IA avec ta photo.")
  }

  // What perso.json would hold with the answers given so far.
  var brouillon: Perso {
    var p = perso
    if let drawn { (p.couleurs, p.tete, p.haut) = (drawn.couleurs, drawn.tete, drawn.haut) }
    (p.pays, p.lancer) = (monPays, objet.id)
    p.nom = typed(name)
    p.ia = chosenAI
    p.ias = choisies.filter { $0 != "autre" }
    p.apps = choisies.contains("autre") ? typed(other).map { [$0.lowercased()] } : perso.iaID == nil ? nil : perso.apps
    p.gratuit = gratuit
    (p.prix, p.abonnement) = gratuit ? (nil, nil) : (typed(price), typed(plan))
    p.surnom = typed(callsMe)
    p.surnomIA = typed(iCall)
    // Japanese and Arabic have commas of their own.
    let two = words.stringValue.split { ",、،，".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }
    p.tics = two.isEmpty ? nil : two
    let lines = { (t: NSTextView) -> [String]? in
      let l = t.string.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
      return l.isEmpty ? nil : l
    }
    p.repliquesIA = lines(aiLines)
    p.cris = lines(myLines)
    return p
  }

  func finish() {
    monLancer = objet
    prefs.set(true, forKey: "nouveautesV7")
    if etapes.contains(.toi) {
      do { try savePerso(brouillon) } catch {
        message.stringValue = L("Enregistrement impossible : {0}", error.localizedDescription)
        return
      }
      // Show their mascot; with several AIs, follow the one in front. The app then restarts to read the new answers.
      prefs.set(choisies.count > 1 ? 0 : (ias.firstIndex { $0.id == main } ?? 0) + 1, forKey: "mode")
    }
    window.orderOut(nil)
    done()
  }
}

// Writes the settings, keeping the previous ones next to them.
func savePerso(_ p: Perso) throws {
  let files = FileManager.default
  try files.createDirectory(at: persoFile.deletingLastPathComponent(), withIntermediateDirectories: true)
  // Keep the previous answers: redoing the welcome never loses them.
  let previous = persoFile.deletingLastPathComponent().appendingPathComponent("perso.avant.json")
  if files.fileExists(atPath: persoFile.path) {
    try? files.removeItem(at: previous)
    try files.copyItem(at: persoFile, to: previous)
  }
  let encoder = JSONEncoder()
  encoder.outputFormatting = .prettyPrinted
  try encoder.encode(p).write(to: persoFile, options: .atomic)
}

// Without an Edit menu, ⌘C and ⌘V do nothing in a menu bar app.
func installEditMenu() {
  let edit = NSMenu(title: L("Édition"))
  for (title, action, key) in [
    (L("Couper"), #selector(NSText.cut(_:)), "x"), (L("Copier"), #selector(NSText.copy(_:)), "c"),
    (L("Coller"), #selector(NSText.paste(_:)), "v"), (L("Tout sélectionner"), #selector(NSText.selectAll(_:)), "a"),
  ] {
    edit.addItem(withTitle: title, action: action, keyEquivalent: key)
  }
  let item = NSMenuItem()
  item.submenu = edit
  NSApp.mainMenu = NSMenu()
  NSApp.mainMenu?.addItem(item)
}

extension Boss {
  func startWelcome() {
    // Kept from the first launch: once perso.json exists, an app without this setting is an older, French one.
    if !testing { prefs.set(langue, forKey: "langue") }
    installEditMenu()
    let welcome = Accueil()
    welcome.done = restartApp
    accueil = welcome
    update()
    welcome.show()
  }
  // Once, for people who had the app before countries and objects: they redo nothing, and "later" is a fine answer.
  func proposeNews() -> Bool {
    guard !prefs.bool(forKey: "nouveautesV7") else { return false }
    prefs.set(true, forKey: "nouveautesV7")
    let before = langue
    prefs.set(before, forKey: "langue")
    let news = Accueil([.langue, .objet])
    let close = { [weak self] in
      if langue != before { return restartApp() }
      self?.accueil = nil
      self?.update()
    }
    (news.done, news.cancel) = (close, close)
    accueil = news
    update()
    news.show()
    return true
  }
}

// A fresh copy of the app reads the new settings.
func restartApp() {
  let open = Process()
  open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
  open.arguments = ["-n", Bundle.main.bundlePath]
  try? open.run()
  NSApp.terminate(nil)
}
