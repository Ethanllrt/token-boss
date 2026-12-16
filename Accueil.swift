import Cocoa
import UniformTypeIdentifiers

// First launch: nothing runs until the person has said who they are and which AI they use.
// The answers become perso.json, then the app restarts with them.
let aiChoices = ["Claude", "ChatGPT", "Codex", "Gemini", "Cursor", "Le Chat", "Perplexity", "Autre"]

// Works with any AI that reads images: they paste this with their photo, then paste the answer back.
func avatarPrompt() -> String {
  """
  Dessine mon avatar en pixel art d'après la photo que je joins (ou ma description).
  Réponds uniquement avec un JSON : {"couleurs": {...}, "tete": [...], "haut": [...]}
  - couleurs : cheveux, reflets, peau, ombrePeau, tenue, ombreTenue, detailTenue, lunettes, en "#rrggbb".
  - tete : exactement \(defaultHead.count) lignes de \(defaultHead[0].count) caractères maximum.
  - haut : exactement \(defaultJacket.count) lignes de \(defaultJacket[0].count) caractères maximum.
  Adapte la coiffure, les lunettes, la barbe et la tenue à la photo, avec les mêmes lettres que ce modèle (espace = transparent).
  tete = \(defaultHead)
  haut = \(defaultJacket)
  """
}

// The AI often wraps its JSON in sentences or code fences.
func readAvatar(_ answer: String) -> Perso? {
  guard let a = answer.firstIndex(of: "{"), let z = answer.lastIndex(of: "}"), a < z else { return nil }
  return try? JSONDecoder().decode(Perso.self, from: Data(answer[a...z].utf8))
}

func avatarImage(_ avatar: Perso) -> NSImage {
  let saved = (hair, jacket, palette, violet)
  let team = b.teams[0]
  b.teams[0] = Team()  // the preview shows them fresh, not curled up
  palette = avatar.palette(saved.2)
  hair = Perso.rows(avatar.tete, defaultHead)
  jacket = Perso.rows(avatar.haut, defaultJacket)
  violet = palette["p"]!
  let image = NSImage(size: NSSize(width: 110, height: 120), flipped: true) { _ in true }
  image.lockFocusFlipped(true)
  box(0, 0, 110, 120, 0x23152f, 10)
  sprite(1, 0, NSPoint(x: 55, y: 62), true, .ground, 0, 10, 0, false, false, muted: false)
  image.unlockFocus()
  (hair, jacket, palette, violet) = saved
  b.teams[0] = team
  return image
}

// "Claude Code draws it": the photo goes to the person's own AI, only when they click.
var claudeRun = "PATH=\"$HOME/.local/bin:/opt/homebrew/bin:$PATH\"; exec claude -p \"$1\" --allowedTools Read"

