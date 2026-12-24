import Cocoa

// Today's real token use, read from Claude Code's own logs (read only, nothing leaves this Mac). Only numbers, titles
// and folders are kept, never the text of a message.

// One reply of Claude: it is logged on several lines, and counts once.
struct Reponse: Codable {
  var sent, written, cached: Int
  var session: String
  var at: Date
  var model: String
}
// What a project used today, with all that its page shows.
struct ProjetJour {
  var cle = ""
  var name: String, sent: Int, written: Int, cached: Int
  var heures = Array(repeating: 0, count: 24)
  var conversations = [(name: String, used: Int)](), modeles = [(name: String, used: Int)]()
  var debut = Date(), fin = Date()
  var used: Int { sent + written }
}

// A folder names its project. Chats without one are named after their title.
func projectFolder(_ cwd: String?) -> String? {
  guard let cwd, !cwd.contains("/scratch-workspaces/"), cwd != NSHomeDirectory() else { return nil }
  return URL(fileURLWithPath: cwd.components(separatedBy: "/.claude/worktrees/")[0]).lastPathComponent
}
func projectName(_ cwd: String?, _ title: String?) -> String {
  projectFolder(cwd) ?? title ?? L("Conversation sans titre")
}
// "MED-IA" and "MED'IA · Chef de projet" are one project: same letters, before the dot.
func cleProjet(_ name: String) -> String {
  let cle = name.components(separatedBy: " · ")[0].folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    .filter { $0.isLetter || $0.isNumber }
  return cle.count < 3 ? name : cle  // too short to be sure: "C++" is not "C#"
}
// "claude-opus-5-6" → "Opus 5.6", "claude-3-5-sonnet-20241022" → "Sonnet 3.5"
func nomModele(_ id: String) -> String {
  let bouts = id.split(separator: "-").filter { $0 != "claude" && !($0.count == 8 && Int($0) != nil) }
  let mots = bouts.filter { Int($0) == nil }.map(\.localizedCapitalized), chiffres = bouts.filter { Int($0) != nil }
  return (mots + (chiffres.isEmpty ? [] : [chiffres.joined(separator: ".")])).joined(separator: " ")
}

// Each file is only read from where we stopped, even after a restart: `memoire` keeps the place and the day's replies.
final class TokenCounter {
  private struct Lu: Codable { var jusque: UInt64, inode: UInt64 }
  private struct Carnet: Codable {
    var jour = Date.distantPast
    var lus = [String: Lu]()
    var reponses = [String: Reponse]()
    var titles = [String: String](), folders = [String: String]()
  }
  private var carnet = Carnet()
  private let memoire: URL?
  private var tampon = [UInt8](repeating: 0, count: 1 << 20)
  private let stamp = ISO8601DateFormatter()

  init(memoire: URL? = testing ? nil : persoFile.deletingLastPathComponent().appendingPathComponent("tokens.json")) {
    self.memoire = memoire
    stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let memoire, let data = try? Data(contentsOf: memoire), let kept = try? JSONDecoder().decode(Carnet.self, from: data) { carnet = kept }
  }

