import Cocoa
import IOKit.ps
import IOKit.pwr_mgt

// Watches over lid mode, as the user. It switches sleep off and back on through the only two
// commands the sudoers rule allows, so a crash, a forced quit, a shutdown, the end time or a low
// battery all restore normal sleep. Args: app pid, flag file holding "end-epoch battery-floor".
let lidWatch = """
  f=$2
  sleepoff() { sudo -n /usr/bin/pmset -a disablesleep $1; }
  off() { sleepoff 0; rm -f $f; }
  trap off EXIT
  trap exit HUP INT TERM
  sleepoff 1 || exit 3
  while kill -0 $1 2>/dev/null && [ -e $f ]; do
  read e m < $f
  [ $(date +%s) -lt ${e:-0} ] || break
  if pmset -g batt | grep -q discharging; then
  [ $(pmset -g batt | grep -oE [0-9]+% | head -1 | tr -d %) -le ${m:-20} ] && break
  fi
  sleep 5
  done
  """

// Installed once with the password: two exact commands, nothing else, without asking again.
let sudoersPath = "/etc/sudoers.d/tokenboss"
func sudoersRule(_ user: String) -> String? {
  let safe = !user.isEmpty && user.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_-.".contains($0)) }
  guard safe else { return nil }
  return "\(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
}

var awakeChoices: [(String, Double)] { [
  (L("15 min"), 15), (L("30 min"), 30), (L("1 h"), 60), (L("2 h"), 120), (L("4 h"), 240), (L("8 h"), 480),
  ("∞", .infinity),
] }

