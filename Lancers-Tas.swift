import Cocoa

// What stays on whoever was hit. One Tache per hit: its seed decides which bits stick and where, so nothing moves
// between two frames, and the last one in is the first one out.
struct Tache {
  let objet: String, graine: Int
  var depart = 0.0, touche = 0.0  // when it was thrown, when it lands
}
struct Tas {
  static let max = 30
  var taches = [Tache]()
  var partis = [(tache: Tache, rang: Int, quand: Double)]()  // on their way out, still drawn for a moment
  static let sortie = 0.8
  mutating func ajouter(_ tache: Tache) { if taches.count < Tas.max { taches.append(tache) } }
  mutating func retirer(_ n: Int) {
    partis.removeAll { now - $0.quand > Tas.sortie }
    for _ in 0..<Swift.max(0, min(n, taches.count)) { partis.append((taches.removeLast(), taches.count, now)) }
  }
  var visibles: [Tache] { taches.filter { $0.touche <= now } }
  var vide: Bool { taches.isEmpty && !partis.contains { now - $0.quand < Tas.sortie } }
}

// The shape of a character on its own pixel grid, read from its real drawing: any mascot or hair works, and nothing
// is ever stuck in the empty space next to it.
struct Silhouette {
  let u, x0, y0: Double  // size of a square, corner of the grid
  let w = 26, h = 36
  let human, curled: Bool
  var plein = [Bool]()
  var ancres = [Int]()  // where something may stick, from top to bottom
  func at(_ x: Double, _ y: Double) -> (Int, Int) { (Int(((x - x0) / u).rounded(.down)), Int(((y - y0) / u).rounded(.down))) }
  func x(_ i: Int) -> Double { x0 + Double(i) * u }
  func y(_ j: Int) -> Double { y0 + Double(j) * u }
  func corps(_ i: Int, _ j: Int) -> Bool { i >= 0 && j >= 0 && i < w && j < h && plein[j * w + i] }
  // On the body, or one square off its edge: still touching it.
  func tient(_ i: Int, _ j: Int) -> Bool { corps(i, j) || corps(i - 1, j) || corps(i + 1, j) || corps(i, j - 1) || corps(i, j + 1) }

  init(_ index: Int, _ id: Int, curled: Bool) {
    human = index == 1
    self.curled = curled
    (u, x0, y0) = human ? (3, -38, -66) : (4, -50, -81)
    let side = 160, mid = 90.0
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: side * 4, bitsPerPixel: 32)!
    NSGraphicsContext.saveGraphicsState()
    let g = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)
    g.translateBy(x: 0, y: Double(side))
    g.scaleBy(x: 1, y: -1)
    if curled {
      g.translateBy(x: mid, y: mid)
      curledEthan(false)
    } else {
      let kept = (b.teams[id], b.lastCare)
      (b.teams[id], b.lastCare) = (Team(), -100)
      sprite(index, id, NSPoint(x: mid, y: mid), true, .ground, -Double(index) / 4, 10, 0, false, false, muted: false, tas: [])
      (b.teams[id], b.lastCare) = kept
    }
    NSGraphicsContext.restoreGraphicsState()
    let feet = human ? 40.0 : 28.0, reach = 24.0, low = curled ? 34.0 : human ? 22 : 10
    plein = (0..<w * h).map { k in
      let px = x(k % w) + u / 2, py = y(k / w) + u / 2
      guard py < feet, let data = rep.bitmapData else { return false }
      return data[(Int(mid + py) * side + Int(mid + px)) * 4 + 3] > 128
    }
    ancres = plein.indices.filter { plein[$0] && abs(x($0 % w) + u / 2) <= reach && y($0 / w) < low }
  }
}
private var silhouettes = [String: Silhouette]()
func silhouette(_ index: Int, _ id: Int, curled: Bool) -> Silhouette {
  let key = "\(index) \(index == 1 ? hair.hashValue ^ jacket.hashValue : id) \(curled) \(christmas)"
  if let found = silhouettes[key] { return found }
  if silhouettes.count > 24 { silhouettes = [:] }
  let made = Silhouette(index, id, curled: curled)
  silhouettes[key] = made
  return made
}

