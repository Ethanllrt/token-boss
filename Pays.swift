import Foundation

// The player's country, "FR" style (ISO), nil until they choose one.
var monPays: String? {
  get { prefs.string(forKey: "pays") ?? perso.pays }
  set { prefs.set(newValue, forKey: "pays") }
}
func drapeau(_ code: String?) -> String {
  let letters = (code ?? "").uppercased().unicodeScalars
  guard letters.count == 2, letters.allSatisfy({ ("A"..."Z").contains($0) }) else { return "" }
  return String(String.UnicodeScalarView(letters.compactMap { UnicodeScalar(0x1F1E6 + $0.value - 65) }))
}
func nomPays(_ code: String) -> String { Locale(identifier: langue).localizedString(forRegionCode: code) ?? code }