func drawWithClaude(_ photo: NSImage, done: @escaping (String?) -> Void) {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tb-photo-\(UUID().uuidString)")
  // 768 px is plenty for a 19 pixel wide head, and costs far fewer tokens than the original.
  let scale = min(1, 768 / max(photo.size.width, photo.size.height, 1))
  let size = NSSize(width: photo.size.width * scale, height: photo.size.height * scale)
  let small = NSImage(size: size, flipped: false) { photo.draw(in: $0); return true }
  guard let tiff = small.tiffRepresentation,
    let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
    (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil,
    (try? png.write(to: folder.appendingPathComponent("photo.png"))) != nil
  else { return done(nil) }
  let run = Process()
  let out = Pipe()
  run.executableURL = URL(fileURLWithPath: "/bin/zsh")
  run.arguments = ["-lc", claudeRun, "tokenboss", avatarPrompt() + "\nLa photo est le fichier photo.png du dossier courant."]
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
  let drawButton = NSButton()
  let ai = NSPopUpButton()
  let paid = NSSegmentedControl(labels: ["Gratuit", "Abonnement"], trackingMode: .selectOne, target: nil, action: nil)
  let aiLines = NSTextView(), myLines = NSTextView(), answer = NSTextView()
  let avatar = NSImageView(), message = NSTextField(labelWithString: "")
  var done: () -> Void = {}

  override init() {
    super.init()
    window.title = "Bienvenue dans Token Boss"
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

    plan.addItems(withObjectValues: ["Pro", "Plus", "Max 5x", "Max 20x", "Team", "Étudiant"])
    price.addItems(withObjectValues: ["8 €", "20 €", "23 €", "100 €", "200 €"])
    callsMe.addItems(withObjectValues: ["chef", "bro", "patron", "cheffe", "poto", "maître"])
    iCall.addItems(withObjectValues: ["mon reuf", "frérot", "stagiaire", "la machine", "boss", "ma star"])
    words.addItems(withObjectValues: ["wesh, frr", "neh, deh", "hein, oh", "tah, wallah", "bref, voilà"])

    y = 40
    title("1. Ton prénom *", 30)
    field(name, "Camille", 30)
    title("2. Ton IA *", 30)
    ai.addItems(withTitles: ["Choisis…"] + aiChoices)
    put(ai, 30, 340, 26)
    field(other, "Si « Autre » : le nom de l’application", 30)
    title("3. Ton abonnement *", 30)
    put(paid, 30, 340, 26)
    field(plan, "Lequel ? Choisis ou écris", 30)
    field(price, "Prix par mois : choisis ou écris", 30)
    title("4. Vos surnoms (choisis ou écris)", 30)
    field(callsMe, "Comment ton IA t’appelle", 30)
    field(iCall, "Comment tu appelles ton IA", 30)
    field(words, "Deux expressions à toi", 30)

    y = 40
    title("5. Ton perso (facultatif)", 390)
    photo.isEditable = true  // accepts a dragged picture
    photo.imageFrameStyle = .grayBezel
    photo.imageScaling = .scaleProportionallyUpOrDown
    put(photo, 390, 110, 120)
    y -= 126
    avatar.image = avatarImage(Perso())
    put(avatar, 620, 110, 120)
    y -= 126
    put(NSTextField(labelWithString: "← ta photo"), 506, 100, 18)
    put(NSTextField(labelWithString: "ton perso →"), 530, 90, 18)
    y += 78
    button("Choisir ma photo…", #selector(choosePhoto), 390, 160)
    y -= 36
    drawButton.title = "Dessiner via Claude"
    drawButton.bezelStyle = .rounded
    drawButton.target = self
    drawButton.action = #selector(drawAvatar)
    put(drawButton, 560, 170, 30)
    title("Autre IA : copie, joins ta photo, colle ici sa réponse.", 390)
    button("Copier la demande", #selector(copyPrompt), 390, 160)
    y -= 36
    button("Voir mon perso", #selector(showAvatar), 560, 170)
    area(answer, 390, 44)
    title("6. Répliques (facultatif, une par ligne)", 390)
    button("Me proposer des répliques", #selector(suggestLines), 390, 210)
    title("Ce que ton IA te répond :", 390)
    area(aiLines, 390, 56)
    title("Ce que tu lui lances :", 390)
    area(myLines, 390, 56)

    y = 614
    button("Quitter", #selector(quit), 30, 90)
    message.textColor = .systemOrange
    message.frame = NSRect(x: 130, y: 20, width: 470, height: 18)
    root.addSubview(message)
    y = 614
    button("C’est parti !", #selector(finish), 610, 120)
  }

  @objc func choosePhoto() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.message = "Choisis la photo à transformer en perso"
    if panel.runModal() == .OK, let url = panel.url { photo.image = NSImage(contentsOf: url) }
  }
  @objc func drawAvatar() {
    guard let picture = photo.image else {
      message.stringValue = "Mets d’abord ta photo dans le cadre."
      return
    }
    drawButton.isEnabled = false
    message.stringValue = "Claude Code dessine… (ta photo part chez Anthropic, sur ton abonnement)"
    drawWithClaude(picture) { [weak self] reply in
      guard let self else { return }
      self.drawButton.isEnabled = true
      guard let reply, readAvatar(reply) != nil else {
        self.message.stringValue = "Claude Code n’a pas répondu : utilise « Copier la demande »."
        return
      }
      self.answer.string = reply
      self.showAvatar()
    }
  }
  // Ready-made lines built from what they have typed so far, to edit freely.
  @objc func suggestLines() {
    var p = Perso()
    p.surnom = callsMe.stringValue.isEmpty ? nil : callsMe.stringValue
    p.surnomIA = iCall.stringValue.isEmpty ? nil : iCall.stringValue
    p.nom = name.stringValue.isEmpty ? nil : name.stringValue
    p.prix = price.stringValue.isEmpty ? nil : price.stringValue
    p.gratuit = paid.selectedSegment == 0
    let two = words.stringValue.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    if !two.isEmpty { p.tics = two }
    aiLines.string = p.replies.joined(separator: "\n")
    myLines.string = p.shouts.map { $0.prefix(1) + $0.dropFirst().lowercased() }.joined(separator: "\n")
  }

  func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.center()
    window.makeKeyAndOrderFront(nil)
  }

  @objc func copyPrompt() {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(avatarPrompt(), forType: .string)
    message.stringValue = "Copié. Colle-le dans ton IA avec ta photo."
  }
  @objc func showAvatar() {
    guard let found = readAvatar(answer.string) else {
      message.stringValue = "Je ne trouve pas de dessin dans cette réponse."
      return
    }
    avatar.image = avatarImage(found)
    message.stringValue = found.problems.joined(separator: " · ")
  }
  @objc func quit() { NSApp.terminate(nil) }

  // nil while something required is missing; the message says what.
  func answers() -> Perso? {
    let text = { (f: NSTextField) -> String? in
      let t = f.stringValue.trimmingCharacters(in: .whitespaces)
      return t.isEmpty ? nil : t
    }
    let chosen = ai.indexOfSelectedItem - 1
    var missing = [String]()
    if text(name) == nil { missing.append("ton prénom") }
    if chosen < 0 || (aiChoices[chosen] == "Autre" && text(other) == nil) { missing.append("ton IA") }
    if paid.selectedSegment < 0 || (paid.selectedSegment == 1 && text(price) == nil) {
      missing.append("ton abonnement")
    }
    if !answer.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && readAvatar(answer.string) == nil {
      missing.append("une réponse d’IA lisible (ou vide la case)")
    }
    if !missing.isEmpty {
      message.stringValue = "Il manque : " + missing.joined(separator: ", ") + "."
      return nil
    }
    var p = readAvatar(answer.string).map { Perso(couleurs: $0.couleurs, tete: $0.tete, haut: $0.haut) } ?? Perso()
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

  func write(_ p: Perso) throws {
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

  @objc func finish() {
    guard let p = answers() else { return }
    do { try write(p) } catch {
      message.stringValue = "Enregistrement impossible : \(error.localizedDescription)"
      return
    }
    // Show their mascot, then restart so everything reads the new answers.
    prefs.set(max(0, aiChoices.prefix(3).firstIndex(of: p.ia ?? "") ?? 0) + 1, forKey: "mode")
    done()
  }
}

// Without an Edit menu, ⌘C and ⌘V do nothing in a menu bar app.
func installEditMenu() {
  let edit = NSMenu(title: "Édition")
  for (title, action, key) in [
    ("Couper", #selector(NSText.cut(_:)), "x"), ("Copier", #selector(NSText.copy(_:)), "c"),
    ("Coller", #selector(NSText.paste(_:)), "v"), ("Tout sélectionner", #selector(NSText.selectAll(_:)), "a"),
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
    installEditMenu()
    let welcome = Accueil()
    welcome.done = {
      let open = Process()
      open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
      open.arguments = ["-n", Bundle.main.bundlePath]
      try? open.run()
      NSApp.terminate(nil)
    }
    accueil = welcome
    update()
    welcome.show()
  }
}
