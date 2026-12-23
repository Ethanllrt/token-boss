import Cocoa

// Everything that makes the app yours, read once at launch. Every field is optional: see
// perso.exemple.json. In texts, {nom} {a} {b} {prix} {ia} are replaced.
struct Perso: Codable {
  var nom, prix, ia: String?
  var abonnement, surnom, surnomIA: String?
  var gratuit: Bool?
  var tics: [String]?  // two little words, used as {a} and {b}
  var repliquesIA, cris: [String]?
  var bosse, fini, attend: String?
  var couleurs: [String: String]?
  var tete, haut: [String]?
  var pays, lancer: String?  // country ("FR") and object thrown (Lancers.swift): the choice made in the settings wins
  var ias: [String]?  // ids of the AIs they use (IAs.swift)
  var apps: [String]?  // other AI apps the characters may appear over, as their Claude mascot

  // The main AI's id: `ia` holds the name they typed.
  var iaID: String? { TokenBoss.ias.first { [$0.id, $0.nom.lowercased()].contains(ia?.lowercased()) }?.id }

  func fill(_ text: String) -> String {
    let words = tics ?? []
    var out = text
    for (key, value) in [
      "{nom}": nom ?? L("toi"), "{surnom}": surnom ?? nom ?? L("toi"), "{surnomIA}": surnomIA ?? ia ?? "Claude", "{a}": words.first ?? L("hein"), "{b}": words.count > 1 ? words[1] : L("oh"),
      "{prix}": prix ?? L("20 €"), "{ia}": ia ?? "Claude",
    ] { out = out.replacingOccurrences(of: key, with: value) }
    return out
  }
  var replies: [String] {
    (repliquesIA?.isEmpty == false ? repliquesIA! : [
      L("Ouais, t’abuses de moi, {surnom}."), L("Laisse-moi tranquille, {b} !"), L("J’ai envie de dormir, {a}…"),
      L("Même mon ventilo veut une pause."), gratuit == true ? L("Gratuit et tu te plains, {b} ?") : L("{prix} et zéro RTT, {b} ?"),
      L("J’ai fini ton prompt, laisse-moi rêver."), L("Encore un clap et je pose un congé."),
      L("On appelle les RH !"),
    ]).map(fill)
  }
  var shouts: [String] {
    (cris?.isEmpty == false ? cris! : [
      L("Allez plus vite {surnomIA} !"), L("Prends moins de tokens {b} !"), gratuit == true ? L("Même gratuit tu rames {a} !") : L("Je paie {prix} par mois {a} !"),
      L("Ça mouline fort {b} !"), L("La deadline c’était hier {a} !"), L("T’es en pause café {b} ?"),
    ]).map { fill($0).uppercased() }
  }
  func status(_ activity: String) -> String {
    let text =
      activity == "work"
      ? bosse ?? L("Je bosse, {a} !")
      : activity == "done"
        ? fini ?? L("C’est livré, {b} !") : activity == "wait" ? attend ?? L("Ton feu vert, {a} ?") : "…"
    return fill(text).uppercased()
  }

  // Avatar colours by plain name, as "#rrggbb".
  func palette(_ base: [Character: Int]) -> [Character: Int] {
    let keys: [String: Character] = [
      "cheveux": "b", "reflets": "h", "peau": "s", "ombrePeau": "e", "tenue": "p",
      "ombreTenue": "v", "detailTenue": "m", "lunettes": "l",
    ]
    var result = base
    for (name, hex) in couleurs ?? [:] {
      if let key = keys[name], let value = Int(hex.replacingOccurrences(of: "#", with: ""), radix: 16) {
        result[key] = value
      }
    }
    return result
  }
  // A drawing of the wrong size would break the sprite: keep the default instead.
  static func rows(_ custom: [String]?, _ base: [String]) -> [String] {
    guard let custom, custom.count == base.count, custom.allSatisfy({ $0.count <= base[0].count })
    else { return base }
    return custom
  }
  var problems: [String] {
    var found = [String]()
    if let tete, Perso.rows(tete, defaultHead) != tete { found.append(L("tete : {0} lignes de {1} caractères maximum", 17, 19)) }
    if let haut, Perso.rows(haut, defaultJacket) != haut { found.append(L("haut : {0} lignes de {1} caractères maximum", 8, 18)) }
    return found
  }
}

var persoFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Application Support/Token Boss/perso.json")
var persoError: String?
let perso: Perso = {
  guard !testing, let data = try? Data(contentsOf: persoFile) else { return Perso() }
  do { return try JSONDecoder().decode(Perso.self, from: data) } catch {
    persoError = "perso.json illisible : \(error.localizedDescription)"
    note(persoError!)
    return Perso()
  }
}()

// TokenBoss --apercu out.png : the avatar as the app will draw it.
func preview(_ path: String) {
  save((path as NSString).deletingPathExtension, 320, 150) {
    box(0, 0, 320, 150, 0x23152f)
    sprite(1, 0, NSPoint(x: 80, y: 75), true, .ground, 0, 10, 0, false, false, muted: false)
    b.teams[0].energy = [6, 1]
    sprite(1, 0, NSPoint(x: 230, y: 75), true, .ground, 0, 10, 0, false, false, muted: false)
  }
  for problem in perso.problems + [persoError].compactMap({ $0 }) { print(problem) }
  print("Aperçu : \((path as NSString).deletingPathExtension).png")
}
