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
    // The splash is heard when it lands: a faster throw skips the beginning of the whoosh.
    let vol = objet.id == "fouet" ? objet.impact : activeFight != nil ? Fight.vol : objet.impact / pace
    fx?.currentTime = objet.impact - vol
    fx?.volume = testing ? 0 : 1
    // The mic must not take our own noise for a clap, but be deaf as briefly as possible.
    if fx?.play() == true { muteUntil = now + (objet.id == "fouet" ? 0.29 : vol + 0.15) }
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
    showTab(0)  // where the message is written
  }
}
// What an object sounds like where it lands: a deep thump, a wet or dry body of noise, tiny grains, a slap.
struct Bruit {
  var coup = (de: 85.0, a: 55.0, chute: 22.0, fort: 0.6)  // the thump glides from one pitch to the other
  var corps = (clair: 0.1, fin: 0.1, chute: 28.0, fort: 0.9)  // noise, from muffled (0.05) to bright (0.8)
  var grains = (dense: 0.035, chute: 9.0, fort: 0.4, grave: 1400.0, large: 3200.0)
  var claque = 0.0, fuse = 0.0  // a flat slap; the fizz that lasts
  var bat = 0.0  // flutter in flight, in beats a second
}
let bruits: [String: Bruit] = [
  "neige": Bruit(),
  // Heavy and wet: a low thud, a squelch that closes, a few drips.
  "burger": Bruit(coup: (130, 48, 15, 0.6), corps: (0.5, 0.06, 15, 0.8), grains: (0.006, 7, 0.3, 500, 900)),
  // A stick of dry crust: a woody knock and a lot of crumbs.
  "baguette": Bruit(coup: (430, 330, 38, 0.55), corps: (0.6, 0.5, 60, 0.3), grains: (0.05, 11, 0.5, 2200, 3800), claque: 0.15),
  // Water, ice, then bubbles.
  "soda": Bruit(coup: (210, 90, 26, 0.35), corps: (0.8, 0.25, 13, 0.5), grains: (0.012, 6, 0.42, 2600, 3000), fuse: 0.09),
  "tomate": Bruit(coup: (330, 75, 24, 0.55), corps: (0.65, 0.12, 24, 0.75), grains: (0.01, 12, 0.25, 700, 1300)),
  // Flat dough: spins like a fan, then slaps.
  "pizza": Bruit(coup: (170, 90, 32, 0.45), corps: (0.35, 0.15, 30, 0.6), grains: (0.004, 9, 0.2, 600, 900), claque: 0.5, bat: 17),
  // Small and round: a drop falling into a cup.
  "sushi": Bruit(coup: (320, 780, 24, 0.8), corps: (0.3, 0.1, 45, 0.5), grains: (0.006, 14, 0.2, 900, 1200)),
  // A brittle shell: a sharp snap, then bits that keep cracking.
  "taco": Bruit(coup: (260, 150, 40, 0.55), corps: (0.8, 0.45, 40, 0.5), grains: (0.03, 8, 0.45, 1600, 3200), claque: 0.3),
  // Dense bread on a head: a hollow knock.
  "bretzel": Bruit(coup: (290, 210, 20, 0.9), corps: (0.3, 0.12, 50, 0.45), grains: (0.01, 14, 0.25, 1800, 2400), claque: 0.1),
  // China clinks, the tea splashes and hisses.
  "the": Bruit(coup: (1500, 1450, 20, 0.6), corps: (0.6, 0.15, 12, 0.5), grains: (0.007, 8, 0.3, 2400, 2800), fuse: 0.07),
  // Boing: the pitch climbs and rings.
  "ballon": Bruit(coup: (120, 440, 8, 0.85), corps: (0.2, 0.06, 40, 0.4), grains: (0.0001, 1, 0, 200, 200), claque: 0.12),
]
// Short, synthesized arcade sounds. No files or speaker volume changes. The reply (`reverse`) is higher.
func effectData(_ reverse: Bool, _ objet: Lancer) -> Data {
  let bruit = bruits[objet.id]  // nil: the lash
  var data = Data()
  func tag(_ s: String) { data.append(contentsOf: s.utf8) }
  func number<T: FixedWidthInteger>(_ x: T) {
    var v = x.littleEndian
    withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
  }
  let rate = 24000
  let n = bruit == nil ? 4080 : Int((objet.impact + 0.3) * Double(rate))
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
  if let bruit {
    // A soft whoosh while it flies, then what it is made of.
    var low = 0.0, soft = 0.0, grainAmp = 0.0, grainTone = 0.0, grainPhase = 0.0
    let pitch = reverse ? 1.3 : 1.0, hit = objet.impact
    for i in 0..<n {
      let t = Double(i) / Double(rate)
      seed = 1_664_525 &* seed &+ 1_013_904_223
      let noise = Double(seed) / 2_147_483_648 - 1
      var sample = 0.0
      if t < hit {
        let p = t / hit
        let swell = pow(sin(p * .pi), 2) * (bruit.bat > 0 ? 0.55 + 0.45 * sin(2 * .pi * bruit.bat * t) : 1)
        low += (0.03 + 0.2 * swell * pitch) * (noise - low)  // the filter opens as it passes: fwoo
        sample += 0.9 * low * swell + 0.12 * sin(2 * .pi * (180 + 160 * p) * pitch * t) * swell
      } else {
        let d = t - hit
        seed = 1_664_525 &* seed &+ 1_013_904_223
        // Each grain is a tiny ringing click; they thin out as it settles.
        if Double(seed >> 8 & 0xffff) / 65536 < bruit.grains.dense * exp(-bruit.grains.chute * d) {
          grainAmp = 0.35 + 0.4 * Double((seed >> 4) & 0xff) / 255
          grainTone = (bruit.grains.grave + bruit.grains.large * Double((seed >> 12) & 0xff) / 255) * (reverse ? 1.15 : 1)
        }
        grainAmp *= 0.9 + 0.08 * min(1, 0.03 / bruit.grains.dense)  // rarer grains ring longer
        grainPhase += 2 * .pi * grainTone / Double(rate)
        let glide = min(1, d * 8), k = bruit.corps.clair + (bruit.corps.fin - bruit.corps.clair) * glide
        soft += min(0.95, k * pitch) * (noise - soft)
        phase += 2 * .pi * (bruit.coup.de + (bruit.coup.a - bruit.coup.de) * glide) * pitch / Double(rate)
        let edge = min(1, d / 0.002)  // no click at the very start
        sample += bruit.coup.fort * sin(phase) * exp(-bruit.coup.chute * d)
        sample += bruit.corps.fort * soft * exp(-bruit.corps.chute * d) * edge
        sample += bruit.grains.fort * grainAmp * sin(grainPhase) * (0.5 + 0.5 * noise)
        sample += bruit.claque * noise * (exp(-120 * d) + (d > 0.022 ? 0.5 * exp(-140 * (d - 0.022)) : 0))
        sample += bruit.fuse * noise * exp(-5 * d) * edge
      }
      let out = min(1, Double(n - i) / 480)  // ends in silence
      number(Int16(clamping: Int(32767 * 0.95 * tanh(sample * out))))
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