func battery() -> (percent: Int, plugged: Bool)? {
  guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
    let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
    let first = list.first,
    let d = IOPSGetPowerSourceDescription(info, first)?.takeUnretainedValue() as? [String: Any],
    let level = d[kIOPSCurrentCapacityKey] as? Int
  else { return nil }
  return (level, d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
}

// What macOS really does right now, not what was asked.
func sleepDisabled() -> Bool {
  let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
  defer { IOObjectRelease(root) }
  return IORegistryEntryCreateCFProperty(root, "SleepDisabled" as CFString, kCFAllocatorDefault, 0)?
    .takeRetainedValue() as? Bool ?? false
}

extension Boss {
  var lidOn: Bool { !lidFlag.isEmpty && FileManager.default.fileExists(atPath: lidFlag) }
  var batteryFloor: Int {
    let v = prefs.integer(forKey: "batteryFloor")
    return v == 0 ? 20 : v
  }
  // end == nil turns everything off; .distantFuture means no time limit.
  func setAwake(_ end: Date?, choice: Int? = nil) {
    awakeTimer?.invalidate()
    awakeTimer = nil
    if awakeAssertion != 0 {
      IOPMAssertionRelease(awakeAssertion)
      awakeAssertion = 0
    }
    awakeEnd = nil
    awakeChoice = nil
    guard let end, end > Date() else {
      stopLid()
      watchClaude()
      refreshAwake()
      return
    }
    let type =
      prefs.bool(forKey: "keepDisplay")
      ? kIOPMAssertionTypePreventUserIdleDisplaySleep
      : kIOPMAssertionTypePreventUserIdleSystemSleep
    guard
      IOPMAssertionCreateWithName(
        type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Token Boss" as CFString,
        &awakeAssertion) == kIOReturnSuccess
    else { return }
    awakeEnd = end
    awakeChoice = choice
    if end != .distantFuture {
      let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
        self?.setAwake(nil)
      }
      awakeTimer = timer
      RunLoop.main.add(timer, forMode: .common)
    }
    if lidOn {
      writeLidFlag()
    } else if prefs.bool(forKey: "lidMode") {
      startLid()
    }
    watchClaude()
    refreshAwake()
  }
  // Clicking the running duration again stops, like the chips it is modelled on.
  func choose(_ i: Int) {
    if awakeChoice == i {
      setAwake(nil)
      return
    }
    let minutes = awakeChoices[i].1
    setAwake(minutes.isFinite ? Date() + minutes * 60 : .distantFuture, choice: i)
  }
  // A time already passed today means tomorrow.
  func stayUntil(_ picked: Date, now: Date = Date()) {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: picked)
    setAwake(
      Calendar.current.nextDate(after: now, matching: parts, matchingPolicy: .nextTime),
      choice: awakeChoices.count)
  }
  func toggleLidPreference() {
    if lidOn {
      prefs.set(false, forKey: "lidMode")
      stopLid()
    } else {
      prefs.set(true, forKey: "lidMode")
      // Switching it on must do something at once: without a duration, start 4 hours.
      if awakeEnd == nil { choose(4) } else { startLid() }
    }
    refreshAwake()
  }
  func writeLidFlag() {
    let end = min(awakeEnd?.timeIntervalSince1970 ?? 0, 4_000_000_000)
    try? "\(Int(end)) \(batteryFloor)\n".write(toFile: lidFlag, atomically: true, encoding: .utf8)
  }
  func stopLid() {
    if lidOn { try? FileManager.default.removeItem(atPath: lidFlag) }
  }
  var lidAuthorized: Bool { FileManager.default.fileExists(atPath: sudoersPath) }
  func startLid() {
    guard !testing else { return }
    if lidAuthorized {
      watchLid()
      return
    }
    guard let rule = sudoersRule(NSUserName()) else { return }
    // Written as root, checked by visudo before it takes effect.
    let f = sudoersPath
    asRoot(
      "mkdir -p /etc/sudoers.d && umask 077 && echo '\(rule)' > \(f).tmp && /usr/sbin/visudo -cf \(f).tmp && chmod 440 \(f).tmp && mv \(f).tmp \(f)",
      L("Token Boss : une seule fois, pour activer l’écran rabattu sans mot de passe ensuite.")
    ) { [weak self] ok in
      guard let self else { return }
      if ok && self.awakeEnd != nil {
        self.watchLid()
      } else {
        prefs.set(false, forKey: "lidMode")
      }
      // Show the outcome, so a refusal or a success is never silent.
      if !self.pop.isShown { self.toggle() }
      self.showTab(1)
    }
  }
  func watchLid() {
    stopLid()
    // A new name each time, so a watchdog that is still stopping cannot remove the new flag.
    lidFlag = NSTemporaryDirectory() + "tokenboss.lid.\(UUID().uuidString)"
    writeLidFlag()
    let watch = Process()
    watch.executableURL = URL(fileURLWithPath: "/bin/sh")
    let pid = ProcessInfo.processInfo.processIdentifier
    watch.arguments = ["-c", lidWatch, "tokenboss-lid", "\(pid)", lidFlag]
    watch.terminationHandler = { [weak self] done in
      DispatchQueue.main.async {
        if done.terminationStatus == 3 { prefs.set(false, forKey: "lidMode") }
        self?.refreshAwake()
      }
    }
    do { try watch.run() } catch { stopLid() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.refreshAwake() }
  }
  func forgetLid() {
    prefs.set(false, forKey: "lidMode")
    stopLid()
    asRoot("rm -f \(sudoersPath)", L("Token Boss : retirer l’autorisation de l’écran rabattu.")) {
      [weak self] _ in self?.refreshAwake()
    }
  }
  func asRoot(_ shell: String, _ prompt: String, _ done: @escaping (Bool) -> Void) {
    let ask = Process()
    ask.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    ask.arguments = [
      "-e", "do shell script \"\(shell)\" with prompt \"\(prompt.replacingOccurrences(of: "\"", with: "\\\""))\" with administrator privileges",
    ]
    ask.terminationHandler = { p in DispatchQueue.main.async { done(p.terminationStatus == 0) } }
    pop.performClose(nil)
    NSApp.activate(ignoringOtherApps: true)
    do { try ask.run() } catch { done(false) }
  }
  func refreshAwake() {
    awakePage.refresh()
    refreshIcon()
  }
}
