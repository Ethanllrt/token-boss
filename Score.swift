import Cocoa

// What this person did to their AI, counted on this Mac. Nothing leaves it unless they join the
// ranking; then only their pseudo and these four numbers are sent. Server side: supabase.sql.
var tallyAllowed = !CommandLine.arguments.contains("--test")
func tally(_ key: String) {
  guard tallyAllowed else { return }
  rollWeek()
  for name in [key, "w." + key] { prefs.set(prefs.integer(forKey: name) + 1, forKey: name) }
  b.scorePage.pushSoon()
}
func tallyStreak(_ combo: Int) {
  guard tallyAllowed, combo > 1 else { return }
  rollWeek()
  if combo > prefs.integer(forKey: "w.best") { prefs.set(combo, forKey: "w.best") }
}

// Weeks start on Monday, in French time so that everyone changes week together.
func currentWeek(_ date: Date = Date()) -> String {
  var calendar = Calendar(identifier: .iso8601)
  calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
  let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
  return String(format: "%d-W%02d", c.yearForWeekOfYear!, c.weekOfYear!)
}
// A finished week is kept a while: Monday's letter tells it (whips, whipped, kind, best streak).
func rollWeek() {
  guard prefs.string(forKey: "week") != currentWeek() else { return }
  let counters = ["w.scoreWhips", "w.scoreWhipped", "w.scoreKind", "w.best"]
  if let ended = prefs.string(forKey: "week") {
    var past = pastWeeks
    past[ended] = counters.map { prefs.integer(forKey: $0) }
    for old in past.keys.sorted().dropLast(4) { past[old] = nil }
    prefs.set(past, forKey: "semaines")
  }
  counters.forEach { prefs.removeObject(forKey: $0) }
  prefs.set(currentWeek(), forKey: "week")
}
var pastWeeks: [String: [Int]] { prefs.dictionary(forKey: "semaines") as? [String: [Int]] ?? [:] }

// A heal only counts when there was something to heal, or "the kindest" is whoever clicks most.
func tallyCare(_ team: Team, visible: Bool) {
  if visible && team.hurt { tally("scoreKind") }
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

struct Week: Codable {
  var id: String
  var whips, whipped, kind, streak: Int
}

// One line of the ranking, as the server places it. `id` names a player for good, even among namesakes.
struct Rank: Decodable {
  var id, pseudo: String
  var score, place: Int
  var pays: String?
  var mine: Bool
  var avatar: Perso?
  var face: NSImage?

  init(id: String, pseudo: String, score: Int, place: Int, pays: String? = nil, mine: Bool = false, avatar: Perso? = nil) {
    (self.id, self.pseudo, self.score, self.place) = (id, pseudo, score, place)
    (self.pays, self.mine, self.avatar) = (pays, mine, avatar)
    if hiddenPlayers.contains(id) { (self.pseudo, self.avatar) = (L("Joueur masqué"), avatar.map { _ in Perso() }) }
    face = self.avatar.map { avatarImage($0, backdrop: false) }
  }
  enum Keys: String, CodingKey { case id, pseudo, score, place, country, mine, avatar }
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: Keys.self)
    // Someone else wrote these: an unreadable drawing must not break the whole ranking.
    self.init(id: try c.decode(String.self, forKey: .id), pseudo: cleanPseudo(try c.decode(String.self, forKey: .pseudo)),
      score: try c.decode(Int.self, forKey: .score), place: try c.decode(Int.self, forKey: .place),
      pays: try? c.decode(String.self, forKey: .country), mine: (try? c.decode(Bool.self, forKey: .mine)) ?? false,
      avatar: try? c.decode(Perso.self, forKey: .avatar))
  }
}
struct Board: Decodable {
  struct Land: Decodable { var code: String, players, whips: Int }
  var total: Int
  var rows: [Rank]
  var countries: [Land]  // most whips first
  var name: String?  // how the others see my name
}

// Players this person no longer wants to see, on this Mac only.
var hiddenPlayers: [String] {
  get { prefs.stringArray(forKey: "masques") ?? [] }
  set { prefs.set(newValue, forKey: "masques") }
}

