import Cocoa

final class HintView: NSView {
  override var isFlipped: Bool { true }
  override func draw(_ dirtyRect: NSRect) {
    box(0, 0, 246, 16, 0x15141c, 5, 0.69)
    let on = b.listening
    let title = on ? L("M Mic ON") : L("M Mic OFF")
    let items = [
      ("⌃⌥", 6.0), (L("B ON/OFF"), 25), (title, 72), (b.sound ? L("S Son ON") : L("S Son OFF"), 119),
      (L("X Clap"), 168), (L("T Menu"), 207),
    ]
    for (i, pair) in items.enumerated() {
      let color = (i == 2 && on) || (i == 3 && b.sound) ? 0x7fdfc7 : 0xc2bfc9
      (pair.0 as NSString).draw(
        at: NSPoint(x: pair.1, y: 2),
        withAttributes: [
          .font: police(8.5, i == 0 ? .medium : .regular),
          .foregroundColor: c(color),
        ])
      surTexte?(pair.0, NSRect(x: pair.1, y: 2, width: (pair.0 as NSString).size(withAttributes: [.font: police(8.5, .regular)]).width, height: 11))
    }
  }
}
final class Dismiss: NSView {
  override var isFlipped: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
  override func draw(_ dirtyRect: NSRect) {
    box(0, 0, 16, 16, 0x15141c, 5, 0.69)
    label("×", 8, 0, 12, 0xcac8d0, true, true)
  }
  override func mouseDown(with event: NSEvent) { b.hint.dismiss() }
}
final class Hint {
  var dismissed = false
  let text = Hint.window(HintView(frame: NSRect(x: 0, y: 0, width: 246, height: 16)), true)
  let close = Hint.window(Dismiss(frame: NSRect(x: 0, y: 0, width: 16, height: 16)), false)
  static func window(_ view: NSView, _ pass: Bool) -> NSPanel {
    let panel = FloatPanel(
      contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .floating
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    if pass { panel.ignoresMouseEvents = true }  // set to false, even the transparent pixels would take the clicks
    panel.contentView = view
    return panel
  }
  // Always bottom-right: the characters stand above it instead of pushing it around.
  func position(_ area: NSRect, _ floor: Double) {
    let y = area.maxY - floor + 3
    text.setFrameOrigin(.init(x: area.maxX - 271, y: y))
    close.setFrameOrigin(.init(x: area.maxX - 22, y: y))
  }
  func display(_ show: Bool) {
    if show && !dismissed && showHints {
      text.orderFrontRegardless()
      close.orderFrontRegardless()
      text.contentView?.needsDisplay = true
    } else {
      text.orderOut(nil)
      close.orderOut(nil)
    }
  }
  func dismiss() {
    b.settle {
      dismissed = true
      display(false)
    }
  }
}
