import Cocoa
import CoreAudio

func frontWindowRect(_ pid: pid_t) -> NSRect? {
  guard
    let windows = CGWindowListCopyWindowInfo(
      [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
    let top = NSScreen.screens.first?.frame.maxY
  else { return nil }
  let own = windows.filter {
    $0[kCGWindowOwnerPID as String] as? Int32 == pid && $0[kCGWindowLayer as String] as? Int == 0
  }
  func size(_ w: [String: Any]) -> CGFloat {
    let d = w[kCGWindowBounds as String] as? [String: CGFloat]
    return (d?["Width"] ?? 0) * (d?["Height"] ?? 0)
  }
  let largest = own.map(size).max() ?? 0
  for w in own where size(w) >= largest * 0.3 {
    guard let d = w[kCGWindowBounds as String] as? [String: CGFloat], let x = d["X"],
      let y = d["Y"], let width = d["Width"], let h = d["Height"], width >= 220, h >= 140
    else { continue }
    let rect = NSRect(x: x, y: top - y - h, width: width, height: h)
    guard
      let screen = NSScreen.screens.max(by: {
        $0.frame.intersection(rect).areaValue < $1.frame.intersection(rect).areaValue
      })
    else { continue }
    let visible = rect.intersection(screen.frame)
    if visible.width >= 220 && visible.height >= 140 { return visible }
  }
  return nil
}
extension CGRect { fileprivate var areaValue: CGFloat { isNull ? 0 : width * height } }
extension Boss {
  func followWindow() {
    guard !testing, visible, detected, drag == nil, aiIndex(frontApp()) != nil,
      let app = NSWorkspace.shared.frontmostApplication,
      app.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else { return }
    // Minimised or on another desktop: show nothing rather than float over the desktop.
    guard let frame = frontWindowRect(app.processIdentifier) else {
      setOnScreen(false)
      return
    }
    applyWindow(frame, id)
    setOnScreen(true)
  }
  func setOnScreen(_ show: Bool) {
    guard show != panel.isVisible else { return }
    if show {
      // Coming back after a while: they drop in from the top.
      if now - lastHidden > 20 && !testing {
        for i in 0...1 {
          let top = NSPoint(x: points[i].x, y: max(60 * zoom, topInset + 50 * zoom))
          if points[i].y > top.y + 90 * zoom { fly(i, from: top, delay: Double(i) * 0.18) }
        }
      }
      players.forEach { $0.orderFrontRegardless() }
      panel.orderFrontRegardless()
    } else {
      lastHidden = now
      (players + [panel]).forEach { $0.orderOut(nil) }
    }
    hint.display(show)
    animate()
  }
  func applyWindow(_ frame: NSRect, _ ai: Int) {
    guard frame != area || !following || placementID != ai else { return }
    placementID = ai
    let key = "anchors." + names[ai]
    let saved = (prefs.array(forKey: key) ?? prefs.array(forKey: "windowAnchors")) as? [Double]
    let anchors =
      saved?.count == 4
      ? saved!
      : [
        clamp(points[0].x / max(1, area.width), 0, 1), 1,
        clamp(points[1].x / max(1, area.width), 0, 1), 1,
      ]
    if saved == nil { prefs.set(anchors, forKey: key) }
    following = true
    let resized = area.size != frame.size, old = points
    area = frame
    points = (0...1).map { i in
      bounded(
        .init(x: anchors[i * 2] * area.width, y: anchors[i * 2 + 1] * (area.height - foot(i))), i)
    }
    move(1, points[1], true)
    // A window that changed size moves the floor: they come down by parachute or fly up on rockets.
    if resized && !testing { for i in 0...1 { fly(i, from: old[i]) } }
  }
  func scheduleFollow() {
    followJob?.cancel()
    guard visible && detected else { return }
    let job = DispatchWorkItem { [weak self] in self?.followWindow() }
    followJob = job
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: job)
  }
}

// True while any app records from the default input (dictation, voice mode). No permission needed.
// shortcut: a headset exposing one device for input and output would also count playback.
func micBusy() -> Bool {
  var device = AudioObjectID(0)
  var size = UInt32(MemoryLayout<AudioObjectID>.size)
  var address = AudioObjectPropertyAddress(
    mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal,
    mElement: kAudioObjectPropertyElementMain)
  guard
    AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr
  else { return false }
  var running = UInt32(0)
  size = UInt32(MemoryLayout<UInt32>.size)
  address.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
  return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr
    && running != 0
}

extension Boss {
  // macOS sends no permission-free event for a window resized by keyboard, menu or full screen,
  // so one cheap check per second runs while the characters are on screen.
  func startWatch() {
    guard watch == nil else { return }
    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    timer.tolerance = 0.3
    watch = timer
    RunLoop.main.add(timer, forMode: .common)
  }
  func stopWatch() {
    watch?.invalidate()
    watch = nil
    workSeconds = 0
  }
  func tick() {
    guard aiIndex(frontApp()) != nil else {
      detect()
      return
    }
    let idle = userIdle()
    // The clap microphone stops macOS from ever sleeping and drains the battery: off when you leave.
    if (mic != nil || requesting) && idle > 120 {
      stop()
      notice = "Micro coupé après 2 min sans toi."
      update()
      return
    }
    // Windows do not move while nobody touches the Mac.
    if idle < 30 { followWindow() }
    let app = NSWorkspace.shared.frontmostApplication?.localizedName?.lowercased() ?? ""
    guard teams[id].hurt, names.contains(where: { app.contains($0.lowercased()) }) else {
      workSeconds = 0
      return
    }
    let typing =
      CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 1.5
    work(typing || (mic == nil && micBusy()))
  }
  // Four seconds of typing or dictating, not necessarily in a row, heal one step.
  func work(_ working: Bool) {
    guard working else { return }
    workSeconds += 1
    if workSeconds >= 4 {
      workSeconds = 0
      cooperate(id)
    }
  }
}
