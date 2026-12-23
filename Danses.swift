import Cocoa

// Six short dances. Arms are two segments (upper arm, forearm) from the shoulder; `u` and `f` are their angles seen from the
// character: 0 down, π/2 out to the side, π straight up. `amp` brings them back to rest at the end of the dance.
let danses = ["Floss", "Dab", "Disco", "Raise the roof", "Robot", "Victoire"]
func danceArm(_ dir: Double, _ u: Double, _ f: Double, _ pres: Double) {
  // Small, snapped to the 3 px grid of the sprite, like the other arms. `pres` grows them out of the shoulder.
  let l1 = 13.0 * pres, l2 = 12.0 * pres
  func snap(_ p: NSPoint) -> NSPoint { NSPoint(x: (p.x / 3).rounded() * 3, y: (p.y / 3).rounded() * 3) }
  let s = NSPoint(x: dir * 23, y: 9)
  let e = NSPoint(x: s.x + dir * sin(u) * l1, y: s.y + cos(u) * l1)
  let h = NSPoint(x: e.x + dir * sin(f) * l2, y: e.y + cos(f) * l2)
  var stamps = [NSPoint]()
  for (a, b) in [(s, e), (e, h)] {
    for k in 0...6 {
      let p = Double(k) / 6
      stamps.append(snap(NSPoint(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p)))
    }
  }
  // Outline first, then the sleeve on top, so the stamps do not cut each other into stripes.
  for p in stamps { box(p.x - 5, p.y - 5, 10, 10, ink) }
  for p in stamps { box(p.x - 3, p.y - 3, 6, 6, violet) }
  let hand = snap(h)
  box(hand.x - 5, hand.y - 5, 10, 10, ink)
  box(hand.x - 3, hand.y - 3, 6, 6, 0xffbc92)
}
func danceArms(_ kind: Int, _ t: Double, _ amp: Double) {
  // The arms come out at the start and go back in at the end: nothing pops in or stays after the dance.
  let pres = min(amp, clamp(t / 0.25, 0, 1))
  guard pres > 0.06 else { return }
  for dir in [-1.0, 1.0] {
    let rest = 0.12
    var u = rest, f = rest
    let beat = t * 2.4
    switch kind {
    case 0:  // Floss: both arms swing across the body, straight
      u = 0.95 * sin(t * 12) * dir
      f = u
    case 1:  // Dab: one arm folded over the face, the other shot out on the same side, snapped on every beat
      let p = min(1, max(0, sin(beat * .pi) * 2.5))
      let (pu, pf) = dir > 0 ? (-2.0, -3.0) : (2.3, 2.3)
      u = rest + (pu - rest) * p
      f = rest + (pf - rest) * p
    case 2:  // Disco: one arm points to the sky, the other on the hip, then they swap
      let up = Int(floor(t * 2.6)) % 2 == 0
      let pointing = (dir > 0) == up
      if pointing { u = 2.55; f = 2.55 } else { u = 0.95; f = -0.5 }
    case 3:  // Raise the roof: elbows out, hands pumping to the ceiling
      u = 1.35; f = 2.6 + 0.5 * sin(t * 11 + (dir > 0 ? 0 : .pi))
    case 4:  // Robot: stiff right angles, one jerk every beat
      switch Int(floor(t * 3.4)) % 4 {
      case 0: u = 1.57; f = 1.57
      case 1: u = 1.57; f = 3.14
      case 2: u = 0.3; f = 1.57
      default: u = 1.57; f = 0
      }
    default:  // Victory: arms in a V, pumped
      u = 2.45 + 0.2 * sin(t * 9); f = u
    }
    danceArm(dir, rest + (u - rest) * pres, rest + (f - rest) * pres, pres)
  }
}
// How the whole body moves with the dance: up and down, leaning, side to side.
func dancePas(_ kind: Int, _ t: Double, _ amp: Double) -> (lift: Double, tilt: Double, slide: Double) {
  switch kind {
  case 0: return (0, sin(t * 12) * 0.14 * amp, -sin(t * 12) * 7 * amp)  // Floss: hips go against the arms
  case 1: return (-5 * max(0, sin(t * 2.4 * .pi)) * amp, -0.1 * max(0, sin(t * 2.4 * .pi) * 2.5) * amp, 0)
  case 2: return (-4 * abs(sin(t * 5)) * amp, 0, sin(t * 5) * 5 * amp)
  case 3: return (-9 * abs(sin(t * 5.5)) * amp, 0, 0)
  case 4: return (0, 0, 0)
  default: return (-20 * abs(sin(Double.pi * t / 0.55)) * amp, 0, 0)
  }
}
let danceScale = 1.327  // the podium's: the steps above are in its points
// The whole character dancing, drawn live in its own colours, feet at (0, 0). `amp` 1 = full, back to 0 at the end.
func danser(_ kind: Int, _ t: Double, _ amp: Double, _ avatar: Perso) {
  let g = NSGraphicsContext.current!.cgContext, pas = dancePas(kind, t, amp), pivot = 20.639 / danceScale
  g.saveGState()
  g.translateBy(x: pas.slide / danceScale, y: pas.lift / danceScale + pivot)
  g.rotate(by: pas.tilt)
  g.translateBy(x: 0, y: -pivot)
  withAvatar(avatar) {
    sprite(1, 0, NSPoint(x: 0, y: -43), true, .ground, t, 10, 0, false, false, muted: false, dance: kind, danceT: t, amp: amp)
  }
  g.restoreGState()
}
