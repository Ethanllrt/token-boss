import Cocoa
import IOKit.pwr_mgt
import UserNotifications

// Live state of Claude Code, for the menu bar and the "Claude a fini" alert. macOS tells us when
// a session log changes (FSEvents), so this costs nothing while Claude does nothing.
var settleDelay = 10.0  // a queued prompt restarts within seconds: not an end
var announceEnd: (String) -> Void = { text in
  NSSound(named: "Glass")?.play()
  let content = UNMutableNotificationContent()
  content.title = L("Claude a fini")
  content.body = text
  UNUserNotificationCenter.current().add(
    UNNotificationRequest(identifier: "fini", content: content, trigger: nil))
}

// Bytes, with the C library: cutting and searching Strings took seconds on a long session.
func textLines(_ text: String) -> [Data] {
  let all = Data(text.utf8)
  return all.withUnsafeBytes { raw in
    var found = [Data](), at = 0
    while at < raw.count {
      let start = raw.baseAddress! + at
      let end = memchr(start, 10, raw.count - at).map { UnsafeRawPointer($0) - raw.baseAddress! } ?? raw.count
      if end > at { found.append(all[at..<end]) }
      at = end + 1
    }
    return found
  }
}
extension Data {
  func has(_ word: String) -> Bool {
    withUnsafeBytes { raw in raw.count > 0 && memmem(raw.baseAddress!, raw.count, word, word.utf8.count) != nil }
  }
}

// A question or a plan to approve: Claude is stopped until you answer.
func asksUser(_ tail: String) -> Bool {
  guard let last = textLines(tail).reversed().first(where: {
    $0.has("\"type\":\"assistant\"") || $0.has("\"type\":\"user\"")
  }) else { return false }
  return last.has("\"type\":\"assistant\"")
    && ["AskUserQuestion", "ExitPlanMode"].contains { last.has("\"name\":\"\($0)\"") }
}

func tail(_ url: URL, _ bytes: UInt64) -> String {
  guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
  defer { try? handle.close() }
  let size = (try? handle.seekToEnd()) ?? 0
  try? handle.seek(toOffset: size > bytes ? size - bytes : 0)
  return String(decoding: handle.readDataToEndOfFile(), as: UTF8.self)
}

// When the person last asked for something: tool results and background notices are not them.
func promptTime(_ text: String) -> Date? {
  for line in textLines(text).reversed() where line.has("\"type\":\"user\"") {
    if let at = humanPrompt(line) { return at }
  }
  return nil
}
let logStamp: ISO8601DateFormatter = {
  let f = ISO8601DateFormatter()
  f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  return f
}()
private func humanPrompt(_ line: Data) -> Date? {
  guard let d = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
    d["type"] as? String == "user", d["isMeta"] as? Bool != true,
    let message = d["message"] as? [String: Any]
  else { return nil }
  let first = (message["content"] as? [[String: Any]])?.first
  guard let said = message["content"] as? String ?? (first?["type"] as? String == "tool_result" ? nil : first?["text"] as? String ?? (first == nil ? nil : "image")),
    !said.hasPrefix("<task-notification"), !localLine(said)
  else { return nil }
  return (d["timestamp"] as? String).flatMap(logStamp.date(from:))
}

// How long past requests took, from the person's message to the final answer.
func taskDurations(_ text: String) -> [Double] {
  var start: Date?, end: Date?, found = [Double]()
  func close() {
    if let start, let end, end.timeIntervalSince(start) >= 60, end.timeIntervalSince(start) < 4 * 3600 {
      found.append(end.timeIntervalSince(start))
    }
  }
  for line in textLines(text) {
    if line.has("\"type\":\"user\""), let at = humanPrompt(line) {
      close()
      (start, end) = (at, nil)
    } else if line.has("\"stop_reason\":\"end_turn\""),
      let d = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
      let at = (d["timestamp"] as? String).flatMap(logStamp.date(from:)) {
      end = at
    }
  }
  close()
  return found
}
// Read once, the first time the app runs: afterwards only the durations are kept, in its settings.
// shortcut: the last 4 MB of each log of the week; enough for an estimate.
func pastDurations(_ root: URL) -> [Double] {
  recentLogs(root, since: Date() - 7 * 86400).filter { !$0.path.contains("/subagents/") }
    .flatMap { url in autoreleasepool { taskDurations(tail(url, 4 << 20)) } }
}
// Latest first.
func recentLogs(_ root: URL, since: Date) -> [URL] {
  let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey])
  var found = [(url: URL, at: Date)]()
  while let url = files?.nextObject() as? URL {
    guard url.pathExtension == "jsonl",
      let at = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, at > since
    else { continue }
    found.append((url, at))
  }
  return found.sorted { $0.at > $1.at }.map(\.url)
}
// Of the past tasks that lasted longer than this one has, how much longer did the middle one go?
// A guess from habit, not from the task itself; nothing is shown without three to compare with.
func timeLeft(_ elapsed: Double, _ past: [Double]) -> Double? {
  let longer = past.filter { $0 > elapsed }.sorted()
  return longer.count < 3 ? nil : longer[longer.count / 2] - elapsed
}

