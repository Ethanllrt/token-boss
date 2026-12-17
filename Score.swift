import Cocoa

// What this person did to their AI, counted on this Mac. Nothing leaves it unless they join the
// ranking; then only their pseudo and these four numbers are sent. Server side: supabase.sql.
var tallyAllowed = !CommandLine.arguments.contains("--test")
func tally(_ key: String) {
  if tallyAllowed { prefs.set(prefs.integer(forKey: key) + 1, forKey: key) }
}

let cupTab = [
  "#########", "# ##### #", "# ##### #", " ####### ", "   ###   ", "    #    ", "  #####  ",
]

let boardURL = "https://eupgajofhezhtokducbl.supabase.co/rest/v1/rpc/"
let boardKey = "sb_publishable_-x9v8Fw3E9VNaErUoUj20Q_xdP1qXDk"  // public by design: the table is closed

var boardCall: (String, [String: Any], @escaping (Int, Data) -> Void) -> Void = { name, body, done in
  var request = URLRequest(url: URL(string: boardURL + name)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
  request.httpMethod = "POST"
  request.setValue(boardKey, forHTTPHeaderField: "apikey")
  request.setValue("application/json", forHTTPHeaderField: "Content-Type")
  request.httpBody = try? JSONSerialization.data(withJSONObject: body)
  URLSession.shared.dataTask(with: request) { data, response, _ in
    DispatchQueue.main.async { done((response as? HTTPURLResponse)?.statusCode ?? 0, data ?? Data()) }
  }.resume()
}

struct Rank: Decodable {
  var pseudo: String
  let whips, whipped, kind, streak: Int
}

// One line, at most 20 characters as the database counts them.
func cleanPseudo(_ text: String) -> String {
  let line = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
  return String(String.UnicodeScalarView(line.unicodeScalars.prefix(20)))
}

final class ScorePage: NSView {
  override var isFlipped: Bool { true }
  var ranks = [Rank](), status = ""
  lazy var key = Key("", 16, 500, 348, 30) { [weak self] in self?.pressed() }

  // Set only once someone has agreed to appear in the ranking.
  var pseudo: String? { prefs.string(forKey: "boardName") }
  var owner: String {
    if let id = prefs.string(forKey: "boardOwner") { return id }
    let id = UUID().uuidString
    prefs.set(id, forKey: "boardOwner")
    return id
  }
  var mine: Rank {
    Rank(pseudo: pseudo ?? cleanPseudo(perso.nom ?? perso.surnom ?? "Toi"), whips: prefs.integer(forKey: "scoreWhips"),
      whipped: prefs.integer(forKey: "scoreWhipped"), kind: prefs.integer(forKey: "scoreKind"), streak: prefs.integer(forKey: "best"))
  }

  func show(_ text: String) {
    status = text
    key.title = pseudo == nil ? "Participer au classement" : "Quitter le classement"
    key.needsDisplay = true
    needsDisplay = true
  }
  // Sends my scores, then reads everyone's. Does nothing until I have joined.
  func refresh() {
    if key.superview == nil { addSubview(key) }
    guard let pseudo else {
      ranks = []
      return show("Scores de ce Mac. Participe pour te comparer.")
    }
    show("Mise à jour…")
    let me = mine
    boardCall("push_score", ["p_owner": owner, "p_pseudo": pseudo, "p_whips": me.whips, "p_whipped": me.whipped,
      "p_kind": me.kind, "p_streak": me.streak]) { [weak self] code, _ in
      guard let self, self.pseudo != nil else { return }
      guard (200..<300).contains(code) else { return self.show("Classement injoignable, réessaie plus tard.") }
      boardCall("leaderboard", [:]) { [weak self] code, data in
        guard let self, self.pseudo != nil else { return }
        guard code == 200, let found = try? JSONDecoder().decode([Rank].self, from: data) else {
          return self.show("Classement injoignable, réessaie plus tard.")
        }
        self.ranks = found.map { var rank = $0; rank.pseudo = cleanPseudo(rank.pseudo); return rank }
        self.show("\(found.count) participant\(found.count > 1 ? "s" : "")")
      }
    }
  }
  func join(_ name: String) {
    let name = cleanPseudo(name)
    guard !name.isEmpty else { return }
    prefs.set(name, forKey: "boardName")
    refresh()
  }
  // The pseudo is only forgotten once the server has really deleted the line.
  func leave() {
    show("Suppression…")
    boardCall("leave_board", ["p_owner": owner]) { [weak self] code, _ in
      guard let self else { return }
      guard (200..<300).contains(code) else { return self.show("Suppression impossible, réessaie plus tard.") }
      prefs.removeObject(forKey: "boardName")
      self.refresh()
    }
  }
  func pressed() {
    if pseudo != nil { return leave() }
    let alert = NSAlert()
    alert.messageText = "Participer au classement ?"
    alert.informativeText = "Ton pseudo et tes 4 scores seront envoyés en ligne et visibles par les autres participants. Rien d’autre n’est envoyé. Tu peux quitter quand tu veux."
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
    field.stringValue = mine.pseudo
    alert.accessoryView = field
    alert.addButton(withTitle: "Participer")
    alert.addButton(withTitle: "Annuler")
    NSApp.activate(ignoringOtherApps: true)
    if alert.runModal() == .alertFirstButtonReturn { join(field.stringValue) }
  }

  override func draw(_ rect: NSRect) {
    box(0, 0, 380, 566, 0x170e20, 0, 0.3)
    label("CLASSEMENT", 20, 16, 24, paper, false)
    let all = ranks.isEmpty ? [mine] : ranks
    let titles: [(String, KeyPath<Rank, Int>)] = [
      ("LE PLUS GRAND FOUETTEUR", \.whips), ("LE PLUS FOUETTÉ", \.whipped),
      ("LE PLUS GENTIL", \.kind), ("LA PLUS LONGUE SÉRIE", \.streak),
    ]
    for (i, title) in titles.enumerated() {
      let y = 52 + Double(i) * 104
      glass(16, y, 348, 96)
      label(title.0, 30, y + 10, 11, lime)
      for (place, rank) in all.sorted(by: { $0[keyPath: title.1] > $1[keyPath: title.1] }).prefix(3).enumerated() {
        let line = y + 30 + Double(place) * 20, mineToo = rank.pseudo == pseudo
        label("\(place + 1).  \(rank.pseudo)", 30, line, 14, mineToo ? lime : paper, false)
        let value = exact(rank[keyPath: title.1])
        label(value, 350 - Double(value.count) * 8.6, line, 13, mineToo ? lime : paper)
      }
    }
    label(status, 190, 478, 11, 0xbab6ce, false, true)
  }
}
