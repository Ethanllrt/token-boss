import Cocoa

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
  func press(_ title: String) {
    let all = w.fond.subviews + w.fond.subviews.flatMap(\.subviews)
    guard let key = all.compactMap({ $0 as? Key }).first(where: { $0.title == title }) else { return assert(false, "pas de bouton « \(title) »") }
    key.performClick(nil)
  }
  // 1. The language changes the window at once; the country is optional.
  assert(w.next.title == "Suivant" && w.back.title == "Quitter" && monPays == nil)
  press("English")
  assert(langue == "en" && w.next.title == L("Suivant"))
  press("Français")
  assert(langue == "fr" && w.next.title == "Suivant")
  w.pays.selectItem(withTitle: paysEcrit("JP"))
  w.countryChosen()
  assert(monPays == "JP" && drapeau(monPays) == "🇯🇵")
  w.pays.selectItem(at: 0)
  w.countryChosen()
  assert(monPays == nil)
  monPays = "FR"
  press("Suivant")
  // 2. One AI or several, and the main one.
  press("Suivant")
  assert(w.message.stringValue.contains("ton IA") && w.etape == 1)
  press("ChatGPT")
  assert(w.main == "chatgpt" && w.message.stringValue.isEmpty)
  press("Claude")
  w.principale.selectItem(withTitle: "Claude")
  w.mainChosen()
  assert(w.choisies == ["chatgpt", "claude"] && w.main == "claude")
  press("Claude")  // unticking the main one hands over to another
  assert(w.main == "chatgpt")
  press("Claude")
  press("Autre")
  press("Suivant")
  assert(w.etape == 1 && w.message.stringValue.contains("nom"))
  w.other.stringValue = "Zed"
  press("Claude")
  press("Claude")
  w.main = "claude"
  press("Suivant")
  // 3. Only the first name is required, and the price of a subscription.
  press("Suivant")
  assert(w.etape == 2 && w.message.stringValue.contains("prénom"))
  w.name.stringValue = "Sarah"
  press("Abonnement")
  press("Suivant")
  assert(w.etape == 2 && w.message.stringValue.contains("prix"))
  w.price.stringValue = "22 €"
  w.callsMe.stringValue = "cheffe"
  w.iCall.stringValue = "Gégé"
  w.words.stringValue = "ouais、 bon"
  assert(w.brouillon.tics == ["ouais", "bon"])
  press("Suivant")
  // 4. Skipped in one click, or drawn by their AI.
  assert(w.etape == 3 && w.next.title == "Passer")
  w.drawAvatar()
  assert(w.message.stringValue.contains("photo"))  // no picture yet: nothing is sent
  w.photo.image = NSImage(size: NSSize(width: 2000, height: 1000), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
  assert(w.drawButton.title == "Dessiner via Claude" && w.linesButton.title.hasSuffix("Claude"))
  assert(w.linesPrompt().contains("« Gégé »"))
  aiCommands["claude"] = "test -f photo.png && printf '%s' 'ok {\"couleurs\":{\"tenue\":\"#112233\"}}'"
  w.drawAvatar()
  assert(w.drawButton.dim)
  spin(4)
  assert(!w.drawButton.dim && opened.isEmpty && w.brouillon.couleurs?["tenue"] == "#112233")
  aiCommands["claude"] = "printf '%s' '{\"repliquesIA\":[\"Oui cheffe\"],\"cris\":[\"Vite Gégé\"]}'"
  w.writeLines()
  spin(4)
  assert(w.aiLines.string == "Oui cheffe" && w.myLines.string == "Vite Gégé" && w.next.title == "Suivant")
  aiCommands["claude"] = nil  // no command line: copy and open their AI
  w.writeLines()
  assert(opened == ["https://claude.ai/new"] && w.message.stringValue.contains("copiée"))
  (aiCommands, openSite) = (real2.0, real2.1)
  NSPasteboard.general.clearContents()
  if let old = real2.2 { NSPasteboard.general.setString(old, forType: .string) }
  w.answer.string = "rien d’utile"
  press("Suivant")
  assert(w.etape == 3 && w.message.stringValue.contains("lisible"))
  w.aiLines.string = ""
  w.myLines.string = ""
  w.answer.string = "Voici : ```json\n{\"couleurs\":{\"tenue\":\"#1f7a5c\"}}\n```"
  press("Suivant")
  assert(palette["p"] == 0xa13293 && w.answer.string.isEmpty)  // a preview changes nothing
  // 5. The object, tried on the mascot; nothing keeps moving afterwards.
  assert(w.etape == 4 && w.next.title == "C’est parti !")
  press(lancers[1].nom)
  assert(w.objet.id == lancers[1].id && w.essai.coups == 1 && w.essai.objet.id == w.objet.id)
  assert(!FileManager.default.fileExists(atPath: persoFile.path))
  press("C’est parti !")
  let p = try! JSONDecoder().decode(Perso.self, from: Data(contentsOf: persoFile))
  assert(finished == 1 && p.nom == "Sarah" && p.ia == "Claude" && p.apps == ["zed"] && p.gratuit == false)
  assert(p.ias == ["chatgpt", "claude"] && p.pays == "FR" && p.lancer == lancers[1].id && monLancer.id == lancers[1].id)
  assert(prefs.integer(forKey: "mode") == 0)  // several AIs: follow the one in front
  assert(p.palette(palette)["p"] == 0x1f7a5c && p.repliquesIA == nil)
  assert(p.replies[0].contains("cheffe") && p.shouts[0].contains("GÉGÉ"))
  w.pay(false)
  w.choisies = ["codex"]
  w.main = "codex"
  w.finish()
  assert(FileManager.default.fileExists(atPath: dir.appendingPathComponent("perso.avant.json").path) && prefs.integer(forKey: "mode") == 3)
  assert(try! JSONDecoder().decode(Perso.self, from: Data(contentsOf: persoFile)).shouts.joined().contains("GRATUIT"))
  // Older users: two steps, their answers untouched, and a way out that keeps everything.
  let before = try! Data(contentsOf: persoFile), news = Accueil([.langue, .objet])
  var left = 0
  news.cancel = { left += 1 }
  news.build()
  assert(news.back.title == "Plus tard")
  news.forward()
  news.finish()
  news.previous()
  news.previous()
  assert(left == 1 && (try! Data(contentsOf: persoFile)) == before)
  // Leaving a redo half-way also gives the language back.
  let redo = Accueil()
  redo.cancel = { left += 1 }
  langue = "de"
  redo.previous()
  assert(left == 2 && langue == "fr")
  print("Accueil OK")
}