// Claude Code also keeps one small file per open session: its process, and whether it is busy. It settles what a
// log cannot say: a window closed in the middle of a task, a turn stopped without a word.
var openSessions = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/sessions")
func sessionStates() -> [String: (alive: Bool, idleSince: Date?)] {
  var found = [String: (alive: Bool, idleSince: Date?)]()
  for url in (try? FileManager.default.contentsOfDirectory(at: openSessions, includingPropertiesForKeys: nil)) ?? []
  where url.pathExtension == "json" {
    guard let d = (try? JSONSerialization.jsonObject(with: Data(contentsOf: url))) as? [String: Any],
      let id = d["sessionId"] as? String, let pid = d["pid"] as? Int32 else { continue }
    let alive = kill(pid, 0) == 0 || errno == EPERM
    if found[id]?.alive == true && !alive { continue }
    let at = (d["statusUpdatedAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
    found[id] = (alive, d["status"] as? String == "idle" ? at : nil)
  }
  return found
}

var logLatency = 5.0
final class ClaudeMonitor {
  enum State { case idle, working, waiting, done }
  // What the logs say at one moment. `command`: something Claude started still runs after its answer.
  struct Look { var turns = [Turn](), asks = false, command = false, prompt: Date? }
  private struct Session { var turn: Turn, asks: Bool, prompt: Date?, offset: UInt64 }
  private(set) var state = State.idle
  private(set) var since = Date()
  private(set) var quietSince: Date?  // when Claude was first seen with nothing left to do
  var changed: () -> Void = {}
  var finished: () -> Void = {}
  var history = [Double]()
  // Logs are read on this queue, never on the main thread; `sessions` belongs to it.
  private let queue = DispatchQueue(label: "claude.logs", qos: .utility)
  private var sessions = [String: Session]()
  private var stream: FSEventStreamRef?
  private var timer: Timer?
  private var settle: DispatchWorkItem?

  func start(_ root: URL = claudeProjects) {
    stop()
    var context = FSEventStreamContext()
    context.info = Unmanaged.passUnretained(self).toOpaque()
    let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
      let monitor = Unmanaged<ClaudeMonitor>.fromOpaque(info!).takeUnretainedValue()
      let list = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as! [String]
      var news = false
      for path in Set(list) where monitor.read(URL(fileURLWithPath: path)) { news = true }
      // macOS dropped some events: look at the folder again.
      for i in 0..<count where flags[i] & UInt32(kFSEventStreamEventFlagMustScanSubDirs) != 0 {
        recentLogs(URL(fileURLWithPath: list[i]), since: Date() - abandonedAfter).forEach { if monitor.read($0) { news = true } }
      }
      if news { DispatchQueue.main.async { monitor.evaluate() } }
    }
    stream = FSEventStreamCreate(
      nil, callback, &context, [root.path] as CFArray,
      FSEventStreamEventId(kFSEventStreamEventIdSinceNow), logLatency,
      FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes))
    if let stream {
      FSEventStreamSetDispatchQueue(stream, queue)
      FSEventStreamStart(stream)
    }
    queue.async { [weak self] in
      recentLogs(root, since: Date() - abandonedAfter).forEach { _ = self?.read($0) }
      DispatchQueue.main.async { self?.evaluate() }
    }
  }
  func stop() {
    if let stream {
      FSEventStreamStop(stream)
      FSEventStreamInvalidate(stream)
      FSEventStreamRelease(stream)
    }
    stream = nil
    timer?.invalidate()
    timer = nil
    settle?.cancel()
    queue.sync { sessions = [:] }
    state = .idle
    quietSince = nil
  }

  // On `queue`. Only what was added since the last time is read. True if there was something to learn.
  private func read(_ url: URL) -> Bool {
    guard url.pathExtension == "jsonl", let handle = try? FileHandle(forReadingFrom: url) else { return false }
    defer { try? handle.close() }
    let size = (try? handle.seekToEnd()) ?? 0
    var old = sessions[url.path]
    if let known = old, known.offset > 0 {  // rewritten rather than added to: start again
      try? handle.seek(toOffset: known.offset - 1)
      if size < known.offset || (try? handle.read(upToCount: 1))?.first != 10 { old = nil }
    }
    // The first time, a screenshot can make one line huge: read further back only when needed.
    let starts = old.map { [$0.offset] } ?? [UInt64(1 << 18), 1 << 23].map { size > $0 ? size - $0 : 0 }
    for start in starts {
      try? handle.seek(toOffset: start)
      let data = handle.readDataToEndOfFile()
      let text = String(decoding: data, as: UTF8.self)
      // A half-written line is read again next time.
      let next = start + UInt64((data.lastIndex(of: 10) ?? -1) + 1)
      guard let turn = turnState(text) else {
        old?.offset = next
        continue
      }
      var prompt = promptTime(text) ?? old?.prompt
      if prompt == nil && old == nil && start > 0 && !turn.done { prompt = promptTime(tail(url, 1 << 23)) }
      sessions[url.path] = Session(turn: turn, asks: asksUser(text), prompt: prompt, offset: next)
      return true
    }
    if let old { sessions[url.path] = old }
    return false
  }

  // On `queue`.
  private func look(_ now: Date) -> Look {
    sessions = sessions.filter { now.timeIntervalSince($0.value.turn.at) < 86400 }
    let open = sessions.values.contains { stillRunning($0.turn, now) } ? sessionStates() : [:]
    var seen = Look()
    for (path, s) in sessions {
      var turn = s.turn
      let parts = path.components(separatedBy: "/subagents/")
      let id = URL(fileURLWithPath: parts[0]).lastPathComponent.replacingOccurrences(of: ".jsonl", with: "")
      if !turn.done, let window = open[id] {
        if !window.alive { turn.done = true }
        // Its helpers can go on after the session itself has answered.
        if parts.count == 1, let idle = window.idleSince, idle > turn.at { turn.done = true }
      }
      seen.turns.append(turn)
      if s.asks && now.timeIntervalSince(turn.at) < abandonedAfter { seen.asks = true }
      if stillRunning(turn, now), let at = s.prompt { seen.prompt = min(at, seen.prompt ?? at) }
    }
    // The answer can be over while a command it started is still at it.
    seen.command = !seen.turns.contains { stillRunning($0, now) } && commandRunning()
    return seen
  }
  // Answers on the main thread.
  func look(_ done: @escaping (Look) -> Void) {
    queue.async { [weak self] in
      guard let seen = self?.look(Date()) else { return }
      DispatchQueue.main.async {
        guard let self, self.stream != nil else { return }
        let busy = seen.command || seen.turns.contains { stillRunning($0, Date()) }
        self.quietSince = busy ? nil : self.quietSince ?? Date()
        done(seen)
      }
    }
  }

  func evaluate() { look { [weak self] in self?.apply($0) } }
  private func apply(_ seen: Look) {
    let running = seen.turns.contains { stillRunning($0, Date()) }
    if running || (seen.command && !seen.asks) {
      settle?.cancel()
      settle = nil
      set(.working, asked: seen.prompt)
    } else if seen.asks {
      settle?.cancel()
      settle = nil
      set(.waiting)
    } else if state == .working || state == .waiting {
      if settle != nil { return changed() }  // already counting down
      let job = DispatchWorkItem { [weak self] in
        guard let self else { return }
        self.settle = nil
        let lasted = Date().timeIntervalSince(self.since)
        if lasted >= 60 { self.history = Array((self.history + [lasted]).suffix(200)) }
        self.set(.done)
        if b.notifyEnd { announceEnd(L("Après {0} min de travail.", max(1, Int(lasted / 60)))) }
        self.finished()
      }
      settle = job
      DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay, execute: job)
    } else if state == .done && Date().timeIntervalSince(since) > 600 {
      set(.idle)
    }
    changed()
  }

  private func set(_ new: State, asked: Date? = nil) {
    guard new != state else { return }
    // The clock of a task keeps running through a question.
    if !(new == .waiting && state == .working) && !(new == .working && state == .waiting) {
      // Counted from their message, so restarting the app does not restart the clock.
      since = asked ?? Date()
    }
    state = new
    timer?.invalidate()
    timer = nil
    if new != .idle {  // only to count minutes and forget closed sessions
      let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.evaluate() }
      t.tolerance = 10
      RunLoop.main.add(t, forMode: .common)
      timer = t
    }
    changed()
  }

  // Short text next to the menu bar icon.
  var badge: (text: String, color: Int) {
    switch state {
    case .idle: return ("", paper)
    case .working:
      let elapsed = Date().timeIntervalSince(since)
      let done = Int(elapsed / 60), left = timeLeft(elapsed, history).map { max(1, Int($0 / 60)) }
      return (" ● " + (left.map { L("{0} min · ≈{1} restantes", done, $0) } ?? L("{0} min", done)), gold)
    case .waiting: return (" ● ?", 0xff679d)
    case .done: return (" ✓", 0x53ebc1)
    }
  }
}

