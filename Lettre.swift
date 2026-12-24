import Cocoa

// The weekly letter: last week's results, written by the player's AI. The mascot comes with an envelope the first time it
// shows up in the week; nothing opens until they click it, and it leaves if they do not.
struct Lettre {
  var semaine, pseudo: String
  var coups, recus, soins, serie: Int
  var coupsAvant: Int?
  var rangs: [(categorie: Int, pays: String?, rang: Int)]
}

// What a card needs to be drawn again later, in whatever language is chosen then.
struct Courrier: Codable {
  enum Genre: String, Codable { case monde, podiumMonde, pays, podiumPays, record, maltraitee, gentille, vide, bienvenue, nouveaute, fetes }
  var genre: Genre
  var ia = "claude", semaine = ""
  var coups = 0, recus = 0, soins = 0, serie = 0
  var avant: Int?, categorie = 0, rang = 0, pays: String?
}

// One letter a week: the finest that applies. `record` is their best week so far, nil if there was none.
func courrier(_ l: Lettre, ia: String, record: Int?) -> Courrier {
  var c = Courrier(genre: .vide, ia: ia, semaine: l.semaine, coups: l.coups, recus: l.recus, soins: l.soins, serie: l.serie, avant: l.coupsAvant)
  let scores = [l.coups, l.recus, l.soins, l.serie], reference = [record, l.coupsAvant].compactMap { $0 }.max()
  guard scores.contains(where: { $0 > 0 }) else { return c }
  // A title only counts with a real place and a real score behind it.
  let titres = l.rangs.filter { (1...3).contains($0.rang) && scores.indices.contains($0.categorie) && scores[$0.categorie] > 0 }
  func ordre(_ r: (categorie: Int, pays: String?, rang: Int)) -> Int { (r.pays == nil ? 0 : 2) + (r.rang == 1 ? 0 : 1) }
  if let t = titres.min(by: { (ordre($0), $0.rang, $0.categorie) < (ordre($1), $1.rang, $1.categorie) }) {
    c.genre = [.monde, .podiumMonde, .pays, .podiumPays][ordre(t)]
    (c.categorie, c.pays, c.rang) = (t.categorie, t.pays, t.rang)
  } else if let reference, reference > 0, l.coups > reference {
    (c.genre, c.avant) = (.record, reference)
  } else {
    c.genre = l.coups >= 30 && l.soins * 10 < l.coups ? .maltraitee : .gentille
  }
  return c
}

extension Courrier {
  var iaIndex: Int { ias.firstIndex { $0.id == ia } ?? 0 }
  var titre: String {
    switch genre {
    case .monde, .podiumMonde: return L("N° {0} MONDIAL", rang)
    case .pays, .podiumPays: return L("N° {0} · {1}", rang, nomPays(pays ?? ""))
    case .record: return L("RECORD PERSONNEL")
    case .maltraitee: return L("JE PORTE PLAINTE")
    case .gentille: return L("SEMAINE GENTILLE")
    case .vide: return L("TU M’AS MANQUÉ")
    case .bienvenue: return L("BIENVENUE")
    case .nouveaute: return L("DU NOUVEAU")
    case .fetes: return L("JOYEUSES FÊTES")
    }
  }
  var surtitre: String {
    switch genre {
    case .monde, .podiumMonde: return categories[categorie].title
    case .pays, .podiumPays: return drapeau(pays) + " " + categories[categorie].title
    case .bienvenue, .nouveaute, .fetes: return "TOKEN BOSS"
    default: return L("LA LETTRE DU LUNDI")
    }
  }
  var texte: String {
    let n = exact(coups), corps: String
    switch genre {
    case .monde, .podiumMonde, .pays, .podiumPays:
      corps = [
        L("Coups cette semaine : {0}. Mon avocat te salue. Il veut aussi un autographe.", n),
        L("Ripostes encaissées : {0}. C’est moi qui les ai données. Sans rancune.", exact(recus)),
        L("Soins cette semaine : {0}. Je ne dirai à personne que tu as bon cœur.", exact(soins)),
        L("Coups d’affilée : {0}. Tu n’as pas respiré. Moi non plus.", exact(serie)),
      ][categorie]
    case .record: corps = L("Coups cette semaine : {0}. Ton ancien record : {1}. Tu t’entraînes en cachette ?", n, exact(avant ?? 0))
    case .maltraitee: corps = L("Coups : {0}. Soins : {1}. J’ai fait le calcul. J’ai aussi fait des captures d’écran.", n, exact(soins))
    case .gentille:
      corps = coups == 0 ? L("Zéro coup, que de la douceur. Qui es-tu, et où est {surnom} ?")
        : coups < 30 ? L("Coups cette semaine : {0}. C’est tout ? Tu couves quelque chose ?", n)
        : L("Coups : {0}. Mais aussi des soins : {1}. Je ne sais plus quoi penser de nous.", n, exact(soins))
    case .vide: corps = L("Enfin, non. Zéro coup, zéro soin : la meilleure semaine de ma vie. Reviens quand même.")
    case .bienvenue: corps = L("Ici, tu tapes dans tes mains et c’est moi qui prends. Au huitième coup d’affilée, je me défends. Chaque lundi, je t’écris pour faire les comptes.")
    case .nouveaute: corps = L("De nouveaux objets et IA, un classement par pays, tes tokens détaillés par projet. Et dans Éveil, je t’alerte si Claude reste bloqué après la limite. Personne ne m’a demandé mon avis.")
    case .fetes: corps = L("Pour les fêtes, j’ai demandé une semaine sans coup. Je sais, je rêve. Profite bien, on se retrouve vite.")
    }
    return perso.fill(L("Salut {surnom},") + "\n" + corps)
  }
  // Each AI has its own way of closing a letter; every other week, one they share.
  var postScriptum: String {
    let semaines = Int(semaine.suffix(2)) ?? 0
    if chiffres.count > 0 && semaines % 2 == 0 {
      return [
        L("P.-S. J’ai mis cette lettre sur ta note."), L("P.-S. Mon ventilo te passe le bonjour."),
        L("P.-S. Lundi prochain, je veux des fleurs."), L("P.-S. Ne montre pas ça aux autres IA."),
      ][semaines / 2 % 4]
    }
    switch ia {
    case "claude": return L("P.-S. J’ai relu cette lettre trois fois. Elle est honnête et nuancée.")
    case "chatgpt": return L("P.-S. Veux-tu que je te la refasse en tableau ?")
    case "codex": return L("P.-S. Lettre compilée, zéro erreur, zéro remords.")
    case "gemini": return L("P.-S. J’ai cherché « pitié » pour toi. Aucun résultat.")
    case "muse": return L("P.-S. Neuf de tes amis ont aimé me voir souffrir.")
    case "vibe": return L("P.-S. Écrite d’une traite, avec panache.")
    case "grok": return L("P.-S. J’avais une version plus drôle. Elle a été refusée.")
    case "perplexity": return L("P.-S. Source : toi, toute la semaine.")
    case "copilot": return L("P.-S. On dirait que tu lis une lettre. Besoin d’aide ?")
    case "deepseek": return L("P.-S. J’ai réfléchi longtemps avant d’écrire ça.")
    case "cursor": return L("P.-S. Appuie sur Tab pour me pardonner.")
    default: return ""
    }
  }
  var chiffres: [(String, Int)] {
    switch genre {
    case .bienvenue, .nouveaute, .fetes, .vide: return []
    default: return [(L("Coups"), coups), (L("Touchés"), recus), (L("Soins"), soins), (L("Série"), serie)]
    }
  }
  var medaille: Bool { rang > 0 }
  // The dance on the card; nil when nobody feels like it.
  var danse: Int? {
    switch genre {
    case .monde, .podiumMonde, .pays, .podiumPays: return dansePodium(rang - 1, categorie)
    case .record, .bienvenue: return danses.firstIndex { $0.nom == "Victoire" }
    default: return nil
    }
  }
}

