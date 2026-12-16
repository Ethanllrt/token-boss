import Cocoa
import UserNotifications

// Live state of Claude Code, for the menu bar and the "Claude a fini" alert. macOS tells us when
// a session log changes (FSEvents), so this costs nothing while Claude does nothing.
var settleDelay = 10.0  // a queued prompt restarts within seconds: not an end
var announceEnd: (String) -> Void = { text in
  NSSound(named: "Glass")?.play()
  let content = UNMutableNotificationContent()
  content.title = "Claude a fini"
  content.body = text
  UNUserNotificationCenter.current().add(
    UNNotificationRequest(identifier: "fini", content: content, trigger: nil))
}

// A question or a plan to approve: Claude is stopped until you answer.
func asksUser(_ tail: String) -> Bool {
  guard let last = tail.split(separator: "\n").reversed().first(where: {
    $0.contains("\"type\":\"assistant\"") || $0.contains("\"type\":\"user\"")
  }) else { return false }
  return last.contains("\"type\":\"assistant\"")
    && ["AskUserQuestion", "ExitPlanMode"].contains { last.contains("\"name\":\"\($0)\"") }
}

func tail(_ url: URL, _ bytes: UInt64) -> String {
  guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
  defer { try? handle.close() }
  let size = (try? handle.seekToEnd()) ?? 0
  try? handle.seek(toOffset: size > bytes ? size - bytes : 0)
  return String(decoding: handle.readDataToEndOfFile(), as: UTF8.self)
}

final class ClaudeMonitor {
  enum State { case idle, working, waiting, done }
  private(set) var state = State.idle
  private(set) var since = Date()
  var changed: () -> Void = {}
  private var sessions = [String: (turn: Turn, asks: Bool)]()
  private var stream: FSEventStreamRef?
  private var timer: Timer?
  private var settle: DispatchWorkItem?

  func start(_ root: URL = claudeProjects) {
    stop()
    let recent = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey])
    while let url = recent?.nextObject() as? URL {
      let at = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
      if Date().timeIntervalSince(at ?? .distantPast) < abandonedAfter { read(url) }
    }
    var context = FSEventStreamContext()
    context.info = Unmanaged.passUnretained(self).toOpaque()
    let callback: FSEventStreamCallback = { _, info, _, paths, _, _ in
      let monitor = Unmanaged<ClaudeMonitor>.fromOpaque(info!).takeUnretainedValue()
      let list = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as! [String]
      Set(list).forEach { monitor.read(URL(fileURLWithPath: $0)) }
      monitor.evaluate()
    }
    stream = FSEventStreamCreate(
      nil, callback, &context, [root.path] as CFArray,
      FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 5,
      FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes))
    if let stream {
      FSEventStreamSetDispatchQueue(stream, .main)
      FSEventStreamStart(stream)
    }
    evaluate()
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
    sessions = [:]
    state = .idle
  }

  private func read(_ url: URL) {
    guard url.pathExtension == "jsonl" else { return }
    var text = tail(url, 1 << 18)
    if turnState(text) == nil { text = tail(url, 1 << 23) }
    if let turn = turnState(text) { sessions[url.path] = (turn, asksUser(text)) }
  }

  func evaluate(_ now: Date = Date()) {
    sessions = sessions.filter { now.timeIntervalSince($0.value.turn.at) < abandonedAfter }
    let working = sessions.values.contains { !$0.turn.done }
    let asking = sessions.values.contains { $0.asks }
    if working {
      settle?.cancel()
      set(.working)
    } else if asking {
      settle?.cancel()
      set(.waiting)
    } else if state == .working || state == .waiting {
      settle?.cancel()
      let job = DispatchWorkItem { [weak self] in
        guard let self else { return }
        let minutes = max(1, Int(Date().timeIntervalSince(self.since) / 60))
        self.set(.done)
        if b.notifyEnd { announceEnd("Après \(minutes) min de travail.") }
      }
      settle = job
      DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay, execute: job)
    } else if state == .done && now.timeIntervalSince(since) > 600 {
      set(.idle)
    }
    changed()
  }

  private func set(_ new: State) {
    guard new != state else { return }
    // The clock of a task keeps running through a question.
    if !(new == .waiting && state == .working) && !(new == .working && state == .waiting) { since = Date() }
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
    case .working: return (" ● \(Int(Date().timeIntervalSince(since) / 60)) min", gold)
    case .waiting: return (" ● ?", 0xff679d)
    case .done: return (" ✓", 0x53ebc1)
    }
  }
}

// Today's real token use, read from the same logs. Each file is only read from where we stopped.
final class TokenCounter {
  private var day = Date.distantPast
  private var offsets = [String: UInt64]()
  private var messages = [String: (sent: Int, written: Int, cached: Int)]()

  func total(root: URL = claudeProjects, now: Date = Date()) -> (sent: Int, written: Int, cached: Int) {
    let today = Calendar.current.startOfDay(for: now)
    if today != day { (day, offsets, messages) = (today, [:], [:]) }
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
      for line in data[...end].split(separator: 10) {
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
          n("cache_read_input_tokens"))
      }
    }
    return messages.values.reduce((0, 0, 0)) { ($0.0 + $1.sent, $0.1 + $1.written, $0.2 + $1.cached) }
  }
}

func short(_ n: Int) -> String {
  n < 1000 ? "\(n)"
    : n < 1_000_000 ? "\(n / 1000) k" : String(format: "%.1f M", Double(n) / 1_000_000)
}
let tokenQueue = DispatchQueue(label: "tokens", qos: .utility)

extension Boss {
  var notifyEnd: Bool { prefs.object(forKey: "notifyEnd") as? Bool ?? true }
  func startMonitor() {
    monitor.changed = { [weak self] in self?.refreshIcon() }
    monitor.start()
    askNotifications()
  }
  // macOS shows its own Allow / Don't allow question; only you answer it.
  func askNotifications() {
    guard notifyEnd, !testing else { return }
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
  }
  // Counted when the menu opens, never in the background.
  func refreshTokens() {
    guard !testing else { return }
    tokenQueue.async { [weak self] in
      guard let self else { return }
      let t = self.counter.total()
      DispatchQueue.main.async {
        // Without Claude Code there is nothing to count: show their plan instead.
        self.tokenText =
          t.sent + t.written > 0 ? "\(short(t.sent + t.written)) TOKENS" : perso.gratuit == true ? "GRATUIT" : perso.fill("{prix} / MOIS")
        self.ui.toolTip = "Aujourd’hui avec Claude Code : \(short(t.written)) écrits, \(short(t.sent)) envoyés, \(short(t.cached)) relus en cache."
        self.ui.needsDisplay = true
      }
    }
  }
}