// Who a mega clap can start with. Unset: someone who took part before teams existed, and still plays with the
// older versions; join() sets it for newcomers.
var clapScope: String {
  get { prefs.string(forKey: "megaPortee") ?? (prefs.string(forKey: "boardName") == nil ? "monde" : "avant") }
  set { prefs.set(newValue, forKey: "megaPortee") }
}
var teamCode: String? {
  get { prefs.string(forKey: "megaCode") }
  set { prefs.set(newValue, forKey: "megaCode") }
}
func cleanCode(_ text: String) -> String? {
  let code = text.uppercased().filter { !$0.isWhitespace }
  return code.range(of: "^[A-Z2-9]{6}$", options: .regularExpression) == nil ? nil : code
}
func newCode() -> String { String((0..<6).map { _ in "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".randomElement()! }) }
// The room sent with a clap; nil = nothing is sent.
var clapRoom: String? {
  switch clapScope {
  case "avant": return ""
  case "monde": return "monde"
  case "equipe": return teamCode
  default: return nil
  }
}

// One line, at most 20 characters as the database counts them.
func cleanPseudo(_ text: String) -> String {
  let line = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
  return String(String.UnicodeScalarView(line.unicodeScalars.prefix(20)))
}

var categories: [(tab: String, title: String, rule: String)] { [
  (L("Lanceurs"), L("LE MEILLEUR LANCEUR"), L("Dès le 8e CLAP d’affilée, l’IA riposte : ça compte en Touchés.")),
  (L("Touchés"), L("LE PLUS TOUCHÉ"), L("Les ripostes de l’IA et les clics sur ton propre perso.")),
  (L("Gentils"), L("LE PLUS GENTIL"), L("Tes prompts à Claude, et tes soins quand l’équipe est blessée.")),
  (L("Séries"), L("LA PLUS LONGUE SÉRIE"), L("Coups enchaînés à moins de 1,6 s, ripostes comprises.")),
] }

struct Usurp {
  var place: Int
  var newcomer: String  // ids
  var fallen: String?
  var start: Double
}

