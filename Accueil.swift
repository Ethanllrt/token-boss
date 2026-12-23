import Cocoa
import UniformTypeIdentifiers

// First launch: nothing runs until the person has said who they are and which AI they use.
// The answers become perso.json, then the app restarts with them.
let aiChoices = ["Claude", "ChatGPT", "Codex", "Gemini", "Cursor", "Le Chat", "Perplexity", "Autre"]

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
var aiCommands = [
  "Claude": "exec claude -p \"$1\" --allowedTools Read",
  // shortcut: written from Codex's documentation, never run here; any failure falls back to copy/paste.
  "ChatGPT": codexCommand, "Codex": codexCommand,
]
let aiSites = [
  "Claude": "https://claude.ai/new", "ChatGPT": "https://chatgpt.com/", "Codex": "https://chatgpt.com/",
  "Gemini": "https://gemini.google.com/app", "Le Chat": "https://chat.mistral.ai/chat",
  "Perplexity": "https://www.perplexity.ai/",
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

final class Accueil: NSObject {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 760, height: 660), styleMask: [.titled, .fullSizeContentView],
    backing: .buffered, defer: false)
  let name = NSTextField(), other = NSTextField()
  let plan = NSComboBox(), price = NSComboBox(), words = NSComboBox(), callsMe = NSComboBox(), iCall = NSComboBox()
  let photo = NSImageView()
  let drawButton = NSButton(), linesButton = NSButton()
  private var drawn: Perso?
  let ai = NSPopUpButton()
  let paid = NSSegmentedControl(labels: [L("Gratuit"), L("Abonnement")], trackingMode: .selectOne, target: nil, action: nil)
  let aiLines = NSTextView(), myLines = NSTextView(), answer = NSTextView()
  let avatar = NSImageView(), message = NSTextField(labelWithString: "")
  var done: () -> Void = {}
  var cancel: (() -> Void)?  // set when this is a redo: the first button then goes back instead of quitting

  override init() {
    super.init()
    window.title = L("Bienvenue dans Token Boss")
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .darkAqua)
    window.titlebarAppearsTransparent = true
    window.isMovableByWindowBackground = true
    let root = window.contentView!
    root.addSubview(glassBackground(root.bounds))
    var y = 0.0
    func put(_ view: NSView, _ x: Double, _ w: Double, _ h: Double) {
      view.frame = NSRect(x: x, y: 660 - y - h, width: w, height: h)
      root.addSubview(view)
      y += h + 6
    }
    func title(_ text: String, _ x: Double) {
      let t = NSTextField(labelWithString: text)
      t.font = .boldSystemFont(ofSize: 12)
      put(t, x, 340, 18)
    }
    func field(_ f: NSTextField, _ hint: String, _ x: Double) {
      f.placeholderString = hint
      put(f, x, 340, 24)
    }
    func area(_ t: NSTextView, _ x: Double, _ h: Double) {
      let scroll = NSScrollView()
      scroll.hasVerticalScroller = true
      scroll.borderType = .bezelBorder
      t.frame = NSRect(x: 0, y: 0, width: 325, height: h)
      t.isRichText = false
      t.autoresizingMask = .width
      scroll.documentView = t
      put(scroll, x, 340, h)
    }
    func button(_ text: String, _ action: Selector, _ x: Double, _ w: Double) {
      put(NSButton(title: text, target: self, action: action), x, w, 30)
    }

    plan.addItems(withObjectValues: ["Pro", "Plus", "Max 5x", "Max 20x", "Team", L("Étudiant")])
    price.addItems(withObjectValues: ["8 €", "20 €", "23 €", "100 €", "200 €"])
    callsMe.addItems(withObjectValues: [L("chef"), L("bro"), L("patron"), L("cheffe"), L("poto"), L("maître")])
    iCall.addItems(withObjectValues: [L("mon reuf"), L("frérot"), L("stagiaire"), L("la machine"), L("boss"), L("ma star")])
    words.addItems(withObjectValues: [L("wesh, frr"), L("neh, deh"), L("hein, oh"), L("tah, wallah"), L("bref, voilà")])

    y = 40
    title(L("1. Ton prénom *"), 30)
    field(name, L("Camille"), 30)
    title(L("2. Ton IA *"), 30)
    ai.addItems(withTitles: [L("Choisis…")] + aiChoices.map { $0 == "Autre" ? L("Autre") : $0 })
    ai.target = self
    ai.action = #selector(aiChanged)
    put(ai, 30, 340, 26)
    field(other, L("Si « Autre » : le nom de l’application"), 30)
    title(L("3. Ton abonnement *"), 30)
    put(paid, 30, 340, 26)
    field(plan, L("Lequel ? Choisis ou écris"), 30)
    field(price, L("Prix par mois : choisis ou écris"), 30)
    title(L("4. Vos surnoms (choisis ou écris)"), 30)
    field(callsMe, L("Comment ton IA t’appelle"), 30)
    field(iCall, L("Comment tu appelles ton IA"), 30)
    field(words, L("Deux expressions à toi"), 30)

    y = 40
    title(L("5. Ton perso (facultatif)"), 390)
    photo.isEditable = true  // accepts a dragged picture
    photo.imageFrameStyle = .grayBezel
    photo.imageScaling = .scaleProportionallyUpOrDown
    put(photo, 390, 110, 120)
    y -= 126
    avatar.image = avatarImage(Perso())
    put(avatar, 620, 110, 120)
    y -= 126
    put(NSTextField(labelWithString: L("← ta photo")), 506, 100, 18)
    put(NSTextField(labelWithString: L("ton perso →")), 530, 90, 18)
    y += 78
    button(L("Choisir ma photo…"), #selector(choosePhoto), 390, 160)
    y -= 36
    drawButton.bezelStyle = .rounded
    drawButton.target = self
    drawButton.action = #selector(drawAvatar)
    put(drawButton, 560, 170, 30)
    title(L("Si l’app l’a copié : colle chez ton IA, puis sa réponse ici."), 390)
    button(L("Copier la demande"), #selector(copyDrawing), 390, 160)
    y -= 36
    button(L("Utiliser la réponse"), #selector(useAnswer), 560, 170)
    area(answer, 390, 44)
    title(L("6. Répliques (facultatif, une par ligne)"), 390)
    linesButton.bezelStyle = .rounded
    linesButton.target = self
    linesButton.action = #selector(writeLines)
    put(linesButton, 390, 260, 30)
    aiChanged()
    title(L("Ce que ton IA te répond :"), 390)
    area(aiLines, 390, 56)
    title(L("Ce que tu lui lances :"), 390)
    area(myLines, 390, 56)

    y = 614
    button(L("Quitter"), #selector(quit), 30, 90)
    message.textColor = .systemOrange
    message.frame = NSRect(x: 130, y: 20, width: 470, height: 18)
    root.addSubview(message)
    y = 614
    button(L("C’est parti !"), #selector(finish), 610, 120)
  }

  @objc func choosePhoto() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.message = L("Choisis la photo à transformer en perso")
    if panel.runModal() == .OK, let url = panel.url { photo.image = NSImage(contentsOf: url) }
  }
  private var chosenAI: String? {
    let i = ai.indexOfSelectedItem - 1
    guard i >= 0 else { return nil }
    let typed = other.stringValue.trimmingCharacters(in: .whitespaces)
    return aiChoices[i] == "Autre" ? (typed.isEmpty ? "Autre" : typed) : aiChoices[i]
  }
  @objc func aiChanged() {
    let who = chosenAI == "Autre" || chosenAI == nil ? L("mon IA") : chosenAI!
    drawButton.title = L("Dessiner via {0}", who)
    linesButton.title = L("Répliques écrites par {0}", who)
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
      paid.selectedSegment == 0 ? L("gratuit") : L("{0} par mois", value(price, L("inconnu"))))
  }

  private func ask(_ prompt: String, photo picture: NSImage?, button: NSButton) {
    guard let who = chosenAI else {
      message.stringValue = L("Choisis d’abord ton IA (case 2).")
      return
    }
    button.isEnabled = false
    message.stringValue = L("{0} travaille… (envoyé à ton compte, sur ton abonnement)", who)
    askAI(who, prompt, photo: picture) { [weak self] reply in
      guard let self else { return }
      button.isEnabled = true
      if let reply, self.apply(reply) { return }
      // No answer possible from here: hand them the request and open their AI.
      self.copy(prompt)
      if let site = aiSites[who] { openSite(site) }
      self.message.stringValue = picture == nil
        ? L("Demande copiée : colle-la dans {0}, puis sa réponse ici.", who)
        : L("Demande copiée : colle-la dans {0} avec ta photo, puis sa réponse ici.", who)
    }
  }
  @objc func drawAvatar() {
    guard let picture = photo.image else {
      message.stringValue = L("Mets d’abord ta photo dans le cadre.")
      return
    }
    ask(avatarPrompt() + "\n" + L("La photo est jointe, ou dans le fichier photo.png du dossier courant."), photo: picture, button: drawButton)
  }
  @objc func writeLines() { ask(linesPrompt(), photo: nil, button: linesButton) }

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
    return used
  }
  @objc func useAnswer() {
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
  @objc func copyDrawing() {
    copy(avatarPrompt())
    message.stringValue = L("Copié. Colle-le dans ton IA avec ta photo.")
  }
  @objc func quit() {
    guard let cancel else { return NSApp.terminate(nil) }
    window.orderOut(nil)
    cancel()
  }

  // nil while something required is missing; the message says what.
  func answers() -> Perso? {
    let text = { (f: NSTextField) -> String? in
      let t = f.stringValue.trimmingCharacters(in: .whitespaces)
      return t.isEmpty ? nil : t
    }
    let chosen = ai.indexOfSelectedItem - 1
    var missing = [String]()
    if text(name) == nil { missing.append(L("ton prénom")) }
    if chosen < 0 || (aiChoices[chosen] == "Autre" && text(other) == nil) { missing.append(L("ton IA")) }
    if paid.selectedSegment < 0 || (paid.selectedSegment == 1 && text(price) == nil) {
      missing.append(L("ton abonnement"))
    }
    // A pasted answer they did not click on still counts.
    if !answer.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !apply(answer.string) {
      missing.append(L("une réponse d’IA lisible (ou vide la case)"))
    }
    if !missing.isEmpty {
      message.stringValue = L("Il manque : {0}.", missing.joined(separator: ", "))
      return nil
    }
    var p = drawn.map { Perso(couleurs: $0.couleurs, tete: $0.tete, haut: $0.haut) } ?? Perso()
    // Not asked here yet: redoing the character keeps them.
    (p.pays, p.lancer, p.ias) = (monPays, prefs.string(forKey: "lancer") ?? perso.lancer, perso.ias)
    p.nom = text(name)
    p.ia = aiChoices[chosen] == "Autre" ? text(other) : aiChoices[chosen]
    if chosen > 2 { p.apps = [p.ia!.lowercased()] }
    p.gratuit = paid.selectedSegment == 0
    if paid.selectedSegment == 1 {
      p.prix = text(price)
      p.abonnement = text(plan)
    }
    p.surnom = text(callsMe)
    p.surnomIA = text(iCall)
    let two = words.stringValue.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    if !two.isEmpty { p.tics = two }
    let lines = { (t: NSTextView) -> [String]? in
      let l = t.string.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
      return l.isEmpty ? nil : l
    }
    p.repliquesIA = lines(aiLines)
    p.cris = lines(myLines)
    return p
  }

  func write(_ p: Perso) throws { try savePerso(p) }

  @objc func finish() {
    guard let p = answers() else { return }
    do { try write(p) } catch {
      message.stringValue = L("Enregistrement impossible : {0}", error.localizedDescription)
      return
    }
    // These two are also settings: the newest answer wins.
    if let pays = p.pays { monPays = pays }
    if let id = p.lancer { monLancer = lancer(id) }
    // Show their mascot, then restart so everything reads the new answers.
    prefs.set(max(0, aiChoices.prefix(3).firstIndex(of: p.ia ?? "") ?? 0) + 1, forKey: "mode")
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
}

// A fresh copy of the app reads the new settings.
func restartApp() {
  let open = Process()
  open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
  open.arguments = ["-n", Bundle.main.bundlePath]
  try? open.run()
  NSApp.terminate(nil)
}