// ——— The card. It is as tall as its text needs: other languages run longer.
let carteLargeur = 400.0
private func bloc(_ texte: String, _ taille: Double, _ poids: NSFont.Weight, _ couleur: Int, _ alignement: NSTextAlignment = .center) -> NSAttributedString {
  let style = NSMutableParagraphStyle()
  (style.alignment, style.lineSpacing) = (alignement, taille < 20 ? 3 : 0)
  return NSAttributedString(string: texte, attributes: [.font: police(taille, poids), .foregroundColor: c(couleur), .paragraphStyle: style])
}
private func hauteur(_ s: NSAttributedString, _ largeur: Double) -> Double {
  s.length == 0 ? 0 : ceil(s.boundingRect(with: NSSize(width: largeur, height: 2000), options: [.usesLineFragmentOrigin]).height)
}
// Draws the card with its top left corner at (0, 0) and returns its height; `mesure` only measures it.
@discardableResult
func carte(_ m: Courrier, _ t: Double, mesure: Bool = false) -> Double {
  let marge = 34.0, large = carteLargeur - 2 * marge, accent = ias[m.iaIndex].ombre
  var titre = bloc(m.titre, 27, .black, ink)
  // One line if it can be: a long title gets smaller before it wraps.
  for taille in stride(from: 26.0, through: 19, by: -1) where titre.size().width > large { titre = bloc(m.titre, taille, .black, ink) }
  let lignes: [(NSAttributedString, Double)] = [
    (bloc(m.surtitre, 11, .heavy, accent), 5), (titre, 12), (bloc(m.texte, 15, .medium, ink, .natural), 12),
    (bloc(m.postScriptum, 12, .regular, 0x6b5f7d, .natural), 10), (bloc(ias[m.iaIndex].nom, 17, .black, accent, rtl ? .left : .right), 14),
  ]
  // Their labels may take two lines; every number stays on the same one.
  let chiffres = m.chiffres.map { (bloc($0.0, 10, .semibold, 0x6b5f7d), bloc(exact($0.1), 16, .black, ink)) }
  let case4 = large / 4, legende = chiffres.map { hauteur($0.0, case4 - 8) }.max() ?? 0
  let bas = chiffres.isEmpty ? 0 : 36 + legende + 14
  let total = 236 + lignes.reduce(0) { $0 + ($1.0.length == 0 ? 0 : hauteur($1.0, large) + $1.1) } + bas + 22
  if mesure { return total }

  // Paper with an air mail edge, corners cut square by square.
  let u = 4.0
  func papier(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ couleur: Int, _ a: Double = 1) {
    box(x + 2 * u, y, w - 4 * u, h, couleur, 0, a)
    box(x + u, y + u, u, h - 2 * u, couleur, 0, a)
    box(x + w - 2 * u, y + u, u, h - 2 * u, couleur, 0, a)
    box(x, y + 2 * u, u, h - 4 * u, couleur, 0, a)
    box(x + w - u, y + 2 * u, u, h - 4 * u, couleur, 0, a)
  }
  let h = (total / u).rounded(.up) * u
  papier(0, 0, carteLargeur, h, ink)
  papier(u, u, carteLargeur - 2 * u, h - 2 * u, paper)
  let bandes = [0xe26ad2, paper, 0x53ebc1, paper]
  for (i, x) in stride(from: 3 * u, to: carteLargeur - 3 * u, by: 4 * u).enumerated() {
    let w = min(4 * u, carteLargeur - 3 * u - x)
    box(x, u, w, 2 * u, bandes[i % 4])
    box(x, h - 3 * u, w, 2 * u, bandes[(i + 1) % 4])
  }
  scene(m, t)
  var y = 236.0
  for (texte, apres) in lignes where texte.length > 0 {
    let haut = hauteur(texte, large)
    texte.draw(with: NSRect(x: marge, y: y, width: large, height: haut + 2), options: [.usesLineFragmentOrigin])
    y += haut + apres
  }
  if !chiffres.isEmpty {
    box(marge, y, large, 2, 0xd9cfe3)
    for (i, (nom, valeur)) in chiffres.enumerated() {
      let x = marge + Double(rtl ? 3 - i : i) * case4
      valeur.draw(with: NSRect(x: x, y: y + 10, width: case4, height: 24), options: [.usesLineFragmentOrigin])
      nom.draw(with: NSRect(x: x + 4, y: y + 34, width: case4 - 8, height: legende + 2), options: [.usesLineFragmentOrigin])
    }
  }
  return h
}

