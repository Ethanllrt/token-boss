import Cocoa

// The count as it was up to 7.0, kept as the reference: the new one must give the same figures.
private final class AncienCompteur {
  private var day = Date.distantPast
  private var offsets = [String: UInt64]()
  private var messages = [String: (sent: Int, written: Int, cached: Int, session: String)]()
  private var titles = [String: String](), folders = [String: String]()

  func total(root: URL = claudeProjects, now: Date = Date()) -> (sent: Int, written: Int, cached: Int) {
    let today = Calendar.current.startOfDay(for: now)
    if today != day { (day, offsets, messages, titles, folders) = (today, [:], [:], [:], [:]) }
    let stamp = ISO8601DateFormatter()
    stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey])
    while let url = files?.nextObject() as? URL {
      guard url.pathExtension == "jsonl",
        let changed = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
        changed >= today, let handle = try? FileHandle(forReadingFrom: url)
      else { continue }
      defer { try? handle.close() }
      try? handle.seek(toOffset: offsets[url.path] ?? 0)
      let data = handle.readDataToEndOfFile()
      guard let end = data.lastIndex(of: 10) else { continue }  // keep a half-written line for later
      offsets[url.path, default: 0] += UInt64(end - data.startIndex + 1)
      // A helper agent's log (<session>/subagents/x.jsonl) counts for its conversation.
      let session = url.path.components(separatedBy: "/subagents/")[0].replacingOccurrences(of: ".jsonl", with: "")
      for line in data[...end].split(separator: 10) {
        let isTitle = line.starts(with: Data("{\"type\":\"custom-title\"".utf8)) || line.starts(with: Data("{\"type\":\"ai-title\"".utf8))
        if isTitle || (folders[session] == nil && line.range(of: Data("\"cwd\"".utf8)) != nil) {
          let d = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
          if let title = (d?["customTitle"] ?? d?["aiTitle"]) as? String { titles[session] = title }
          if folders[session] == nil { folders[session] = d?["cwd"] as? String }
        }
        guard line.range(of: Data("\"usage\"".utf8)) != nil,
          let d = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
          let at = (d["timestamp"] as? String).flatMap(stamp.date(from:)), at >= today,
          let m = d["message"] as? [String: Any], let u = m["usage"] as? [String: Any],
          let id = m["id"] as? String
        else { continue }
        let n = { (key: String) in u[key] as? Int ?? 0 }
        // One reply is logged on several lines: keyed by its id, it counts once.
        messages[id] = (
          n("input_tokens") + n("cache_creation_input_tokens"), n("output_tokens"),
          n("cache_read_input_tokens"), session)
      }
    }
    return messages.values.reduce((0, 0, 0)) { ($0.0 + $1.sent, $0.1 + $1.written, $0.2 + $1.cached) }
  }
}