// How long the podium dances once the tab opens. The timer stops after it: no endless redraw (battery).
let danceLength = 4.4
let podiumFoot = 386.0  // the rows below are 28 high
var renewEvery = 30.0
final class ScorePage: NSView {
  override var isFlipped: Bool { true }
  var emoteStart = -100.0, danceVariant = 0, usurp: Usurp?, danceTimer: Timer?
  // The podium shows off when the tab opens, and a newcomer knocks the one he replaces off the stand.
  func opened() {
    guard !effetsReduits else { return }
    emoteStart = now
    danceVariant = Int.random(in: 0..<6)
    dance()
  }
  func dance() {
    guard !testing || watchInTests, !isHidden, danceTimer == nil else { return }
    danceTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
      guard let self else { return timer.invalidate() }
      let end: Double = max(self.emoteStart + danceLength + 0.6, (self.usurp?.start ?? -100) + 2.8)  // + the last dancer's delay
      let over: Bool = now > end
      if over || !self.onScreen {
        timer.invalidate()
        self.danceTimer = nil
        if over { self.usurp = nil }
      }
      self.needsDisplay = true
    }
  }
  func podiumCheck() {
    guard window?.isVisible == true || testing, !isHidden || testing else { return }
    let top: [String] = ranks.prefix(3).map(\.id)
    guard top.count == 3 else { return }
    let key = "podiumIds." + view
    let old: [String] = prefs.stringArray(forKey: key) ?? []
    prefs.set(top, forKey: key)
    guard old.count == 3, !effetsReduits else { return }
    for (place, name) in top.enumerated() where !old.contains(name) {
      usurp = Usurp(place: place, newcomer: name, fallen: old.first { !top.contains($0) }, start: now)
      dance()
    }
  }
  // The world until a country is chosen. Each view keeps its last answer, shown while the next one arrives.
  var status = "", category = 0, weekly = true, land: String?
  var boards = [String: Board]()
  var view: String { "\(category).\(weekly ? currentWeek() : "all").\(land ?? "")" }
  var board: Board? { boards[view] }
  var ranks: [Rank] { board?.rows ?? [] }
  var refused: Bool { pseudo != nil && board?.name?.hasPrefix("Player ") == true && board?.name != pseudo }
  var card = perso  // whose drawing and name I take part with
  var synced = Date.distantPast, pushPending = false, ticker: Timer?
  lazy var key = Key("", 16, 522, 348, 30) { [weak self] in self?.pressed() }
  lazy var bar = categories.enumerated().map { i, item in
    Key(item.tab, 16 + i * 88, 473, 84, 30) { [weak self] in self?.pick(i) }
  }

  lazy var spans = [L("Cette semaine"), L("Depuis toujours")].enumerated().map { i, title in
    Key(title, 16 + i * 116, 86, 112, 28) { [weak self] in
      self?.weekly = i == 0
      self?.turn()
    }
  }
  lazy var landKey: Key = Key("", 248, 86, 116, 28) { [weak self] in
    guard let self else { return }
    popMenu(self.landChoices, current: self.landTitle(self.land), under: self.landKey)
  }
  func landTitle(_ code: String?, _ whips: Int? = nil) -> String {
    guard let code else { return "🌍 " + L("Monde") }
    return drapeau(code) + " " + nomPays(code) + (whips.map { "  ·  " + L("{0} coups", exact($0)) } ?? "")
  }
  // Mine first, then the others by their total of whips: the war of the countries.
  var lands: [Board.Land] { (board?.countries ?? []).filter { knownCountries.contains($0.code) } }
  var landChoices: [(String, () -> Void)] {
    let order = lands.map(\.code), mine = monPays.map { [$0] } ?? []
    return ([nil] + mine + order.filter { $0 != monPays }).map { (code: String?) in
      let whips = code == land ? nil : lands.first { $0.code == code }?.whips
      return (landTitle(code, whips), { [weak self] in
        self?.land = code
        self?.turn()
      })
    }
  }

  // Only people with a character of their own take part.
  var drawing: Perso? {
    guard card.tete != nil || card.haut != nil || card.couleurs != nil else { return nil }
    // Friends' Macs also learn where I play, what I throw and which AI I use; older versions ignore it.
    return Perso(ia: card.iaID, couleurs: card.couleurs, tete: card.tete, haut: card.haut, pays: monPays, lancer: monLancer.id)
  }
  // Set only once someone has agreed to appear in the ranking.
  var pseudo: String? { prefs.string(forKey: "boardName") }
  var owner: String {
    if let id = prefs.string(forKey: "boardOwner") { return id }
    let id = UUID().uuidString
    prefs.set(id, forKey: "boardOwner")
    return id
  }
  var myWeek: Week {
    rollWeek()
    return Week(id: currentWeek(), whips: prefs.integer(forKey: "w.scoreWhips"), whipped: prefs.integer(forKey: "w.scoreWhipped"),
      kind: prefs.integer(forKey: "w.scoreKind"), streak: prefs.integer(forKey: "w.best"))
  }
  var total: Week {
    Week(id: "", whips: prefs.integer(forKey: "scoreWhips"), whipped: prefs.integer(forKey: "scoreWhipped"),
      kind: prefs.integer(forKey: "scoreKind"), streak: prefs.integer(forKey: "best"))
  }
  var open: Bool { !isHidden && window?.isVisible == true }
  var onScreen: Bool { open && b.settings?.isHidden != false }  // the settings cover it
  // My scores reach the others without my having to open this tab, at most every ten minutes.
  func syncQuietly() {
    if Date().timeIntervalSince(synced) > 600 { refresh(look: onScreen) }
  }
  // Scores reach the others soon after they change, not only when the menu is opened.
  func pushSoon() {
    guard pseudo != nil, !testing, !pushPending else { return }
    pushPending = true
    DispatchQueue.main.asyncAfter(deadline: .now() + max(15, 60 - Date().timeIntervalSince(synced))) { [weak self] in
      guard let self else { return }
      self.pushPending = false
      self.refresh(look: self.onScreen)
    }
  }
  // Before anyone else is known, only me, and only with my own character.
  var standing: [Rank] {
    guard ranks.isEmpty, pseudo == nil, land == nil, let drawing else { return ranks }
    let w = weekly ? myWeek : total
    return [Rank(id: "", pseudo: cleanPseudo(card.nom ?? card.surnom ?? L("Toi")), score: [w.whips, w.whipped, w.kind, w.streak][category],
      place: 1, pays: monPays, avatar: drawing)]
  }

  func show(_ text: String) {
    status = text
    key.title = refused ? L("Changer de pseudo") : pseudo != nil ? L("Quitter le classement") : drawing == nil ? L("Créer mon perso") : L("Participer au classement")
    for (i, tab) in bar.enumerated() {
      tab.active = i == category
      tab.needsDisplay = true
    }
    for (i, span) in spans.enumerated() {
      span.active = (i == 0) == weekly
      span.needsDisplay = true
    }
    let name = landTitle(land)
    landKey.title = name.count > 12 ? drapeau(land) + " " + (land ?? "") + " ▾" : name + " ▾"
    landKey.setAccessibilityLabel(L("Pays") + ", " + name)
    landKey.active = land != nil
    landKey.needsDisplay = true
    key.needsDisplay = true
    placeMore()
    needsDisplay = true
    podiumCheck()
  }
  func pick(_ i: Int) {
    category = i
    turn()
  }
  // Another category, period or country: only that page is asked for, nothing is sent.
  func turn() {
    show(board == nil ? L("Mise à jour…") : summary)
    read()
  }
  // Sends my scores and drawing if I took part, then reads this page of the ranking if it is being looked at.
  // While this tab is on screen it renews itself every 30 s.
  func refresh(look: Bool = true) {
    if key.superview == nil { ([key, landKey] + bar + spans).forEach(addSubview); retourner() }
    if look && ticker == nil && (!testing || watchInTests) {
      ticker = Timer.scheduledTimer(withTimeInterval: renewEvery, repeats: true) { [weak self] timer in
        guard let self, self.open else {  // opening the page starts it again
          timer.invalidate()
          self?.ticker = nil
          return
        }
        if self.onScreen { self.refresh() }
      }
      ticker?.tolerance = renewEvery / 10
    }
    guard let pseudo, let drawing else { return look ? read() : () }
    synced = Date()
    if look { show(L("Mise à jour…")) }
    let me = total
    func json(_ value: some Encodable) -> Any {
      (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(value))) ?? [String: Any]()
    }
    boardCall("push_score", ["p_owner": owner, "p_pseudo": pseudo, "p_whips": me.whips, "p_whipped": me.whipped,
      "p_kind": me.kind, "p_streak": me.streak, "p_avatar": json(drawing), "p_week": json(myWeek)]) { [weak self] code, _ in
      guard let self, look, self.pseudo != nil else { return }
      guard (200..<300).contains(code) else { return self.show(L("Classement injoignable, réessaie plus tard.")) }
      self.read()
    }
  }
  func read() {
    let asked = view
    // My secret only goes out once I take part.
    let body: [String: Any] = ["p_owner": pseudo == nil ? NSNull() : owner as Any, "p_cat": category,
      "p_week": weekly ? currentWeek() as Any : NSNull(), "p_country": land as Any? ?? NSNull(), "p_top": 6]
    boardCall("board", body) { [weak self] code, data in
      guard let self else { return }
      let found = code == 200 ? try? JSONDecoder().decode(Board.self, from: data) : nil
      if let found { self.boards[asked] = found }
      guard asked == self.view else { return }  // they already turned to another page
      self.show(found == nil ? L("Classement injoignable, réessaie plus tard.") : self.summary)
    }
  }
  var summary: String {
    if refused { return L("Ce pseudo n’est pas accepté : les autres voient « {0} ».", board?.name ?? "") }
    if pseudo == nil { return drawing == nil ? L("Crée ton perso pour participer.") : L("Participe pour apparaître au classement.") }
    let count = board?.total ?? 0
    if let land, let at = lands.firstIndex(where: { $0.code == land }) {
      return L("{0} participants · {1} coups · pays n° {2}", exact(count), exact(lands[at].whips), at + 1)
    }
    let players = count > 1 ? L("{0} participants", exact(count)) : L("{0} participant", count)
    return weekly ? L("{0} · remis à zéro lundi", players) : players
  }
  func join(_ name: String) {
    let name = cleanPseudo(name)
    guard !name.isEmpty, drawing != nil else { return }
    if pseudo == nil && prefs.string(forKey: "megaPortee") == nil { clapScope = "monde" }  // a newcomer
    prefs.set(name, forKey: "boardName")
    refresh()
  }
  // The pseudo is only forgotten once the server has really deleted the line.
  func leave() {
    show(L("Suppression…"))
    boardCall("leave_board", ["p_owner": owner]) { [weak self] code, _ in
      guard let self else { return }
      guard (200..<300).contains(code) else { return self.show(L("Suppression impossible, réessaie plus tard.")) }
      prefs.removeObject(forKey: "boardName")
      self.boards = [:]
      self.refresh()
    }
  }
  func pressed() {
    if pseudo != nil && !refused { return leave() }
    if drawing == nil { return makeCharacter() }
    let alert = NSAlert()
    alert.messageText = refused ? L("Choisis un autre pseudo") : L("Participer au classement ?")
    alert.informativeText = L("Envoyés : ton pseudo, ton perso en pixel art, tes scores, ton pays si tu en as choisi un, l’objet que tu lances, ton IA, et l’heure de tes claps avec ton code d’équipe (pour le méga clap). Tout le monde peut les voir, sauf l’heure des claps et le code. Rien d’autre n’est envoyé. Tu peux quitter quand tu veux.")
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
    field.stringValue = card.nom ?? card.surnom ?? ""
    field.placeholderString = L("Ton pseudo")
    alert.accessoryView = field
    alert.addButton(withTitle: refused ? L("Valider") : L("Participer"))
    alert.addButton(withTitle: L("Annuler"))
    NSApp.activate(ignoringOtherApps: true)
    if alert.runModal() == .alertFirstButtonReturn { join(field.stringValue) }
  }
  // Only the drawing is added to their settings: names and lines stay as they are.
  func makeCharacter() {
    let alert = NSAlert()
    alert.messageText = L("Crée ton perso")
    alert.informativeText = L("1. Copie la demande et colle-la chez ton IA avec ta photo.\n2. Copie sa réponse, puis reviens ici.")
    alert.addButton(withTitle: L("Copier la demande"))
    alert.addButton(withTitle: L("Utiliser la réponse copiée"))
    alert.addButton(withTitle: L("Annuler"))
    installEditMenu()
    NSApp.activate(ignoringOtherApps: true)
    let choice = alert.runModal()
    if choice == .alertFirstButtonReturn {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(avatarPrompt(), forType: .string)
    } else if choice == .alertSecondButtonReturn {
      guard let found = readAvatar(NSPasteboard.general.string(forType: .string) ?? ""),
        found.tete != nil || found.haut != nil || found.couleurs != nil
      else { return show(L("Pas de dessin dans ce que tu as copié.")) }
      var updated = card
      (updated.couleurs, updated.tete, updated.haut) = (found.couleurs, found.tete, found.haut)
      do { try savePerso(updated) } catch { return show(L("Enregistrement impossible.")) }
      restartApp()
    }
  }

  override func draw(_ rect: NSRect) {
    box(0, 0, 380, 566, 0x170e20, 0, 0.3)
    let title = fit(categories[category].title, 16, 356, false), rule = fit(categories[category].rule, 10, 364, false)
    label(title.text, 190, 40, title.size, lime, false, true)
    label(rule.text, 190, 68, rule.size, 0xbab6ce, false, true)
    let all = standing
    // Second on the left, first in the middle, third on the right.
    let usurper: Usurp? = (usurp.map { now - $0.start < 2.8 } ?? false) ? usurp : nil
    let g = NSGraphicsContext.current!.cgContext
    for (place, x, height) in [(1, 20.0, 84.0), (0, 135.0, 112.0), (2, 250.0, 68.0)] {
      let top: Double = podiumFoot - height
      glass(x, top, 110, height, 8, place == 0 ? 0.14 : 0.07)
      label("\(place + 1)", x + 55, top + 3, 24, place == 0 ? gold : paper, false, true)
      guard place < all.count else { continue }
      let rank = all[place]
      // While a newcomer is on his way, the old holder still stands here.
      let u: Double = usurper.map { now - $0.start } ?? 9
      let replaced: Bool = usurper?.place == place && u < 0.8
      let holder: Rank? = replaced ? ranks.first { $0.id == usurper?.fallen } : rank
      if !replaced { label(exact(rank.score), x + 55, top + 29, 13, paper, true, true) }
      let a: Double = now - emoteStart - Double(place) * 0.25
      let kind = dansePodium(place, danceVariant)  // a different mix each time the tab opens
      let dancer = a >= 0 && a < danceLength ? holder?.avatar : nil
      let amp = min(1, (danceLength - a) / 0.4)  // settles at the end instead of cutting
      var hop = 0.0
      if usurper?.place == place && u >= 0.8 && u < 1.6 {
        hop = -26 * abs(sin(Double.pi * (u - 0.8) / 0.4))
      }
      g.saveGState()
      g.translateBy(x: x + 55, y: top + 18 + hop)
      if let dancer {
        g.translateBy(x: 0, y: 43 * danceScale - 77.7)
        g.scaleBy(x: danceScale, y: danceScale)
        danser(kind, a, amp, dancer)
      } else {
        holder?.face?.draw(in: NSRect(x: -73, y: -160, width: 146, height: 160), from: .zero,
          operation: .sourceOver, fraction: 1, respectFlipped: true,
          hints: [.interpolation: NSImageInterpolation.none.rawValue])
      }
      g.restoreGState()
      let shown: Rank = holder ?? rank
      var tag = fit(flagged(shown), 12, 104, false)
      if tag.text.hasSuffix("…"), let pays = shown.pays {  // no room for both: the flag goes up beside the place
        tag = fit(shown.pseudo, 12, 106, false)
        label(drapeau(pays), x + 22, top + 7, 14, paper, false, true)
      }
      label(tag.text, x + 55, top + 46, tag.size, shown.mine ? lime : paper, false, true)
    }
    if let up = usurper {
      let u: Double = now - up.start
      let spot: Double = [20.0, 135.0, 250.0][min(2, max(0, up.place == 0 ? 1 : up.place == 1 ? 0 : 2))] + 55
      let topY: Double = [podiumFoot - 112, podiumFoot - 84, podiumFoot - 68][min(2, up.place)]
      let winner: Rank? = ranks.first { $0.id == up.newcomer }
      let faceRect = NSRect(x: -73, y: -160, width: 146, height: 160)
      if u < 0.8 {
        // He storms in from the right.
        let k: Double = 1 - pow(1 - u / 0.8, 3)
        g.saveGState()
        g.translateBy(x: 560 + (spot - 560) * k, y: topY + 18)
        g.rotate(by: -0.18)
        winner?.face?.draw(in: faceRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.none.rawValue])
        g.restoreGState()
        let runX: Double = 560 + (spot - 560) * k + 40
        for j in 0..<5 {
          let trail: Double = Double(j)
          box(runX + trail * 16, topY + 8 - (trail.truncatingRemainder(dividingBy: 2)) * 6, 10, 3, paper, 1, 0.5 - trail * 0.08)
        }
      } else if u < 1.7, let fallen = ranks.first(where: { $0.id == up.fallen }) {
        // The old holder is sent flying, spinning.
        let f: Double = (u - 0.8) / 0.9
        g.saveGState()
        g.translateBy(x: spot - 330 * f, y: topY + 18 - 190 * sin(Double.pi * f) + 140 * f * f)
        g.rotate(by: -9 * f)
        fallen.face?.draw(in: faceRect, from: .zero, operation: .sourceOver, fraction: 1 - f, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.none.rawValue])
        g.restoreGState()
        if u < 1.2 { label(L("BOUM !"), spot, topY - 70, 26, gold, true, true) }
      }
      let fallen: Rank? = ranks.first { $0.id == up.fallen }
      let other: String = fallen?.pseudo ?? L("quelqu’un")
      var line: String = L("{0} prend la place de {1} !", winner?.pseudo ?? "", other)
      if winner?.mine == true { line = L("Tu prends la place de {0} !", other) }
      if fallen?.mine == true { line = L("{0} te prend ta place !", winner?.pseudo ?? "") }
      if u > 0.7 {
        let news = fit(line, 12, 348, true)
        label(news.text, 190, 121, news.size, fallen?.mine == true ? 0xff679d : lime, true, true)
      }
    }
    if all.isEmpty { label(L("Personne pour l’instant."), 190, 180, 13, paper, false, true) }
    for (i, rank) in lower.enumerated() {
      let line = fit("\(exact(rank.place)).  \(flagged(rank))  ·  \(exact(rank.score))", 11, 272, true)
      label(line.text, 190, podiumFoot + 8 + Double(i) * 28, line.size, rank.mine ? lime : 0xbab6ce, true, true)
    }
    if prefs.integer(forKey: "bossFights") > 0 {
      label(L("♥ {0}  ·  boss battus {1}/{2}", prefs.integer(forKey: "bond"), prefs.integer(forKey: "bossWins"), prefs.integer(forKey: "bossFights")), 190, 554, 10, 0xbab6ce, true, true)
    }
    let foot = fit(status, 11, 356, false)
    label(foot.text, 190, 505, foot.size, refused ? 0xff679d : 0xbab6ce, false, true)
  }

  // Places 4 to 6, and mine instead of the last one when I am further down.
  var lower: [Rank] {
    let rest = Array(standing.dropFirst(3))
    guard rest.count > 3, let me = rest.last, me.mine else { return Array(rest.prefix(3)) }
    return Array(rest.prefix(2)) + [me]
  }
  func flagged(_ rank: Rank) -> String { rank.pays.map { drapeau($0) + " " + rank.pseudo } ?? rank.pseudo }
  func canReport(_ rank: Rank) -> Bool { !rank.mine && !rank.id.isEmpty }

  // Report someone, or stop seeing them: only through their own « ⋯ » button, never by clicking on the character.
  var spots: [(area: NSRect, rank: Rank)] {
    let steps: [(x: Double, height: Double)] = [(135, 112), (20, 84), (250, 68)]
    let podium: [(NSRect, Rank)] = zip(steps, standing).map { step, rank in
      (NSRect(x: step.x + 78, y: podiumFoot - step.height, width: 32, height: 28), rank)
    }
    let lines: [(NSRect, Rank)] = lower.enumerated().map { i, rank in
      (NSRect(x: rtl ? 16 : 328, y: podiumFoot + 1 + Double(i) * 28, width: 36, height: 28), rank)
    }
    return (podium + lines).filter { canReport($0.1) }
  }
  var more = [Key]()
  func placeMore() {
    let wanted = spots
    while more.count < wanted.count {
      let i = more.count
      let button = Key("⋯", 0, 0, 36, 28) { [weak self] in
        guard let self, i < self.spots.count else { return }
        popMenu(self.playerChoices(self.spots[i].rank), current: "", under: self.more[i])
      }
      more.append(button)
      addSubview(button)
    }
    for (i, button) in more.enumerated() {
      button.isHidden = i >= wanted.count
      guard i < wanted.count else { continue }
      button.frame = wanted[i].area
      button.setAccessibilityLabel(L("Masquer ou signaler {0}", wanted[i].rank.pseudo))
      button.toolTip = L("Masquer ou signaler {0}", wanted[i].rank.pseudo)
    }
    // The ranking is drawn, not made of labels: VoiceOver reads it here.
    let rows = (standing.prefix(3) + lower).map { "\(exact($0.place)). \($0.pseudo), \(exact($0.score))" }
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityLabel(([categories[category].title] + rows).joined(separator: ". "))
  }
  func playerChoices(_ rank: Rank) -> [(String, () -> Void)] {
    let hidden = hiddenPlayers.contains(rank.id)
    let hide = (hidden ? L("Ne plus masquer ce joueur") : L("Masquer ce joueur"), { [weak self] in
      hiddenPlayers = hidden ? hiddenPlayers.filter { $0 != rank.id } : hiddenPlayers + [rank.id]
      self?.boards = [:]
      self?.turn()
    })
    let reasons = [(L("Signaler son pseudo"), "pseudo"), (L("Signaler son dessin"), "dessin"), (L("Signaler une triche"), "triche")]
    return [hide] + reasons.map { title, why in (title, { [weak self] in self?.report(rank, why) }) }
  }
  func report(_ rank: Rank, _ why: String) {
    boardCall("report", ["p_owner": owner, "p_id": rank.id, "p_why": why]) { [weak self] code, _ in
      self?.show((200..<300).contains(code) ? L("Merci, c’est signalé.") : L("Signalement pas envoyé, réessaie plus tard."))
    }
  }
}

