import Cocoa

// Éveil et veille, fonction par fonction : `--test eveil`. Nothing here touches the Mac: sleep, battery, lid and
// pmset are all replaced.
func testEveil() {
  // What one check costs on this Mac's own logs (only read).
  b.monitor.start()
  var ready = false
  b.monitor.look { _ in ready = true }  // answers once every recent log has been read
  while !ready { spin(0.05) }
  let start = clock(), asked = 20
  var answered = 0
  for _ in 0..<asked { b.monitor.look { _ in answered += 1 } }
  while answered < asked { spin(0.05) }
  print("Une vérification :", String(format: "%.1f ms", Double(clock() - start) / 1000 / Double(asked)))
  b.monitor.stop()
  let real = (claudeProjects, checkEvery, quietBeforeSleep, commandRunning, userAway, putToSleep, sleepDelay, noteFile)
  let real2 = (screenHeld, readBattery, lidScript, restoreSleep, sleepIsOff, logLatency, openSessions, settleDelay, announceEnd)
  let root = FileManager.default.temporaryDirectory.appendingPathComponent("tb-eveil-\(UUID().uuidString)")
  let logs = root.appendingPathComponent("logs"), helpers = logs.appendingPathComponent("a/subagents")
  try! FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
  openSessions = root.appendingPathComponent("sessions")
  try! FileManager.default.createDirectory(at: openSessions, withIntermediateDirectories: true)
  var slept = 0, away = true, command = false, alerts = 0, level = (percent: 80, plugged: false)
  noteFile = root.appendingPathComponent("log.txt")
  (claudeProjects, checkEvery, quietBeforeSleep, sleepDelay, logLatency, settleDelay) = (logs, 0.3, 1, 0.6, 0.1, 0.3)
  (commandRunning, userAway, putToSleep, screenHeld) = ({ command }, { away }, { slept += 1 }, { false })
  (readBattery, announceEnd, wokeAt) = ({ level }, { _ in alerts += 1 }, .distantPast)
  watchInTests = true
  defer {
    b.setAwake(nil)
    b.monitor.stop()
    watchInTests = false
    (claudeProjects, checkEvery, quietBeforeSleep, commandRunning, userAway, putToSleep, sleepDelay, noteFile) = real
    (screenHeld, readBattery, lidScript, restoreSleep, sleepIsOff, logLatency, openSessions, settleDelay, announceEnd) = real2
    try? FileManager.default.removeItem(at: root)
  }
  var working: String { logLine("assistant", "{\"stop_reason\":\"tool_use\"}") }
  let over = "{\"stop_reason\":\"end_turn\"}"
  func write(_ name: String, _ text: String) { try! Data(text.utf8).write(to: logs.appendingPathComponent(name)) }
  func add(_ name: String, _ text: String) {
    let h = try! FileHandle(forWritingTo: logs.appendingPathComponent(name))
    h.seekToEndOfFile()
    h.write(Data(text.utf8))
    try! h.close()
  }
  func session(_ id: String, _ pid: Int32, _ status: String, _ at: Date = Date()) {
    let d: [String: Any] = ["sessionId": id, "pid": pid, "status": status, "statusUpdatedAt": at.timeIntervalSince1970 * 1000]
    try! JSONSerialization.data(withJSONObject: d).write(to: openSessions.appendingPathComponent(id + ".json"))
  }
  func wait(_ what: String, _ limit: Double = 6, _ ok: () -> Bool) {
    let end = Date() + limit
    while !ok() && Date() < end { spin(0.05) }
    assert(ok(), what)
  }
  func busy() -> Bool {
    var found: Bool?
    b.monitor.look { seen in found = seen.command || seen.turns.contains { stillRunning($0, Date()) } }
    wait("réponse du suivi") { found != nil }
    return found!
  }

  // How a turn ends.
  assert(turnState(logLine("assistant", "{\"stop_reason\":\"refusal\"}"))!.done && turnState(logLine("assistant", "{\"stop_reason\":\"model_context_window_exceeded\"}"))!.done)
  assert(!turnState(logLine("assistant", "{\"stop_reason\":null}"))!.done && !turnState(logLine("assistant", "{\"stop_reason\":\"pause_turn\"}"))!.done)
  assert(turnState(logLine("user", "{\"content\":[{\"type\":\"tool_result\"},{\"type\":\"text\",\"text\":\"[Request interrupted by user]\"}]}"))!.done)
  assert(turnState(logLine("user", "{\"content\":\"<command-name>/compact</command-name>\"}"))!.done && !turnState(logLine("user", "{\"content\":\"salut\"}"))!.done)
  let handed = logLine("user", "{\"content\":[{\"type\":\"tool_result\"}]}").replacingOccurrences(of: "{\"type\":\"user\"", with: "{\"toolEndsTurn\":true,\"type\":\"user\"")
  assert(turnState(handed)!.done)
  print("Fins de tour OK")

  // Several sessions, helpers, a long command, a closed window.
  b.monitor.finished = {}
  write("a.jsonl", working)
  write("b.jsonl", working)
  b.monitor.start(logs)
  assert(busy())
  add("a.jsonl", logLine("assistant", over))
  spin(0.6)
  assert(busy())  // b goes on
  add("b.jsonl", String(logLine("assistant", over).dropLast(30)))  // half a line: not an end yet
  spin(0.6)
  assert(busy())
  write("b.jsonl", working + logLine("assistant", over))
  wait("fin de b") { !busy() }
  try! Data(working.utf8).write(to: helpers.appendingPathComponent("agent-1.jsonl"))
  wait("sous-agent au travail") { busy() }
  session("a", getpid(), "idle")
  assert(busy())  // the chat is quiet, its helper is not
  try! Data((working + handed).utf8).write(to: helpers.appendingPathComponent("agent-1.jsonl"))
  wait("sous-agent fini") { !busy() }
  command = true
  assert(busy())
  command = false
  add("b.jsonl", working)
  wait("b repart") { busy() }
  session("b", 999_999, "busy")
  assert(!busy())  // its window was closed in the middle of the task
  session("b", getpid(), "busy")
  assert(busy())
  session("b", getpid(), "idle", Date() + 1)
  assert(!busy())  // stopped without a word in the log
  print("Sessions, sous-agents, commande, fenêtre fermée OK")

  // Asleep only when all is over, nobody is back, and Claude has not started again.
  func finishTask() {
    session("b", getpid(), "busy")
    write("b.jsonl", working)
    wait("travaille") { busy() }
    b.choose(5)
    wait("vu au travail") { b.sawBusy }
    add("b.jsonl", logLine("assistant", over))
    wait("éveil terminé \((try? String(contentsOf: noteFile, encoding: .utf8)) ?? "")") { b.awakeEnd == nil }
  }
  finishTask()
  wait("mise en veille") { slept == 1 }
  finishTask()
  away = false  // back during the last seconds
  spin(1.2)
  assert(slept == 1)
  away = true
  finishTask()
  write("a.jsonl", working)  // another session starts during the last seconds
  spin(1.2)
  assert(slept == 1)
  add("a.jsonl", logLine("assistant", over))
  finishTask()
  wokeAt = Date()
  spin(1.2)
  assert(slept == 1)
  wokeAt = .distantPast
  // Claude is waiting for an answer: nothing left to do, the Mac may sleep.
  write("b.jsonl", working)
  wait("travaille") { busy() }
  b.choose(5)
  wait("vu au travail") { b.sawBusy }
  add("b.jsonl", logLine("assistant", "{\"stop_reason\":\"tool_use\",\"content\":[{\"type\":\"tool_use\",\"name\":\"AskUserQuestion\"}]}"))
  wait("veille pendant la question") { slept == 2 }
  print("Veille quand Claude a fini OK")

  // The usage limit: up until the reset, then an alert only if a chat stayed silent.
  let realGrace = resumeGrace, realStuck = announceStuck
  var stuck = 0
  (resumeGrace, announceStuck) = (0.5, { stuck = $0 })
  defer { (resumeGrace, announceStuck) = (realGrace, realStuck) }
  func blocked(_ after: Double) -> String {
    logLine("assistant", over).replacingOccurrences(of: "{\"type\"", with:
      "{\"error\":\"rate_limit\",\"quotaLimits\":{\"resetsAt\":\(Int((Date() + after).timeIntervalSince1970.rounded(.up)))},\"type\"")
  }
  let asleep = slept
  assert(limitReset(working) == .distantPast && limitReset(logLine("user", "{\"content\":\"salut\"}")) == nil)
  func hitLimit(_ after: Double) {
    write("a.jsonl", working)
    write("b.jsonl", working)
    session("b", getpid(), "busy")
    wait("travaille") { busy() }
    b.choose(6)
    wait("vu au travail") { b.sawBusy }
    add("a.jsonl", logLine("assistant", over))
    add("b.jsonl", blocked(after))
    wait("limite vue") { b.resumeAt != nil }
  }
  write("vieux.jsonl", blocked(-3600))  // given up long ago: never counted
  hitLimit(4)
  spin(2.5)  // quiet for longer than it takes to sleep
  assert(b.awakeEnd != nil && slept == asleep && stuck == 0)
  b.awakeEnd = Date() - 1
  b.woke()
  assert(b.awakeEnd == .distantFuture)  // the chosen time ran out first
  add("b.jsonl", logLine("user", "{\"content\":\"continue\"}"))  // sent again, never answered
  wait("alerte") { stuck == 1 && b.resumeAt == nil }
  b.setAwake(nil)
  stuck = 0
  hitLimit(3)
  add("b.jsonl", working)
  wait("reprise") { b.resumeAt == nil }
  spin(3.5)
  assert(stuck == 0 && b.awakeEnd != nil)
  b.setAwake(nil)
  add("b.jsonl", logLine("assistant", over))
  b.limitsSeen([Date() + 3 * 86400])
  assert(b.resumeAt == nil)  // the weekly limit
  prefs.set(false, forKey: "resumeAfterLimit")
  b.limitsSeen([Date() + 60])
  assert(b.resumeAt == nil)
  prefs.removeObject(forKey: "resumeAfterLimit")
  wait("calme") { !busy() }
  slept = 2
  print("Reprise après la limite OK")

  // The Mac wakes after the hour that was asked.
  b.choose(2)
  b.awakeEnd = Date() - 5
  b.woke()
  assert(b.awakeEnd == nil && b.awakeAssertion == 0)
  b.choose(2)
  b.woke()
  assert(b.awakeEnd != nil)
  b.setAwake(nil)
  wokeAt = .distantPast
  // Low battery: normal sleep comes back, unless plugged in, and the page says why.
  b.choose(2)
  level = (b.batteryFloor, true)
  b.powerChanged()
  assert(b.awakeEnd != nil)
  level.plugged = false
  b.powerChanged()
  assert(b.awakeEnd == nil && b.awakeAssertion == 0 && b.claudeStatus.contains("\(b.batteryFloor) %"))
  level.percent = 80
  b.choose(2)
  assert(b.awakeEnd != nil && lowStop == nil)
  b.setAwake(nil)
  print("Réveil et batterie OK")

  // No duration chosen: awake while Claude works, not on a low battery, then sleep once nobody is there.
  let idle = userIdle
  (b.monitor.changed, b.monitor.finished) = ({ b.holdWhileWorking() }, { b.sleepAfterTask() })
  defer { (userIdle, b.monitor.changed, b.monitor.finished) = (idle, {}, {}) }
  userIdle = { 400 }
  session("b", getpid(), "busy")
  add("b.jsonl", working)
  wait("éveil pendant le travail") { b.workAssertion != 0 }
  level.percent = b.batteryFloor
  b.powerChanged()
  assert(b.workAssertion == 0)
  level.percent = 80
  b.monitor.evaluate()
  wait("batterie remontée") { b.workAssertion != 0 }
  let (before, rung) = (slept, alerts)
  add("b.jsonl", logLine("assistant", over))
  wait("fin sans durée") { slept == before + 1 }
  assert(b.workAssertion == 0 && alerts == rung + (b.notifyEnd ? 1 : 0))
  print("Éveil pendant le travail OK")

  // The lid: normal sleep comes back on stop, and turning it off then on at once does not lose it.
  let pm = root.appendingPathComponent("pmset.txt")
  func calls() -> String { ((try? String(contentsOf: pm, encoding: .utf8)) ?? "").filter { $0.isNumber } }
  lidScript = "pmset() { echo 'AC Power; 80%; charging'; }\nsudo() { printf $5 >> '\(pm.path)'; }\n" + lidWatch.replacingOccurrences(of: "sleep 5\n", with: "sleep 0.3\n")
  b.choose(5)
  b.watchLid()
  wait("écran rabattu") { calls() == "1" }
  b.stopLid()
  b.watchLid()
  wait("coupé puis remis", 4) { calls() == "101" }
  assert(b.lidOn)
  b.setAwake(nil)
  wait("veille rendue") { calls() == "1010" }
  spin(0.5)
  assert(calls() == "1010" && !b.lidOn)
  // After a power cut, the next start puts normal sleep back; otherwise nothing is touched.
  var restored = 0
  restoreSleep = { restored += 1 }
  sleepIsOff = { true }
  prefs.removeObject(forKey: "lidArmed")
  b.repairSleep()
  assert(restored == 0)
  prefs.set(true, forKey: "lidArmed")
  b.repairSleep()
  assert(restored == (b.lidAuthorized ? 1 : 0) && !prefs.bool(forKey: "lidArmed"))
  print("Écran rabattu OK")
}
