import Cocoa

// Five very different players: long hair, shaved head, beard, dress, glasses.
let danseurs: [(nom: String, avatar: Perso)] = {
  func tete(_ change: (inout [String]) -> Void) -> [String] {
    var t = defaultHead
    change(&t)
    return t
  }
  let sansLunettes = [" #b#####ssss#####b#", " e#sssssssssssss#e ", " es#s##sssss##s#se ", "  e#s##sssss##s#e  "]
  let longs = tete {
    $0.replaceSubrange(8...11, with: ["#bb#####ssss#####bb", "#bb#ssssssssssss#bb", "#bh#s##sssss##s#hb#", "#bh#s##sssss##s#hb#"])
    $0.replaceSubrange(12...16, with: ["#bb#sssseesssss#bb#", "#bh#esssssssse#hb#", "#bb##ess##sse##bb#", "#bh# #eesssee# #hb#", " ##    #eeee#   ## "])
  }
  let rase = tete {
    $0.replaceSubrange(0...7, with: ["                   ", "      #######      ", "    ##sssssss##    ", "   #sssssssssss#   ", "  #sswwssssssssse# ", "  #swsssssssssse#  ", " #sssssssssssssse# ", " #sssssssssssssse# "])
    $0.replaceSubrange(8...11, with: [" #s####ssss####sse#", " e#sssssssssssss#e ", " es#s##sssss##s#se ", "  e#s##sssss##s#e  "])
  }
  let barbe = tete {
    $0.replaceSubrange(8...11, with: sansLunettes)
    $0.replaceSubrange(12...16, with: ["   #bsssseessssb#  ", "   #bbbbbbbbbbb#   ", "    #bbb#ww#bbb#   ", "     #bbbbbbbb#    ", "      ##bbbb##     "])
  }
  let robe = ["   ##sssssss##   ", "  #ss#psssp#ss#  ", " #ss#ppppppp#ss# ", " #ss#pmpppmp#ss# ", " #ss#ppppppp#ss# ", " #s#ppwpppwpp#s# ", " #s#pppppppppp## ", "  #vvvvvvvvvvv#  "]
  return [
    ("Cheveux longs", Perso(couleurs: ["cheveux": "#d9a441", "reflets": "#f2cf7a", "tenue": "#2e8bc0", "ombreTenue": "#1b5e86", "detailTenue": "#9fd8f5"], tete: longs)),
    ("Crâne rasé", Perso(couleurs: ["peau": "#8d5a3c", "ombrePeau": "#6b412a", "tenue": "#f2f2f2", "ombreTenue": "#b8b8c8", "detailTenue": "#ff5a5a"], tete: rase)),
    ("Barbe", Perso(couleurs: ["cheveux": "#7a3b1a", "reflets": "#b0602c", "tenue": "#3d6b35", "ombreTenue": "#27481f", "detailTenue": "#a9d18e"], tete: barbe)),
    ("Robe", Perso(couleurs: ["cheveux": "#1c1626", "reflets": "#3d3055", "peau": "#c98a5e", "ombrePeau": "#a0653f", "tenue": "#e0457b", "ombreTenue": "#a02552", "detailTenue": "#ffd0e0"], tete: longs, haut: robe)),
    ("Lunettes", Perso()),
  ]
}()

// `TB_RENDUS=dossier --test danses` writes every frame there, to judge the dances in motion.
let dossierRendus = ProcessInfo.processInfo.environment["TB_RENDUS"]
func pixels(_ w: Int, _ h: Int, _ draw: () -> Void) -> NSBitmapImageRep {
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  let g = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
  NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
  g.translateBy(x: 0, y: Double(h))
  g.scaleBy(x: 1, y: -1)
  draw()
  NSGraphicsContext.restoreGraphicsState()
  return rep
}

