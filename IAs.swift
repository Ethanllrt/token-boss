import Foundation

// The AI characters. The first three keep their place: settings and scores of older versions count on it.
struct IA {
  let id, nom: String
  let couleur, ombre: Int
  let apps: [String]  // what the name of its app contains, in lower case
}
let ias = [
  IA(id: "claude", nom: "Claude", couleur: 0xff895d, ombre: 0xcb5039, apps: ["claude"]),
  IA(id: "chatgpt", nom: "ChatGPT", couleur: 0x53ebc1, ombre: 0x108e80, apps: ["chatgpt"]),
  IA(id: "codex", nom: "Codex", couleur: 0x7dbaff, ombre: 0x3558d8, apps: ["codex"]),
]
func knownAI(_ app: String) -> Int? { ias.firstIndex { $0.apps.contains(where: app.contains) } }
// Those the player uses, for the menu; every one until they say so.
var mesIAs: [Int] {
  let mine = ias.indices.filter { perso.ias?.contains(ias[$0].id) == true }
  return mine.isEmpty ? Array(ias.indices) : mine
}
// Section: L("Persos").
var reglagesPersos: [Reglage] { [] }
