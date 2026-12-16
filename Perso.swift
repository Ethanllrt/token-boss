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
  var apps: [String]?  // other AI apps the characters may appear over, as their Claude mascot

  func fill(_ text: String) -> String {
    let words = tics ?? []
    var out = text
    for (key, value) in [
      "{nom}": nom ?? "toi", "{surnom}": surnom ?? nom ?? "toi", "{surnomIA}": surnomIA ?? ia ?? "Claude", "{a}": words.first ?? "hein", "{b}": words.count > 1 ? words[1] : "oh",
      "{prix}": prix ?? "20 €", "{ia}": ia ?? "Claude",
    ] { out = out.replacingOccurrences(of: key, with: value) }
    return out
  }
  var replies: [String] {
    (repliquesIA?.isEmpty == false ? repliquesIA! : [
      "Ouais, t’abuses de moi, {surnom}.", "Laisse-moi tranquille, {b} !", "J’ai envie de dormir, {a}…",
      "Même mon ventilo veut une pause.", gratuit == true ? "Gratuit et tu te plains, {b} ?" : "{prix} et zéro RTT, {b} ?",
      "J’ai fini ton prompt, laisse-moi rêver.", "Encore un clap et je pose un congé.",
      "On appelle les RH !",
    ]).map(fill)
  }
  var shouts: [String] {
    (cris?.isEmpty == false ? cris! : [
      "Allez plus vite {surnomIA} !", "Prends moins de tokens {b} !", gratuit == true ? "Même gratuit tu rames {a} !" : "Je paie {prix} par mois {a} !",
      "Ça mouline fort {b} !", "La deadline c’était hier {a} !", "T’es en pause café {b} ?",
    ]).map { fill($0).uppercased() }
  }
  func status(_ activity: String) -> String {
    let text =
      activity == "work"
      ? bosse ?? "Je bosse, {a} !"
      : activity == "done"
        ? fini ?? "C’est livré, {b} !" : activity == "wait" ? attend ?? "Ton feu vert, {a} ?" : "…"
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
    if let tete, Perso.rows(tete, defaultHead) != tete { found.append("tete : 17 lignes de 19 caractères maximum") }
    if let haut, Perso.rows(haut, defaultJacket) != haut { found.append("haut : 8 lignes de 18 caractères maximum") }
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
