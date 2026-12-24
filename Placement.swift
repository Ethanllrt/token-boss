import Cocoa

// Window coordinates are bottom-up. Keep sprite centers in top-down stage coordinates.
final class FloatPanel: NSPanel {
  // The self-test runs real windows: keep them invisible on the user's screen.
  override func orderFrontRegardless() {
    if testing { alphaValue = 0 }
    super.orderFrontRegardless()
  }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}
// Invisible margin above the sprite: the Santa hat, jumps and the snow mound never touch the window edge.
let playerPad = 26.0
let sizeRange = 0.5...1.6
var zoom: Double {
  let saved = prefs.double(forKey: "size")
  return saved == 0 ? 1 : clamp(saved, sizeRange.lowerBound, sizeRange.upperBound)
}
final class Player: NSView {
  let index: Int
  var start = NSPoint.zero, origin = NSPoint.zero
  init(_ i: Int) {
    index = i
    super.init(frame: .init(x: 0, y: 0, width: 84, height: (i == 0 ? 94 : 106) + playerPad))
  }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  // The invisible margin above the sprite lets clicks through.
  override func hitTest(_ point: NSPoint) -> NSView? {
    NSRect(x: 0, y: playerPad, width: bounds.width, height: bounds.height - playerPad).contains(convert(point, from: superview)) ? self : nil
  }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
  override func mouseDown(with event: NSEvent) {
    start = window!.convertPoint(toScreen: event.locationInWindow)
    origin = b.points[index]
    window?.orderFrontRegardless()
    pressed = true
  }
  var pressed = false
  func cancelPress() {
    pressed = false
    if b.drag == index {
      b.drag = nil
      NSCursor.pop()
    }
  }
  override func mouseDragged(with event: NSEvent) {
    guard pressed else { return }
    let m = window!.convertPoint(toScreen: event.locationInWindow)
    if b.drag != index {
      guard hypot(m.x - start.x, m.y - start.y) >= 5 else { return }
      b.drag = index
      b.glide[index] = nil
      b.traps[index] = nil
      NSCursor.closedHand.push()
    }
    b.move(index, NSPoint(x: origin.x + m.x - start.x, y: origin.y - m.y + start.y), false)
  }
  override func mouseUp(with event: NSEvent) {
    guard pressed else { return }
    mouseDragged(with: event)
    let moved = b.drag == index
    cancelPress()
    guard moved else {
      b.hit(target: index)
      return
    }
    b.move(index, b.points[index], true)
    b.storePlacement()
  }
  override func draw(_ dirtyRect: NSRect) {
    NSColor.black.withAlphaComponent(0.012).setFill()
    bounds.fill(using: .copy)
    let pos = b.shown(index), cy = bounds.midY + playerPad / 2
    let s = zoom
    let squash: Double = max(0, 1 - (now - b.landed[index]) / 0.25)
    if squash > 0 {
      let g = NSGraphicsContext.current!.cgContext
      g.translateBy(x: bounds.midX, y: cy + (index == 0 ? 31 : 43))
      g.scaleBy(x: 1 + 0.15 * squash, y: 1 - 0.18 * squash)
      g.translateBy(x: -bounds.midX, y: -(cy + (index == 0 ? 31 : 43)))
    }
    let boosted = b.turbo && b.turboTarget == index
    let pose = spritePose(
      NSPoint(x: pos.x / s, y: (pos.y - b.topInset) / s), (b.floorY - b.topInset) / s, b.drag == index)
    let trap = b.trapAge(index), waiting = trap == nil && b.traps[index].map { now < $0 } == true
    // Wide awake while it arrives.
    let asleep = b.asleep && b.glide[index] == nil && b.traps[index] == nil && now - b.landed[index] > 0.5
    func character(_ stance: Pose) {
      sprite(
        index, b.id, NSPoint(x: bounds.midX, y: cy), b.points[1 - index].x >= pos.x, stance,
        boosted ? now * 3 : now, (now - b.when) * b.pace, b.combo, asleep,
        b.activity == "work" || boosted, reverse: b.reverse)
    }
    if waiting { return }
    if let age = trap {
      let g = NSGraphicsContext.current!.cgContext
      let feet: Double = index == 0 ? 31 : 43, floor: Double = feet - (pose == .seat ? 13 : 0)
      let rise: Double = Trappe.rise(age, index == 0 ? 72 : 108, christmas ? 12 : 16).rounded()
      g.saveGState()
      g.translateBy(x: bounds.midX.rounded(), y: cy.rounded())
      hatch(floor, Trappe.lift(age), Trappe.width(age))
      g.restoreGState()
      if age >= Trappe.open && age < Trappe.land {
        g.saveGState()
        // Still in the hole: nothing shows below its front edge.
        if age < (Trappe.open + Trappe.land) / 2 { 
          let back = cy.rounded() + floor - 11
          g.clip(to: [CGRect(x: 0, y: 0, width: bounds.width, height: back), CGRect(x: bounds.midX - 28, y: back, width: 56, height: 11)])
        }
        g.translateBy(x: 0, y: -rise)
        character(.held)
        g.restoreGState()
      }
      if age >= Trappe.land { character(pose) }
      if age < Trappe.land {
        g.saveGState()
        g.translateBy(x: bounds.midX.rounded(), y: cy.rounded())
        hatchLip(floor, Trappe.width(age))
        g.restoreGState()
      }
    } else {
      // Someone jumps out of the floor next to you: a start.
      if index == 1, let age = b.trapAge(0), age > Trappe.open {
        NSGraphicsContext.current!.cgContext.translateBy(x: 0, y: -(sin(clamp((age - Trappe.open) / 0.3, 0, 1) * .pi) * 2).rounded() * 3)
      }
      character(b.glide[index].map { $0.start <= now } == true ? .held : pose)
    }
    if asleep && index == 0 { snore(bounds.midX + 27, cy - 25) }
    if boosted {
      // The badge hops and blinks while the boost lasts.
      let beat = now * 16
      label(
        L("⚡ TURBO"), bounds.midX + sin(beat * 0.7) * 4, 3 + playerPad + abs(sin(beat)) * -3 + 2, 11,
        Int(beat / 2) % 2 == 0 ? gold : paper, true, true)
      for k in 0..<3 {
        box(4 + Double(k) * 3, 30 + playerPad + Double(k) * 17 + sin(beat + Double(k)) * 3, 11 - Double(k), 2, gold)
      }
    }
  }
}
extension Boss {
  var asleep: Bool { now - when > 40 && activity.isEmpty && !facteur.tendue }
  func makePlayers() {
    for i in 0...1 {
      let view = Player(i)
      let win = FloatPanel(
        contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
        defer: false)
      win.isOpaque = false
      win.backgroundColor = .clear
      win.hasShadow = false
      win.level = .floating
      win.hidesOnDeactivate = false
      win.collectionBehavior = panel.collectionBehavior
      win.contentView = view
      win.isMovable = false
      players.append(win)
    }
    resizePlayers()
  }
  // Same drawing, scaled: the window grows, the view keeps its own coordinates.
  func resizePlayers() {
    for (i, win) in players.enumerated() {
      let base = NSSize(width: 84, height: (i == 0 ? 94 : 106) + playerPad)
      win.setContentSize(.init(width: base.width * zoom, height: base.height * zoom))
      win.contentView?.setBoundsSize(base)
      win.contentView?.needsDisplay = true
    }
  }
  func setSize(_ value: Double) {
    let grounded = (0...1).map { abs(points[$0].y + foot($0) - floorY) < 37 }
    prefs.set(value, forKey: "size")
    resizePlayers()
    for i in 0...1 {
      var p = points[i]
      if grounded[i] { p.y = floorY - foot(i) }
      move(i, p, true)
    }
    storePlacement()
  }
  var display: NSScreen { NSScreen.screens.first(where: { $0.frame == area }) ?? selectedScreen }
  var topInset: Double { following ? 0 : area.maxY - display.visibleFrame.maxY }
  var floorY: Double {
    if following { return area.height }
    let options = NSApp.currentSystemPresentationOptions
    if options.contains(.hideDock) || options.contains(.autoHideDock)
      || options.contains(.fullScreen)
    {
      return area.height
    }
    return area.maxY - display.visibleFrame.minY
  }
  func foot(_ i: Int) -> Double { (i == 0 ? 37 : 49) * zoom }
  func dockAtBottom() {
    visible = true
    for i in 0...1 { points[i].y = floorY - foot(i) }
    for i in 0...1 { move(i, points[i], true) }
    layoutPlayers()
    storePlacement()
    update()
  }
  @objc func refreshSpace() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
      self?.followWindow()
      self?.scheduleFollow()
    }
  }
  func storePlacement() {
    if following {
      let anchors: [Double] = points.enumerated().flatMap { i, p -> [Double] in
        [p.x / area.width, p.y / (area.height - foot(i))]
      }
      prefs.set(anchors, forKey: "anchors." + ias[placementID ?? id].nom)
      return
    }
    prefs.set(points.flatMap { [$0.x, $0.y] }, forKey: "duo")
    prefs.set(
      points.enumerated().map { abs($0.element.y + foot($0.offset) - floorY) < 2 },
      forKey: "floorPins")

    if let display = NSScreen.screens.first(where: { $0.frame == area }) {
      prefs.set(display.localizedName, forKey: "display")
    }
  }
  @objc func restore() {
    if following {
      followWindow()
      return
    }
    let display =
      NSScreen.screens.first(where: { $0.localizedName == prefs.string(forKey: "display") })
      ?? selectedScreen
    area = display.frame
    if let p = prefs.array(forKey: "duo") as? [Double], p.count == 4 {
      let pins = prefs.array(forKey: "floorPins") as? [Bool]
      points = (0...1).map { i in
        let old = p[2 * i + 1]
        let stick = pins?.count == 2 ? pins![i] : old >= display.visibleFrame.height - 82
        let converted = old + (pins == nil ? area.maxY - display.visibleFrame.maxY : 0)
        return bounded(.init(x: p[2 * i], y: stick ? floorY - foot(i) : converted), i)
      }
      if pins == nil { storePlacement() }
      move(1, points[1], true)
    } else {
      place()
    }
  }
  @objc func place() {
    area = selectedScreen.frame
    points = [
      .init(x: area.width - 355, y: floorY - foot(0)),
      .init(x: area.width - 65, y: floorY - foot(1)),
    ]
    layoutPlayers()
    storePlacement()
  }
  // Lowest center for a character: on top of the shortcut bar when it is over it.
  func lowest(_ x: Double, _ i: Int) -> Double {
    let overBar = showHints && !hint.dismissed && x + 42 * zoom > area.width - 272
    return overBar
      ? min(area.height - foot(i), floorY - 20 - (i == 0 ? 47 : 53) * zoom) : area.height - foot(i)
  }
  // The bar appeared or left: whoever stands there steps up or drops down, with a small motion.
  func settle(_ change: () -> Void) {
    let resting = (0...1).map { abs(points[$0].y - min(lowest(points[$0].x, $0), floorY - foot($0))) < 2 }
    let before = players.map(\.frame)
    change()
    for i in 0...1 {
      var p = points[i]
      if resting[i] { p.y = floorY - foot(i) }
      points[i] = bounded(p, i)
    }
    layoutPlayers()
    storePlacement()
    for (i, win) in players.enumerated() where win.frame != before[i] {
      let after = win.frame
      win.setFrame(before[i], display: false)
      NSAnimationContext.runAnimationGroup { motion in
        motion.duration = testing ? 0 : 0.28
        motion.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 1.3, 0.5, 1)
        win.animator().setFrame(after, display: true)
      }
    }
  }
  func bounded(_ p: NSPoint, _ i: Int) -> NSPoint {
    let hat: Double = christmas ? 26 : 0  // the bonnet needs room above the head
    let top = max((52 + hat) * zoom, topInset + (44 + hat) * zoom)
    return NSPoint(
      x: round(clamp(p.x, 38 * zoom, area.width - 38 * zoom)), y: round(clamp(p.y, top, lowest(p.x, i))))
  }
  func move(_ i: Int, _ new: NSPoint, _ finish: Bool) {
    var p = bounded(new, i)
    let before = points[i]
    if !finish && p.y < before.y - 3 { liftUntil[i] = now + 0.2 }  // being carried up: rockets
    if finish && abs(p.y + foot(i) - floorY) < 37 { p.y = floorY - foot(i) }
    let other = points[1 - i]
    if finish && abs(p.x - other.x) < 82 * zoom && abs(p.y - other.y) < 98 * zoom {
      let sign = p.x >= other.x ? 1.0 : -1.0
      p.x = other.x + sign * 90 * zoom
      if p.x < 42 * zoom || p.x > area.width - 42 * zoom { p.x = other.x - sign * 90 * zoom }
    }
    points[i] = bounded(p, i)
    layoutPlayers()
  }
  func layoutPlayers() {
    hint.position(area, floorY)
    for i in 0...1 {
      let win = players[i]
      win.setFrameOrigin(
        .init(
          x: area.minX + shown(i).x - win.frame.width / 2,
          y: area.maxY - shown(i).y - win.frame.height / 2 + playerPad * zoom / 2))
      win.contentView?.needsDisplay = true
    }
    let a = shown(0)
    let d = shown(1)
    let extent = NSRect(
      x: min(a.x, d.x) - 330 * zoom, y: min(a.y, d.y) - 155 * zoom,
      width: abs(a.x - d.x) + 660 * zoom, height: abs(a.y - d.y) + 310 * zoom
    ).intersection(.init(origin: .zero, size: area.size))
    offset = extent.origin
    panel.setFrame(
      .init(
        x: area.minX + extent.minX, y: area.maxY - extent.maxY, width: extent.width,
        height: extent.height), display: false)
    scene.needsDisplay = true
  }
}