// Where one hit's bits stick: the first ones anywhere, more towards the top, then only on the head once the heap grows.
private let collants = 9
private func endroits(_ tache: Tache, _ rang: Int, _ s: Silhouette) -> [(piece: Grille, i: Int, j: Int)] {
  let d = dessinDe(lancer(tache.objet)), signe = tache.graine % 5 == 1 && rang < collants
  guard !s.ancres.isEmpty else { return [] }
  var r = Hasard(tache.graine, 7)
  return (0..<(rang < 4 ? 2 : 1)).map { n in
    let first = n == 0
    let piece = signe ? d.morceaux[first ? 0 : 1 % d.morceaux.count] : r.parmi(d.morceaux)
    let spread = rang < collants && first ? 1.0 : 0.4
    var spot = s.ancres[min(s.ancres.count - 1, Int(pow(r.next(), 1.4) * spread * Double(s.ancres.count)))]
    if signe && first && !s.curled {  // the lettuce over the eye
      let eye = s.at(s.human ? 13 : 14, s.human ? -14 : -9)
      spot = eye.1 * s.w + eye.0
    }
    return (piece, spot % s.w - piece[0].count / 2, spot / s.w - piece.count / 2)
  }
}
private var composes = [String: Grille]()
// Everything one character carries, square by square. Rebuilt only when a hit lands or something falls off.
func composer(_ taches: [Tache], _ s: Silhouette, _ key: String) -> Grille {
  if let found = composes[key] { return found }
  if composes.count > 24 { composes = [:] }
  var out = Array(repeating: Array(repeating: -1, count: s.w), count: s.h)
  // One eye always looks out until the heap reaches it.
  let eyeA = s.at(s.human ? -20 : -17, s.human ? -18 : -11), eyeB = s.at(s.human ? -6 : -8, s.human ? -9 : 4)
  func eye(_ i: Int, _ j: Int) -> Bool { !s.curled && i >= eyeA.0 && i <= eyeB.0 && j >= eyeA.1 && j <= eyeB.1 }
  func put(_ i: Int, _ j: Int, _ color: Int) { if color >= 0 && s.tient(i, j) && !eye(i, j) && j >= 0 && j < s.h && i >= 0 && i < s.w { out[j][i] = color } }

  // The whip leaves plasters, then bandages, up to a mummy.
  let coups = taches.filter { $0.objet == "fouet" }, nourriture = taches.filter { $0.objet != "fouet" }
  if coups.count > 5 {
    var rows = Array(Set(s.ancres.map { $0 / s.w })).sorted()
    var r = Hasard(3)
    for k in rows.indices.dropFirst() { rows.swapAt(k, Int(r.next() * Double(k + 1))) }
    for (n, j) in rows.prefix(rows.count * (coups.count - 5) / (Tas.max - 5)).enumerated() {
      for i in 0..<s.w where s.corps(i, j) && abs(s.x(i) + s.u / 2) < 28 {
        put(i, j, (i + n * 3) % 7 == 0 ? 0xc9b99a : j % 2 == 0 ? 0xf7ecd6 : 0xe4d5b7)
      }
    }
  }
  for (n, t) in coups.prefix(6).enumerated() {
    guard let spot = endroits(t, n, s).first else { continue }
    let slant = t.graine % 2 == 0 ? 1 : -1
    for k in -2...2 {
      let j = spot.j + 1 + (k * slant + 2) / 2, i = spot.i + 1 + k
      put(i, j, k == 0 ? 0xfff0dc : 0xf2b58c)
      put(i, j + 1, k == 0 ? 0xf7dcc0 : 0xd98f66)
    }
  }

  for (n, t) in nourriture.enumerated() where n < collants || n % 4 == 0 {
    var r = Hasard(t.graine, 8)
    for spot in endroits(t, n, s).reversed() {
      if let color = dessinDe(lancer(t.objet)).coule, r.next() < 0.75 {  // runs down from under the bit
        let i = spot.i + Int(r.next() * Double(spot.piece[0].count)), long = 2 + Int(r.next() * 4)
        for k in 0..<long where s.corps(i, spot.j + spot.piece.count + k) { put(i, spot.j + spot.piece.count + k, k == long - 1 ? sombre(color) : color) }
      }
      for (dj, row) in spot.piece.enumerated() { for (di, color) in row.enumerated() { put(spot.i + di, spot.j + dj, color) } }
    }
  }
  composes[key] = out
  return out
}
// The heap, flat on the ground: it starts at the feet and climbs up to the eyes. Oldest hits at the bottom.
func monceau(_ taches: [Tache], _ s: Silhouette, _ bas: Bool, _ key: String) -> Grille {
  if let found = composes[key] { return found }
  var out = Array(repeating: Array(repeating: -1, count: s.w), count: s.h)
  let nourriture = taches.filter { $0.objet != "fouet" }
  let level = clamp(Double(nourriture.count - 4) / Double(Tas.max - 4), 0, 1)
  if level > 0 {
    let bottom = s.human ? 42.0 : 28.0, top = s.curled ? 2.0 : s.human ? (bas ? 2 : -8) : bas ? 2 : -2
    let j1 = s.at(0, bottom - 1).1, j0 = min(j1 - 1, s.at(0, bottom - (bottom - top) * level).1), wide = (s.human ? 36.0 : 38.0) * (0.6 + 0.4 * level)
    var r = Hasard(nourriture[0].graine, 5)
    let bumps = (0..<s.w).map { _ in Int(r.next() * 2) }
    var pile = [(Int, Int)]()
    for i in 0..<s.w {
      let x = (s.x(i) + s.u / 2) / wide
      guard abs(x) < 1 else { continue }
      let start = j1 - Int((Double(j1 - j0) * (1 - x * x).squareRoot()).rounded()) + bumps[i]
      guard start <= j1 else { continue }
      for j in start...j1 { pile.append((i, j)) }
    }
    let inside = Set(pile.map { $0.1 * s.w + $0.0 })
    func layer(_ j: Int) -> Int { Int(Double(j1 - j) / Double(j1 - j0 + 1) * Double(nourriture.count)) }
    for (i, j) in pile {
      var q = Hasard(j * s.w + i, 11)
      let t = nourriture[min(nourriture.count - 1, max(0, layer(j) + Int(q.entre(-3, 3))))]
      out[j][i] = sombre(q.parmi(dessinDe(lancer(t.objet)).miettes), 0.86)
    }
    for (n, t) in nourriture.enumerated() {
      var q = Hasard(t.graine, 12)
      let piece = q.parmi(dessinDe(lancer(t.objet)).morceaux)
      let j = j1 - Int(Double(n) / Double(nourriture.count) * Double(j1 - j0 + 1)) - piece.count / 2
      let i = s.w / 2 + Int(q.entre(-wide, wide) / s.u) - piece[0].count / 2
      for (dj, row) in piece.enumerated() {
        for (di, color) in row.enumerated() where color >= 0 && i + di >= 0 && i + di < s.w && inside.contains((j + dj) * s.w + i + di) {
          out[j + dj][i + di] = color
        }
      }
    }
    // Shaded on the right, where the light does not reach.
    for (i, j) in pile where !inside.contains(j * s.w + i + 1) || i == s.w - 1 { out[j][i] = sombre(out[j][i]) }
  }
  composes[key] = out
  return out
}

