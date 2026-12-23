import Cocoa

// The dances. Every pose is the whole body, placed by hand on the sprite's own 3 px grid: a pose is held, then the next
// one comes fast. Coordinates are in squares of that grid: x to the right of the middle, y up is negative, 0 = the ground.
typealias Case = SIMD2<Double>

struct Figure {
  var saut = 0.0, glisse = 0.0  // the whole body, feet included
  var hanche = Case(0, 0), buste = 0.0  // away from standing; the chest is counted from the hips
  var tete = Case(0, 0), penche = 0.0  // away from the neck; how far the top of the head leans
  // Arms follow the chest, legs do not. G is on the left of the picture, D on the right.
  var coudeG = Case(-6, -10), mainG = Case(-6, -7), coudeD = Case(5, -10), mainD = Case(5, -7)
  var genouG = Case(-4, -4), piedG = Case(-4, -3), genouD = Case(2, -4), piedD = Case(2, -3)
  var pointeG = Pied.droite, pointeD = Pied.droite
  var doigtG = false, doigtD = false  // the index finger, stretched
  var derriereG = false, derriereD = false  // this arm goes behind the body
  enum Pied { case gauche, droite, talon, orteils }  // flat to one side, on the heel, on the toes

  var miroir: Figure {
    func m(_ p: Case) -> Case { Case(-p.x - 1, p.y) }  // limbs are two squares wide
    func m(_ p: Pied) -> Pied { p == .gauche ? .droite : p == .droite ? .gauche : p }
    var f = self
    (f.glisse, f.hanche.x, f.buste, f.tete.x, f.penche) = (-glisse, -hanche.x, -buste, -tete.x, -penche)
    (f.coudeG, f.mainG, f.coudeD, f.mainD) = (m(coudeD), m(mainD), m(coudeG), m(mainG))
    (f.genouG, f.piedG, f.genouD, f.piedD) = (m(genouD), m(piedD), m(genouG), m(piedG))
    (f.pointeG, f.pointeD, f.doigtG, f.doigtD) = (m(pointeD), m(pointeG), doigtD, doigtG)
    (f.derriereG, f.derriereD) = (derriereD, derriereG)
    return f
  }
  func vers(_ b: Figure, _ k: Double) -> Figure {
    if k <= 0 { return self }
    if k >= 1 { return b }
    func l(_ x: Double, _ y: Double) -> Double { x + (y - x) * k }
    func l(_ x: Case, _ y: Case) -> Case { x + (y - x) * k }
    var f = k < 0.5 ? self : b  // what cannot be in between changes halfway
    (f.saut, f.glisse, f.buste, f.penche) = (l(saut, b.saut), l(glisse, b.glisse), l(buste, b.buste), l(penche, b.penche))
    (f.hanche, f.tete) = (l(hanche, b.hanche), l(tete, b.tete))
    (f.coudeG, f.mainG, f.coudeD, f.mainD) = (l(coudeG, b.coudeG), l(mainG, b.mainG), l(coudeD, b.coudeD), l(mainD, b.mainD))
    (f.genouG, f.piedG, f.genouD, f.piedD) = (l(genouG, b.genouG), l(piedG, b.piedG), l(genouD, b.genouD), l(piedD, b.piedD))
    return f
  }
}
func figure(_ base: Figure = Figure(), _ change: (inout Figure) -> Void) -> Figure {
  var f = base
  change(&f)
  return f
}

struct Danse {
  let nom: String
  var passage = 0.1  // s from one pose to the next; the rest of the time it is held
  let pas: [(Figure, Double)]  // s until the next one
}
// Feet apart, knees bent outwards.
let campe = figure {
  ($0.piedG, $0.genouG, $0.pointeG) = (Case(-7, -3), Case(-6, -5), .gauche)
  ($0.piedD, $0.genouD, $0.pointeD) = (Case(6, -3), Case(5, -5), .droite)
}
let danses: [Danse] = [floss, dab, disco, moonwalk, cavalier, cosaque, victoire]
// One dance per step of the podium, never the same twice, the most spectacular for the winner.
func dansePodium(_ place: Int, _ tirage: Int) -> Int {
  let choix = [[5, 6, 4], [2, 0], [1, 3]][min(place, 2)]
  return choix[tirage % choix.count]
}