// `TB_JOURNAUX=folder … --test tokens` compares both counts on a real folder of logs.
func testTokens() {
  let fm = FileManager.default, dir = fm.temporaryDirectory.appendingPathComponent("tb-tokens-\(UUID().uuidString)")
  let root = dir.appendingPathComponent("projects"), memoire = dir.appendingPathComponent("tokens.json")
  try! fm.createDirectory(at: root.appendingPathComponent("p/s1/subagents"), withIntermediateDirectories: true)
  defer { try? fm.removeItem(at: dir) }
  let midi = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
  let stamp = ISO8601DateFormatter()
  stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  func reply(_ id: String, _ n: Int, _ at: Date, cwd: String = "/Users/a/MED-IA", model: String = "claude-opus-5-6") -> String {
    "{\"type\":\"assistant\",\"cwd\":\"\(cwd)\",\"timestamp\":\"\(stamp.string(from: at))\",\"message\":{\"id\":\"\(id)\",\"model\":\"\(model)\",\"usage\":{\"input_tokens\":\(n),\"output_tokens\":\(n * 2),\"cache_creation_input_tokens\":\(n * 3),\"cache_read_input_tokens\":\(n * 9)}}}\n"
  }
  func add(_ path: String, _ text: String) {
    let url = root.appendingPathComponent(path)
    if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
    let h = try! FileHandle(forWritingTo: url)
    h.seekToEndOfFile()
    h.write(Data(text.utf8))
    try! h.close()
  }
  func same(_ counter: TokenCounter, _ step: String, at: Date = midi) {
    let new = counter.total(root: root, now: at), old = AncienCompteur().total(root: root, now: at)
    assert(new == old, "\(step) : \(new) au lieu de \(old)")
    assert(counter.byProject().reduce(0) { $0 + $1.used } == new.sent + new.written, step)
  }
  let scratch = "/x/scratch-workspaces/y", photo = String(repeating: "A", count: 3_000_000)
  add("p/s1.jsonl", "{\"type\":\"ai-title\",\"aiTitle\":\"Écrire le script\"}\n" + reply("hier", 7, midi - 86400) + reply("a", 10, midi - 7200) + reply("a", 10, midi - 7200))
  add("p/s1.jsonl", "\n{\"type\":\"user\",\"message\":{\"content\":\"\(photo)\"}}\npas du json \"usage\"\n" + reply("b", 100, midi - 3600))
  add("p/s1/subagents/x.jsonl", reply("c", 1000, midi - 60, model: "claude-3-5-sonnet-20241022"))
  add("p/s2.jsonl", "{\"type\":\"custom-title\",\"customTitle\":\"MED'IA · Chef de projet\"}\n" + reply("d", 50, midi, cwd: scratch))
  add("p/s3.jsonl", "{\"type\":\"custom-title\",\"customTitle\":\"Recette\"}\n" + reply("e", 5, midi, cwd: scratch))
  let counter = TokenCounter(memoire: memoire)
  same(counter, "première lecture")
  // One project from its folder and from a chat's title, with all its page shows.
  let p = counter.byProject()
  assert(p.map(\.name) == ["MED-IA", "Recette"], "\(p.map(\.name))")
  assert(p[0].conversations.map(\.name) == ["Écrire le script", "MED'IA · Chef de projet"] && p[0].conversations[0].used == 1110 * 6)
  assert(p[0].modeles.map(\.name) == ["Sonnet 3.5", "Opus 5.6"] && p[0].debut == midi - 7200 && p[0].fin == midi)
  assert(p[0].heures[10] == 60 && p[0].heures[11] == 6600 && p[0].heures[12] == 300 && p[0].cached == 1160 * 9)
  // A line still being written is counted once it is whole.
  let half = reply("f", 3, midi)
  add("p/s3.jsonl", String(half.prefix(80)))
  same(counter, "ligne à moitié écrite")
  add("p/s3.jsonl", String(half.dropFirst(80)))
  same(counter, "ligne finie")
  // Restarted: what was read is not read again, what is new counts.
  let kept = try! Data(contentsOf: memoire)
  assert(!String(decoding: kept, as: UTF8.self).contains("AAAA"))
  add("p/s2.jsonl", reply("g", 8, midi, cwd: scratch))
  same(TokenCounter(memoire: memoire), "après un redémarrage")
  // A log replaced by another, a shorter one, a damaged memory, the next day, a clock set back.
  try! reply("h", 4, midi).write(to: root.appendingPathComponent("p/s3.jsonl"), atomically: true, encoding: .utf8)
  let again = TokenCounter(memoire: memoire)
  let sum = again.total(root: root, now: midi).sent
  assert(sum == (10 + 100 + 1000 + 50 + 5 + 3 + 8 + 4) * 4, "\(sum)")  // what was used today stays used
  try! Data("cassé".utf8).write(to: memoire)
  same(TokenCounter(memoire: memoire), "mémoire abîmée")
  let demain = TokenCounter(memoire: memoire)
  assert(demain.total(root: root, now: midi + 86400) == (0, 0, 0) && demain.byProject().isEmpty)
  same(demain, "horloge reculée")
  // Sure to be the same, or left apart.
  assert(cleProjet("TokenBoss") == cleProjet("TOKEN BOSS") && cleProjet("MED-IA") == cleProjet("MED'IA · Chef de projet"))
  assert(cleProjet("Token Boss : ouvrir l'app") != cleProjet("TokenBoss") && cleProjet("C++") != cleProjet("C#"))
  assert(nomModele("claude-opus-5-6") == "Opus 5.6" && nomModele("claude-sonnet-4-20250514") == "Sonnet 4")

  // The page: a click opens a project, back returns to the list where it was, then to the menu.
  let page = b.details
  func exemple(_ i: Int) -> ProjetJour { ProjetJour(cle: "p\(i)", name: "Projet \(i)", sent: 1000 - i, written: 10, cached: 0) }
  page.isHidden = false
  page.rows = (0..<12).map(exemple)
  page.liste.documentView!.scroll(NSPoint(x: 0, y: 200))
  let lignes = page.liste.documentView!.subviews.map { $0 as! NSButton }
  assert(lignes.count == 12 && lignes.allSatisfy { $0.frame.height >= 28 && $0.accessibilityLabel()!.contains("tokens") })
  lignes[5].performClick(nil)
  assert(page.ouvert == "p5" && !page.detail.isHidden && page.liste.isHidden)
  page.rows = (0..<12).map(exemple)  // counted again meanwhile: the page stays
  assert(page.ouvert == "p5")
  func key(_ code: UInt16) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
  }
  page.keyDown(with: key(53))
  assert(page.ouvert == nil && !page.liste.isHidden && page.liste.contentView.bounds.minY == 200 && !page.isHidden)
  lignes[2].keyDown(with: key(36))
  assert(page.ouvert == "p2")
  page.rows = [exemple(0)]
  assert(page.ouvert == nil && !page.liste.isHidden)  // that project is gone
  page.keyDown(with: key(53))
  assert(page.isHidden)
  for rows in [[], [exemple(0)], [exemple(0), exemple(1)]] { assert(!phraseTokens(rows).contains("{")) }

  if let folder = ProcessInfo.processInfo.environment["TB_JOURNAUX"] {
    let logs = URL(fileURLWithPath: folder), memoire = dir.appendingPathComponent("reel.json"), t = Date()
    func cpu(_ run: () -> (sent: Int, written: Int, cached: Int)) -> (sent: Int, written: Int, cached: Int) {
      let start = clock(), wall = Date(), r = run()
      print(String(format: "  %.3f s de calcul, %.3f s d’attente", Double(clock() - start) / Double(CLOCKS_PER_SEC), -wall.timeIntervalSinceNow), r)
      return r
    }
    print("Ancien, tout lire :"); let old = cpu { AncienCompteur().total(root: logs, now: t) }
    let first = TokenCounter(memoire: memoire)
    print("Nouveau, tout lire :"); let new = cpu { first.total(root: logs, now: t) }
    print("Nouveau, menu rouvert :"); _ = cpu { first.total(root: logs, now: t) }
    print("Nouveau, app relancée :"); let back = cpu { TokenCounter(memoire: memoire).total(root: logs, now: t) }
    assert(old == new && new == back)
    print("Mémoire : \(try! Data(contentsOf: memoire).count / 1000) Ko")
  }
  print("Tokens OK")
}
