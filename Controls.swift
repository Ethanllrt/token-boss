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
        notice = L("Raccourci ⌃⌥{0} déjà utilisé.", pair.0.uppercased())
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
    let objet = monLancer
    fx = son(objet, reverse)
    fx?.currentTime = 0
    fx?.volume = testing ? 0 : 1
    if fx?.play() == true { muteUntil = now + (objet.id == "neige" ? 0.7 : 0.29) }
  }
  // Made the first time it is heard, then kept.
  func son(_ objet: Lancer, _ reverse: Bool) -> AVAudioPlayer? {
    let key = objet.id + (reverse ? " riposte" : "")
    if sons[key] == nil { sons[key] = try? AVAudioPlayer(data: effectData(reverse, objet)) }
    return sons[key]
  }
  func micIssue(_ message: String) {
    stop()
    notice = message
    update()
    if !pop.isShown { toggle() }
  }
}
// Two short, synthesized arcade sounds. No files or speaker volume changes.
func effectData(_ reverse: Bool, _ objet: Lancer) -> Data {
  let snow = objet.id == "neige"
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
    // A snowball: a soft whoosh while it flies (0.4 s), then a muffled "fwump" and a crunch of many tiny grains where it lands.
    var low = 0.0, soft = 0.0, grainAmp = 0.0, grainTone = 0.0, grainPhase = 0.0
    let pitch = reverse ? 1.3 : 1.0, hit = 0.4
    for i in 0..<n {
      let t = Double(i) / Double(rate)
      seed = 1_664_525 &* seed &+ 1_013_904_223
      let noise = Double(seed) / 2_147_483_648 - 1
      var sample = 0.0
      if t < hit {
        let p = t / hit
        let swell = pow(sin(p * .pi), 2)
        low += (0.03 + 0.2 * swell * pitch) * (noise - low)  // the filter opens as it passes: fwoo
        sample += 0.9 * low * swell + 0.12 * sin(2 * .pi * (180 + 160 * p) * pitch * t) * swell
      } else {
        let d = t - hit
        seed = 1_664_525 &* seed &+ 1_013_904_223
        // Each grain is a tiny ringing click; they thin out as the snow settles.
        if Double(seed >> 8 & 0xffff) / 65536 < 0.035 * exp(-9 * d) {
          grainAmp = 0.35 + 0.4 * Double((seed >> 4) & 0xff) / 255
          grainTone = 1400 + 3200 * Double((seed >> 12) & 0xff) / 255
        }
        grainAmp *= 0.9
        grainPhase += 2 * .pi * grainTone / Double(rate)
        soft += 0.1 * (noise - soft)
        sample += 0.6 * sin(2 * .pi * (85 - 30 * min(1, d * 8)) * pitch * d) * exp(-22 * d)  // fwump
        sample += 0.9 * soft * exp(-28 * d)  // muffled body
        sample += 0.4 * grainAmp * sin(grainPhase) * (0.5 + 0.5 * noise)  // crunch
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