let floss: Danse = {
  // Legs together, both straight arms on one side, one in front and one behind, the hips on the other.
  let cote = figure {
    ($0.hanche, $0.buste, $0.tete) = (Case(-3, -2), 3, Case(0, 0))
    ($0.piedG, $0.genouG, $0.pointeG) = (Case(-4, -3), Case(-6, -5), .gauche)
    ($0.piedD, $0.genouD) = (Case(3, -3), Case(1, -5))
    ($0.coudeD, $0.mainD) = (Case(9, -10), Case(14, -8))
    ($0.coudeG, $0.mainG) = (Case(2, -7), Case(11, -3))
    $0.derriereD = true
  }
  let bas = figure(cote) {
    ($0.hanche, $0.buste) = (Case(0, -1), 0)
    ($0.genouG, $0.genouD) = (Case(-4, -5), Case(3, -5))
    ($0.coudeD, $0.mainD) = (Case(7, -8), Case(8, -3))
    ($0.coudeG, $0.mainG) = (Case(-8, -8), Case(-9, -3))
  }
  return Danse(nom: "Floss", passage: 0.07, pas: [(bas, 0.07), (cote, 0.2), (bas, 0.07), (cote.miroir, 0.2)])
}()

let dab: Danse = {
  let elan = figure(campe) {
    ($0.hanche, $0.tete) = (Case(0, 1), Case(0, 1))
    ($0.coudeD, $0.mainD) = (Case(9, -9), Case(9, -5))
    ($0.coudeG, $0.mainG) = (Case(-10, -9), Case(-10, -5))
  }
  // The face dives into one elbow, both forearms shoot the same way.
  let pose = figure(campe) {
    ($0.hanche, $0.buste, $0.tete, $0.penche) = (Case(1, 1), 1, Case(1, 3), 4)
    ($0.coudeD, $0.mainD) = (Case(11, -13), Case(-3, -20))
    ($0.coudeG, $0.mainG) = (Case(-10, -15), Case(-16, -20))
    ($0.genouD, $0.piedD) = (Case(8, -5), Case(7, -3))
  }
  return Danse(nom: "Dab", passage: 0.08, pas: [(elan, 0.22), (pose, 0.62), (elan, 0.22), (pose.miroir, 0.62)])
}()

let disco: Danse = {
  let ciel = figure(campe) {
    ($0.hanche, $0.buste, $0.tete, $0.penche) = (Case(3, 0), -1, Case(-2, 0), -3)
    ($0.coudeD, $0.mainD, $0.doigtD) = (Case(9, -15), Case(14, -21), true)
    ($0.coudeG, $0.mainG) = (Case(-12, -9), Case(-7, -6))
    ($0.genouG, $0.pointeG) = (Case(-4, -5), .orteils)
  }
  let sol = figure(campe) {
    ($0.hanche, $0.buste, $0.tete, $0.penche) = (Case(-2, 1), 0, Case(0, 1), -1)
    ($0.coudeD, $0.mainD, $0.doigtD) = (Case(5, -9), Case(-7, -4), true)
    ($0.coudeG, $0.mainG) = (Case(-12, -9), Case(-7, -6))
  }
  return Danse(nom: "Disco", pas: [(ciel, 0.42), (sol, 0.3), (ciel, 0.42), (sol, 0.3),
    (ciel.miroir, 0.42), (sol.miroir, 0.3), (ciel.miroir, 0.42), (sol.miroir, 0.3)])
}()

let moonwalk: Danse = {
  // One hand on the hat. The flat foot slides back while the other pushes on its toes, then they swap.
  let a = figure {
    ($0.hanche, $0.tete, $0.penche) = (Case(0, 0), Case(1, 1), 2)
    ($0.coudeD, $0.mainD) = (Case(12, -17), Case(8, -23))
    ($0.coudeG, $0.mainG) = (Case(-9, -10), Case(-12, -7))
    ($0.genouG, $0.piedG, $0.genouD, $0.piedD, $0.pointeD) = (Case(-5, -4), Case(-6, -3), Case(6, -6), Case(3, -3), .orteils)
  }
  let z = figure(a) {
    ($0.genouG, $0.piedG, $0.pointeG, $0.genouD, $0.piedD, $0.pointeD) = (Case(0, -6), Case(-4, -3), .orteils, Case(3, -4), Case(4, -3), .droite)
    $0.mainG = Case(-10, -6)
  }
  func pas(_ n: Int, _ x: Double) -> (Figure, Double) { (figure(n % 2 == 0 ? a : z) { $0.glisse = x }, 0.2) }
  let recul = (0..<7).map { pas($0, 6 - Double($0) * 2) }
  return Danse(nom: "Moonwalk", passage: 0.14, pas: recul + recul.map { ($0.0.miroir, $0.1) })
}()