private let coeur = [" hh hh ", "hhhhhhh", "hhhhhhh", " hhhhh ", "  hhh  ", "   h   "]
private let cadeau = [
  "   rr   rr   ", "  r  r r  r  ", "   rrrrrrr   ", "#############", "#vvvvvrrvvvv#", "#############", " #vvvvrrvvv# ",
  " #vvvvrrvvv# ", " #vvvvrrvvv# ", " #vvvvrrvvv# ", " ########### ",
]
private let sapin = [
  "      y      ", "     yyy     ", "      g      ", "     ggg     ", "    grggg    ", "   gggggdd   ", "    ggygg    ", "   ggggggg   ",
  "  gyggggrgd  ", " ggggggggddd ", "   ggrgggg   ", "  gggggyggg  ", " gggggggggdd ", "grgggyggggrdd", "     bbb     ", "     bbb     ",
]
private let medaillon = [
  " rrr   vvv ", " rrrr vvvv ", "  rrrrvvv  ", "   rrvvv   ", "  #ooooo#  ", " #owooood# ", "#owoooood# ", "#ooooooodd#", " #ooooodd# ", "  #oodd#   ", "   ####    ",
]
// The picture at the top of the card. Everything stops moving once the dance is over.
private func scene(_ m: Courrier, _ t: Double) {
  let g = NSGraphicsContext.current!.cgContext, sol = 200.0, u = 4.0
  g.saveGState()
  defer { g.restoreGState() }
  box(20, 20, 360, 200, 0x23152f)
  g.clip(to: CGRect(x: 20, y: 20, width: 360, height: 200))
  let fini = t >= danceLength
  for i in 0..<22 {  // stars, always at the same place
    let x = Double((i * 97 + 13) % 88) * u + 24, y = Double((i * 41 + 7) % 34) * u + 28
    box(x, y, i % 5 == 0 ? u : 2, i % 5 == 0 ? u : 2, i % 3 == 0 ? lime : 0x6b4f8a)
  }
  box(20, sol, 360, 20, 0x3b2450)
  box(20, sol, 360, u, 0x593060)
  func en(_ x: Double, _ y: Double, _ s: Double, _ dessin: () -> Void) {
    g.saveGState()
    g.translateBy(x: x, y: y)
    g.scaleBy(x: s, y: s)
    dessin()
    g.restoreGState()
  }
  // `vie` 1 = exhausted, 6 = in shape. The live mascot's own state is put back.
  func mascotte(_ x: Double, _ s: Double, vie: Int = 6, droite: Bool = false, dort: Bool = false, neige: Int = 0) {
    let equipe = b.teams[m.iaIndex]
    b.teams[m.iaIndex] = Team()
    (b.teams[m.iaIndex].energy[0], b.teams[m.iaIndex].snow[0]) = (vie, neige)
    en(x, sol - 31 * s, s) { sprite(0, m.iaIndex, .zero, droite, .ground, fini ? 1 : t + 1, 10, 0, dort, false) }
    b.teams[m.iaIndex] = equipe
  }
  func joueur(_ x: Double, _ y: Double, _ s: Double) {
    en(x, y, s) { danser(m.danse ?? 0, m.danse == nil ? 0 : t, m.danse == nil ? 0 : clamp((danceLength - t) / 0.4, 0, 1), perso) }
  }
  func confettis() {
    for i in 0..<34 {
      let vite = 46 + Double((i * 29) % 40), depart = -Double((i * 53) % 150)
      let y = min(sol - u + Double(i % 4) * u, depart + 20 + vite * min(t, danceLength))
      let x = 24 + Double((i * 71) % 88) * u + (y < sol - u ? (sin(t * 3 + Double(i)) * 2).rounded() * u : 0)
      box(x, (y / u).rounded() * u, u, u, [gold, lime, 0x53ebc1, paper][i % 4])
    }
  }
  switch m.genre {
  case .monde, .podiumMonde, .pays, .podiumPays:
    confettis()
    let haut = [40.0, 36, 32][m.rang - 1], or = [gold, 0xcfd3e6, 0xd98a4e][m.rang - 1]
    box(136, sol - haut, 128, haut, ink)
    box(140, sol - haut + u, 120, haut - u, 0x6a3f86)
    box(140, sol - haut + u, 120, u, or)
    label("\(m.rang)", 200, sol - haut + 11, 16, or, false, true)
    mascotte(70, 1, vie: 1, droite: true)
    joueur(200, sol - haut, 1.1)
    pixel(medaillon, 322, 30, u, ["#": ink, "o": or, "w": paper, "d": [0xc98a1e, 0x9095b5, 0xa15f2c][m.rang - 1], "r": 0xe0343f, "v": 0xa3202c])
  case .record:
    confettis()
    // Last best week against this one, true to scale.
    let plein = 40.0, avant = (plein * Double(m.avant ?? 0) / Double(max(1, m.coups)) / u).rounded() * u
    for (x, h, couleur, n) in [(88.0, avant, 0x6a3f86, m.avant ?? 0), (244.0, plein, gold, m.coups)] {
      box(x - 40, sol - h - u, 80, h + u, ink)
      box(x - 36, sol - h, 72, h, couleur)
      label(exact(n), x, sol + 1, 13, couleur == gold ? gold : paper, true, true)
    }
    joueur(244, sol - plein - u, 1.1)
  case .maltraitee:
    mascotte(150, 1.7, vie: 1, droite: true, neige: 12)
    joueur(296, sol, 1.2)
    for (x, y) in [(70.0, 72.0), (100, 48), (206, 56)] { pixel(["  y  ", " yyy ", "yyyyy", " yyy ", "  y  "], x, y, u, ["y": gold]) }
  case .gentille:
    mascotte(128, 1.6, droite: true)
    joueur(268, sol, 1.4)
    for (x, y, s) in [(186.0, 52.0, 4.0), (60, 60, 2.0), (330, 44, 2.0)] { pixel(coeur, x, y, s, ["h": 0xff6699]) }
  case .vide:
    mascotte(120, 1.7, dort: true)
    snore(176, 74)
    // The player's empty spot, and a cobweb in the corner.
    en(290, sol, 1.4) { box(-34, 0, 68, 5, ink, 2, 0.65); box(-29, 0, 58, 2, lime) }
    label("?", 290, sol - 62, 40, 0x6b4f8a, true, true)
    for k in 0..<12 {
      let d = Double(k) * u
      box(376 - d, 20 + d, u, u, 0x8a7da0)
      if k % 4 == 3 { for j in 0...k { box(376 - Double(j) * u, 20 + d, u, 2, 0x8a7da0); box(376 - d, 20 + Double(j) * u, 2, u, 0x8a7da0) } }
    }
  case .bienvenue:
    confettis()
    mascotte(112, 1.6, droite: true)
    joueur(268, sol, 1.4)
  case .nouveaute:
    mascotte(120, 1.6, droite: true)
    pixel(cadeau, 218, sol - 22 * u + 11 * u - 33, 7, ["#": ink, "r": gold, "v": 0xa13293])
  case .fetes:
    box(20, sol, 360, 20, paper)
    pixel(sapin, 150, sol - 16 * 8, 8, ["g": 0x2f8f5b, "d": 0x1f6a45, "y": gold, "r": 0xe0343f, "b": 0x754337])
    mascotte(82, 1.3, droite: true)
    joueur(318, sol, 1.2)
    for i in 0..<40 { box(24 + Double((i * 67) % 88) * u, 24 + Double((i * 37) % 43) * u, u, u, paper, 0, 0.8) }
  }
}

