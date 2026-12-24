import Cocoa

// Every screen in every language: nothing cut, nothing overlapping. `TB_RENDUS=folder … --test ecrans` also keeps the
// pictures. Some texts are read once, at launch: each language is therefore a process of its own.
func testEcrans() {
  guard ProcessInfo.processInfo.environment["TB_LANGUE"] == nil else { return testEcransIci() }
  let runs = langues.map { code, _ -> (String, Process, Pipe) in
    let p = Process(), out = Pipe()
    p.executableURL = Bundle.main.executableURL
    p.arguments = ["--test", "ecrans"]
    p.environment = ProcessInfo.processInfo.environment.merging(["TB_LANGUE": code]) { $1 }
    p.standardOutput = out
    try! p.run()
    return (code, p, out)
  }
  var ok = true
  for (code, p, out) in runs {
    let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    p.waitUntilExit()
    print("ÉCRANS \(code) :", p.terminationStatus == 0 ? "OK" : "KO\n" + text)
    if p.terminationStatus != 0 { ok = false }
    forgetTestSettings(p.processIdentifier)
  }
  assert(ok)
}

// Letters do not fill the whole height of their line.
private func lettres(_ r: NSRect) -> NSRect { r.insetBy(dx: 1, dy: max(2, r.height * 0.2)) }

private var defauts = Set<String>()
private func defaut(_ screen: String, _ what: String) { defauts.insert("  [\(screen)] \(what)") }

// Draws a view and all it holds, then compares where its texts landed.
private func examine(_ screen: String, _ view: NSView) {
  let w = view.bounds.width, h = view.bounds.height
  if let folder = ProcessInfo.processInfo.environment["TB_RENDUS"] {
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    // The glass behind the windows is see-through: a dark sheet stands in for it.
    let g = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    g.setBlendMode(.destinationOver)
    g.setFillColor(c(0x241a30).cgColor)
    g.fill(CGRect(x: 0, y: 0, width: 9999, height: 9999))
    g.flush()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(folder)/\(langue)-\(screen).png"))
  }
  var items = [(text: String, rect: NSRect)]()
  // Each view is drawn alone, so that its texts can be placed for sure.
  let sheet = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  func place(_ s: NSView) -> NSRect {
    let r = view.convert(s.bounds, from: s)
    return view.isFlipped ? r : NSRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
  }
  func listen(_ s: NSView) {
    if s is Essai { return }  // its bubble moves out of the way by itself; its width is checked below
    let at = place(s)
    surTexte = { text, rect in
      guard !text.trimmingCharacters(in: .whitespaces).isEmpty, text != "+", let g = NSGraphicsContext.current?.cgContext else { return }
      items.append((text, rect.applying(g.ctm).offsetBy(dx: at.minX, dy: at.minY)))
    }
    sheet.saveGState()
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: sheet, flipped: true)
    s.draw(s.bounds)
    NSGraphicsContext.restoreGraphicsState()
    sheet.restoreGState()
    surTexte = nil
  }
  var controls = [(text: String, rect: NSRect)]()
  func walk(_ v: NSView) {
    for s in v.subviews where !s.isHidden && s.alphaValue > 0 {
      let rect = place(s)
      if !(s is NSControl) || s is Key { listen(s) }
      if let key = s as? Key {
        if !(key is TabKey), largeur(key.title, 12) > rect.width - 8 { defaut(screen, "bouton trop étroit : « \(key.title) » \(Int(largeur(key.title, 12))) dans \(Int(rect.width))") }
        controls.append((key.title, rect))
      } else if let f = s as? NSTextField, !f.isEditable {
        guard !f.stringValue.isEmpty else { continue }
        let need = f.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: rect.width, height: 1000))
        if need.height > rect.height + 1 { defaut(screen, "texte coupé : « \(f.stringValue) » \(Int(need.height)) de haut dans \(Int(rect.height))") }
        controls.append((f.stringValue, NSRect(x: rect.minX, y: rect.minY, width: min(rect.width, need.width), height: rect.height)))
      } else if let f = s as? NSTextField {
        let hint = f.placeholderString ?? "", room = rect.width - (f is NSComboBox ? 30 : 10)
        if f.cell?.wraps != true, (hint as NSString).size(withAttributes: [.font: f.font!]).width > room { defaut(screen, "indice coupé : « \(hint) »") }
        controls.append((hint, rect))
      } else if let p = s as? NSPopUpButton {
        if p.cell!.cellSize.width > rect.width + 1 { /* long country names end with … */ }
        controls.append((p.title, rect))
      } else if s is NSScrollView && s.frame.height < 200 {
        controls.append(("zone de texte", rect))
      } else {
        walk(s)
      }
    }
  }
  listen(view)
  walk(view)
  for item in items where item.rect.minX < 2 || item.rect.maxX > w - 2 {
    defaut(screen, "sort de l’écran : « \(item.text) » \(Int(item.rect.minX))…\(Int(item.rect.maxX)) sur \(Int(w))")
  }
  items = items.filter { i in !controls.contains { $0.text == i.text && $0.rect.insetBy(dx: -40, dy: -4).contains(i.rect) } } + controls
  for (n, a) in items.enumerated() {
    for z in items[(n + 1)...] where a.text != z.text && lettres(a.rect).intersects(lettres(z.rect)) {
      defaut(screen, "se chevauchent : « \(a.text) » et « \(z.text) »")
    }
    if a.rect.maxY > h + 1 || a.rect.minY < -1 { defaut(screen, "dépasse en hauteur : « \(a.text) »") }
  }
}

