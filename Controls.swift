import AVFoundation
import Carbon
import Cocoa

// Resolve the printed letter, not the physical US position (especially M on AZERTY).
func keyCode(_ letter: String, _ fallback: Int) -> Int {
  guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
    let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
  else { return fallback }
  let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
  guard let bytes = CFDataGetBytePtr(data) else { return fallback }
  return bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
    for code in 0..<128 {
      var dead: UInt32 = 0
      var len = 0
      var chars = [UniChar](repeating: 0, count: 8)
      let result = UCKeyTranslate(
        layout, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
        OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 8, &len, &chars)
      if result == noErr && len == 1
        && String(utf16CodeUnits: chars, count: len).lowercased() == letter
      {
        return code
      }
    }
    return fallback
  }
}
let bindings = [
  ("b", kVK_ANSI_B), ("x", kVK_ANSI_X), ("m", kVK_ANSI_M), ("t", kVK_ANSI_T), ("s", kVK_ANSI_S),
]
extension Boss {
  @objc func bindKeys() {
    refs.forEach { UnregisterEventHotKey($0) }
    refs.removeAll()
    guard shortcutsOn else { return }
    for (i, pair) in bindings.enumerated() {
      let key = keyCode(pair.0, pair.1)
      var ref: EventHotKeyRef?
      if RegisterEventHotKey(
        UInt32(key), UInt32(controlKey | optionKey),
        EventHotKeyID(signature: 0x5442_4f53, id: UInt32(i + 1)), GetApplicationEventTarget(), 0,
        &ref) == noErr, let r = ref
      {
        refs.append(r)
      } else {
        notice = "Raccourci ⌃⌥" + pair.0.uppercased() + " déjà utilisé."
      }
    }
  }
  func command(_ id: UInt32) {
    switch id {
    case 1: hideShow()
    case 2: hit()
    case 3: micro()
    case 4: toggle()
    case 5: toggleSound()
    case 6: activeFight?.leave()
    default: break
    }
  }
  func toggleSound() {
    sound.toggle()
    if !sound { fx?.stop() }
    if !CommandLine.arguments.contains("--test") { prefs.set(sound, forKey: "sound") }
    update()
  }
  func playEffect() {
    guard sound else { return }
    let snow = throwMode == 1
    fx = snow ? (reverse ? snowReverseFX : snowFX) : (reverse ? reverseFX : normalFX)
    fx?.currentTime = 0
    fx?.volume = testing ? 0 : 1
    if fx?.play() == true { muteUntil = now + (snow ? 0.7 : 0.29) }
  }
  func micIssue(_ message: String) {
    stop()
    notice = message
    update()
    if !pop.isShown { toggle() }
  }
}
// Two short, synthesized arcade sounds. No files or speaker volume changes.
func effectData(_ reverse: Bool, snow: Bool = false) -> Data {
  var data = Data()
  func tag(_ s: String) { data.append(contentsOf: s.utf8) }
  func number<T: FixedWidthInteger>(_ x: T) {
    var v = x.littleEndian
    withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
  }
  let rate = 24000
  let n = snow ? 16800 : 4080
  tag("RIFF")
  number(UInt32(36 + n * 2))
  tag("WAVEfmt ")
  number(UInt32(16))
  number(UInt16(1))
  number(UInt16(1))
  number(UInt32(rate))
  number(UInt32(rate * 2))
  number(UInt16(2))
  number(UInt16(16))
  tag("data")
  number(UInt32(n * 2))
  var seed: UInt32 = 77
  var phase = 0.0
  if snow {
    // A snowball: a soft whoosh while it flies (0.4 s), then a dull thump and a crunch of packed snow where it lands.
    var low = 0.0, grain = 0.0, soft = 0.0
    let pitch = reverse ? 1.35 : 1.0, hit = 0.4
    for i in 0..<n {
      let t = Double(i) / Double(rate)
      seed = 1_664_525 &* seed &+ 1_013_904_223
      let noise = Double(seed) / 2_147_483_648 - 1
      var sample = 0.0
      if t < hit {
        let p = t / hit
        low += (0.04 + 0.22 * sin(p * .pi) * pitch) * (noise - low)  // the filter opens and closes: fwoosh
        sample += 1.5 * low * pow(sin(p * .pi), 2) * 0.5
      } else {
        let d = t - hit
        if i % 30 == 0 { grain = Double((seed >> 8) % 100) > 62 ? 1 : 0 }  // random gate: crunchy grains
        soft += 0.18 * (noise - soft)
        sample += 0.55 * sin(2 * .pi * 95 * pitch * d) * exp(-26 * d)  // thump
        sample += 0.32 * grain * noise * exp(-16 * d)  // crunch
        sample += 0.7 * soft * exp(-30 * d)  // puff
      }
      number(Int16(clamping: Int(32767 * max(-0.95, min(0.95, sample)))))
    }
    return data
  }
  for i in 0..<n {
    let t = Double(i) / Double(rate)
    seed = 1_664_525 &* seed &+ 1_013_904_223
    let noise = Double(seed) / 2_147_483_648 - 1
    let tone = reverse ? 300 + 1400 * t : 240 + 730 * exp(-40 * t)
    phase += 2 * Double.pi * tone / Double(rate)
    let burst = exp(-85 * t) + (t > 0.016 ? 0.45 * exp(-100 * (t - 0.016)) : 0)
    let sample = 0.42 * burst * noise + 0.21 * sin(phase) * exp(-25 * t)
    number(Int16(clamping: Int(32767 * sample)))
  }
  return data
}