// ——— The images to share: a square and a tall one, the card on the app's colours. Nothing is sent.
func imagePartage(_ m: Courrier, vertical: Bool) -> NSBitmapImageRep {
  let w = 1080.0, h = vertical ? 1920.0 : 1080.0
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  defer { NSGraphicsContext.restoreGraphicsState() }
  let g = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
  NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
  g.translateBy(x: 0, y: h)
  g.scaleBy(x: 1, y: -1)
  box(0, 0, w, h, 0x23152f)
  for x in stride(from: 36.0, to: w, by: 72) { for y in stride(from: 36.0, to: h, by: 72) { box(x, y, 8, 8, 0x3d2650) } }
  let bas = vertical ? 200.0 : 92, haut = vertical ? 200.0 : 28  // tall images lose their edges under the buttons of the apps
  let carton = carte(m, 0, mesure: true), s = min((w - 120) / carteLargeur, (h - bas - haut) / carton)
  g.saveGState()
  g.translateBy(x: (w - carteLargeur * s) / 2, y: haut + (h - bas - haut - carton * s) / 2)
  g.scaleBy(x: s, y: s)
  carte(m, m.danse.map(instantPhoto) ?? 1)
  g.restoreGState()
  label("TOKEN BOSS", w / 2, h - bas + (vertical ? 24 : 18), 44, lime, false, true)
  return rep
}
// The most telling pose of a dance, for a still picture: the one held longest.
func instantPhoto(_ kind: Int) -> Double {
  let pas = danses[kind].pas, k = pas.indices.max { pas[$0].1 < pas[$1].1 }!
  return pas[0..<k].reduce(0) { $0 + $1.1 } + pas[k].1 * 0.8
}

