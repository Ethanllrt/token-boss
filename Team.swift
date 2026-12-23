import Cocoa
import CoreGraphics

struct Team {
  var energy = [6, 6]
  // Snow stuck on each one: every snowball adds some, even once the life is at zero; care and life steal melt it.
  var snow = [0, 0]
  static let snowMax = 30
  var trust = 4
  // Life steal: whoever lands the hit takes back what the other one loses.
  mutating func strike(_ member: Int) {
    if energy[member] > 0 {
      energy[1 - member] = min(6, energy[1 - member] + 1)
      snow[1 - member] = max(0, snow[1 - member] - 2)
    }
    snow[member] = min(Team.snowMax, snow[member] + 1)
    energy[member] = max(0, energy[member] - 1)
    trust = max(0, trust - 1)
  }
  mutating func cooperate() {
    energy = energy.map { min(6, $0 + 2) }
    snow = snow.map { max(0, $0 - 8) }
    trust = min(6, trust + 2)
  }
  var hurt: Bool { energy.contains { $0 < 6 } || trust < 6 }
  var mood: String { trust <= 1 ? L("Tendue") : trust >= 5 ? L("Complice") : L("Tranquille") }
}

extension Boss {
  // Snow melts by itself once the hits stop: a short timer that only runs while there is snow to melt (battery).
  func startMelt() {
    guard meltTimer == nil, !testing else { return }
    meltTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] timer in
      guard let self else { return timer.invalidate() }
      let covered = self.teams.contains { $0.snow.contains { $0 > 0 } }
      if !covered || !self.visible {
        timer.invalidate()
        self.meltTimer = nil
        return
      }
      guard now - self.when > 1.0 else { return }
      for i in self.teams.indices { self.teams[i].snow = self.teams[i].snow.map { max(0, $0 - 1) } }
      self.players.forEach { $0.contentView?.needsDisplay = true }
      self.scene.needsDisplay = true
    }
  }
  func cooperate(_ ai: Int) {
    guard visible else { return }
    teams[ai].cooperate()
    if ai == id {
      lastCare = now
      scene.needsDisplay = true
      animate()
    }
  }
  func configureReturn() {
    guard CGPreflightListenEventAccess() else {
      _ = CGRequestListenEventAccess()
      notice = L("Autorise le suivi des entrées, puis reclique.")
      update()
      return
    }
    prefs.set(true, forKey: "returnHealing")
    startReturn()
  }
  func startReturn() {
    guard returnMonitor == nil, visible, detected, prefs.bool(forKey: "returnHealing"),
      CGPreflightListenEventAccess()
    else { return }
    returnMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self, [36, 76].contains(event.keyCode), !event.isARepeat,
        event.modifierFlags.intersection([.shift, .option, .control]).isEmpty,
        let name = NSWorkspace.shared.frontmostApplication?.localizedName?.lowercased(),
        let ai = names.firstIndex(where: { name.contains($0.lowercased()) })
      else { return }
      tallyCare(self.teams[ai], visible: self.visible)
      self.cooperate(ai)
    }
  }
  func stopReturn() {
    if let monitor = returnMonitor {
      NSEvent.removeMonitor(monitor)
      returnMonitor = nil
    }
  }
}
