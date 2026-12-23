import Cocoa
import CoreGraphics

struct Team {
  var energy = [6, 6]
  // What is stuck on each one: every hit adds some, even once the life is at zero; care and life steal take it off.
  var tas = [Tas(), Tas()]
  var jets = [(cible: Int, tache: Tache, combien: Int)]()  // the last throws, until their bits are gone
  var coups = 0
  static let snowMax = Tas.max
  var trust = 4
  // How many hits each one still carries.
  var snow: [Int] {
    get { tas.map(\.taches.count) }
    set {
      for i in 0...1 {
        tas[i].retirer(tas[i].taches.count - newValue[i])
        while tas[i].taches.count < min(newValue[i], Team.snowMax) { tas[i].ajouter(Tache(objet: monLancer.id, graine: tas[i].taches.count * 7 + 1)) }
      }
    }
  }
  init(energy: [Int] = [6, 6], trust: Int = 4) { (self.energy, self.trust) = (energy, trust) }
  // Life steal: whoever lands the hit takes back what the other one loses.
  mutating func strike(_ member: Int, _ objet: Lancer = monLancer) {
    if energy[member] > 0 {
      energy[1 - member] = min(6, energy[1 - member] + 1)
      tas[1 - member].retirer(2)
    }
    coups += 1
    let tache = Tache(objet: objet.id, graine: coups, depart: now, touche: now + objet.impact / b.pace)
    tas[member].ajouter(tache)
    jets.removeAll { now - $0.tache.touche > 1.6 }
    jets.append((member, tache, Int(22 / b.pace)))  // a fast streak: fewer bits each, or nobody is seen any more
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
  // It all leaves by itself once the hits stop: a timer that only runs while someone is covered (battery).
  func startMelt() {
    guard meltTimer == nil, !testing else { return }
    meltTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] timer in
      guard let self, self.visible, self.melt() else {
        timer.invalidate()
        self?.meltTimer = nil
        return
      }
    }
  }
  // One step; false once everybody is clean.
  func melt() -> Bool {
    guard teams.contains(where: { $0.tas.contains { !$0.vide } }) else { return false }
    guard now - when > 1.8 else { return true }
    if now - melted >= 0.28 {
      melted = now
      for i in teams.indices { for k in 0...1 where !teams[i].tas[k].taches.isEmpty { teams[i].tas[k].retirer(1) } }
    }
    for k in 0...1 where players.count > k { players[k].contentView?.needsDisplay = true }
    if pop.isShown { demo.needsDisplay = true }
    return true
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
        let ai = knownAI(name)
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