// Texts that show up one at a time in the same place: each must fit its room.
private func place(_ screen: String, _ room: Double, _ size: Double, _ texts: [String], mono: Bool = false) {
  for t in texts where largeur(t, size, mono: mono) > room {
    defaut(screen, "trop long : « \(t) » \(Int(largeur(t, size, mono: mono))) pour \(Int(room))")
  }
}
private func testMessages() {
  let nom = "Maximilienne", heureLongue = heure(Calendar.current.date(bySettingHour: 22, minute: 45, second: 0, of: Date())!)
  place("Menu messages", 344, 12, [
    L("En attente de ton IA"), L("Écran actif  ·  {0}", "Perplexity"), L("Masqué  ·  Micro coupé"), L("Raccourci ⌃⌥{0} déjà utilisé.", "M"),
    L("Autorise le suivi des entrées, puis reclique."), L("Micro coupé après 2 min sans toi."), L("Micro interrompu. Relance avec ⌃⌥M."),
    L("Ouvre ton IA, puis réessaie ⌃⌥M."),
  ])
  place("Menu équipe", 250, 11, [L("Tendue"), L("Complice"), L("Tranquille")].map { L("ÉQUIPE · {0}", $0.uppercased()) }, mono: true)
  place("Menu micro", 180, 11, [L("CLAP DÉTECTÉ  ×{0}", 12), L("ÉCOUTE  ·  {0} CLAPS", 12), L("MICRO COUPÉ")], mono: true)
  place("Menu compteur", 127, 11, [L("TOKENS"), L("GRATUIT")] + prixProposes.map { L("{prix} / MOIS").replacingOccurrences(of: "{prix}", with: $0) }, mono: true)
  place("Menu sous le compteur", 150, 8, [L("TOKENS AUJOURD’HUI ›")], mono: true)
  place("Menu micro et son", 104, 12, [L("Seuil normal"), L("Seuil haut"), L("Seuil bas")])
  place("Menu son", 92, 12, [L("Son ON"), L("Son OFF")])
  place("Menu IA", 246, 12, [L("Choisir une IA") + "  ▾"])
  place("Éveil état", 256, 12, [L("Le Mac suit ses règles normales"), L("Éveillé jusqu’à la fin de Claude"), L("Éveillé sans limite"), L("Éveillé jusqu’à {0}", heureLongue)])
  place("Éveil Claude", 256, 11, [
    L("Claude a fini à {0} : veille rétablie.", heureLongue), L("Seule la durée choisie compte."), L("S’arme avec une durée."), L("Vérifie chaque minute."),
    L("Claude travaille · vu à {0}, chaque minute", heureLongue), L("Claude au repos · vu à {0}, chaque minute", heureLongue),
  ])
  place("Éveil alerte", 120, 12, [L("Alerte fin ON"), L("Alerte fin OFF")])
  place("Éveil écran", 108, 12, [L("Reste allumé"), L("Peut s’éteindre")])
  place("Éveil capot", 344, 11, [L("Sans mot de passe désormais."), L("Mot de passe demandé une seule fois."), L("S’active tout de suite (4 h si rien).")])
  place("Éveil bas", 344, 11, [L("Capot fermé : le Mac continue ✓"), L("Capot fermé : le Mac se met en veille"), L("Batterie {0} %  ·  sur secteur", 100), L("Batterie {0} %  ·  sur batterie", 100)], mono: true)
  place("Score messages", 364, 11, [
    L("Crée ton perso pour participer."), L("Participe pour apparaître au classement."), L("Mise à jour…"), L("Classement injoignable, réessaie plus tard."), L("Suppression…"),
    L("Suppression impossible, réessaie plus tard."), L("Pas de dessin dans ce que tu as copié."), L("Enregistrement impossible."), L("{0} · remis à zéro lundi", L("{0} participants", 1234)),
  ])
  // This line shrinks down to 8.5 before it is cut.
  place("Score pied", 356, 8.5, [
    L("Ce pseudo n’est pas accepté : les autres voient « {0} ».", "Player 123456"), L("Merci, c’est signalé."), L("Signalement pas envoyé, réessaie plus tard."),
    L("{0} participants · {1} coups · pays n° {2}", 1234, "1 234 567", 12),
  ])
  place("Objets", 71, 8.5, lancers.map(\.nom))
  place("Lettre chiffres", 75, 10, [L("Coups"), L("Touchés"), L("Soins"), L("Série")].flatMap { $0.components(separatedBy: " ") })
  place("Score bouton", 340, 12, [L("Changer de pseudo"), L("Quitter le classement"), L("Créer mon perso"), L("Participer au classement")])
  place("Score relève", 372, 12, [L("{0} prend la place de {1} !", nom, "Camille"), L("Tu prends la place de {0} !", nom), L("{0} te prend ta place !", nom)], mono: true)
  place("Score bas", 372, 10, [L("♥ {0}  ·  boss battus {1}/{2}", 123, 45, 67)], mono: true)
  place("Réglages messages", 372, 11, [
    L("Écris au moins quelques mots."), L("Ce code n’est pas bon : 6 lettres ou chiffres, sans 0 ni 1."), L("Envoi…"), L("Merci ! Ton idée est bien arrivée ✓"), L("Pas envoyé : 5 idées par jour au maximum, ou pas de connexion."),
  ])
  place("Mise à jour", 316, 12, [
    L("Mettre à jour"), L("Recherche…"), L("Nouvelle version : installer"), L("Pas de connexion à GitHub : réessaie"), L("Tu as la dernière version ✓"),
    L("Installation… l’app va redémarrer"), L("Outils Apple manquants : xcode-select --install"), L("Échec, rien n’a changé : réessaie"),
  ])
  place("Turbo", 88, 11, [L("⚡ TURBO")], mono: true)
  place("Impact", 200, 22, [L("GRÈVE !"), L("PAF !")] + lancers.map(\.mot))
  place("Méga clap", 1380, 104, [L("MÉGA CLAP !")])
  place("Méga clap", 1380, 34, [L("COALITION ×{0} MAC", 12)], mono: true)
  // The fight, on a 1440-wide sheet; the attack names go inside two sentences.
  let coups = Rules.attacks.indices.map(Rules.attackName)
  place("Combat", 1380, 48, coups.map { L("ATTAQUE : {0}", $0) })
  place("Combat", 1380, 28, coups.map { L("{0} · chaque coup le soigne", $0) })
  place("Combat", 900, 22, (0...2).map(Rules.phaseName))
  place("Combat", 1380, 64, [L("TU ES K.O."), L("BOUCLIER ! STOP !"), L("FRAPPEZ CLAUDE !"), L("PRÉPAREZ-VOUS")])
  place("Combat", 1380, 52, [L("ATTAQUE ! CLAUDE TE FRAPPE !")])
  place("Combat", 1380, 90, [L("ÉCRASÉ !"), L("COMBAT QUITTÉ"), L("COMBAT ANNULÉ")])
  place("Combat", 1380, 150, [L("VICTOIRE !"), L("DÉFAITE…")])
  place("Combat", 1380, 28, [
    L("Ton équipe continue sans toi. Échap pour sortir."), L("Il va se protéger : lâche tout une seconde."), L("Tu perds de la vie tant que tu ne le frappes pas."),
    L("Claquez le plus vite possible, mais arrêtez dès que Claude attaque."), L("Tes potes continuent sans toi, tu ne gagnes ni ne perds rien."), L("Connexion perdue : personne n’a gagné ni perdu."),
    L("Claude est K.O. et il vous respecte un peu plus."), L("Plus personne debout. Claquez en rythme, sauf pendant ses attaques."), L("Claude tient bon. Plus de rythme, et pas un clap pendant ses attaques."),
  ])
  place("Combat", 1380, 20, [L("Clique vite, n’importe où : 3 clics par seconde et plus, ça combote. Claude ne frappe que ceux qui ralentissent.")])
  // Bubbles: 45 characters at most once filled, and never wider than the little stage.
  for gratuit in [true, false] {
    var p = Perso(nom: "Camille", prix: prixProposes[1])
    p.gratuit = gratuit
    for line in p.replies + p.shouts + ["work", "done", "wait"].map(p.status) {
      if line.count > 45 { defaut("Répliques", "plus de 45 caractères : « \(line) » \(line.count)") }
      if line.contains("{") { defaut("Répliques", "valeur oubliée : « \(line) »") }
      place("Répliques", 380, 13, [line], mono: true)
    }
  }
  // The welcome: two lines of 306 points under the buttons.
  let ligne = L("Il manque : {0}.", [L("ton prénom"), L("le prix de ton abonnement")].joined(separator: ", "))
  for t in [ligne, L("Il manque : {0}.", L("une réponse d’IA lisible (ou vide la case)")), L("Choisis d’abord ton IA (étape 2)."), L("Mets d’abord ta photo dans le cadre."),
    L("{0} travaille… (envoyé à ton compte, sur ton abonnement)", "Perplexity"), L("Demande copiée : colle-la dans {0}, puis sa réponse ici.", "Perplexity"),
    L("Demande copiée : colle-la dans {0} avec ta photo, puis sa réponse ici.", "Perplexity"), L("Je ne trouve ni dessin ni répliques dans cette réponse."),
    L("Copié. Colle-le dans ton IA avec ta photo."), L("Tes anciennes réponses sont gardées au cas où.")] {
    let f = NSTextField(wrappingLabelWithString: t)
    f.font = .systemFont(ofSize: 12, weight: .semibold)
    let h = f.sizeThatFits(NSSize(width: 306, height: 300)).height
    if h > 34 { defaut("Accueil messages", "plus de deux lignes : « \(t) »") }
  }
}

