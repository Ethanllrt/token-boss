import Cocoa
import IOKit
import IOKit.pwr_mgt

// Claude Code logs each session in ~/.claude/projects/**.jsonl. Read only: nothing is installed
// in Claude, and no message leaves this Mac.
var claudeProjects = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  ".claude/projects")
var checkEvery = 60.0
var quietBeforeSleep = 60.0  // a queued message must not be mistaken for the end
let abandonedAfter = 1800.0

// A command Claude started and left running (render, build, download) is still work. Past an
// hour it counts only while it, or something it launched, still uses the processor: an idle dev
// server must not keep the Mac up, a long Blender render must.
func hasClaudeCommand(_ ps: String) -> Bool {
  var cpu = [String: Double](), children = [String: [String]](), commands = [(pid: String, young: Bool)]()
  for line in ps.split(separator: "\n") {
    let f = line.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: true).map(String.init)
    guard f.count == 5 else { continue }
    cpu[f[0]] = Double(f[2].replacingOccurrences(of: ",", with: ".")) ?? 0
    children[f[1], default: []].append(f[0])
    if f[4].contains("/.claude/shell-snapshots/") { commands.append((f[0], f[3].split(separator: ":").count == 2)) }
  }
  func load(_ pid: String) -> Double { (cpu[pid] ?? 0) + (children[pid] ?? []).map(load).reduce(0, +) }
  return commands.contains { $0.young || load($0.pid) > 5 }
}
var commandRunning: () -> Bool = {
  let ps = Process()
  let pipe = Pipe()
  ps.executableURL = URL(fileURLWithPath: "/bin/ps")
  ps.arguments = ["-axo", "pid=,ppid=,pcpu=,etime=,command="]
  ps.standardOutput = pipe
  guard (try? ps.run()) != nil else { return false }
  let out = pipe.fileHandleForReading.readDataToEndOfFile()
  ps.waitUntilExit()
  return hasClaudeCommand(String(decoding: out, as: UTF8.self))
}
// A film or a call keeps the screen awake: never put the Mac to sleep in the middle of it.
var screenHeld: () -> Bool = {
  var status: Unmanaged<CFDictionary>?
  guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
    let d = status?.takeRetainedValue() as? [String: Int] else { return false }
  return (d["PreventUserIdleDisplaySleep"] ?? 0) > 0
}
var userIdle: () -> Double = {
  CGEventSource.secondsSinceLastEventType(
    .combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
}
// Away = lid closed, or nobody touched the Mac for two minutes.
var userAway: () -> Bool = { lidClosed() || userIdle() > 120 }
var sleepDelay = 12.0  // the lid watchdog needs a few seconds to switch normal sleep back on
var putToSleep: () -> Void = {
  let sleep = Process()
  sleep.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
  sleep.arguments = ["sleepnow"]
  sleep.terminationHandler = { note("pmset sleepnow terminé, code \($0.terminationStatus)") }
  do { try sleep.run() } catch { note("veille impossible : \(error.localizedDescription)") }
}
var watchInTests = false
var noteFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Logs/TokenBoss.log")
// What was seen and done, so a night run can be checked afterwards. No message content.
func note(_ text: String) {
  let f = DateFormatter()
  f.dateFormat = "dd/MM HH:mm:ss"
  let line = Data("\(f.string(from: Date()))  \(text)\n".utf8)
  if let handle = try? FileHandle(forWritingTo: noteFile) {
    defer { try? handle.close() }
    if (try? handle.seekToEnd()) ?? 0 < 100_000 {
      try? handle.write(contentsOf: line)
      return
    }
  }
  try? line.write(to: noteFile)
}

typealias Turn = (done: Bool, at: Date)

// Last real message of a session: is the turn over, and when.
func turnState(_ text: String) -> Turn? {
  let stamp = ISO8601DateFormatter()
  stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  for line in text.split(separator: "\n").reversed() {
    guard let d = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any],
      let kind = d["type"] as? String, kind == "user" || kind == "assistant",
      d["isMeta"] as? Bool != true,
      let at = (d["timestamp"] as? String).flatMap(stamp.date(from:)),
      let message = d["message"] as? [String: Any]
    else { continue }
    if kind == "assistant" {
      if asksUser(String(line)) { return (true, at) }  // waiting for you is not working
      let stop = message["stop_reason"] as? String ?? ""
      return (["end_turn", "stop_sequence", "max_tokens"].contains(stop), at)
    }
    let said =
      message["content"] as? String
      ?? (message["content"] as? [[String: Any]])?.first?["text"] as? String ?? ""
    // An interrupted turn and a local command leave no reply to wait for.
    return (said.hasPrefix("[Request interrupted") || said.hasPrefix("<local-command"), at)
  }
  return nil
}

