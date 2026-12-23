import Cocoa

// classement et pays : `--test classement` ne lance que cette partie.
func testClassement() {
  assert(drapeau("FR") == "🇫🇷" && drapeau("jp") == "🇯🇵" && drapeau(nil) == "" && drapeau("F1") == "" && drapeau("FRA") == "")
  assert(nomPays("FR") == "France" && nomPays("DE") == "Allemagne")
}