  func total(root: URL = claudeProjects, now: Date = Date()) -> (sent: Int, written: Int, cached: Int) {
    let today = Calendar.current.startOfDay(for: now)
    var change = today != carnet.jour
    // Earlier than what we kept (another time zone, the clock set back): what was skipped may count now.
    if today < carnet.jour { carnet = Carnet() }
    if change {
      carnet.jour = today
      carnet.reponses = carnet.reponses.filter { $0.value.at >= today }
    }
    var vus = Set<String>(), files = [(url: URL, born: Date)]()
    let keys: [URLResourceKey] = [.contentModificationDateKey, .creationDateKey]
    let all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys)
    while let url = all?.nextObject() as? URL {
      guard url.pathExtension == "jsonl" else { continue }
      vus.insert(url.path)
      if let v = try? url.resourceValues(forKeys: Set(keys)), let changed = v.contentModificationDate, changed >= today {
        files.append((url, v.creationDate ?? changed))
      }
    }
    // Oldest first: a copied conversation starts with the replies of its original, which keeps them.
    for file in files.sorted(by: { $0.born < $1.born }) where lire(file.url, today) { change = true }
    if change {
      let gardees = Set(vus.map(session)).union(carnet.reponses.values.map(\.session))
      carnet.lus = carnet.lus.filter { vus.contains($0.key) }
      carnet.titles = carnet.titles.filter { gardees.contains($0.key) }
      carnet.folders = carnet.folders.filter { gardees.contains($0.key) }
      if let memoire { try? JSONEncoder().encode(carnet).write(to: memoire, options: .atomic) }
    }
    return carnet.reponses.values.reduce((0, 0, 0)) { ($0.0 + $1.sent, $0.1 + $1.written, $0.2 + $1.cached) }
  }

  // A helper agent's log (<session>/subagents/x.jsonl) counts for its conversation.
  private func session(_ path: String) -> String {
    path.components(separatedBy: "/subagents/")[0].replacingOccurrences(of: ".jsonl", with: "")
  }
  // Reads what is new, 1 MB at a time; a half-written line is kept for later. False if there was nothing.
  private func lire(_ url: URL, _ today: Date) -> Bool {
    let fd = open(url.path, O_RDONLY)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    var info = stat()
    guard fstat(fd, &info) == 0 else { return false }
    var lu = carnet.lus[url.path] ?? Lu(jusque: 0, inode: info.st_ino)
    // Replaced or cut short: read again from the start, a reply never counts twice.
    if lu.inode != info.st_ino || lu.jusque > UInt64(info.st_size) { lu = Lu(jusque: 0, inode: info.st_ino) }
    guard lu.jusque < UInt64(info.st_size) else { return false }
    let session = session(url.path), debut = lu.jusque
    var plein = 0  // bytes waiting in the buffer: the beginning of a line
    while true {
      if plein == tampon.count { tampon.append(contentsOf: [UInt8](repeating: 0, count: tampon.count)) }
      let fini: Int? = tampon.withUnsafeMutableBytes { t in
        let base = t.baseAddress!, n = pread(fd, base + plein, t.count - plein, off_t(lu.jusque) + off_t(plein))
        guard n > 0 else { return nil }
        let bout = plein + n
        var ligne = 0, cherche = plein
        while let saut = memchr(base + cherche, 10, bout - cherche) {
          let fin = UnsafeRawPointer(saut) - UnsafeRawPointer(base)
          if fin > ligne { noter(UnsafeRawBufferPointer(start: base + ligne, count: fin - ligne), session, today) }
          (ligne, cherche) = (fin + 1, fin + 1)
        }
        memmove(base, base + ligne, bout - ligne)
        plein = bout - ligne
        return ligne
      }
      guard let fini else { break }
      lu.jusque += UInt64(fini)
    }
    if tampon.count > 1 << 24 { tampon = [UInt8](repeating: 0, count: 1 << 20) }  // one huge line must not cost memory for good
    carnet.lus[url.path] = lu
    return lu.jusque > debut
  }
  // Most lines are neither a reply nor a title: they are thrown away before any decoding.
  private func noter(_ line: UnsafeRawBufferPointer, _ session: String, _ today: Date) {
    func has(_ key: StaticString) -> Bool { memmem(line.baseAddress!, line.count, key.utf8Start, key.utf8CodeUnitCount) != nil }
    func starts(_ key: StaticString) -> Bool { line.count > key.utf8CodeUnitCount && memcmp(line.baseAddress!, key.utf8Start, key.utf8CodeUnitCount) == 0 }
    let isTitle = starts("{\"type\":\"custom-title\"") || starts("{\"type\":\"ai-title\"")
    let place = carnet.folders[session] == nil && has("\"cwd\""), usage = has("\"usage\"")
    guard isTitle || place || usage else { return }
    autoreleasepool {
      let data = Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: line.baseAddress!), count: line.count, deallocator: .none)
      guard let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
      if isTitle, let title = (d["customTitle"] ?? d["aiTitle"]) as? String { carnet.titles[session] = title }
      if place { carnet.folders[session] = d["cwd"] as? String }
      guard usage, let at = (d["timestamp"] as? String).flatMap(stamp.date(from:)), at >= today,
        let m = d["message"] as? [String: Any], let u = m["usage"] as? [String: Any], let id = m["id"] as? String
      else { return }
      let n = { (key: String) in u[key] as? Int ?? 0 }
      carnet.reponses[id] = Reponse(
        sent: n("input_tokens") + n("cache_creation_input_tokens"), written: n("output_tokens"), cached: n("cache_read_input_tokens"),
        session: carnet.reponses[id]?.session ?? session, at: at, model: m["model"] as? String ?? "")
    }
  }

  // The same figures as total(), split by project, biggest first. Call total() before.
  func byProject() -> [ProjetJour] {
    var groupes = [String: [Reponse]]()
    for r in carnet.reponses.values {
      groupes[cleProjet(projectName(carnet.folders[r.session], carnet.titles[r.session])), default: []].append(r)
    }
    func parts(_ replies: [Reponse], _ key: (Reponse) -> String) -> [(name: String, used: Int)] {
      Dictionary(grouping: replies, by: key).map { ($0.key, $0.value.reduce(0) { $0 + $1.sent + $1.written }) }
        .filter { $0.1 > 0 }.sorted { ($1.1, $0.0) < ($0.1, $1.0) }
    }
    return groupes.map { cle, replies in
      let chats = parts(replies) { $0.session }
      // The folder is the project's real name; without one, what its chats have in common.
      let dossier = parts(replies.filter { projectFolder(carnet.folders[$0.session]) != nil }) { projectFolder(carnet.folders[$0.session])! }.first?.name
      let titre = projectName(nil, chats.first.flatMap { carnet.titles[$0.name] })
      var p = ProjetJour(
        cle: cle, name: dossier ?? (chats.count > 1 ? titre.components(separatedBy: " · ")[0] : titre),
        sent: replies.reduce(0) { $0 + $1.sent }, written: replies.reduce(0) { $0 + $1.written }, cached: replies.reduce(0) { $0 + $1.cached })
      for r in replies { p.heures[Calendar.current.component(.hour, from: r.at)] += r.sent + r.written }
      let dates = replies.map(\.at)
      (p.debut, p.fin) = (dates.min()!, dates.max()!)
      p.conversations = chats.map { chat in
        (carnet.titles[chat.name] ?? L("Conversation de {0}", heure(replies.filter { $0.session == chat.name }.map(\.at).min()!)), chat.used)
      }
      p.modeles = parts(replies) { nomModele($0.model) }
      return p
    }.filter { $0.used > 0 }.sorted { ($1.used, $0.name) < ($0.used, $1.name) }
  }
}