// The size at which a text holds in `width`, cut short if even small letters do not.
func fit(_ text: String, _ size: Double, _ width: Double, _ mono: Bool) -> (text: String, size: Double) {
  func wide(_ s: String, _ size: Double) -> Double {
    let font = mono ? police(size, .bold, mono: true) : police(size)
    return (s as NSString).size(withAttributes: [.font: font]).width
  }
  var size = size, cut = text
  while size > 8.5 && wide(text, size) > width { size -= 0.5 }
  while cut.count > 1 && wide(cut == text ? cut : cut + "…", size) > width { cut.removeLast() }
  return (cut == text ? text : cut + "…", size)
}

// Last week, for the letter: my totals from this Mac, my places from the server. nil while there is nothing to
// tell, or while the server does not answer someone who takes part: ask again later, never a letter without ranks.
func derniereLettre(_ done: @escaping (Lettre?) -> Void) {
  rollWeek()
  var paris = Calendar(identifier: .iso8601)
  paris.timeZone = TimeZone(identifier: "Europe/Paris")!
  let past = pastWeeks, page = b.scorePage
  let ended = [-7, -14].map { currentWeek(paris.date(byAdding: .day, value: $0, to: Date())!) }
  guard !past.isEmpty else { return done(nil) }
  let w = past[ended[0]] ?? [0, 0, 0, 0]
  var lettre = Lettre(semaine: ended[0], pseudo: page.pseudo ?? cleanPseudo(page.card.nom ?? page.card.surnom ?? L("Toi")),
    coups: w[0], recus: w[1], soins: w[2], serie: w[3], coupsAvant: past[ended[1]]?[0], rangs: [])
  guard page.pseudo != nil else { return done(lettre) }
  struct Place: Decodable { var cat: Int, country: String?, place: Int }
  boardCall("week_ranks", ["p_owner": page.owner, "p_week": ended[0]]) { code, data in
    guard code == 200, let places = try? JSONDecoder().decode([Place].self, from: data) else { return done(nil) }
    lettre.rangs = places.map { ($0.cat, $0.country, $0.place) }
    done(lettre)
  }
}