let cavalier: Danse = {
  // Riding: wrists crossed on the reins, hopping from one bent leg to the other, then the lasso.
  let renes = figure(campe) {
    ($0.hanche, $0.genouG, $0.piedG, $0.genouD, $0.piedD) = (Case(2, -2), Case(-10, -9), Case(-8, -5), Case(8, -6), Case(6, -3))
    ($0.coudeD, $0.mainD, $0.coudeG, $0.mainG) = (Case(9, -8), Case(-2, -9), Case(-10, -8), Case(1, -9))
  }
  let creux = figure(renes) { ($0.hanche, $0.genouG, $0.piedG, $0.tete) = (Case(0, 1), Case(-9, -4), Case(-7, -3), Case(0, 1)) }
  let autre = figure(creux) { ($0.hanche, $0.genouD, $0.piedD, $0.tete) = (Case(-2, -2), Case(9, -9), Case(7, -5), Case(0, 0)) }
  func lasso(_ f: Figure, _ main: Case) -> Figure {
    figure(f) {
      ($0.coudeD, $0.mainD) = (Case(11, -17), main)
      ($0.tete.x, $0.penche) = (-2, -3)
    }
  }
  let trot = [(renes, 0.17), (creux, 0.1), (autre, 0.17), (creux, 0.1)]
  let tour = [(lasso(renes, Case(8, -26)), 0.14), (lasso(creux, Case(13, -27)), 0.13), (lasso(autre, Case(16, -23)), 0.14), (lasso(creux, Case(11, -22)), 0.13)]
  return Danse(nom: "Cavalier", passage: 0.08, pas: trot + trot + tour + tour + tour)
}()

let cosaque: Danse = {
  // Squatting, arms folded, one leg shot out after the other; then the big split jump.
  let bras = figure {
    ($0.hanche, $0.coudeD, $0.mainD, $0.coudeG, $0.mainG) = (Case(0, 3), Case(9, -10), Case(-4, -10), Case(-10, -10), Case(3, -9))
  }
  let coup = figure(bras) {
    ($0.genouD, $0.piedD, $0.pointeD) = (Case(8, -4), Case(13, -4), .talon)
    ($0.genouG, $0.piedG, $0.pointeG) = (Case(-7, -4), Case(-3, -3), .gauche)
    ($0.tete, $0.penche) = (Case(-1, 0), -2)
  }
  let ramasse = figure(bras) {
    ($0.saut, $0.hanche.y) = (-1, 2)
    ($0.genouD, $0.piedD, $0.pointeD) = (Case(7, -4), Case(3, -3), .droite)
    ($0.genouG, $0.piedG, $0.pointeG) = (Case(-8, -4), Case(-4, -3), .gauche)
  }
  let grand = figure {
    ($0.saut, $0.hanche.y) = (-8, 0)
    ($0.genouD, $0.piedD, $0.pointeD) = (Case(8, -6), Case(13, -8), .talon)
    ($0.genouG, $0.piedG, $0.pointeG) = (Case(-9, -6), Case(-14, -8), .talon)
    ($0.coudeD, $0.mainD, $0.coudeG, $0.mainG) = (Case(9, -13), Case(14, -13), Case(-10, -13), Case(-15, -13))
  }
  let coups = [(ramasse, 0.1), (coup, 0.18), (ramasse, 0.1), (coup.miroir, 0.18)]
  return Danse(nom: "Cosaque", passage: 0.07, pas: coups + coups + coups + [(figure(ramasse) { ($0.saut, $0.hanche.y) = (0, 4) }, 0.14), (grand, 0.36)])
}()

