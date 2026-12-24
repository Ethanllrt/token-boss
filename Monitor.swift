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

// When the person last asked for something: tool results and background notices are not them.
func promptTime(_ text: String) -> Date? {
  for line in text.split(separator: "\n").reversed() where line.contains("\"type\":\"user\"") {
    if let at = humanPrompt(line) { return at }
  }
  return nil
}
private let logStamp: ISO8601DateFormatter = {
  let f = ISO8601DateFormatter()
  f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  return f
}()
private func humanPrompt(_ line: Substring) -> Date? {
  guard let d = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
    d["type"] as? String == "user", d["isMeta"] as? Bool != true,
    let message = d["message"] as? [String: Any]
  else { return nil }
  let first = (message["content"] as? [[String: Any]])?.first
  guard let said = message["content"] as? String ?? (first?["type"] as? String == "tool_result" ? nil : first?["text"] as? String ?? (first == nil ? nil : "image")),
    !said.hasPrefix("<task-notification"), !said.hasPrefix("[Request interrupted"), !said.hasPrefix("<local-command")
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
  for line in text.split(separator: "\n") {
    if line.contains("\"type\":\"user\""), let at = humanPrompt(line) {
      close()
      (start, end) = (at, nil)
    } else if line.contains("\"stop_reason\":\"end_turn\""),
      let d = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
      let at = (d["timestamp"] as? String).flatMap(logStamp.date(from:)) {
      end = at
    }
  }
  close()
  return found
}
// shortcut: the last 4 MB of each log touched this week; enough for an estimate.
func pastDurations(_ root: URL) -> [Double] {
  let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey])
  var found = [Double]()
  while let url = files?.nextObject() as? URL {
    let at = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    if url.pathExtension == "jsonl", !url.path.contains("/subagents/"),
      Date().timeIntervalSince(at ?? .distantPast) < 7 * 86400 {
      found += taskDurations(tail(url, 1 << 22))
    }
  }
  return found
}
// Of the past tasks that lasted longer than this one has, how much longer did the middle one go?
// A guess from habit, not from the task itself; nothing is shown without three to compare with.
func timeLeft(_ elapsed: Double, _ past: [Double]) -> Double? {
  let longer = past.filter { $0 > elapsed }.sorted()
  return longer.count < 3 ? nil : longer[longer.count / 2] - elapsed
}

final class ClaudeMonitor {
  enum State { case idle, working, waiting, done }
  private(set) var state = State.idle
  private(set) var since = Date()
  var changed: () -> Void = {}
  var finished: () -> Void = {}
  var history = [Double]()
  private var sessions = [String: (turn: Turn, asks: Bool, prompt: Date?)]()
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
    guard let turn = turnState(text) else { return }
    var prompt = promptTime(text) ?? sessions[url.path]?.prompt
    if prompt == nil && sessions[url.path] == nil { prompt = promptTime(tail(url, 1 << 23)) }
    sessions[url.path] = (turn, asksUser(text), prompt)
  }

  func evaluate(_ now: Date = Date()) {
    sessions = sessions.filter { now.timeIntervalSince($0.value.turn.at) < abandonedAfter }
    var working = sessions.values.contains { !$0.turn.done }
    let asking = sessions.values.contains { $0.asks }
    // The answer can be over while a command it started is still at it.
    if !working && !asking && commandRunning() { working = true }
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
        let lasted = Date().timeIntervalSince(self.since)
        if lasted >= 60 { self.history.append(lasted) }
        self.set(.done)
        if b.notifyEnd { announceEnd(L("Après {0} min de travail.", max(1, Int(lasted / 60)))) }
        self.finished()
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
    if !(new == .waiting && state == .working) && !(new == .working && state == .waiting) {
      // Counted from their message, so restarting the app does not restart the clock.
      let asked = new == .working ? sessions.values.filter { !$0.turn.done }.compactMap(\.prompt).min() : nil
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
    monitor.finished = { [weak self] in self?.sleepAfterTask() }
    monitor.start()
    tokenQueue.async { [weak self] in
      let past = pastDurations(claudeProjects)
      DispatchQueue.main.async {
        self?.monitor.history += past
        self?.refreshIcon()
      }
    }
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
    let wanted = monitor.state == .working && sleepWhenDone
    if wanted && workAssertion == 0 {
      IOPMAssertionCreateWithName(
        kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Token Boss : Claude travaille" as CFString, &workAssertion)
    } else if !wanted && workAssertion != 0 {
      IOPMAssertionRelease(workAssertion)
      workAssertion = 0
    }
  }
  // With an awake timer set, its own check takes care of the end. Otherwise: a minute of quiet,
  // then sleep only if the lid is closed or nobody has touched the Mac for five minutes.
  func sleepAfterTask() {
    guard sleepWhenDone, awakeEnd == nil else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + quietBeforeSleep) { [weak self] in
      guard let self, self.sleepWhenDone, self.awakeEnd == nil, self.monitor.state == .done,
        lidClosed() || userIdle() > 300 else { return }
      self.sleepIfAway()
    }
  }
}