var reglagesClassement: [Reglage] {
  let section = L("Classement et méga clap"), page = b.scorePage
  let scopes = [("equipe", L("Mon équipe")), ("monde", L("Monde")), ("coupe", L("Coupé"))]
  func play(_ code: String) {
    teamCode = code
    clapScope = "equipe"
  }
  return [
    Reglage(section: L("Langue et pays"), titre: L("Mon pays"), valeur: { monPays.map { drapeau($0) + " " + nomPays($0) } ?? L("Aucun") },
      choix: { countryChoices },
      aide: { L("Ton drapeau au classement. Un seul changement tous les 7 jours.") }),
    Reglage(section: section, titre: L("Méga clap avec"), valeur: { scopes.first { $0.0 == clapScope }?.1 ?? L("Comme avant") },
      choix: { scopes.map { id, name in (name, { id == "equipe" ? play(teamCode ?? newCode()) : (clapScope = id) }) } },
      aide: {
        switch clapScope {
        case "equipe": return L("Seulement ceux qui ont ton code d’équipe : envoie-le à tes potes.")
        case "monde": return L("Avec n’importe qui dans le monde, au plus une fois toutes les 20 minutes.")
        case "avant": return L("Avec tous ceux qui jouaient avant les équipes.")
        default: return L("Tes claps restent sur ton Mac.")
        }
      }),
    Reglage(section: section, titre: L("Code d’équipe"), valeur: { teamCode ?? L("Aucun") },
      choix: {
        var choices: [(String, () -> Void)] = [(L("Entrer un code…"), { if let code = askCode() { play(code) } }), (L("Nouveau code"), { play(newCode()) })]
        if let code = teamCode {
          choices.insert((L("Copier le code"), {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(code, forType: .string)
          }), at: 0)
        }
        return choices
      }),
    Reglage(section: section, titre: L("Joueurs masqués"), valeur: { exact(hiddenPlayers.count) },
      choix: { hiddenPlayers.isEmpty ? [] : [("", { hiddenPlayers = []; page.boards = [:] })] },
      aide: { hiddenPlayers.isEmpty ? L("Au classement, le bouton ⋯ à côté d’un joueur sert à le masquer ou à le signaler.") : L("Clique sur le nombre pour tous les réafficher.") }),
  ]
}
var countryChoices: [(String, () -> Void)] {
  func pick(_ code: String?) {
    monPays = code
    b.scorePage.refresh(look: false)
  }
  let named: [(code: String, name: String)] = knownCountries.map { ($0, nomPays($0)) }
  let sorted = named.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  return [(L("Aucun"), { pick(nil) })] + sorted.map { land in (drapeau(land.code) + " " + land.name, { pick(land.code) }) }
}
func askCode() -> String? {
  let alert = NSAlert(), field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
  alert.messageText = L("Le code de ton équipe")
  alert.informativeText = L("6 lettres ou chiffres, donnés par un pote.")
  alert.accessoryView = field
  alert.addButton(withTitle: L("Valider"))
  alert.addButton(withTitle: L("Annuler"))
  NSApp.activate(ignoringOtherApps: true)
  guard alert.runModal() == .alertFirstButtonReturn else { return nil }
  guard let code = cleanCode(field.stringValue) else {
    b.settings.say(L("Ce code n’est pas bon : 6 lettres ou chiffres, sans 0 ni 1."))
    return nil
  }
  return code
}
