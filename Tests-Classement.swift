import Cocoa

// classement et pays : `--test classement` ne lance que cette partie.
func testClassement() {
  assert(drapeau("FR") == "🇫🇷" && drapeau("jp") == "🇯🇵" && drapeau(nil) == "" && drapeau("F1") == "" && drapeau("FRA") == "")
  assert(nomPays("FR") == "France" && nomPays("DE") == "Allemagne")
  // What friends receive: the drawing, plus country, object and AI, well under the server's 4,000 bytes.
  b.scorePage.card = Perso(nom: "Secret", ia: "Claude", couleurs: ["tenue": "#1f7a5c"], tete: defaultHead, haut: defaultJacket)
  (monPays, monLancer) = ("FR", lancer("neige"))
  let sent = try! JSONEncoder().encode(b.scorePage.drawing!), got = try! JSONDecoder().decode(Perso.self, from: sent)
  assert(got.pays == "FR" && got.lancer == "neige" && got.ia == "claude" && got.nom == nil && got.tete == defaultHead)
  assert(sent.count < 2000)
  assert(Perso(ia: "Inconnue").iaID == nil && Perso(ia: "chatgpt").iaID == "chatgpt" && Perso().iaID == nil)
  (monPays, monLancer) = (nil, lancer("fouet"))
  assert(monPays == nil && knownCountries.contains("FR") && !knownCountries.contains("EU"))
  let page = b.scorePage, realCall = boardCall
  // What each page asks for, and what goes out before and after joining.
  var calls = [(name: String, body: [String: Any])](), reply: [String: String] = [:]
  boardCall = { name, body, done in
    calls.append((name, body))
    done(reply[name] == nil ? 0 : 200, Data((reply[name] ?? "").utf8))
  }
  func row(_ id: String, _ name: String, _ score: Int, _ place: Int, _ pays: String?, _ mine: Bool = false) -> String {
    let look = place > 4 ? "" : ",\"avatar\":{\"couleurs\":{\"tenue\":\"\(["#1f7a5c", "#3366ff", "#ff8800", "#cc3355"][place - 1])\"}}"
    return "{\"id\":\"\(id)\",\"pseudo\":\"\(name)\",\"score\":\(score),\"place\":\(place),\"mine\":\(mine)" + (pays.map { ",\"country\":\"\($0)\"" } ?? "") + look + "}"
  }
  func answer(_ rows: [String], _ total: Int, _ name: String = "Alex") -> String {
    "{\"total\":\(total),\"name\":\"\(name)\",\"rows\":[\(rows.joined(separator: ","))],\"countries\":[{\"code\":\"US\",\"players\":2100,\"whips\":9120344},{\"code\":\"FR\",\"players\":812,\"whips\":3480112},{\"code\":\"ZZ\",\"players\":1,\"whips\":2}]}"
  }
  func shot(_ name: String, _ other: ScorePage? = nil) {
    let page = other ?? page
    let away = page.isHidden
    page.isHidden = false
    defer { page.isHidden = away }
    let rep = page.bitmapImageRepForCachingDisplay(in: page.bounds)!
    page.cacheDisplay(in: page.bounds, to: rep)
    save(name, 380, 566) {
      box(0, 0, 380, 566, 0x23152f)
      NSImage(cgImage: rep.cgImage!, size: page.bounds.size).draw(in: page.bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
  }
  for key in ["boardName", "megaPortee", "megaCode", "masques"] { prefs.removeObject(forKey: key) }
  (page.category, page.weekly, page.land, page.boards) = (0, true, nil, [:])
  let top = [row("u1", "Alex", 1_204_300, 1, "US"), row("u2", "Alex", 1_100_000, 2, "FR", false), row("u3", "Sakura さくら", 998_000, 3, "JP"),
    row("u4", "Sans pays", 5000, 4, nil), row("u5", "João", 4999, 5, "BR"), row("u6", "Jürgen", 4998, 6, "DE")]
  reply["board"] = answer(top, 9_812)
  page.refresh()
  assert(calls.map(\.name) == ["board"] && calls[0].body["p_owner"] is NSNull && calls[0].body["p_country"] is NSNull)  // reading gives nothing away
  assert(page.ranks.count == 6 && page.lands.map(\.code) == ["US", "FR"] && page.lower.map(\.place) == [4, 5, 6])
  assert(clapScope == "monde")
  reply["push_score"] = "null"
  reply["board"] = answer(top + [row("me", "Alex", 12, 4812, "FR", true)], 9_812)
  page.join("Alex")
  assert(calls.suffix(2).map(\.name) == ["push_score", "board"] && calls.last?.body["p_owner"] as? String == page.owner)
  assert(page.standing.filter(\.mine).map(\.place) == [4812] && page.lower.map(\.place) == [4, 5, 4812])  // three Alex, one me
  assert(page.spots.count == 5 && page.spots.allSatisfy { !$0.rank.mine })
  // Hide and report: only through the « ⋯ » buttons, big enough, named, never one over another.
  let dots = page.more.filter { !$0.isHidden }
  assert(page.subviews.allSatisfy { $0.frame.height >= 28 })
  assert(dots.count == 5 && dots.allSatisfy { $0.frame.height >= 28 && $0.frame.width >= 28 && $0.accessibilityLabel()?.hasPrefix("Masquer ou signaler ") == true })
  let controls = page.subviews.filter { !$0.isHidden }
  for (i, one) in controls.enumerated() { assert(!controls[(i + 1)...].contains { $0.frame.insetBy(dx: 0.5, dy: 0.5).intersects(one.frame) }, "\(one)") }
  let away = page.isHidden
  page.isHidden = false
  for point in [NSPoint(x: 190, y: 250), NSPoint(x: 75, y: 240), NSPoint(x: 190, y: 400)] {  // a character, a name, a row
    assert(page.hitTest(page.convert(point, to: page.superview)) === page)
  }
  page.isHidden = away
  // Out of sight: no dance, no request, and the clock that renews the page stops.
  (watchInTests, renewEvery) = (true, 0.1)
  page.isHidden = true
  let asked = calls.count
  page.dance()
  page.ticker?.invalidate()
  page.ticker = nil
  page.refresh(look: false)  // a new score still reaches the others, once
  assert(page.danceTimer == nil && page.ticker == nil && calls.count == asked + 1)
  page.refresh()
  let after = calls.count
  spin(0.5)
  assert(page.ticker == nil && calls.count == after, "\(calls.count - after)")
  page.isHidden = away
  (watchInTests, renewEvery) = (false, 30)
  frozen = 1e7
  page.emoteStart = -100
  shot("Classement-Monde")
  // One click: my country, first in the list. Nothing is sent again.
  calls = []
  monPays = "FR"
  assert(page.landChoices.count == 3 && page.landChoices[1].0.hasPrefix("🇫🇷 France"))
  reply["board"] = answer([row("u2", "Alex", 1_100_000, 1, "FR"), row("u7", "WWWWWWWWWWWWWWWWWWWW", 9_999_999, 2, "FR"), row("u8", "Léa du Finistère Sud", 1_000_000, 3, "FR"),
    row("u9", "Nom de vingt lettres", 9_999_999, 4, "FR"), row("me", "Alex", 12, 398, "FR", true)], 812)
  page.landChoices[1].1()
  assert(calls.map(\.name) == ["board"] && calls[0].body["p_country"] as? String == "FR" && page.lower.map(\.place) == [4, 398])
  shot("Classement-Pays")
  // Mirrored in Arabic: the buttons stay beside their player, clear of the text.
  langue = "ar"
  let arab = ScorePage(frame: page.frame)
  (arab.card, arab.land) = (page.card, "FR")
  arab.refresh()
  assert(arab.more.last { !$0.isHidden }!.frame.minX == 16 && arab.more[0].frame == page.more[0].frame)
  shot("Classement-Arabe", arab)
  langue = "fr"
  // An answer for a page already left does not land on the one being looked at.
  var late: ((Int, Data) -> Void)?
  boardCall = { _, _, done in late = done }
  page.pick(1)
  let old = late
  page.pick(2)
  old?(200, Data(answer([row("x", "X", 1, 1, nil)], 1).utf8))
  assert(page.ranks.isEmpty)
  boardCall = { name, body, done in calls.append((name, body)); done(reply[name] == nil ? 0 : 200, Data((reply[name] ?? "").utf8)) }
  page.pick(0)
  // Hide and report.
  let foe = page.ranks[1]
  page.playerChoices(foe)[0].1()
  assert(page.ranks[1].pseudo == "Joueur masqué" && page.ranks[1].avatar?.couleurs == nil && page.playerChoices(page.ranks[1])[0].0 == "Ne plus masquer ce joueur")
  shot("Classement-Masque")
  hiddenPlayers = []
  calls = []
  reply["report"] = "null"
  page.playerChoices(foe)[2].1()
  assert(calls[0].name == "report" && calls[0].body["p_id"] as? String == "u7" && calls[0].body["p_why"] as? String == "dessin" && page.status == "Merci, c’est signalé.")
  // A refused name: said clearly, and the button offers another one.
  reply["board"] = answer([], 0, "Player 3fa2")
  page.turn()
  assert(page.refused && page.key.title == "Changer de pseudo")
  shot("Classement-Pseudo")
  reply["board"] = nil
  page.turn()
  assert(page.status.hasPrefix("Classement injoignable"))
  assert(fit("Alex", 12, 104, false).size == 12 && fit(String(repeating: "W", count: 20), 12, 104, false).text.hasSuffix("…"))
  // Who a clap goes to. Someone from before the teams stays with the older versions.
  assert(clapRoom == "monde")
  prefs.removeObject(forKey: "megaPortee")
  assert(clapScope == "avant" && clapRoom == "")
  clapScope = "equipe"
  teamCode = newCode()
  assert(cleanCode(teamCode!) == teamCode && clapRoom == teamCode && cleanCode(" abc 234 ") == "ABC234" && cleanCode("ABC10X") == nil)
  func clapped() -> String? {
    (calls, megaSent, activeFight) = ([], -10, nil)
    megaClap(page)
    return calls.first?.body["p_room"] as? String
  }
  assert(clapped() == teamCode)
  clapScope = "coupe"
  assert(clapped() == nil && calls.isEmpty)
  b.settings.rebuild()
  assert(reglagesClassement[0].choix().count > 200)
  clapScope = "equipe"
  let lines = reglagesClassement.map { "\($0.titre) = \($0.valeur())" }
  assert(lines[0] == "Mon pays = 🇫🇷 France" && lines[1] == "Méga clap avec = Mon équipe" && lines[2].hasSuffix(teamCode!))
  frozen = nil

  // Monday: the finished week is kept, then told with its places; no answer, no letter.
  let before = (0...2).map { currentWeek(Date(timeIntervalSinceNow: Double($0) * -7 * 86400)) }
  prefs.removeObject(forKey: "semaines")
  var letter: Lettre?
  derniereLettre { letter = $0 }
  assert(letter == nil)
  prefs.set([before[2]: [300, 1, 1, 4]], forKey: "semaines")
  prefs.set(before[1], forKey: "week")
  for (key, n) in [("w.scoreWhips", 412), ("w.scoreWhipped", 30), ("w.scoreKind", 0), ("w.best", 17)] { prefs.set(n, forKey: key) }
  reply["week_ranks"] = "[{\"cat\":0,\"country\":null,\"place\":12},{\"cat\":0,\"country\":\"FR\",\"place\":1}]"
  derniereLettre { letter = $0 }
  assert(letter?.semaine == before[1] && letter?.coups == 412 && letter?.serie == 17 && letter?.coupsAvant == 300 && prefs.integer(forKey: "w.scoreWhips") == 0)
  assert(letter?.rangs.count == 2 && letter?.rangs[1].pays == "FR" && letter?.rangs[1].rang == 1)
  reply["week_ranks"] = nil
  derniereLettre { letter = $0 }
  assert(letter == nil)
  prefs.removeObject(forKey: "boardName")
  derniereLettre { letter = $0 }
  assert(letter?.coups == 412 && letter?.rangs.isEmpty == true)

  // The app against the real SQL, on a local database (V7/sql/serveur.mjs): only when its address is given.
  if let local = ProcessInfo.processInfo.environment["TB_SERVEUR"] {
    boardCall = { name, body, done in
      var request = URLRequest(url: URL(string: local + name)!)
      request.httpMethod = "POST"
      request.httpBody = try! JSONSerialization.data(withJSONObject: body)
      var out = (0, Data())
      let ready = DispatchSemaphore(value: 0)
      URLSession.shared.dataTask(with: request) { data, response, _ in
        out = ((response as? HTTPURLResponse)?.statusCode ?? 0, data ?? Data())
        ready.signal()
      }.resume()
      ready.wait()
      done(out.0, out.1)
    }
    (page.boards, page.land, monPays) = ([:], nil, "JP")
    ["scoreWhips", "w.scoreWhips"].forEach { prefs.set(50, forKey: $0) }  // at zero, nobody is ranked
    page.join("Testeur local")
    assert(page.ranks.contains { $0.mine && $0.pays == "JP" && $0.pseudo == "Testeur local" }, page.status)
    page.land = "JP"
    page.turn()
    assert(page.lands.contains { $0.code == "JP" } && page.ranks.allSatisfy { $0.pays == "JP" || $0.mine })
    var said = 0
    boardCall("clap", ["p_owner": page.owner, "p_room": "monde"]) { code, _ in said = code }
    assert(said == 200)
    boardCall("week_ranks", ["p_owner": page.owner, "p_week": currentWeek()]) { code, data in
      said = code
      assert(String(decoding: data, as: UTF8.self).contains("place"))
    }
    page.leave()
    assert(said == 200 && page.pseudo == nil)
    print("Serveur local OK")
  }
  boardCall = realCall
  print("Classement OK")
}