// Today's real token use, read from the same logs. Each file is only read from where we stopped.
final class TokenCounter {
  private var day = Date.distantPast
  private var offsets = [String: UInt64]()
  private var messages = [String: (sent: Int, written: Int, cached: Int, session: String)]()
  private var titles = [String: String](), folders = [String: String]()

  // The same figures as total(), split by project, biggest first. Call total() before.
  func byProject() -> [ProjectTokens] {
    var found = [String: ProjectTokens]()
    for m in messages.values {
      let name = projectName(folders[m.session], titles[m.session])
      let old = found[name] ?? (name, 0, 0, 0)
      found[name] = (name, old.sent + m.sent, old.written + m.written, old.cached + m.cached)
    }
    return found.values.filter { $0.sent + $0.written > 0 }.sorted { $0.sent + $0.written > $1.sent + $1.written }
  }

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
  var notifyEnd: Bool { prefs.object(forKey: "notifyEnd") as? Bool ?? true }
  func startMonitor() {
    // Whoever talks to Claude the most is the kindest to them: each time Claude starts working on a prompt, that counts.
    var wasWorking = false
    monitor.changed = { [weak self] in
      let working = self?.monitor.state == .working
      if working && !wasWorking { tally("scoreKind") }
      wasWorking = working
      self?.holdWhileWorking()
      self?.refreshIcon()
    }
    monitor.finished = { [weak self] in
      prefs.set(self?.monitor.history, forKey: "durees")
      self?.sleepAfterTask()
    }
    monitor.start()
    if let known = prefs.array(forKey: "durees") as? [Double] {
      monitor.history = known
    } else {
      tokenQueue.async { [weak self] in
        let past = pastDurations(claudeProjects)
        DispatchQueue.main.async {
          guard let self else { return }
          self.monitor.history += past
          prefs.set(self.monitor.history, forKey: "durees")
          self.refreshIcon()
        }
      }
    }
    repairSleep()
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.woke() }
    askNotifications()
    // A new version is noticed within hours, not only when the menu opens: one small request every 3 h.
    DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.checkUpdate(asked: false) }
    let watch = Timer(timeInterval: 3 * 3600, repeats: true) { [weak self] _ in self?.checkUpdate(asked: false) }
    watch.tolerance = 1800
    RunLoop.main.add(watch, forMode: .common)
  }
  // macOS shows its own Allow / Don't allow question; only you answer it.
  func askNotifications() {
    guard notifyEnd, !testing else { return }
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { granted, error in
      UNUserNotificationCenter.current().getNotificationSettings { s in
        note(granted ? "notifications autorisées" : "notifications refusées (état \(s.authorizationStatus.rawValue), \(error?.localizedDescription ?? "sans erreur")) : seul le son préviendra")
      }
    }
  }
  // The Mac must not doze off while Claude still works, even with no awake timer set.
  func holdWhileWorking() {
    let wanted = monitor.state == .working && sleepWhenDone && !batteryLow
    if wanted && workAssertion == 0 {
      IOPMAssertionCreateWithName(
        kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Token Boss : Claude travaille" as CFString, &workAssertion)
    } else if !wanted && workAssertion != 0 {
      IOPMAssertionRelease(workAssertion)
      workAssertion = 0
    }
    watchPower()
  }
  // With an awake timer set, its own check takes care of the end. Otherwise: a minute of quiet,
  // then sleep only if the lid is closed or nobody has touched the Mac for five minutes.
  func sleepAfterTask() {
    guard sleepWhenDone, awakeEnd == nil else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + quietBeforeSleep) { [weak self] in
      guard let self, self.sleepWhenDone, self.awakeEnd == nil, self.monitor.state == .done,
        shut() || userIdle() > 300 else { return }
      self.sleepIfAway()
    }
  }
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