let victoire: Danse = {
  // Two big jumps, both fists to the sky, then both fists pumped, chin up.
  let elan = figure(campe) {
    ($0.hanche, $0.tete) = (Case(0, 2), Case(0, 1))
    ($0.coudeD, $0.mainD, $0.coudeG, $0.mainG) = (Case(10, -9), Case(10, -15), Case(-11, -9), Case(-11, -15))
  }
  let saut = figure {
    $0.saut = -9
    ($0.coudeD, $0.mainD, $0.coudeG, $0.mainG) = (Case(10, -16), Case(13, -24), Case(-11, -16), Case(-14, -24))
    ($0.genouD, $0.piedD, $0.genouG, $0.piedG, $0.pointeG) = (Case(5, -4), Case(6, 0), Case(-6, -4), Case(-7, 0), .gauche)
  }
  let haut = figure(saut) {
    $0.saut = 0
    ($0.hanche, $0.tete) = (Case(0, -2), Case(0, -1))
    ($0.genouD, $0.piedD, $0.genouG, $0.piedG) = (Case(5, -5), Case(6, -3), Case(-6, -5), Case(-7, -3))
  }
  let poings = [(elan, 0.14), (haut, 0.22)]
  return Danse(nom: "Victoire", passage: 0.08, pas: [(elan, 0.18), (saut, 0.36), (elan, 0.14), (saut, 0.36)] + poings + poings + poings)
}()

// The pose at `t` seconds. `amp` 1 = dancing, 0 = standing again.
func pose(_ kind: Int, _ t: Double, _ amp: Double) -> Figure {
  let d = danses[kind], tour = d.pas.reduce(0) { $0 + $1.1 }
  guard t > 0, amp > 0 else { return Figure() }
  var reste = t.truncatingRemainder(dividingBy: tour), i = 0
  while i < d.pas.count - 1 && reste >= d.pas[i].1 {
    reste -= d.pas[i].1
    i += 1
  }
  let avant = t < tour && i == 0 ? Figure() : d.pas[(i + d.pas.count - 1) % d.pas.count].0
  let k = min(1, reste / d.passage)
  return Figure().vers(avant.vers(d.pas[i].0, 1 - pow(1 - k, 2)), 1 - pow(1 - min(1, amp), 2))
}

let danceScale = 1.327  // the podium's
// The whole character dancing, drawn live in its own colours, feet at (0, 0). `amp` 1 = full, back to 0 at the end.
func danser(_ kind: Int, _ t: Double, _ amp: Double, _ avatar: Perso) {
  withAvatar(avatar) {
    box(-34, 0, 68, 5, ink, 2, 0.65)
    box(-29, 0, 58, 2, lime)
    dessiner(pose(kind, t, amp), debout: t <= 0 || amp <= 0)
  }
}

// One limb: two squares thick, one square of outline, a darker underside.
private func membre(_ points: [Case], _ couleur: Int, _ ombre: Int, main: Bool = false, doigt: Bool = false) {
  var cases = [SIMD2<Int>: Int]()
  func rond(_ p: Case) -> SIMD2<Int> { SIMD2(Int(p.x.rounded()), Int(p.y.rounded())) }
  let carre = [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1), SIMD2(1, 1)]
  let coins = points.map { let r = rond($0); return Case(Double(r.x), Double(r.y)) }
  for (a, b) in zip(coins, coins.dropFirst()) {
    let n = max(1, Int(max(abs(b.x - a.x), abs(b.y - a.y))))
    for i in 0...n { for c in carre { cases[rond(a + (b - a) * (Double(i) / Double(n))) &+ c] = couleur } }
  }
  for p in cases.keys where cases[p &+ SIMD2(0, 1)] == nil { cases[p] = ombre }
  if main, let bout = coins.last {
    let peau = palette["s"]!
    if doigt {
      let d = bout - coins[coins.count - 2], long = max(abs(d.x), abs(d.y), 1)
      for i in 1...3 { cases[rond(bout + Case(d.x > 0 ? 1 : 0, d.y > 0 ? 1 : 0) + d / long * Double(i))] = peau }
    }
    for c in carre { cases[rond(bout) &+ c] = c == SIMD2(1, 1) ? palette["e"]! : peau }
  }
  func carreau(_ p: SIMD2<Int>, _ couleur: Int) { box(Double(p.x) * 3 - 1, Double(p.y) * 3, 3.12, 3.12, couleur) }
  for p in cases.keys {
    for v in [SIMD2(1, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)] where cases[p &+ v] == nil { carreau(p &+ v, ink) }
  }
  for (p, couleur) in cases { carreau(p, couleur) }
}
private func chaussure(_ cheville: Case, _ pointe: Figure.Pied, exterieur: Double) {
  let x = cheville.x.rounded() * 3 - 1, y = cheville.y.rounded() * 3
  switch pointe {
  case .droite:
    box(x - 2, y + 2, 15, 7, ink)
    box(x - 1, y + 4, 13, 3, paper)
  case .gauche:
    box(x - 7, y + 2, 15, 7, ink)
    box(x - 6, y + 4, 13, 3, paper)
  case .talon:  // the sole faces out, toes up
    let bord = exterieur > 0 ? x + 4 : x - 5
    box(bord, y - 7, 7, 15, ink)
    box(bord + 2, y - 6, 3, 13, paper)
  case .orteils:
    box(x - 1, y - 1, 8, 10, ink)
    box(x + 1, y + 6, 6, 3, paper)
  }
}