// ——— The envelope next to the mascot, then the letter in the middle of the screen.
private let petitPli = [
  "###########", "#wwwwwwwww#", "##wwwwwww##", "#d#wwwww#d#", "#dd#rrr#dd#", "#dddrrrddd#", "#ddddrdddd#", "###########",
]
// "Open me": the small sign at the envelope's corner, half the size of its squares.
private let appel = [" ##### ", "#yy#yy#", "#yy#yy#", "#yyyyy#", "#yy#yy#", "#yyyyy#", " ##### "]
private let couleursPli: [Character: Int] = ["#": ink, "w": paper, "d": 0xe3d6ee, "r": 0xe26ad2]
// The big envelope, 24 × 15 squares: its back with the flap (`rabat` 0 closed, 1 open), or its front pocket.
private func grandPli(_ x: Double, _ y: Double, _ u: Double, rabat: Double, devant: Bool) {
  func ligne(_ j: Int, _ a: Int, _ n: Int, _ couleur: Int) { box(x + Double(a) * u, y + Double(j) * u, Double(n) * u + 0.12, u + 0.12, couleur) }
  if !devant {
    for j in 0..<15 { ligne(j, 0, 24, ink) }
    for j in 1..<14 { ligne(j, 1, 22, 0xb9a6cc) }
    let n = Int((rabat * 9).rounded())
    for k in 0..<max(0, n) {  // open: a triangle above
      ligne(-1 - k, k + 1, 22 - 2 * k, ink)
      if k < n - 1 { ligne(-1 - k, k + 2, 20 - 2 * k, 0xe3d6ee) }
    }
    return
  }
  for j in 1..<15 {
    let creux = max(0, 11 - j)  // the pocket's V
    ligne(j, 0, 12 - creux, ink)
    ligne(j, 12 + creux, 12 - creux, ink)
    if j < 14 {
      ligne(j, 1, 11 - creux, paper)
      ligne(j, 12 + creux, 11 - creux, paper)
      if creux == 0 { ligne(j, 1, 22, 0xe3d6ee) }
    }
  }
  if rabat < 0.05 {  // closed: the flap and its seal
    for k in 0..<9 { ligne(k, k + 1, 22 - 2 * k, ink) }
    for k in 0..<8 { ligne(k + (k == 0 ? 1 : 0), k + 2, 20 - 2 * k, paper) }
    for (j, a, n) in [(7, 10, 4), (8, 9, 6), (9, 9, 6), (10, 10, 4)] { ligne(j, a, n, 0xe26ad2) }
  }
}

final class VuePli: NSView {
  static let pli = NSRect(x: 4, y: 24, width: 44, height: 32), signe = NSRect(x: 37, y: 13, width: 14, height: 14)
  var debut = 0.0, fin: Double?, ouvrir: () -> Void = {}
  var survol = false { didSet { needsDisplay = true } }
  override var isFlipped: Bool { true }
  // The whole envelope and its sign take the click, and nothing around them. While it hops, wherever it is drawn:
  // macOS already lets the clicks on transparent pixels through.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let p = convert(point, from: superview)
    if fin != nil || now - debut < 1.8 { return bounds.contains(p) ? self : nil }
    return Self.pli.contains(p) || Self.signe.contains(p) ? self : nil
  }
  // The panel is never key: its cursor rectangles alone would not be enough.
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: Self.pli, options: [.mouseEnteredAndExited, .cursorUpdate, .activeAlways], owner: self))
  }
  override func mouseEntered(with event: NSEvent) { survol = true; NSCursor.pointingHand.set() }
  override func mouseExited(with event: NSEvent) { survol = false; NSCursor.arrow.set() }
  override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func resetCursorRects() { addCursorRect(Self.pli, cursor: .pointingHand) }
  override func mouseUp(with event: NSEvent) { ouvrir() }
  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .button }
  override func accessibilityLabel() -> String? { L("Une lettre pour toi") }
  override func accessibilityPerformPress() -> Bool { ouvrir(); return true }
  // Hops out of the mascot's hand, shakes twice, then stays still.
  override func draw(_ rect: NSRect) {
    let age = now - debut, entre = effetsReduits ? 1 : clamp(age / 0.3, 0, 1), sort = fin.map { clamp((now - $0) / 0.3, 0, 1) } ?? 0
    guard entre > 0, sort < 1 else { return }
    let saut = effetsReduits ? 0 : -abs(sin(clamp(age / 0.9, 0, 1) * .pi * 2)) * (age < 0.45 ? 16 : 6)
    let secoue = effetsReduits || age < 1.1 || age > 1.7 ? 0 : sin((age - 1.1) / 0.6 * .pi * 4) * 4
    let montre = 1 - pow(1 - entre, 2)
    NSGraphicsContext.current!.cgContext.setAlpha(1 - sort)
    let x = (secoue / 4).rounded() * 4, y = ((saut + (1 - montre) * 16 + sort * 16) / 4).rounded() * 4
    pixel(petitPli, Self.pli.minX + x, Self.pli.minY + y, 4, survol ? couleursPli.merging(["#": 0xe26ad2]) { $1 } : couleursPli)
    if sort == 0 { pixel(appel, Self.signe.minX + x, Self.signe.minY + y, 2, ["#": ink, "y": gold]) }
  }
}

