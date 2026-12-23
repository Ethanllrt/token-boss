import Cocoa

// The weekly letter: last week's results, shown on Monday.
struct Lettre {
  var semaine, pseudo: String
  var coups, recus, soins, serie: Int
  var coupsAvant: Int?
  var rangs: [(categorie: Int, pays: String?, rang: Int)]
}
func montrerLettre(_ lettre: Lettre) {}
// Section: L("Lettre").
var reglagesLettre: [Reglage] { [] }
