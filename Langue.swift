import Cocoa

// Every visible text goes through L("texte français"): the French sentence is the key. Each language has its own
// file, Textes-xx.swift, with [French: translation]. A missing text falls back to English, then to French.
let textes: [String: [String: String]] = [
  "en": textesEn, "es": textesEs, "pt": textesPt, "de": textesDe, "ja": textesJa,
  "it": textesIt, "ru": textesRu, "zh": textesZh, "ko": textesKo, "hi": textesHi, "ar": textesAr,
]
// Each language by its own name, in the order they are offered.
let langues = [
  ("en", "English"), ("fr", "Français"), ("es", "Español"), ("pt", "Português (BR)"), ("de", "Deutsch"), ("it", "Italiano"),
  ("ru", "Русский"), ("ja", "日本語"), ("zh", "简体中文"), ("ko", "한국어"), ("hi", "हिन्दी"), ("ar", "العربية"),
]

// "fr", "en"… The setting wins; whoever already used the app stays in French; else the Mac's language, or English.
var langue: String = {
  if testing { return ProcessInfo.processInfo.environment["TB_LANGUE"] ?? "fr" }
  if let chosen = prefs.string(forKey: "langue") { return chosen }
  if FileManager.default.fileExists(atPath: persoFile.path) { return "fr" }
  let mac = Locale.preferredLanguages.first?.split(separator: "-").first.map(String.init) ?? "en"
  return mac == "fr" || textes[mac] != nil ? mac : "en"
}() {
  didSet { prefs.set(langue, forKey: "langue") }
}
// Spanish jokes change with the country: the one chosen, else the kind of Spanish this Mac speaks ("es-MX").
var parler: String {
  monPays ?? Locale.preferredLanguages.first { $0.hasPrefix(langue + "-") }.map { String($0.suffix(2)) } ?? ""
}
var rtl: Bool { NSLocale.characterDirection(forLanguage: langue) == .rightToLeft }
extension NSView {
  // In Arabic, what was on the left goes to the right. Called once, when everything is in place.
  func retourner() {
    if rtl { for v in subviews { v.setFrameOrigin(NSPoint(x: bounds.width - v.frame.maxX, y: v.frame.minY)) } }
  }
}

// {0}, {1}… are replaced by the values, wherever each language puts them.
func L(_ fr: String, _ v: CustomStringConvertible...) -> String {
  var text = langue == "fr" ? fr : (langue == "es" ? textesEsPays[parler]?[fr] : nil) ?? textes[langue]?[fr] ?? textesEn[fr] ?? fr
  for (i, value) in v.enumerated() { text = text.replacingOccurrences(of: "{\(i)}", with: value.description) }
  return text
}

// How wide label() draws a text: Japanese letters are twice as wide as ours, so counting them is not enough.
func largeur(_ text: String, _ size: Double, mono: Bool = false) -> Double {
  let mono = mono && !(rtl && text.contains { "\u{600}"..."\u{6ff}" ~= $0 })
  let font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: .bold) : NSFont.systemFont(ofSize: size, weight: .heavy)
  return ceil((text as NSString).size(withAttributes: [.font: font]).width)
}
// The time as people write it: 15:45, 3:45 PM. The Mac's own habits win when it speaks the same language.
func heure(_ date: Date) -> String {
  let f = DateFormatter()
  f.locale = Locale.current.identifier.hasPrefix(langue) ? .current : Locale(identifier: monPays.map { langue + "_" + $0 } ?? langue)
  f.timeStyle = .short
  return f.string(from: date)
}

// Every country, sorted by its name in the app's language; codes macOS lists but nobody lives in as a country are left out.
var tousPays: [String] {
  let autres: Set = ["AC", "AQ", "BV", "CP", "CQ", "DG", "EA", "HM", "IC", "TA", "TF", "UM"]
  return NSLocale.isoCountryCodes.filter { $0.count == 2 && !autres.contains($0) }
    .map { ($0, nomPays($0)) }.sorted { $0.1.compare($1.1, locale: Locale(identifier: langue)) == .orderedAscending }.map(\.0)
}
// The flag comes last: typing the first letters of a country then finds it in the menu.
func paysEcrit(_ code: String) -> String { nomPays(code) + "  " + drapeau(code) }

// Monthly prices to pick from, in the country's money: rough amounts, anyone can type their own.
var prixProposes: [String] {
  let montants: [String: [Int]] = [
    "USD": [8, 20, 100, 200], "EUR": [8, 20, 23, 100, 200], "GBP": [8, 20, 100, 200], "BRL": [40, 100, 550, 1100],
    "JPY": [1500, 3000, 16000, 30000], "MXN": [150, 400, 2000, 4000], "INR": [399, 1999, 10000, 19900], "KRW": [15000, 29000, 140000, 280000],
  ]
  let place = monPays ?? ["en": "US", "pt": "BR", "ja": "JP", "ko": "KR", "hi": "IN", "ar": "US", "zh": "US", "ru": "US"][langue]
    ?? (parler.isEmpty ? "FR" : parler)
  let local = NSLocale(localeIdentifier: "en_" + place).currencyCode ?? "USD", money = montants[local] == nil ? "USD" : local
  let f = NumberFormatter()
  f.locale = Locale(identifier: langue + "_" + place)
  f.numberStyle = .currency
  f.currencyCode = money
  f.maximumFractionDigits = 0
  return montants[money]!.compactMap { f.string(from: $0 as NSNumber) }
}

var reglagesLangue: [Reglage] {
  let section = L("Langue et pays")
  return [
    // Some texts are read only once, at launch: the app starts again in the new language.
    Reglage(section: section, titre: L("Langue"), valeur: { langues.first { $0.0 == langue }?.1 ?? langue },
      choix: { langues.map { code, nom in (nom, { if code != langue { langue = code; if !testing { restartApp() } } }) } },
      aide: { L("L’app redémarre pour changer de langue.") }),
    Reglage(section: section, titre: L("Pays"), valeur: { monPays.map(paysEcrit) ?? L("Aucun") },
      choix: { [(L("Aucun"), { monPays = nil })] + tousPays.map { code in (paysEcrit(code), { monPays = code }) } },
      aide: { L("Ton drapeau au classement. Jamais deviné : c’est toi qui choisis.") }),
  ]
}