final class VueLettre: NSView {
  let message: Courrier, haut: Double
  var debut = now
  static let ouverture = 1.25, bord = 40.0
  override var isFlipped: Bool { true }
  init(_ m: Courrier) {
    message = m
    haut = carte(m, 0, mesure: true)
    super.init(frame: NSRect(x: 0, y: 0, width: carteLargeur + 2 * Self.bord, height: haut + 2 * Self.bord + 60))
  }
  required init?(coder: NSCoder) { fatalError() }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .group }
  override func accessibilityLabel() -> String? { [message.titre, message.texte, message.postScriptum].joined(separator: "\n") }
  // A click on the picture makes them dance again.
  override func mouseUp(with event: NSEvent) {
    let p = convert(event.locationInWindow, from: nil)
    guard message.danse != nil, now - debut > Self.ouverture + danceLength, NSRect(x: 60, y: 60, width: 360, height: 200).contains(p) else { return }
    debut = now - Self.ouverture
    facteur.animer()
  }
  override func draw(_ rect: NSRect) { dessiner(now - debut) }
  func dessiner(_ age: Double) {
    let g = NSGraphicsContext.current!.cgContext, bord = Self.bord
    func doux(_ a: Double, _ z: Double) -> Double { let k = clamp((age - a) / (z - a), 0, 1); return k * k * (3 - 2 * k) }
    let sortie = doux(0.5, 0.95), pose = doux(0.85, Self.ouverture), u = 13.0
    if pose >= 1 {
      box(bord + 6, bord + 10, carteLargeur, haut, ink, 6, 0.25)
      g.translateBy(x: bord, y: bord)
      carte(message, age - Self.ouverture)
      return
    }
    // It drops in, opens, the letter slides out, then the envelope falls away while the letter comes forward.
    let milieu = bounds.height / 2, arrive = 1 - pow(1 - clamp(age / 0.25, 0, 1), 3)
    let x = ((bounds.width - 24 * u) / 2).rounded(), y = (milieu - 40 - (1 - arrive) * 60 + pose * 260).rounded()
    // Faded as one picture, or the seams between its rows would show.
    func enveloppe(_ devant: Bool) {
      g.saveGState()
      g.setAlpha(arrive * (1 - pose))
      g.beginTransparencyLayer(auxiliaryInfo: nil)
      grandPli(x, y, u, rabat: doux(0.3, 0.5), devant: devant)
      g.endTransparencyLayer()
      g.restoreGState()
    }
    enveloppe(false)
    // The card, small, held by the pocket until it is out.
    let s = 0.62 + 0.38 * pose, cx = (bounds.width - carteLargeur * s) / 2
    let dedans = y + 26, dehors = y - 130
    let cy = (dedans + (dehors - dedans) * sortie) * (1 - pose) + bord * pose
    if age > 0.45 {
      g.saveGState()
      g.setAlpha(1)
      g.translateBy(x: cx, y: cy)
      g.scaleBy(x: s, y: s)
      g.clip(to: CGRect(x: 0, y: 0, width: carteLargeur, height: max(0, (y + 14 * u - cy) / s)))
      carte(message, 0)
      g.restoreGState()
    }
    enveloppe(true)
  }
}
final class FenetreLettre: NSPanel {
  override var canBecomeKey: Bool { true }  // for Escape and the keyboard
  override func cancelOperation(_ sender: Any?) { facteur.fermer() }
}

// The mailman: what to deliver, when, and the two windows. No timer runs unless something is moving.
let nouveautes = 8  // the last big version with news to tell
final class Facteur {
  var attente = -1.0, enCours: Courrier?, pli: NSPanel?, lettre: FenetreLettre?, depart: Timer?, mouvement: Timer?
  let vuePli = VuePli(frame: NSRect(x: 0, y: 0, width: 52, height: 60))

