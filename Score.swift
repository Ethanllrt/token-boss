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
func rollWeek() {
  guard prefs.string(forKey: "week") != currentWeek() else { return }
  ["w.scoreWhips", "w.scoreWhipped", "w.scoreKind", "w.best"].forEach { prefs.removeObject(forKey: $0) }
  prefs.set(currentWeek(), forKey: "week")
}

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

struct Rank: Decodable {
  var pseudo: String
  var whips, whipped, kind, streak: Int
  var avatar: Perso?
  var week: Week?
  var face: NSImage?

  init(pseudo: String, whips: Int, whipped: Int, kind: Int, streak: Int, avatar: Perso? = nil, week: Week? = nil) {
    (self.pseudo, self.whips, self.whipped, self.kind, self.streak) = (pseudo, whips, whipped, kind, streak)
    (self.avatar, self.week) = (avatar, week)
    face = avatar.map { avatarImage($0, backdrop: false) }
  }
  enum Keys: String, CodingKey { case pseudo, whips, whipped, kind, streak, avatar, week }
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: Keys.self)
    // Someone else wrote these: an unreadable drawing or week must not break the whole ranking.
    self.init(pseudo: cleanPseudo(try c.decode(String.self, forKey: .pseudo)), whips: try c.decode(Int.self, forKey: .whips),
      whipped: try c.decode(Int.self, forKey: .whipped), kind: try c.decode(Int.self, forKey: .kind),
      streak: try c.decode(Int.self, forKey: .streak), avatar: try? c.decode(Perso.self, forKey: .avatar),
      week: try? c.decode(Week.self, forKey: .week))
  }
  // The same player with this week's scores only: nothing if they have not played since Monday.
  var thisWeek: Rank {
    var rank = self
    let w = week?.id == currentWeek() ? week : nil
    (rank.whips, rank.whipped, rank.kind, rank.streak) = (w?.whips ?? 0, w?.whipped ?? 0, w?.kind ?? 0, w?.streak ?? 0)
    return rank
  }
}

// One line, at most 20 characters as the database counts them.
func cleanPseudo(_ text: String) -> String {
  let line = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
  return String(String.UnicodeScalarView(line.unicodeScalars.prefix(20)))
}

var categories: [(tab: String, title: String, rule: String, score: KeyPath<Rank, Int>)] { [
  (L("Lanceurs"), L("LE MEILLEUR LANCEUR"), L("Dès le 8e CLAP d’affilée, l’IA riposte : ça compte en Touchés."), \.whips),
  (L("Touchés"), L("LE PLUS TOUCHÉ"), L("Les ripostes de l’IA et les clics sur ton propre perso."), \.whipped),
  (L("Gentils"), L("LE PLUS GENTIL"), L("Chaque prompt envoyé à Claude compte, et chaque soin quand l’équipe est blessée."), \.kind),
  (L("Séries"), L("LA PLUS LONGUE SÉRIE"), L("Coups enchaînés à moins de 1,6 s, ripostes comprises."), \.streak),
] }

struct Usurp {
  var place: Int
  var newcomer: String
  var fallen: String?
  var start: Double
}