// danses et lettre : `--test danses` ne lance que cette partie.
func testDanses() {
  prefs.set(true, forKey: "sansDecor")
  for tirage in 0..<6 { assert(Set((0...2).map { dansePodium($0, tirage) }).count == 3) }
  // Nothing jumps: the first and last frames are the standing character of the podium, to the pixel but for the legs.
  func scene(_ draw: () -> Void) -> NSBitmapImageRep {
    pixels(180, 160) {
      box(0, 0, 180, 160, 0x23152f)
      NSGraphicsContext.current!.cgContext.translateBy(x: 90, y: 135)
      draw()
    }
  }
  func ecart(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Int {
    (0..<180 * 160).filter { a.colorAt(x: $0 % 180, y: $0 / 180) != b.colorAt(x: $0 % 180, y: $0 / 180) }.count
  }
  let avatar = danseurs[4].avatar
  let repos = scene { withAvatar(avatar) { sprite(1, 0, NSPoint(x: 0, y: -43), true, .ground, 0, 10, 0, false, false, muted: false) } }
  for k in danses.indices {
    let debut = ecart(repos, scene { danser(k, 0, 1, avatar) }), fin = ecart(repos, scene { danser(k, 3, 0, avatar) })
    let entree = ecart(repos, scene { danser(k, 0.001, 1, avatar) })
    assert(debut < 400 && fin == debut && entree < 700, "\(danses[k].nom) \(debut) \(fin) \(entree)")
    print(danses[k].nom, "debout", debut, "départ", entree, "tour", danses[k].pas.reduce(0) { $0 + $1.1 })
  }
  testLettres()
  guard let dossier = dossierRendus else { return }
  // Every frame of every dance, by the same player; then the bare silhouettes; then five players side by side.
  func film(_ nom: String, _ w: Int, _ fond: Int, _ dessin: @escaping (Double, Double) -> Void) {
    for i in 0..<Int((danceLength + 0.5) * 30) {
      let t = Double(i) / 30 - 0.2
      try! pixels(w, 320) {
        box(0, 0, Double(w), 320, fond)
        dessin(t, clamp((danceLength - t) / 0.4, 0, 1))
      }.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dossier)/\(nom)-\(String(format: "%03d", i)).png"))
    }
  }
  func place(_ x: Double, _ draw: () -> Void) {
    let g = NSGraphicsContext.current!.cgContext
    g.saveGState()
    g.translateBy(x: x, y: 285)
    g.scaleBy(x: 2, y: 2)
    draw()
    g.restoreGState()
  }
  if CommandLine.arguments.contains("lettres") { return filmLettres(dossier) }
  // One process per dance when asked: `--test danses Floss`.
  let voulues = danses.indices.filter { CommandLine.arguments.contains(danses[$0].nom) }
  for k in voulues.isEmpty ? Array(danses.indices) : voulues {
    film(danses[k].nom, 360, 0x6d5b8c) { t, amp in place(180) { danser(k, t, amp, avatar) } }
    film(danses[k].nom + "-ombre", 360, 0xffffff) { t, amp in
      let g = NSGraphicsContext.current!.cgContext
      // Everything drawn in this layer becomes black.
      g.beginTransparencyLayer(auxiliaryInfo: nil)
      place(180) { danser(k, t, amp, avatar) }
      g.setBlendMode(.sourceIn)
      g.setFillColor(.black)
      g.fill(CGRect(x: 0, y: 0, width: 360, height: 320))
      g.endTransparencyLayer()
    }
    film(danses[k].nom + "-cinq", 1250, 0x6d5b8c) { t, amp in
      for (i, d) in danseurs.enumerated() { place(125 + Double(i) * 250) { danser(k, t, amp, d.avatar) } }
    }
  }
}

