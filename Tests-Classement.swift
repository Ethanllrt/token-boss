import Cocoa

// classement et pays : `--test classement` ne lance que cette partie.
func testClassement() {
  assert(drapeau("FR") == "🇫🇷" && drapeau("jp") == "🇯🇵" && drapeau(nil) == "" && drapeau("F1") == "" && drapeau("FRA") == "")
  assert(nomPays("FR") == "France" && nomPays("DE") == "Allemagne")
  // What friends receive: the drawing, plus country, object and AI, well under the server's 4,000 bytes.
  b.scorePage.card = Perso(nom: "Secret", ia: "Claude", couleurs: ["tenue": "#1f7a5c"], tete: defaultHead, haut: defaultJacket)
  (monPays, monLancer) = ("FR", lancer("neige"))
  let sent = try! JSONEncoder().encode(b.scorePage.drawing!), got = try! JSONDecoder().decode(Perso.self, from: sent)
  assert(got.pays == "FR" && got.lancer == "neige" && got.ia == "claude" && got.nom == nil && got.tete == defaultHead)
  assert(sent.count < 2000)
  assert(Perso(ia: "Inconnue").iaID == nil && Perso(ia: "chatgpt").iaID == "chatgpt" && Perso().iaID == nil)
}