// Called by sprite(), in the character's own coordinates; `sol` is the same before it leaned or crouched. `tas` replaces
// the team's own pile (fight, tests).
func couvrir(_ index: Int, _ id: Int, _ tas: [Tache]?, _ sol: CGAffineTransform, bas: Bool, curled: Bool = false) {
  let mien = b.teams[id].tas[index], taches = tas ?? mien.visibles
  let leaving = tas == nil ? mien.partis.filter { now - $0.quand < Tas.sortie } : []
  guard !taches.isEmpty || !leaving.isEmpty else { return }
  let s = silhouette(index, id, curled: curled)
  if !taches.isEmpty {
    let key = "\(index) \(index == 1 ? hair.hashValue ^ jacket.hashValue : id) \(curled) \(christmas) " + taches.map { "\($0.objet)\($0.graine)" }.joined(separator: " ")
    peindre(composer(taches, s, key), s.x0, s.y0, s.u)
    let g = NSGraphicsContext.current!.cgContext
    g.saveGState()
    g.concatenate(sol.concatenating(g.ctm.inverted()))
    peindre(monceau(taches, s, bas, "tas \(bas) " + key), s.x0, s.y0, s.u)
    g.restoreGState()
  }
  for (tache, rang, quand) in leaving { for spot in endroits(tache, rang, s) { partir(tache, spot, now - quand, s) } }
}
// One bit on its way out.
private func partir(_ tache: Tache, _ spot: (piece: Grille, i: Int, j: Int), _ age: Double, _ s: Silhouette) {
  let d = dessinDe(lancer(tache.objet)), k = age / Tas.sortie, sol = s.human ? 42.0 : 28.0
  func snap(_ v: Double) -> Double { (v / s.u).rounded() * s.u }
  let x = s.x(spot.i), y = s.y(spot.j), high = Double(spot.piece.count) * s.u
  let fade = min(1, (1 - k) * 2.5)
  func fall(_ g: Double) -> Double { snap(min(sol - high, y + g * age * age)) }
  switch d.depart {
  case .tombe: peindre(spot.piece, x, fall(420), s.u, fade)
  case .goutte, .fond:
    if d.depart == .goutte { peindre(spot.piece, x, fall(230), s.u, fade) } else { peindre(Array(spot.piece.suffix(max(1, Int(Double(spot.piece.count) * (1 - k * 1.6))))), x, y + high * min(0.7, k), s.u, fade) }
    for n in 0..<2 {
      let drop = min(sol - 2 * s.u, y + high + (90 + Double(n) * 60) * age * age * 2)
      box(x + Double(1 + n * 2) * s.u, snap(drop), s.u, s.u * (n == 0 ? 2 : 1), d.coule ?? d.accent, 0, fade)
    }
  case .evapore:
    var r = Hasard(tache.graine, 21)
    for n in 0..<4 {
      let size = n == 0 ? s.u * 2 : s.u, side = Double(n) * s.u + sin(age * 7 + Double(n) * 2) * 3
      box(x + snap(side), snap(y - age * r.entre(24, 60)), size, size, n % 2 == 0 ? 0xffe9cf : 0xcdefff, 0, fade * 0.9)
    }
  }
}