func lettreTest(_ coups: Int, _ recus: Int = 0, _ soins: Int = 0, _ serie: Int = 0, avant: Int? = nil,
  _ rangs: [(categorie: Int, pays: String?, rang: Int)] = []) -> Lettre {
  Lettre(semaine: "2026-W51", pseudo: "Camille", coups: coups, recus: recus, soins: soins, serie: serie, coupsAvant: avant, rangs: rangs)
}
let exemples: [(String, Courrier)] = [
  ("1-monde", courrier(lettreTest(1412, 96, 31, 54, [(0, "FR", 1), (0, nil, 1)]), ia: "claude", record: nil)),
  ("2-podium-monde", courrier(lettreTest(820, 340, 31, 54, [(1, nil, 2), (0, "FR", 1)]), ia: "chatgpt", record: nil)),
  ("3-pays", courrier(lettreTest(412, 96, 212, 23, [(2, "FR", 1), (0, nil, 40)]), ia: "codex", record: nil)),
  ("4-podium-pays", courrier(lettreTest(230, 12, 31, 61, [(3, "VC", 3)]), ia: "claude", record: nil)),
  ("5-record", courrier(lettreTest(305, 44, 12, 19, avant: 190), ia: "claude", record: 210)),
  ("6-maltraitee", courrier(lettreTest(412, 38, 3, 27, avant: 500), ia: "claude", record: nil)),
  ("7-gentille", courrier(lettreTest(64, 8, 41, 6), ia: "chatgpt", record: nil)),
  ("8-vide", courrier(lettreTest(0), ia: "codex", record: 210)),
  ("9-bienvenue", Courrier(genre: .bienvenue, semaine: "2026-W51")),
  ("10-nouveaute", Courrier(genre: .nouveaute, semaine: "2026-W51")),
  ("11-fetes", Courrier(genre: .fetes, semaine: "2026-W51")),
]
func testLettres() {
  // The finest letter wins, and everybody gets one.
  assert(exemples.map(\.1.genre) == [.monde, .podiumMonde, .pays, .podiumPays, .record, .maltraitee, .gentille, .vide, .bienvenue, .nouveaute, .fetes])
  // A place out of the podium, an unknown category or a score of zero is no title.
  assert(courrier(lettreTest(12, 0, 0, 0, [(0, nil, 4), (9, nil, 1), (2, nil, 1)]), ia: "claude", record: nil).genre == .gentille)
  assert(courrier(lettreTest(0, 0, 0, 0, [(0, nil, 1)]), ia: "claude", record: nil).genre == .vide)
  // A first week is no record; neither is one below a week older than the last.
  assert(courrier(lettreTest(100, 0, 50), ia: "claude", record: nil).genre == .gentille)
  assert(courrier(lettreTest(100, 0, 50, avant: 90), ia: "claude", record: 300).genre == .gentille)
  // Two titles of the same rank: the better place first.
  let deux = courrier(lettreTest(9, 9, 9, 9, [(0, nil, 3), (3, nil, 2)]), ia: "claude", record: nil)
  assert(deux.rang == 2 && deux.categorie == 3)
  for (nom, m) in exemples {
    assert(!m.titre.contains("{") && !m.texte.contains("{"), nom)
    assert(carte(m, 0, mesure: true) < 720, nom)
  }
  assert(["claude", "chatgpt", "codex"].allSatisfy { !Courrier(genre: .vide, ia: $0).postScriptum.isEmpty })

  // Delivered once, kept for the settings, opened by a click only, gone if it is ignored.
  assert(reglagesLettre.count == 1)
  b.visible = true
  b.mode = 1
  b.detect()
  assert(facteur.special()?.genre == .bienvenue)
  prefs.set(12, forKey: "scoreWhips")
  assert(facteur.special()?.genre == .nouveaute)
  prefs.set(nouveautes, forKey: "lettre.version")
  let date = ISO8601DateFormatter()
  assert(facteur.special(date.date(from: "2026-12-25T12:00:00Z")!)?.genre == .fetes && facteur.special(date.date(from: "2026-11-25T12:00:00Z")!) == nil)
  montrerLettre(lettreTest(305, avant: 190))
  assert(facteur.enCours?.genre == .record && facteur.pli?.isVisible == true && facteur.lettre == nil)
  assert(facteur.pli?.parent === b.players[0] && prefs.integer(forKey: "lettre.record") == 305)
  b.hideShow()  // the characters leave, the envelope with them; it is back when they are
  assert(facteur.pli?.isVisible == false && facteur.enCours != nil)
  b.hideShow()
  assert(facteur.pli?.isVisible == true)
  facteur.vuePli.ouvrir()
  assert(facteur.lettre?.isVisible == true && facteur.enCours == nil && facteur.pli?.isVisible == false)
  let vue = facteur.lettre!.contentView as! VueLettre
  vue.debut = now - 2
  assert(facteur.redessiner() && vue.subviews.allSatisfy { !$0.isHidden })
  vue.debut = now - 60
  assert(!facteur.redessiner())  // at rest: no timer left running
  facteur.lettre?.cancelOperation(nil)
  assert(facteur.lettre == nil)
  assert(reglagesLettre.count == 2)
  reglagesLettre[1].choix()[0].1()
  assert(facteur.lettre?.isVisible == true && facteur.enCours == nil)
  facteur.fermer()
  montrerLettre(lettreTest(20))
  facteur.ignorer()
  facteur.vuePli.fin = now - 1
  facteur.redessiner()
  assert(facteur.enCours == nil && facteur.pli?.isVisible == false && facteur.lettre == nil)
  testEnveloppe()
  reglagesLettre[0].choix()[0].1()  // off: nothing comes any more
  facteur.enCours = exemples[0].1
  b.update()
  assert(facteur.pli?.isVisible == false)
  facteur.enCours = nil
  reglagesLettre[0].choix()[0].1()
  // The pictures to share have the sizes promised.
  let dossier = FileManager.default.temporaryDirectory.appendingPathComponent("tb-lettre-\(UUID().uuidString)")
  try! FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
  let images = try! enregistrer(exemples[0].1, dans: dossier).map { NSBitmapImageRep(data: try! Data(contentsOf: $0))! }
  assert(images.map { [$0.pixelsWide, $0.pixelsHigh] } == [[1080, 1080], [1080, 1920]])
  try? FileManager.default.removeItem(at: dossier)
  print("Lettres OK")
}
// An envelope on screen always has a letter in it, and any click on it opens that letter.
func testEnveloppe() {
  let f = facteur, vue = f.vuePli
  func juste(_ etat: String) { assert((f.pli?.isVisible == true) == (f.enCours != nil), etat) }
  func clic(_ x: Double, _ y: Double) -> Bool {
    let p = vue.convert(NSPoint(x: x, y: y), to: nil)
    guard f.pli!.contentView!.hitTest(vue.superview!.convert(p, from: nil)) === vue else { return false }
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      f.pli!.sendEvent(NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: 0, windowNumber: f.pli!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
    }
    return true
  }
  // Ethan's dead envelope: macOS hid it with the characters, its time ran out, and it came back with them.
  montrerLettre(lettreTest(20))
  (b.players + [b.panel!]).forEach { $0.orderOut(nil) }
  f.ignorer()
  b.update()
  juste("revenue sans lettre")
  assert(clic(26, 40) && f.lettre != nil)
  juste("après le clic")
  // The same through another desktop or a minimised window.
  montrerLettre(lettreTest(20))
  b.setOnScreen(false)
  assert(f.pli?.isVisible == false && f.pli?.parent == nil && f.depart?.isValid == false)
  b.setOnScreen(true)
  juste("retour à l’écran")
  // Every corner of the envelope opens it, at every size, and nothing around it.
  for taille in [0.5, 1, 1.6] {
    b.setSize(taille)
    for (x, y) in [(5.0, 25.0), (47, 25), (5, 55), (47, 55), (26, 40), (44, 15)] {
      montrerLettre(lettreTest(20))
      assert(vue.hitTest(vue.convert(NSPoint(x: 26, y: 12), to: vue.superview)) === vue)  // hopping
      vue.debut = now - 5
      assert(f.pli!.frame.height * 32 / 60 >= 28 && !clic(2, 40) && !clic(26, 10) && !clic(26, 58))
      assert(clic(x, y) && f.lettre?.isVisible == true && f.enCours == nil && f.pli?.isVisible == false, "\(x) \(y)")
      assert(!prefs.bool(forKey: "lettre.nonLue"))
    }
  }
  b.setSize(1)
  // The mascot wakes up to hand it over, and it still opens while it is leaving.
  montrerLettre(lettreTest(20))
  let quand = b.when
  (b.when, b.activity) = (now - 60, "")
  assert(!b.asleep)
  f.ignorer()
  assert(b.asleep && clic(26, 40) && f.lettre != nil)
  juste("cliquée en partant")
  // Too late: it goes, the letter is unread in the settings, where reading it marks it.
  montrerLettre(lettreTest(20))
  f.ignorer()
  f.vuePli.fin = now - 1
  f.redessiner()
  juste("ignorée")
  assert(f.pli?.isVisible == false && reglagesLettre[1].valeur() == L("Lire") && !reglagesLettre[1].aide().isEmpty)
  reglagesLettre[1].choix()[0].1()
  assert(reglagesLettre[1].valeur() == L("Revoir") && f.lettre!.collectionBehavior.contains(.fullScreenAuxiliary))
  // Against either edge of the window it stays whole.
  let place = b.points[0]
  montrerLettre(lettreTest(20))
  for x in [0, b.area.width] {
    b.move(0, NSPoint(x: x, y: place.y), true)
    assert(f.pli!.frame.minX >= b.area.minX && f.pli!.frame.maxX <= b.area.maxX, "bord \(x)")
  }
  b.move(0, place, true)
  f.enCours = nil
  f.ranger()
  f.fermer()
  b.when = quand
}
func filmLettres(_ dossier: String) {
  func ecrire(_ rep: NSBitmapImageRep, _ nom: String) {
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dossier)/\(nom).png"))
  }
  for (nom, m) in exemples {
    if m.genre == .fetes { prefs.set(false, forKey: "sansDecor") }
    let h = Int(carte(m, 0, mesure: true)) + 40
    ecrire(pixels(880, h * 2) {
      box(0, 0, 880, Double(h) * 2, 0x8fa3b8)
      let g = NSGraphicsContext.current!.cgContext
      g.scaleBy(x: 2, y: 2)
      g.translateBy(x: 20, y: 20)
      carte(m, m.danse.map(instantPhoto) ?? 1)
    }, "lettre-" + nom)
  }
  prefs.set(true, forKey: "sansDecor")
  ecrire(imagePartage(exemples[0].1, vertical: false), "partage-carre")
  ecrire(imagePartage(exemples[0].1, vertical: true), "partage-vertical")
  // The envelope next to the mascot, then the whole opening.
  let vue = VueLettre(exemples[0].1), w = Int(vue.bounds.width), h = Int(vue.bounds.height) / 2 * 2
  for i in 0..<Int((VueLettre.ouverture + danceLength + 0.5) * 30) {
    ecrire(pixels(w, h) {
      box(0, 0, Double(w), Double(h), 0x8fa3b8)
      vue.dessiner(Double(i) / 30)
    }, String(format: "ouverture-%03d", i))
  }
  let pli = VuePli(frame: NSRect(x: 0, y: 0, width: 52, height: 60))
  let depart = now
  for i in 0..<90 {
    frozen = depart + Double(i) / 30
    ecrire(pixels(480, 320) {
      box(0, 0, 480, 320, 0x8fa3b8)
      let g = NSGraphicsContext.current!.cgContext
      g.scaleBy(x: 2, y: 2)
      let tendue = i >= 9 && i < 75
      sprite(0, 0, NSPoint(x: 100, y: 100), true, .ground, now, 10, 0, !tendue, false)
      if !tendue { snore(127, 75) }
      pli.survol = i >= 60
      sprite(1, 0, NSPoint(x: 190, y: 88), false, .ground, now, 10, 0, false, false, muted: false)
      (pli.debut, pli.fin) = (depart + 0.3, i < 75 ? nil : depart + 2.5)
      g.translateBy(x: 100 - 30 - 52 + 8, y: 100 - 38)
      pli.draw(pli.bounds)
    }, String(format: "enveloppe-%03d", i))
  }
  frozen = nil
}