private func dessiner(_ f: Figure, debout: Bool) {
  let g = NSGraphicsContext.current!.cgContext
  g.saveGState()
  defer { g.restoreGState() }
  g.translateBy(x: f.glisse.rounded() * 3, y: f.saut.rounded() * 3)
  let hanche = Case(f.hanche.x.rounded(), f.hanche.y.rounded()), corps = Case(hanche.x + f.buste.rounded(), hanche.y)
  let tissu = 0x3f3157
  for (dir, genou, pied, pointe) in [(-1.0, f.genouG, f.piedG, f.pointeG), (1, f.genouD, f.piedD, f.pointeD)] {
    membre([Case(dir < 0 ? -4 : 2, -6) + hanche, genou, pied], tissu, tissu)
    chaussure(pied, pointe, exterieur: dir)
  }
  // Short sleeves, as in a dress: the arms are bare.
  let nu = jacket[3].dropFirst(2).first == "s", manche = palette[nu ? "s" : "p"]!, pli = palette[nu ? "e" : "v"]!
  func bras(_ gauche: Bool) {
    let points = gauche ? [Case(-6, -12), f.coudeG, f.mainG] : [Case(5, -12), f.coudeD, f.mainD]
    membre(points.map { $0 + corps }, manche, pli, main: true, doigt: gauche ? f.doigtG : f.doigtD)
  }
  // Raised hands pass in front of the face, low ones stay under the chin.
  func devant(_ gauche: Bool) -> Bool { min(gauche ? f.mainG.y : f.mainD.y, gauche ? f.coudeG.y : f.coudeD.y) < -12.5 }
  if !debout { for cote in [true, false] where cote ? f.derriereG : f.derriereD { bras(cote) } }
  // The painted sleeves and hands stay only while standing: the moving arms take their place.
  for (i, ligne) in jacket.enumerated() {
    let decale = (corps.x + (hanche.x - corps.x) * Double(i) / 7).rounded() * 3
    var tronc = ligne
    if !debout {
      tronc = String(ligne.enumerated().map { j, k in
        if (1...6).contains(i) && (j == 3 || j == 13) { return "#" }
        return j < 3 || j > 13 ? " " : k == "s" ? "v" : k
      })
    }
    pixel([tronc], -25 + decale, 3 * (Double(i) - 13 + corps.y), 3, palette)
  }
  if !debout { for cote in [true, false] where !(cote ? f.derriereG : f.derriereD) && !devant(cote) { bras(cote) } }
  // The head leans by sliding its rows, never by turning: it stays on the grid.
  let tete = corps + Case(f.tete.x.rounded(), f.tete.y.rounded())
  func rangee(_ i: Int) -> Double { (tete.x + (f.penche * Double(15 - i) / 15).rounded()) * 3 }
  let haut = 3 * (tete.y - 28)
  for (i, ligne) in hair.prefix(9).enumerated() {
    guard let a = ligne.firstIndex(where: { $0 != " " }), let z = ligne.lastIndex(where: { $0 != " " }) else { continue }
    let gauche = Double(ligne.distance(from: ligne.startIndex, to: a)), droite = Double(ligne.distance(from: ligne.startIndex, to: z))
    box(-30 + gauche * 3 + rangee(i), haut - 1 + Double(i) * 3, (droite - gauche + 1) * 3 + 2, 4, 0xda9cdc, 0, 0.7)
  }
  for (i, ligne) in hair.enumerated() { pixel([ligne], -29 + rangee(i), haut + Double(i) * 3, 3, palette) }
  if christmas { for (i, ligne) in santaHat.enumerated() { pixel([ligne], -13.5 + rangee(i - 5), haut + 2 + Double(i - 6) * 3, 3, santaColors) } }
  if !debout { for cote in [true, false] where !(cote ? f.derriereG : f.derriereD) && devant(cote) { bras(cote) } }
}
