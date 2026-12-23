import Cocoa

// The boss: the orange pixel critter with a gold crown. Menu bar and app icon share these rows.
let bossRows = [
  "  y    y    y  ",
  "  yy  yyy  yy  ",
  "  yyyyyyyyyyy  ",
  "  yYYYYYYYYYy  ",
  " ooooooooooooo ",
  " oLLLLLLLLLLLo ",
  " oLooooooooooo ",
  "oooo##ooo##oooo",
  "oooo##ooo##oooo",
  " ooooooooooooo ",
  " ooooo###ooooo ",
  " ddddddddddddd ",
  "  oo oo oo oo  ",
  "  dd dd dd dd  ",
]
let bossPalette: [Character: Int] = [
  "y": gold, "Y": 0xe0981f, "o": 0xff895d, "L": 0xffab87, "d": 0xcb5039, "#": ink,
]

func menuIcon(mic: Bool, awake: Bool) -> NSImage {
  let image = NSImage(size: NSSize(width: 22, height: 18), flipped: true) { _ in
    pixel(bossRows, 2, 2, 1, bossPalette)
    if mic { box(17, 12, 5, 5, 0x53ebc1, 2.5) }
    if awake { pixel(["###", " # ", "###"], 17.5, 1, 1.4, ["#": lime]) }
    return true
  }
  image.isTemplate = false
  return image
}

func appIcon() {
  box(40, 40, 432, 432, ink, 100)
  box(52, 52, 408, 408, 0x30193c, 90)
  for x in stride(from: 88.0, to: 430, by: 32) {
    for y in stride(from: 88.0, to: 430, by: 32) { box(x, y, 6, 6, 0x593060) }
  }
  for (x, y) in [(96.0, 120.0), (396, 100), (408, 300), (84, 320)] {
    pixel([" # ", "###", " # "], x, y, 9, ["#": lime])
  }
  box(128, 408, 256, 14, 0x0d0a14, 7)
  pixel(bossRows, 106, 126, 20, bossPalette)
}

extension Boss {
  func refreshIcon() {
    guard let button = status?.button else { return }
    let badge = monitor.badge
    button.attributedTitle = NSAttributedString(
      string: badge.text,
      attributes: [.foregroundColor: c(badge.color), .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold)])
    button.imagePosition = .imageLeft
    button.image = menuIcon(mic: listening, awake: awakeEnd != nil)
    button.toolTip = (listening ? L("Token Boss · Micro ON") : L("Token Boss · Micro OFF")) + (awakeEnd != nil ? " · " + L("Éveillé") : "")
  }
}
