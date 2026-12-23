import Foundation

// Every visible text goes through L("texte français"): the French sentence is the key. Each language has its own
// file, Textes-xx.swift, with [French: translation]. A missing text falls back to English, then to French.
let textes: [String: [String: String]] = [
  "en": textesEn, "es": textesEs, "pt": textesPt, "de": textesDe, "ja": textesJa,
]

// "fr", "en"… The setting wins; whoever already used the app stays in French; else the Mac's language, or English.
var langue: String = {
  if let chosen = prefs.string(forKey: "langue") { return chosen }
  if testing || FileManager.default.fileExists(atPath: persoFile.path) { return "fr" }
  let mac = Locale.preferredLanguages.first?.split(separator: "-").first.map(String.init) ?? "en"
  return mac == "fr" || textes[mac] != nil ? mac : "en"
}() {
  didSet { prefs.set(langue, forKey: "langue") }
}

// {0}, {1}… are replaced by the values, wherever each language puts them.
func L(_ fr: String, _ v: CustomStringConvertible...) -> String {
  var text = langue == "fr" ? fr : textes[langue]?[fr] ?? textesEn[fr] ?? fr
  for (i, value) in v.enumerated() { text = text.replacingOccurrences(of: "{\(i)}", with: value.description) }
  return text
}
// Section: L("Langue et pays"), shared with the country (Pays.swift).
var reglagesLangue: [Reglage] { [] }