func short(_ n: Int) -> String {
  n < 1000 ? "\(n)"
    : n < 1_000_000 ? "\(n / 1000) k" : String(format: "%.1f M", Double(n) / 1_000_000)
}
// Every digit, so nobody has to wonder whether it is millions or billions.
func exact(_ n: Int) -> String {
  let f = NumberFormatter()
  f.numberStyle = .decimal
  f.locale = Locale(identifier: langue)
  return f.string(from: n as NSNumber) ?? "\(n)"
}
let tokenQueue = DispatchQueue(label: "tokens", qos: .utility)

extension Boss {
  // Counted when the menu opens, never in the background.
  func refreshTokens() {
    guard !testing else { return }
    tokenQueue.async { [weak self] in
      guard let self else { return }
      let t = self.counter.total()
      let projects = self.counter.byProject()
      DispatchQueue.main.async {
        // Without Claude Code there is nothing to count: show their plan instead.
        self.tokenText =
          t.sent + t.written > 0 ? exact(t.sent + t.written) : perso.gratuit == true ? L("GRATUIT") : perso.fill(L("{prix} / MOIS"))
        self.tokenNote = t.sent + t.written > 0 ? L("TOKENS AUJOURD’HUI ›") : ""
        self.details.rows = projects
        self.ui.toolTip = L("Depuis minuit, avec Claude Code sur ce Mac : {0} tokens écrits + {1} envoyés. Non comptés : {2} relus en cache.", exact(t.written), exact(t.sent), exact(t.cached))
        self.ui.needsDisplay = true
      }
    }
  }
}
