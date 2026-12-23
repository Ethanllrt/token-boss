import Foundation

// The texts of the app, read in its sources: every L("…"), with the values it expects.
func textKeys() -> Set<String> {
  let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
  let call = try! NSRegularExpression(pattern: #"\bL\(\s*(?:"""\n([\s\S]*?)\n([ \t]*)"""|"((?:[^"\\]|\\.)*)")"#)
  var keys = Set<String>()
  for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
  where name.hasSuffix(".swift") && !name.hasPrefix("Tests") && !name.hasPrefix("Textes-") {
    guard let source = try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8) else { continue }
    let code = source.split(separator: "\n", omittingEmptySubsequences: false)
      .map { $0.drop { $0 == " " }.hasPrefix("//") ? "" : $0 }.joined(separator: "\n")
    let text = code as NSString
    for m in call.matches(in: code, range: NSRange(location: 0, length: text.length)) {
      var key: String
      if m.range(at: 1).location != NSNotFound {
        let margin = m.range(at: 2).length
        key = text.substring(with: m.range(at: 1)).components(separatedBy: "\n").map { String($0.dropFirst(margin)) }
          .joined(separator: "\n")
      } else {
        key = text.substring(with: m.range(at: 3))
      }
      for (written, real) in [("\\n", "\n"), ("\\\"", "\""), ("\\\\", "\\")] { key = key.replacingOccurrences(of: written, with: real) }
      keys.insert(key)
    }
  }
  return keys
}

func values(_ text: String) -> Set<String> {
  Set(["{0}", "{1}", "{2}", "{3}", "{4}", "{5}", "{a}", "{b}", "{ia}", "{nom}", "{surnom}", "{surnomIA}", "{prix}"].filter(text.contains))
}

func testLangues() {
  let kept = langue
  defer { langue = kept }
  langue = "fr"
  assert(L("COMBO ×{0}", 3) == "COMBO ×3" && L("{0} prend la place de {1} !", "A", "B") == "A prend la place de B !")
  langue = "ja"  // a text nobody translated stays in French rather than vanishing
  assert(L("Texte jamais traduit {0}", 1) == "Texte jamais traduit 1")
  // Informs, never blocks: what is left to translate, and the translations that lost a value or fit no text.
  let keys = textKeys()
  assert(keys.count > 250 && keys.contains("MÉGA CLAP !") && keys.contains { $0.hasPrefix("Dessine mon avatar") && $0.contains("{5}") })
  for (code, table) in textes.sorted(by: { $0.key < $1.key }) {
    let missing = keys.filter { table[$0] == nil }.sorted()
    print("LANGUE \(code) : \(keys.count - missing.count)/\(keys.count) textes traduits")
    if CommandLine.arguments.last == "langues" { missing.forEach { print("  manque [\(code)] \($0.debugDescription)") } }
    for (key, text) in table where values(key) != values(text) { print("  valeurs différentes [\(code)] \(key.debugDescription)") }
    for key in table.keys where !keys.contains(key) { print("  ne sert plus [\(code)] \(key.debugDescription)") }
  }
}