func claudeTurns(since: Date, root: URL = claudeProjects) -> [Turn] {
  let files = FileManager.default.enumerator(
    at: root, includingPropertiesForKeys: [.contentModificationDateKey])
  var turns = [Turn]()
  while let url = files?.nextObject() as? URL {
    guard url.pathExtension == "jsonl",
      let changed = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        .contentModificationDate, changed > since,
      let handle = try? FileHandle(forReadingFrom: url)
    else { continue }
    defer { try? handle.close() }
    let size = (try? handle.seekToEnd()) ?? 0
    // A screenshot can make one line huge: read further back only when needed.
    for chunk: UInt64 in [1 << 18, 1 << 23] {
      try? handle.seek(toOffset: size > chunk ? size - chunk : 0)
      let tail = String(decoding: handle.readDataToEndOfFile(), as: UTF8.self)
      if let turn = turnState(tail) {
        if turn.at > since { turns.append(turn) }
        break
      }
    }
  }
  return turns
}

// A turn silent for half an hour was closed or left waiting: it no longer counts as running.
func stillRunning(_ turn: Turn, _ now: Date) -> Bool {
  !turn.done && now.timeIntervalSince(turn.at) < abandonedAfter
}

// Finished = Claude worked since this was armed, nothing still runs, and it has been quiet.
func claudeFinished(_ turns: [Turn], armed: Date, sawBusy: Bool, now: Date) -> Bool {
  guard let last = turns.map(\.at).max(), !turns.contains(where: { stillRunning($0, now) })
  else { return false }
  return (sawBusy || last > armed) && now.timeIntervalSince(last) >= quietBeforeSleep
}

func lidClosed() -> Bool {
  let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
  defer { IOObjectRelease(root) }
  return IORegistryEntryCreateCFProperty(
    root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
    ?? false
}

extension Boss {
  var sleepWhenDone: Bool { prefs.object(forKey: "sleepWhenDone") as? Bool ?? true }

  // Called each time the awake session starts, changes or stops.
  func watchClaude() {
    claudeTimer?.invalidate()
    claudeTimer = nil
    claudeBusy = false
    sawBusy = false
    lastCheck = nil
    guard awakeEnd != nil, sleepWhenDone, !testing || watchInTests else { return }
    armedAt = Date()
    finishedAt = nil
    let timer = Timer(timeInterval: checkEvery, repeats: true) { [weak self] _ in self?.checkClaude() }
    timer.tolerance = min(10, checkEvery * 0.05)
    RunLoop.main.add(timer, forMode: .common)
    claudeTimer = timer
    note("surveillance lancée, vérification toutes les \(Int(checkEvery)) s")
    checkClaude()
  }

  func checkClaude() {
    let armed = armedAt
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let turns = claudeTurns(since: armed - 3600)
      let command = commandRunning()
      DispatchQueue.main.async {
        guard let self, self.claudeTimer != nil, self.armedAt == armed else { return }
        let now = Date()
        self.lastCheck = now
        self.claudeBusy = command || turns.contains { stillRunning($0, now) }
        if self.claudeBusy { self.sawBusy = true }
        note(self.claudeBusy ? "Claude travaille" : "Claude au repos")
        if !self.claudeBusy && claudeFinished(turns, armed: armed, sawBusy: self.sawBusy, now: now) {
          self.setAwake(nil)
          self.finishedAt = now
          self.sleepIfAway()
        }
        self.awakePage.refresh()
      }
    }
  }

  // Never puts the Mac to sleep under someone's hands.
  func sleepIfAway() {
    guard userAway(), !screenHeld() else {
      note("Claude a fini : tu es là (ou une vidéo tourne), veille normale rétablie")
      return
    }
    note("Claude a fini : mise en veille")
    DispatchQueue.main.asyncAfter(deadline: .now() + sleepDelay) { [weak self] in
      guard self?.awakeEnd == nil else { return }
      putToSleep()
    }
  }

  var claudeStatus: String {
    if let at = finishedAt, awakeEnd == nil {
      let f = DateFormatter()
      f.dateFormat = "HH:mm"
      return L("Claude a fini à {0} : veille rétablie.", f.string(from: at))
    }
    if !sleepWhenDone { return L("Seule la durée choisie compte.") }
    if awakeEnd == nil { return L("S’arme avec une durée.") }
    guard let at = lastCheck else { return L("Vérifie chaque minute.") }
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    let seen = f.string(from: at)
    return claudeBusy ? L("Claude travaille · vu à {0}, chaque minute", seen) : L("Claude au repos · vu à {0}, chaque minute", seen)
  }

  // Opening the app again from Applications or Spotlight shows its menu.
  @objc func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
    if !pop.isShown { toggle() }
    return false
  }
}