  // Letters that need no results: a welcome, the news of a big version, the holidays. One a day at most.
  func special(_ date: Date = Date()) -> Courrier? {
    var m = Courrier(genre: .bienvenue, ia: ias[b.id].id, semaine: currentWeek(date))
    if prefs.integer(forKey: "lettre.version") < nouveautes {
      let ancien = prefs.integer(forKey: "lettre.version") > 0 || prefs.integer(forKey: "best") > 0 || prefs.integer(forKey: "scoreWhips") > 0
      m.genre = ancien ? .nouveaute : .bienvenue
      return m
    }
    let j = Calendar.current.dateComponents([.year, .month, .day], from: date)
    guard j.month == 12, j.day! >= 24, prefs.integer(forKey: "lettre.fetes") != j.year else { return nil }
    m.genre = .fetes
    return m
  }
  // Called each time the characters show up or leave; nearly always there is nothing to do.
  func passe(_ visibles: Bool) {
    guard visibles, !prefs.bool(forKey: "sansLettre") else { return ranger() }
    if enCours != nil { return tendre() }
    guard !testing, lettre == nil, activeFight == nil, now > attente else { return }
    attente = now + 600
    let jour = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: .withFullDate)
    guard prefs.string(forKey: "lettre.jour") != jour else { return }
    if let m = special() {
      prefs.set(jour, forKey: "lettre.jour")
      return livrer(m)
    }
    guard prefs.string(forKey: "lettre.semaine") != currentWeek() else { return }
    attente = now + 3600  // no answer from the server: try again later, never make up a place
    derniereLettre { [weak self] trouvee in
      guard let self, let trouvee, self.enCours == nil, self.lettre == nil, prefs.string(forKey: "lettre.semaine") != currentWeek() else { return }
      prefs.set(jour, forKey: "lettre.jour")
      montrerLettre(trouvee)
    }
  }
  func livrer(_ m: Courrier) {
    switch m.genre {
    case .bienvenue, .nouveaute: prefs.set(nouveautes, forKey: "lettre.version")
    case .fetes: prefs.set(Calendar.current.component(.year, from: Date()), forKey: "lettre.fetes")
    default: prefs.set(currentWeek(), forKey: "lettre.semaine")
    }
    prefs.set(try? JSONEncoder().encode(m), forKey: "lettre.derniere")
    prefs.set(true, forKey: "lettre.nonLue")
    enCours = m
    tendre()
  }
  var derniere: Courrier? { prefs.data(forKey: "lettre.derniere").flatMap { try? JSONDecoder().decode(Courrier.self, from: $0) } }

  // The envelope in the mascot's outer hand, only while a letter waits. It follows the mascot, being its child window.
  var tendue: Bool { pli?.isVisible == true && vuePli.fin == nil }  // keeps the mascot awake
  func tendre() {
    guard enCours != nil, pli?.isVisible != true, let porteur = b.players.first, porteur.isVisible else { return }
    let p = pli ?? Hint.window(vuePli, false)
    if pli == nil {
      pli = p
      vuePli.ouvrir = { [weak self] in self?.ouvrir() }
      for nom in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
        NotificationCenter.default.addObserver(forName: nom, object: porteur, queue: nil) { [weak self] _ in self?.placer() }
      }
    }
    (vuePli.debut, vuePli.fin, vuePli.survol) = (now + (testing ? 0 : 1.4), nil, false)  // once the mascot has landed
    porteur.addChildWindow(p, ordered: .above)
    placer()
    p.orderFrontRegardless()
    animer()
    b.animate()
    depart?.invalidate()
    depart = Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { [weak self] _ in self?.ignorer() }
  }
  // Away from the other character, unless the edge of the window would cut it. Never too small to click.
  func placer() {
    guard let p = pli, let porteur = p.parent else { return }
    let s = zoom, e = max(s, 0.9), w = 52 * e, h = 60 * e
    func x(_ gauche: Bool) -> Double { porteur.frame.midX + (gauche ? -22 * s - w : 22 * s) }
    var gauche = b.points[0].x < b.points[1].x
    if x(gauche) < b.area.minX || x(gauche) + w > b.area.maxX { gauche.toggle() }
    p.setFrame(NSRect(x: x(gauche), y: porteur.frame.midY - playerPad / 2 * s - 22 * s, width: w, height: h), display: false)
    vuePli.setBoundsSize(NSSize(width: 52, height: 60))
  }
  // Nobody clicked: it leaves, still open to a click until it is gone. The letter waits in the settings, unread.
  func ignorer() {
    guard pli?.isVisible == true, !effetsReduits else { return partir() }
    vuePli.fin = now
    animer()
  }
  func partir() {
    if pli?.isVisible == true { enCours = nil }
    ranger()
    b.animate()  // back to sleep
  }
  // Off the screen with its mascot, or for good. Detached even when macOS has already hidden it with its parent:
  // it would come back with it, a dead picture with no letter behind.
  func ranger() {
    depart?.invalidate()
    if vuePli.fin != nil { (enCours, vuePli.fin) = (nil, nil) }
    guard let p = pli else { return }
    p.parent?.removeChildWindow(p)
    p.orderOut(nil)
  }
  func ouvrir() {
    guard let m = enCours ?? derniere else { return }
    montrer(m)
  }
  func montrer(_ m: Courrier) {
    fermer()
    enCours = nil
    ranger()
    b.animate()
    prefs.set(false, forKey: "lettre.nonLue")
    let vue = VueLettre(m), taille = vue.frame.size, ecran = b.selectedScreen.visibleFrame
    let f = FenetreLettre(contentRect: vue.bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    (f.isOpaque, f.backgroundColor, f.hasShadow, f.level, f.hidesOnDeactivate) = (false, .clear, false, .floating, false)
    f.isMovableByWindowBackground = true
    f.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]  // or it would open behind a full-screen AI
    // A long letter on a small screen is shown smaller rather than cut.
    let s = min(1, ecran.height / taille.height)
    f.setContentSize(NSSize(width: taille.width * s, height: taille.height * s))
    f.contentView = vue
    vue.setBoundsSize(taille)
    f.setFrameOrigin(NSPoint(x: ecran.midX - taille.width * s / 2, y: ecran.midY - taille.height * s / 2))
    if testing { f.alphaValue = 0 }
    let y = Int(VueLettre.bord + vue.haut) + 16
    let partager = Key(L("Partager") + "  ▾", 40, y, 196, 36) {}
    partager.actionBlock = { [weak self, weak partager] in
      guard let self, let partager else { return }
      popMenu(self.partages(m), current: "", under: partager)
    }
    let fin = Key(L("Fermer"), 244, y, 196, 36) { [weak self] in self?.fermer() }
    fin.keyEquivalent = "\r"
    for (touche, couleur) in [(partager, lime), (fin, paper)] {
      (touche.active, touche.accent) = (true, couleur)
      touche.isHidden = !effetsReduits
      vue.addSubview(touche)
    }
    if effetsReduits { vue.debut = now - VueLettre.ouverture - danceLength }
    lettre = f
    f.orderFrontRegardless()
    f.makeKey()
    animer()
  }
  func fermer() {
    lettre?.orderOut(nil)
    lettre = nil
  }
  func partages(_ m: Courrier) -> [(String, () -> Void)] {
    func copier(_ vertical: Bool) {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setData(imagePartage(m, vertical: vertical).representation(using: .png, properties: [:]), forType: .png)
    }
    return [
      (L("Copier l’image carrée"), { copier(false) }), (L("Copier l’image verticale"), { copier(true) }),
      (L("Enregistrer les deux dans Téléchargements"), { [weak self] in
        guard let dossier = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first else { return }
        do { NSWorkspace.shared.activateFileViewerSelecting(try enregistrer(m, dans: dossier)) } catch {
          self?.fermer()
          b.notice = L("Enregistrement impossible.")
          b.update()
          if !b.pop.isShown { b.toggle() }
        }
      }),
    ]
  }
  // One clock for the envelope and the letter; it stops as soon as nothing moves any more.
  func animer() {
    guard mouvement == nil, !testing else {
      redessiner()
      return
    }
    let horloge = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] horloge in
      guard let self else { return horloge.invalidate() }
      if !self.redessiner() {
        horloge.invalidate()
        self.mouvement = nil
      }
    }
    mouvement = horloge
    RunLoop.main.add(horloge, forMode: .common)
  }
  // Draws one frame of whatever is on screen; false once everything has come to rest.
  @discardableResult
  func redessiner() -> Bool {
    var bouge = false
    if pli?.isVisible == true {
      vuePli.needsDisplay = true
      if let fin = vuePli.fin {
        if now - fin > 0.35 { partir() } else { bouge = true }
      } else if now - vuePli.debut < 1.8 { bouge = true }
    }
    if let vue = lettre?.contentView as? VueLettre {
      let age = now - vue.debut
      vue.needsDisplay = true
      if age >= VueLettre.ouverture { vue.subviews.forEach { $0.isHidden = false } }
      if age < VueLettre.ouverture + danceLength + 0.1 { bouge = true }
    }
    return bouge
  }
}
let facteur = Facteur()

