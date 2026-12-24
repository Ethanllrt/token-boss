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
var userAway: () -> Bool = { shut() || userIdle() > 120 }
// Lid closed, unless they work on an external screen.
func shut() -> Bool { lidClosed() && !externalScreen() }
func externalScreen() -> Bool {
  var ids = [CGDirectDisplayID](repeating: 0, count: 8), count: UInt32 = 0
  CGGetActiveDisplayList(8, &ids, &count)
  return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
}
var wokeAt = Date.distantPast  // someone has just opened the Mac: leave it on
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

// What the person did without asking Claude anything: a command of Claude Code, a shell line, a stop.
func localLine(_ said: String) -> Bool {
  ["[Request interrupted", "<local-command", "<command-name>", "<bash-"].contains { said.hasPrefix($0) }
}
// Last real message of a session: is the turn over, and when.
func turnState(_ text: String) -> Turn? {
  for line in textLines(text).reversed() where line.has("\"message\"") {
    guard let d = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
      let kind = d["type"] as? String, kind == "user" || kind == "assistant",
      d["isMeta"] as? Bool != true,
      let at = (d["timestamp"] as? String).flatMap(logStamp.date(from:)),
      let message = d["message"] as? [String: Any]
    else { continue }
    if kind == "assistant" {
      if asksUser(String(decoding: line, as: UTF8.self)) { return (true, at) }  // waiting for you is not working
      // Anything else ends it: an answer, a refusal, a full context, a usage limit.
      let stop = message["stop_reason"] as? String
      return (stop != nil && stop != "tool_use" && stop != "pause_turn", at)
    }
    if d["toolEndsTurn"] as? Bool == true { return (true, at) }  // how every helper agent ends
    let parts = (message["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }
    let said = (message["content"] as? String).map { [$0] } ?? parts ?? []
    return (said.contains(where: localLine), at)
  }
  return nil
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
    holdWhileWorking()
    guard awakeEnd != nil, sleepWhenDone, !testing || watchInTests else { return }
    armedAt = Date()
    finishedAt = nil
    let timer = Timer(timeInterval: checkEvery, repeats: true) { [weak self] _ in self?.checkClaude() }
    timer.tolerance = checkEvery / 6
    RunLoop.main.add(timer, forMode: .common)
    claudeTimer = timer
    note("surveillance lancée, vérification toutes les \(Int(checkEvery)) s")
    checkClaude()
  }

  func checkClaude() {
    let armed = armedAt
    monitor.look { [weak self] seen in
      guard let self, self.claudeTimer != nil, self.armedAt == armed else { return }
      let now = Date(), was = self.claudeBusy
      self.claudeBusy = seen.command || seen.turns.contains { stillRunning($0, now) }
      if self.claudeBusy { self.sawBusy = true }
      if self.lastCheck == nil || was != self.claudeBusy { note(self.claudeBusy ? "Claude travaille" : "Claude au repos") }
      self.lastCheck = now
      // Quiet for a while too: a command that ends often wakes Claude up again.
      let quiet = now.timeIntervalSince(self.monitor.quietSince ?? now) >= quietBeforeSleep * 0.8
      if self.resumeAt == nil && !self.claudeBusy && quiet && claudeFinished(seen.turns, armed: armed, sawBusy: self.sawBusy, now: now) {
        self.setAwake(nil)
        self.finishedAt = now
        self.sleepIfAway()
      }
      if !self.awakePage.isHidden { self.awakePage.refresh() }
    }
  }

  // Never puts the Mac to sleep under someone's hands.
  func sleepIfAway() {
    let free = { userAway() && !screenHeld() && Date().timeIntervalSince(wokeAt) > 120 }
    guard free() else {
      note("Claude a fini : tu es là (ou une vidéo tourne), veille normale rétablie")
      return
    }
    note("Claude a fini : mise en veille")
    DispatchQueue.main.asyncAfter(deadline: .now() + sleepDelay) { [weak self] in
      self?.monitor.look { seen in
        let busy = seen.command || seen.turns.contains { stillRunning($0, Date()) }
        guard self?.awakeEnd == nil, !busy, free() else {
          note("veille annulée : quelqu’un est revenu, ou Claude a repris")
          return
        }
        putToSleep()
      }
    }
  }

  // Timers stand still while the Mac sleeps: catch up as soon as it wakes.
  func woke() {
    wokeAt = Date()
    if let end = awakeEnd, end <= wokeAt { timeUp() }
    monitor.evaluate()
    if claudeTimer != nil { checkClaude() }
  }

  var claudeStatus: String {
    if let low = lowStop, awakeEnd == nil { return L("Arrêté à {0} % de batterie : veille rétablie.", low) }
    if let at = finishedAt, awakeEnd == nil {
      return L("Claude a fini à {0} : veille rétablie.", heure(at))
    }
    if !sleepWhenDone { return L("Seule la durée choisie compte.") }
    if awakeEnd == nil { return L("S’arme avec une durée.") }
    guard let at = lastCheck else { return L("Vérifie chaque minute.") }
    let seen = heure(at)
    return claudeBusy ? L("Claude travaille · vu à {0}, chaque minute", seen) : L("Claude au repos · vu à {0}, chaque minute", seen)
  }

  // Opening the app again from Applications or Spotlight shows its menu.
  @objc func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
    if !pop.isShown { toggle() }
    return false
  }
}