// How long the podium dances once the tab opens. The timer stops after it: no endless redraw (battery).
let danceLength = 2.8
final class ScorePage: NSView {
  override var isFlipped: Bool { true }
  var emoteStart = -100.0, danceVariant = 0, usurp: Usurp?, danceTimer: Timer?
  // The podium shows off when the tab opens, and a newcomer knocks the one he replaces off the stand.
  func opened() {
    emoteStart = now
    danceVariant = Int.random(in: 0..<danceNames.count)
    dance()
  }
  func dance() {
    guard !testing, danceTimer == nil else { return }
    danceTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
      guard let self else { return timer.invalidate() }
      let end: Double = max(self.emoteStart + danceLength + 0.6, (self.usurp?.start ?? -100) + 2.8)  // + the last dancer's delay
      let over: Bool = now > end
      if over || self.isHidden || self.window?.isVisible != true {
        timer.invalidate()
        self.danceTimer = nil
        if over { self.usurp = nil }
      }
      self.needsDisplay = true
    }
  }
  func podiumCheck() {
    guard window?.isVisible == true || testing, !isHidden || testing else { return }
    let top: [String] = standing.prefix(3).map(\.pseudo)
    guard top.count == 3 else { return }
    let key = "podium.\(category).\(weekly)"
    let old: [String] = prefs.stringArray(forKey: key) ?? []
    prefs.set(top, forKey: key)
    guard old.count == 3 else { return }
    for (place, name) in top.enumerated() where !old.contains(name) {
      usurp = Usurp(place: place, newcomer: name, fallen: old.first { !top.contains($0) }, start: now)
      dance()
    }
  }
  var ranks = [Rank](), status = "", category = 0, weekly = true
  var card = perso  // whose drawing and name I take part with
  var synced = Date.distantPast, pushPending = false, ticker: Timer?
  lazy var key = Key("", 16, 522, 348, 30) { [weak self] in self?.pressed() }
  lazy var bar = categories.enumerated().map { i, item in
    Key(item.tab, 16 + i * 88, 466, 84, 30) { [weak self] in self?.pick(i) }
  }

  lazy var spans = [L("Cette semaine"), L("Depuis toujours")].enumerated().map { i, title in
    Key(title, 58 + i * 134, 88, 130, 24) { [weak self] in
      self?.weekly = i == 0
      self?.show(self?.status ?? "")
    }
  }

  // Only people with a character of their own take part.
  var drawing: Perso? {
    guard card.tete != nil || card.haut != nil || card.couleurs != nil else { return nil }
    return Perso(couleurs: card.couleurs, tete: card.tete, haut: card.haut)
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
  var mine: Rank {
    Rank(pseudo: pseudo ?? cleanPseudo(card.nom ?? card.surnom ?? L("Toi")), whips: prefs.integer(forKey: "scoreWhips"),
      whipped: prefs.integer(forKey: "scoreWhipped"), kind: prefs.integer(forKey: "scoreKind"),
      streak: prefs.integer(forKey: "best"), avatar: drawing, week: myWeek)
  }
  // My scores reach the others without my having to open this tab, at most every ten minutes.
  func syncQuietly() {
    if Date().timeIntervalSince(synced) > 600 { refresh() }
  }
  // Scores reach the others soon after they change, not only when the menu is opened.
  func pushSoon() {
    guard pseudo != nil, !testing, !pushPending else { return }
    pushPending = true
    DispatchQueue.main.asyncAfter(deadline: .now() + max(15, 60 - Date().timeIntervalSince(synced))) { [weak self] in
      self?.pushPending = false
      self?.refresh()
    }
  }
  // Best first. Before joining, only me, and only with my own character.
  var standing: [Rank] {
    var all = ranks.isEmpty ? (drawing == nil ? [] : [mine]) : ranks
    if weekly { all = all.map(\.thisWeek) }
    let score = categories[category].score
    // Ties are broken by name, so everyone sees the very same order.
    return all.sorted { $0[keyPath: score] != $1[keyPath: score] ? $0[keyPath: score] > $1[keyPath: score] : $0.pseudo < $1.pseudo }
  }

  func show(_ text: String) {
    status = text
    key.title = pseudo != nil ? L("Quitter le classement") : drawing == nil ? L("Créer mon perso") : L("Participer au classement")
    for (i, tab) in bar.enumerated() {
      tab.active = i == category
      tab.needsDisplay = true
    }
    for (i, span) in spans.enumerated() {
      span.active = (i == 0) == weekly
      span.needsDisplay = true
    }
    key.needsDisplay = true
    needsDisplay = true
    podiumCheck()
  }
  func pick(_ i: Int) {
    category = i
    show(status)
  }
  // Sends my scores and drawing if I took part, then reads everyone's: the ranking is the same
  // for all, members or not. While this tab is on screen it renews itself every 30 s.
  func refresh() {
    if key.superview == nil { ([key] + bar + spans).forEach(addSubview) }
    if ticker == nil && !testing {
      ticker = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
        guard let self, !self.isHidden, self.window?.isVisible == true else { return }
        self.refresh()
      }
    }
    guard let pseudo, let drawing else {
      return read(drawing == nil ? L("Crée ton perso pour participer.") : L("Participe pour apparaître au classement."))
    }
    synced = Date()
    show(L("Mise à jour…"))
    let me = mine
    func json(_ value: some Encodable) -> Any {
      (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(value))) ?? [String: Any]()
    }
    boardCall("push_score", ["p_owner": owner, "p_pseudo": pseudo, "p_whips": me.whips, "p_whipped": me.whipped,
      "p_kind": me.kind, "p_streak": me.streak, "p_avatar": json(drawing), "p_week": json(myWeek)]) { [weak self] code, _ in
      guard let self, self.pseudo != nil else { return }
      guard (200..<300).contains(code) else { return self.show(L("Classement injoignable, réessaie plus tard.")) }
      self.read(nil)
    }
  }
  func read(_ note: String?) {
    boardCall("leaderboard", [:]) { [weak self] code, data in
      guard let self else { return }
      guard code == 200, let found = try? JSONDecoder().decode([Rank].self, from: data) else {
        return self.show(L("Classement injoignable, réessaie plus tard."))
      }
      self.ranks = found
      self.show(note ?? (found.count > 1 ? L("{0} participants", found.count) : L("{0} participant", found.count)))
    }
  }
  func join(_ name: String) {
    let name = cleanPseudo(name)
    guard !name.isEmpty, drawing != nil else { return }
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
      self.refresh()
    }
  }
  func pressed() {
    if pseudo != nil { return leave() }
    if drawing == nil { return makeCharacter() }
    let alert = NSAlert()
    alert.messageText = L("Participer au classement ?")
    alert.informativeText = L("Ton pseudo, ton perso en pixel art et tes 4 scores et l’heure de tes claps (pour le méga clap à plusieurs) seront envoyés ; pseudo, perso et scores sont visibles par les autres. Rien d’autre n’est envoyé. Tu peux quitter quand tu veux.")
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
    field.stringValue = card.nom ?? card.surnom ?? ""
    field.placeholderString = L("Ton pseudo")
    alert.accessoryView = field
    alert.addButton(withTitle: L("Participer"))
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
    label(categories[category].title, 190, 40, 16, lime, false, true)
    label(categories[category].rule, 190, 68, 10, 0xbab6ce, false, true)
    let all = standing, score = categories[category].score
    // Second on the left, first in the middle, third on the right.
    let usurper: Usurp? = (usurp.map { now - $0.start < 2.8 } ?? false) ? usurp : nil
    let g = NSGraphicsContext.current!.cgContext
    for (place, x, height) in [(1, 20.0, 84.0), (0, 135.0, 112.0), (2, 250.0, 68.0)] {
      let top: Double = 396 - height
      glass(x, top, 110, height, 8, place == 0 ? 0.14 : 0.07)
      label("\(place + 1)", x + 55, top + 3, 24, place == 0 ? gold : paper, false, true)
      guard place < all.count else { continue }
      let rank = all[place]
      // While a newcomer is on his way, the old holder still stands here.
      let u: Double = usurper.map { now - $0.start } ?? 9
      let replaced: Bool = usurper?.place == place && u < 0.8
      let holder: Rank? = replaced ? ranks.first { $0.pseudo == usurper?.fallen } : rank
      if !replaced { label(exact(rank[keyPath: score]), x + 55, top + 29, 13, paper, true, true) }
      // Short Fortnite-style dances when the tab opens: Floss (swaying), Electro shuffle (side steps), Take the L (hops).
      let a: Double = now - emoteStart - Double(place) * 0.25
      let kind = (place * 2 + danceVariant) % danceNames.count  // a different mix each time the tab opens
      var lift = 0.0, tilt = 0.0, squash = 1.0, slide = 0.0
      if a >= 0 && a < danceLength {
        let fade = min(1, (danceLength - a) / 0.4)  // settles at the end instead of cutting
        switch kind {
        case 0: tilt = sin(a * 12) * 0.14 * fade; slide = -sin(a * 12) * 7 * fade  // Floss: hips go against the arms
        case 1: lift = -5 * max(0, sin(a * 2.4 * .pi)) * fade; tilt = -0.1 * max(0, sin(a * 2.4 * .pi) * 2.5) * fade
        case 2: slide = sin(a * 5) * 5 * fade; lift = -4 * abs(sin(a * 5)) * fade
        case 3: lift = -9 * abs(sin(a * 5.5)) * fade
        case 4: slide = 0; lift = 0
        default: lift = -20 * abs(sin(Double.pi * a / 0.55)) * fade
        }
      }
      if usurper?.place == place && u >= 0.8 && u < 1.6 { lift = -26 * abs(sin(Double.pi * (u - 0.8) / 0.4)) }  // the winner's own hop
      g.saveGState()
      g.translateBy(x: x + 55 + slide, y: top + 18 + lift)
      g.rotate(by: tilt)
      g.scaleBy(x: 1, y: squash)
      if a >= 0 && a < danceLength, let avatar = holder?.avatar {
        // Dancing: the real character is drawn live, arms included, in its own colours.
        g.translateBy(x: 0, y: -77.7)
        g.scaleBy(x: 1.327, y: 1.327)
        withAvatar(avatar) {
          sprite(1, 0, .zero, true, .ground, a, 10, 0, false, false, muted: false,
            dance: kind, danceT: a, amp: min(1, (danceLength - a) / 0.4))
        }
      } else {
        holder?.face?.draw(in: NSRect(x: -73, y: -160, width: 146, height: 160), from: .zero,
          operation: .sourceOver, fraction: 1, respectFlipped: true,
          hints: [.interpolation: NSImageInterpolation.none.rawValue])
      }
      g.restoreGState()
      // Long names would run into the neighbour.
      let shown: String = holder?.pseudo ?? rank.pseudo
      let name = shown.count > 11 ? shown.prefix(10) + "…" : shown[...]
      label(String(name), x + 55, top + 46, 12, shown == pseudo ? lime : paper, false, true)
    }
    if let up = usurper {
      let u: Double = now - up.start
      let spot: Double = [20.0, 135.0, 250.0][min(2, max(0, up.place == 0 ? 1 : up.place == 1 ? 0 : 2))] + 55
      let topY: Double = [396.0 - 112, 396.0 - 84, 396.0 - 68][min(2, up.place)]
      let winner: Rank? = ranks.first { $0.pseudo == up.newcomer }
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
      } else if u < 1.7, let fallen = ranks.first(where: { $0.pseudo == up.fallen }) {
        // The old holder is sent flying, spinning.
        let f: Double = (u - 0.8) / 0.9
        g.saveGState()
        g.translateBy(x: spot - 330 * f, y: topY + 18 - 190 * sin(Double.pi * f) + 140 * f * f)
        g.rotate(by: -9 * f)
        fallen.face?.draw(in: faceRect, from: .zero, operation: .sourceOver, fraction: 1 - f, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.none.rawValue])
        g.restoreGState()
        if u < 1.2 { label(L("BOUM !"), spot, topY - 70, 26, gold, true, true) }
      }
      let other: String = up.fallen ?? L("quelqu’un")
      var line: String = L("{0} prend la place de {1} !", up.newcomer, other)
      if up.newcomer == pseudo { line = L("Tu prends la place de {0} !", other) }
      if up.fallen == pseudo { line = L("{0} te prend ta place !", up.newcomer) }
      if u > 0.7 { label(line, 190, 121, 12, up.fallen == pseudo ? 0xff679d : lime, true, true) }
    }
    if all.isEmpty { label(L("Personne pour l’instant."), 190, 180, 13, paper, false, true) }
    // Places 4 to 6, and mine instead of the last one when I am further down.
    var places = Array(all.indices.dropFirst(3).prefix(3))
    if let me = all.firstIndex(where: { $0.pseudo == pseudo }), me > 5 { places[2] = me }
    for (i, place) in places.enumerated() {
      let rank = all[place]
      label("\(place + 1).  \(rank.pseudo)  ·  \(exact(rank[keyPath: score]))", 190, 408 + Double(i) * 17, 11,
        rank.pseudo == pseudo ? lime : 0xbab6ce, true, true)
    }
    if prefs.integer(forKey: "bossFights") > 0 {
      label(L("♥ {0}  ·  boss battus {1}/{2}", prefs.integer(forKey: "bond"), prefs.integer(forKey: "bossWins"), prefs.integer(forKey: "bossFights")), 190, 554, 10, 0xbab6ce, true, true)
    }
    label(weekly && !ranks.isEmpty ? L("{0} · remis à zéro lundi", status) : status, 190, 504, 11, 0xbab6ce, false, true)
  }
}