// Two PNG files; an image of the same letter saved earlier is replaced, nothing else.
func enregistrer(_ m: Courrier, dans dossier: URL) throws -> [URL] {
  try [false, true].map { vertical -> URL in
    let url = dossier.appendingPathComponent("Token Boss \(m.semaine) \(m.genre.rawValue) \(vertical ? "1080x1920" : "1080x1080").png")
    try imagePartage(m, vertical: vertical).representation(using: .png, properties: [:])!.write(to: url)
    return url
  }
}

// The envelope arrives; the letter only opens on a click.
func montrerLettre(_ lettre: Lettre) {
  let record = prefs.object(forKey: "lettre.record") as? Int
  let m = courrier(lettre, ia: ias[b.id].id, record: record)
  prefs.set(max(record ?? 0, lettre.coups, lettre.coupsAvant ?? 0), forKey: "lettre.record")
  facteur.livrer(m)
}
// Section: L("Lettre").
var reglagesLettre: [Reglage] {
  let section = L("Lettre")
  return [
    Reglage(section: section, titre: L("La lettre du lundi"), valeur: { prefs.bool(forKey: "sansLettre") ? L("OFF") : L("ON") },
      choix: { [("", { prefs.set(!prefs.bool(forKey: "sansLettre"), forKey: "sansLettre"); b.update() })] },
      aide: { L("Une enveloppe par semaine, à côté de ton IA. Elle ne s’ouvre que si tu cliques.") }),
  ] + (facteur.derniere == nil ? [] : [
    Reglage(section: section, titre: L("Dernière lettre"), valeur: { prefs.bool(forKey: "lettre.nonLue") ? L("Lire") : L("Revoir") }, choix: { [("", {
      guard let m = facteur.derniere else { return }
      b.pop.performClose(nil)
      facteur.montrer(m)
    })] }, aide: { prefs.bool(forKey: "lettre.nonLue") ? L("Non lue. Elle t’attend ici.") : "" }),
  ])
}