private func testEcransIci() {
  let real = persoFile
  persoFile = FileManager.default.temporaryDirectory.appendingPathComponent("tb-ecrans-\(UUID().uuidString)/perso.json")
  defer { persoFile = real }
  frozen = 1e7
  let root = b.tabs[0].superview!
  // The welcome.
  let w = Accueil()
  func shoot(_ name: String) { w.fond.layoutSubtreeIfNeeded(); examine(name, w.fond) }
  shoot("Accueil-1-langue")
  w.forward()
  w.forward()
  shoot("Accueil-2-erreur")
  w.toggle("claude")
  w.toggle("chatgpt")
  w.toggle("autre")
  w.toggle("claude")
  shoot("Accueil-2-ia")
  w.other.stringValue = "Zed"
  w.forward()
  w.forward()
  shoot("Accueil-3-toi")
  w.name.stringValue = "Camille"
  w.pay(true)
  w.forward()
  shoot("Accueil-3-prix")
  w.pay(false)
  shoot("Accueil-3-gratuit")
  w.forward()
  shoot("Accueil-4-perso")
  w.drawAvatar()
  shoot("Accueil-4-photo")
  w.forward()
  w.essai.when = now - 0.2
  w.essai.coups = 1
  shoot("Accueil-5-objet")
  let news = Accueil([.langue, .objet])
  news.cancel = {}
  news.build()
  examine("Nouveautes", news.fond)
  // The three tabs, the settings and the details.
  prefs.set("Camille", forKey: "boardName")
  let names = ["Camille", "Léa", "Sam", "Nino", "Maxime"]
  let realCall = boardCall
  defer { boardCall = realCall }
  boardCall = { _, _, done in
    let rows = names.enumerated().map { i, n in
      "{\"id\":\"u\(i)\",\"pseudo\":\"\(n)\",\"score\":\(12345 - i * 2000),\"place\":\(i + 1),\"mine\":\(i == 0),\"country\":\"FR\",\"avatar\":{\"couleurs\":{\"tenue\":\"#00aa66\"}}}"
    }
    done(200, Data("{\"total\":1234,\"name\":\"Camille\",\"rows\":[\(rows.joined(separator: ","))],\"countries\":[{\"code\":\"US\",\"players\":2100,\"whips\":9120344},{\"code\":\"FR\",\"players\":812,\"whips\":3480112}]}".utf8))
  }
  for shortcuts in [false, true] {
    prefs.set(shortcuts, forKey: "shortcuts")
    b.layoutLower()
    b.showTab(0)
    b.update()
    examine(shortcuts ? "Menu-raccourcis" : "Menu", root)
  }
  // Awake, with their bonnets: the two sentences above the characters stay readable.
  let (slept, hits, team) = (b.when, b.combo, b.teams[b.id])
  (b.when, b.combo) = (now - 5, 0)
  b.teams[b.id].energy = [3, 3]  // hurt: the life bars show too
  examine("Menu-reveil", root)
  let scene = b.demo.bitmapImageRepForCachingDisplay(in: b.demo.bounds)!
  b.demo.cacheDisplay(in: b.demo.bounds, to: scene)
  let dot = Double(scene.pixelsWide) / b.demo.bounds.width
  surTexte = { text, rect in
    guard rect.minY > b.demo.frame.minY, rect.maxY < b.demo.frame.minY + 100 else { return }
    let r = rect.offsetBy(dx: -b.demo.frame.minX, dy: -b.demo.frame.minY)
    for x in stride(from: max(0, r.minX), to: min(b.demo.bounds.width, r.maxX), by: 1) {
      for y in stride(from: r.minY + 2, to: r.maxY - 2, by: 1)
      where (scene.colorAt(x: Int(x * dot), y: Int(y * dot))?.alphaComponent ?? 0) > 0.1 {
        return defaut("Menu-reveil", "caché par un perso : « \(text) »")
      }
    }
  }
  _ = b.ui.bitmapImageRepForCachingDisplay(in: b.ui.bounds).map { b.ui.cacheDisplay(in: b.ui.bounds, to: $0) }
  surTexte = nil
  (b.when, b.combo, b.teams[b.id]) = (slept, hits, team)
  b.visible.toggle()
  b.update()
  examine("Menu-masque", root)
  b.visible.toggle()
  b.showTab(1)
  examine("Eveil", root)
  b.awakePage.until.performClick(nil)
  examine("Eveil-jusqua", root)
  b.awakePage.until.performClick(nil)
  b.showTab(2)
  spin(0.1)
  for i in categories.indices {
    b.scorePage.pick(i)
    b.scorePage.emoteStart = now - 9
    examine("Score-\(i + 1)", root)
  }
  hiddenPlayers = ["u1"]
  (b.scorePage.boards, b.scorePage.land) = ([:], "FR")
  b.scorePage.turn()
  b.scorePage.emoteStart = now - 9
  assert(b.scorePage.ranks.count == names.count)
  examine("Score-5-pays", root)
  hiddenPlayers = []
  (b.scorePage.boards, b.scorePage.land) = ([:], nil)
  b.showTab(0)
  let matin = Calendar.current.startOfDay(for: Date()) + 9 * 3600 + 720
  var gros = ProjetJour(cle: "media", name: "MED-IA", sent: 2_203_534, written: 273_033, cached: 148_220_310)
  gros.heures = [0, 0, 0, 0, 0, 0, 0, 0, 0, 120, 310, 540, 80, 0, 460, 690, 280, 150, 0, 0, 90, 220, 60, 0].map { $0 * 1000 }
  gros.conversations = [("MED'IA · Chef de projet", 1_310_000), ("MED'IA · Veille IA et scripts de la semaine", 742_000), ("MED'IA · Voix locale gratuite", 410_567), (L("Conversation de {0}", heure(matin)), 14_000)]
  gros.modeles = [("Opus 5.6", 2_106_567), ("Sonnet 5.6", 370_000)]
  (gros.debut, gros.fin) = (matin, matin + 13.4 * 3600)
  let autres = [("TokenBoss", 1_187_844, 112_111), ("Avatar 3D photoréaliste Blender", 612_737, 89_281), ("site", 98_000, 5678), ("Recette", 9000, 800)].map { nom, envoyes, ecrits in
    ProjetJour(cle: nom, name: nom, sent: envoyes, written: ecrits, cached: 0, debut: matin, fin: matin + 5000)
  }
  b.details.isHidden = false
  b.details.rows = [gros] + autres
  examine("Details", b.details)
  b.details.ouvrir("media")
  // Unrolled, to check what is further down.
  let plein = b.details.frame.size, fenetre = b.details.detail.frame.size
  b.details.detail.setFrameSize(b.details.detail.documentView!.frame.size)
  b.details.setFrameSize(NSSize(width: 380, height: b.details.detail.frame.maxY + 8))
  examine("Details-projet", b.details)
  b.details.setFrameSize(plein)
  b.details.detail.setFrameSize(fenetre)
  b.details.retour()
  // Every sentence of Claude, in its bubble.
  for facteur in [0.01, 0.1, 3] {
    for seul in [true, false] {
      b.details.rows = ([gros] + (seul ? [] : [gros])).map { var p = $0; p.sent = Int(Double(p.sent) * facteur); return p } + (seul ? [autres[3]] : autres)
      examine("Details-phrase-\(facteur)-\(seul)", b.details)
    }
  }
  b.details.rows = []
  examine("Details-vide", b.details)
  b.details.isHidden = true
  ChoixIA.ouvrir()
  examine("ChoixIA", ChoixIA.ouvert!)
  ChoixIA.ouvert!.fermer()
  b.showSettings(true)
  let page = b.settings!, size = page.frame.size
  page.setFrameSize(NSSize(width: 380, height: page.scroll.documentView!.frame.height + 128))
  page.scroll.setFrameSize(NSSize(width: 380, height: page.frame.height - 88))
  // The help under the mega clap changes with each choice; the last one is kept for the picture.
  let scope = clapScope
  for (n, choix) in ["avant", "equipe", "monde", "coupe"].enumerated() {
    clapScope = choix
    page.refresh()
    examine("Reglages-clap-\(n + 1)", page)
  }
  clapScope = scope
  page.refresh()
  examine("Reglages", page)
  page.setFrameSize(size)
  page.scroll.setFrameSize(NSSize(width: 380, height: size.height - 88))
  b.showSettings(false)
  place("Lettre boutons", 188, 12, [L("Partager") + "  ▾", L("Fermer")])
  for (name, m) in exemples {
    let vue = VueLettre(m)
    vue.debut = now - VueLettre.ouverture - (m.danse.map(instantPhoto) ?? 1)
    examine("Lettre-" + name, vue)
  }
  examine("Bulle-raccourcis", b.hint.text.contentView!)
  // The shows, full screen.
  let crew = names.prefix(4).map { Ally(pseudo: $0, avatar: Perso(couleurs: ["tenue": "#00aa66"])) }
  let big = NSRect(x: 0, y: 0, width: 1440, height: 900), show = MegaView(big, crew)
  show.age = 0.95
  examine("MegaClap", show)
  let fight = Fight(t0: "2026-12-17T21:49:37+00:00", start: now - 8.1, allies: crew, owner: "x")
  fight.rows = (0..<14).map { Clap(n: 1 + $0 % 2, t: Double($0) * 0.35) }
  (fight.myN, fight.players) = (1, 4)
  let arena = FightView(big, fight)
  for (name, at) in [("Combat-1-depart", -1.5), ("Combat-2-frappe", 2.0), ("Combat-3-attaque", Rules.start(0) + 0.4), ("Combat-4-bouclier", Rules.start(0) + 0.9)] {
    fight.start = now - at
    examine(name, arena)
  }
  fight.start = now - 12
  for (name, won) in [("Combat-5-victoire", true), ("Combat-6-defaite", false)] {
    fight.outcome = won
    fight.ended = now - 4
    examine(name, arena)
  }
  testMessages()
  frozen = nil
  if !defauts.isEmpty {
    print(defauts.sorted().joined(separator: "\n"))
    exit(1)
  }
}
