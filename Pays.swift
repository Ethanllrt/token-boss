import Foundation

// The player's country, "FR" style (ISO), nil until they choose one.
var monPays: String? {
  get {
    let code = prefs.string(forKey: "pays") ?? perso.pays
    return code?.isEmpty == true ? nil : code
  }
  set { prefs.set(newValue ?? "", forKey: "pays") }  // "" = none, even if perso.json names one
}
func drapeau(_ code: String?) -> String {
  let letters = (code ?? "").uppercased().unicodeScalars
  guard letters.count == 2, letters.allSatisfy({ ("A"..."Z").contains($0) }) else { return "" }
  return String(String.UnicodeScalarView(letters.compactMap { UnicodeScalar(0x1F1E6 + $0.value - 65) }))
}
func nomPays(_ code: String) -> String { Locale(identifier: langue).localizedString(forRegionCode: code) ?? code }
// Real countries only: "EU", "UN" or a made-up code have no place in the ranking.
let knownCountries = Locale.isoRegionCodes.filter { $0.count == 2 && !["EU", "EZ", "UN", "QO", "ZZ", "XA", "XB"].contains($0) }
