import Cocoa

// The objects in pixels: one letter = one square, a space = nothing. The dark edge is added when drawing, after the
// rotation, so it never breaks. `morceaux` are what flies off at the impact and what stays stuck on whoever was hit.
typealias Grille = [[Int]]  // colours, -1 = nothing
enum Depart { case fond, goutte, tombe, evapore }  // how it leaves: melts, drips, falls off, evaporates
struct Dessin {
  let vol: Grille, morceaux: [Grille], miettes: [Int]  // miettes: colours of the crumbs and of the heap
  let accent: Int, bord: Int
  let arc, tours: Double  // height of the throw, turns made on the way
  let depart: Depart
  let coule: Int?  // colour of what runs down, if any
}
private func grille(_ rows: [String], _ pal: [Character: Int]) -> Grille {
  let w = rows.map(\.count).max() ?? 0
  return rows.map { row in row.map { pal[$0] ?? -1 } + Array(repeating: -1, count: w - row.count) }
}
private func dessin(
  _ vol: [String], _ morceaux: [[String]], _ pal: [Character: Int], miettes: String, accent: Int, bord: Int = ink,
  arc: Double, tours: Double, _ depart: Depart, coule: Character? = nil
) -> Dessin {
  Dessin(
    vol: grille(vol, pal), morceaux: morceaux.map { grille($0, pal) }, miettes: miettes.compactMap { pal[$0] }, accent: accent,
    bord: bord, arc: arc, tours: tours, depart: depart, coule: coule.flatMap { pal[$0] })
}
func dessinDe(_ objet: Lancer) -> Dessin { dessins[objet.id] ?? dessins["fouet"]! }
let dessins: [String: Dessin] = [
  // Coiled, for the settings only: in flight it is a lash.
  "fouet": dessin(
    [
      "  LLLLL   ", " LlllllL  ", "Ll     lL ", "L  LLL  L ", "L L   L L ", "L L  LL l ", "Ll      L ", " LlllllLlh", "  LLLLL hH", "       hHh",
    ],
    [[" y ", "yyy", " y "], ["w", "w"], ["yw"], ["Ll"]],
    ["L": 0xc47a48, "l": 0x9a5433, "h": gold, "H": 0x6b3525, "y": gold, "w": paper], miettes: "ywL", accent: gold, arc: 0, tours: 0, .tombe),
  "neige": dessin(
    ["  www  ", " wwwwb ", "wwwwwwb", "wwwwwbb", "wwwwbbb", " wwbbb ", "  bbb  "],
    [[" ww ", "wwwb", " bb "], ["wwb", "wbb"], ["ww", "wb"], [" w ", "wwb"], ["wwwb", " bb "]],
    ["w": paper, "b": 0xbcd9ff], miettes: "wwwb", accent: 0xbcd9ff, bord: 0x6f8fc4, arc: 46, tours: 0.5, .fond, coule: "b"),
  "burger": dessin(
    [
      "   ttttt   ", " ttstttstt ", "tttttsttttT", "tstttttttTT", "gGGgGGGgGGg", "rrrCrrrrrCr", "CCCCCCCCCCC", "mmmmmCmmmmm", "MMMMMMMMMMM", " tttttttTT ",
    ],
    [
      [" GG G ", "GgGGgG", " G gG "],  // lettuce
      ["CCCCC", "CCcCC", " C C ", "   C "],  // melting cheese
      [" rr ", "rYrr", "rrYr", " rr "],  // tomato
      ["mmmm", "MmMM"],  // steak
      [" ttt ", "tsttT", "tttTT"],  // bun
      ["kk ", "kkk", " k "],  // ketchup
    ],
    [
      "t": 0xe9a04b, "T": 0xb96a2a, "s": 0xfff0c4, "g": 0x3f9a3a, "G": 0x7ed957, "r": 0xf04a38, "Y": 0xffb08a, "C": 0xffc62e, "c": 0xe89a12,
      "m": 0x7d4426, "M": 0x532a18, "k": 0xd3202a,
    ], miettes: "ttGmCk", accent: 0xffc62e, arc: 52, tours: 1, .goutte, coule: "k"),
  "baguette": dessin(
    ["   cccccccccccc  ", " ccLcccLcccLcccc ", "cccLLccLLccLLcccd", "ccccLcccLcccLcddd", " dddddddddddddd  "],
    [["ccL ", "cmmd", " dd "], ["mmm", "mMm"], ["Lcc", "cdd"], ["ccLccd", "cmmmmd", " dddd "], ["mm", "Mm"]],
    ["c": 0xdd9340, "L": 0xffe0a0, "d": 0xa65f22, "m": 0xfff0cf, "M": 0xecd09c], miettes: "ccLmMd", accent: 0xffd28a, arc: 40, tours: 1.5, .tombe),
  "soda": dessin(
    [
      "     ww ", "     q  ", "     w  ", " wwwwqww", "wwwwwwww", " rrrrrr ", " rRrrrR ", " rwwwwR ", " rwwwwR ", " rRrrrR ", "  rrrR  ", "  rrrR  ",
    ],
    [
      ["iii", "iIi", "iii"],  // ice
      [" ss ", "ssSs", " Ss "],  // splash of soda
      ["f f", " f "],  // fizz
      ["iiI", "iII"], ["wwwww", "rrrrR", " rrR "],  // half a cup
      ["q", "w", "q", "w"],  // straw
    ],
    ["w": paper, "q": 0xff6f91, "r": 0x2f8df0, "R": 0x1c5fb8, "s": 0x7a3b1e, "S": 0xa75a2e, "i": 0xcdefff, "I": 0x8fd0f2, "f": 0xffe9cf],
    miettes: "sSfsi", accent: 0x8fd0f2, arc: 44, tours: 1, .evapore, coule: "s"),
  "tomate": dessin(
    ["   gg g  ", "  rgggr  ", " rrrgrrr ", "rrwrrrrrR", "rwrrrrrrR", "rrrrrrrRR", "rrrrrrrRR", " rrrrRRR ", "  rRRRR  "],
    [[" RRR ", "RpYpR", "RYpYR", " RRR "], ["rrr", " rR", "  r"], ["pp ", "pYp", " p "], ["g g", " g "], ["rr", "Rr"], ["Y"]],
    ["r": 0xf23c30, "R": 0xb91f24, "g": 0x4caf3f, "w": 0xffb3a3, "p": 0xff6b52, "Y": 0xffd873], miettes: "rRprY", accent: 0xff5a48, arc: 34, tours: 0.75, .goutte, coule: "r"),
  "pizza": dessin(
    [
      "  cccccccc  ", " cCcccccCcc ", "ccddddddddcc", " yyPPyyyyyy ", " yPPPPyyPPy ", "  yPPyyPPP ", "  yyyygyPP  ", "   yPPyyy   ", "   PPPPy    ", "    PPy     ", "    yyy     ", "     y      ",
    ],
    [[" PP ", "PpPP", " PP "], ["yyyyy", "yYyyy", " y  y", " y   "], ["cCcc", "cddc"], ["g ", "gg"], ["ooo", " oo"], ["kk", "kk"]],
    ["c": 0xe0a052, "C": 0xf6cd8b, "d": 0xb8732f, "y": 0xffd34d, "Y": 0xffeb9c, "P": 0xd43a2c, "p": 0xf0705c, "g": 0x4caf3f, "o": 0x453a55, "k": 0xe2492f],
    miettes: "yycPdy", accent: 0xffd34d, arc: 30, tours: 2, .goutte, coule: "y"),
  "sushi": dessin(
    [
      "  ooNNooo   ", " oOoNNoOooo ", "ooOoNNooOoo ", "oOooNNoOooOo", "WWWWNNWWWWWW", "WwWWNNWwWWWW", "WWWWNNWWWWwW", " WWWNNWWWWW ",
    ],
    [["oOooO", "WWNWW", " WNW "], ["ooOoo", "oOooO"], ["WW", "WW"], ["W "], ["WwW", "WWW"], ["NN", "NN", "nN"], ["vv", "v "]],
    ["o": 0xff8648, "O": 0xffc9a3, "N": 0x1f4034, "n": 0x3c6b55, "W": 0xfffaf0, "w": 0xd9d3e4, "v": 0x9bd45a], miettes: "WWwWo", accent: 0xff9d66, arc: 58, tours: 1, .tombe),
  "taco": dessin(
    [
      "    g  r  g    ", "  gGrGGgrGGrg  ", " GgmmyGmmyrmGg ", "gymmmmymmmmymgg", "cLLccccccccccLc", "cLccccccccccccc", " cccccdccccccc ", " dccccccccdccd ", "  ddccccccdd  ", "    dddddd    ",
    ],
    [
      [" GG G", "GgGGg", " G g "],  // lettuce
      ["mmm ", "mMmm", " mm "],  // meat
      [" rr", "rrY", "rr "],  // tomato
      ["yy  ", " yyy", "   y"],  // grated cheese
      ["ccc", "cLcc", " cdd", "  d"],  // shell shard
    ],
    ["c": 0xf2b83a, "L": 0xffdd7a, "d": 0xc4861f, "g": 0x3f9a3a, "G": 0x7ed957, "r": 0xf04a38, "Y": 0xffb08a, "m": 0x7d4426, "M": 0x532a18, "y": 0xffe85a],
    miettes: "ccLGmry", accent: 0xf2b83a, arc: 48, tours: 1, .tombe),
  "bretzel": dessin(
    [
      "  bbbb   bbbb  ", " bLLsbb bbsLLb ", "bbb  bbbbb  bbb", "bs    bLb    sb", "bb   bb bb   bb", "bbb bb   bb bbb", " bbbb  s  bbbb ", "  bbbbbbbbbbb  ", "    bsbbbsb    ",
    ],
    [[" bb ", "bLbb", "  bb"], ["bbbb", "b  s"], ["sb", "bb"], ["s"], [" bL", "bb ", "b  "]],
    ["b": 0xa95d22, "L": 0xe39a4e, "s": paper], miettes: "bbLsb", accent: 0xd88a3c, arc: 42, tours: 2, .tombe),
  "the": dessin(
    [
      " wwwwwwwww    ", " wtttttttw    ", " wwwwwwwwwwww ", " wbbbbbbbw  w ", " wwwwwwwwwwww ", "  wwwwwww     ", "vvvwwwwwvvv   ", " vvvvvvvvv    ",
    ],
    [
      [" tt ", "ttTt", " tt "],  // splash of tea
      ["ww ", "wbw", " ww"],  // shard of the cup
      ["www", "  w", "www"],  // handle
      [" s", " s", "kk", "kk"],  // tea bag
      ["vvvv", " vv "],  // shard of the saucer
      ["f ", " f", "f "],  // steam
    ],
    ["w": paper, "v": 0xcfc8da, "b": 0x2f8df0, "t": 0xc8761f, "T": 0xe8a44a, "f": 0xe6e1f0, "s": 0xd9d3e4, "k": 0x8a5a2b],
    miettes: "ttTwf", accent: 0xe8a44a, arc: 34, tours: 1, .evapore, coule: "t"),
  "ballon": dessin(
    [
      "   wKKKw   ", " wwwwKwwww ", " wwwwwwwww ", "wwwwwKwwwww", "KwwwKKKwwwK", "KKwKKKKKwKK", "KwwwKKKwwwv", "wwwwwwwwwvv", " wwKwwwKwv ", " wKKwwwKKv ", "   vvKvv   ",
    ],
    [
      [" wKw ", "wwwww", "KwKwK", "wKKKw", " www "],  // a little ball
      [" wwv ", "wKKwv", "wKKwv", " vvv "],
      [" K ", "KKK", "K K"],  // patch of leather
      ["g g", "ggg", " g "],  // turf
      ["oo ", "ooo", " o "],  // mud
    ],
    ["w": paper, "v": 0xcfc8da, "K": 0x2a2438, "g": 0x5cbf48, "o": 0x8a5a2b], miettes: "wwvKg", accent: 0x7ed957, arc: 62, tours: 2, .tombe),
]

// A colour a bit darker, for the shaded side.
func sombre(_ color: Int, _ k: Double = 0.78) -> Int {
  (Int(Double(color >> 16) * k) << 16) | (Int(Double((color >> 8) & 255) * k) << 8) | Int(Double(color & 255) * k)
}
// Same numbers for the same seed: a drawing never shakes from one frame to the next.
struct Hasard {
  var seed: UInt64
  init(_ graine: Int, _ n: Int = 0) {
    seed = UInt64(truncatingIfNeeded: graine) &* 0x9E37_79B9_7F4A_7C15 ^ UInt64(truncatingIfNeeded: n + 1) &* 0xD1B5_4A32_D192_ED03
    _ = next()
  }
  mutating func next() -> Double {
    seed = seed &+ 0x9E37_79B9_7F4A_7C15
    var z = seed
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
  }
  mutating func entre(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
  mutating func parmi<T>(_ list: [T]) -> T { list[min(list.count - 1, Int(next() * Double(list.count)))] }
}
// Neighbouring squares of one colour are filled in one go.
func peindre(_ cells: Grille, _ x: Double, _ y: Double, _ u: Double, _ alpha: Double = 1) {
  for (j, row) in cells.enumerated() {
    var i = 0
    while i < row.count {
      let color = row[i], start = i
      while i < row.count && row[i] == color { i += 1 }
      // A hair wider: no seam between two rows when the character leans.
      if color >= 0 { box(x + Double(start) * u, y + Double(j) * u, Double(i - start) * u + 0.12, u + 0.12, color, 0, alpha) }
    }
  }
}
// Turned on the pixel grid itself (each square picks the colour under it), then outlined.
func tourner(_ cells: Grille, _ angle: Double, _ bord: Int?) -> Grille {
  let h = cells.count, w = cells.first?.count ?? 0
  let quarter = Int((angle / (.pi / 2)).rounded())
  let straight = abs(angle - Double(quarter) * .pi / 2) < 0.01
  // An odd/even size keeps the squares whole on quarter turns.
  let side = straight ? (quarter % 2 == 0 ? (w, h) : (h, w)) : { let n = Int(hypot(Double(w), Double(h)).rounded(.up)); return (n, n) }()
  let co = cos(angle), si = sin(angle)
  var out = Array(repeating: Array(repeating: -1, count: side.0 + 2), count: side.1 + 2)
  for j in 0..<side.1 {
    for i in 0..<side.0 {
      let x = Double(i) - Double(side.0 - 1) / 2, y = Double(j) - Double(side.1 - 1) / 2
      let sx = Int((x * co + y * si + Double(w - 1) / 2).rounded()), sy = Int((-x * si + y * co + Double(h - 1) / 2).rounded())
      if sx >= 0 && sx < w && sy >= 0 && sy < h { out[j + 1][i + 1] = cells[sy][sx] }
    }
  }
  guard let bord else { return out }
  let inside = out
  for j in out.indices {
    for i in out[j].indices where inside[j][i] < 0 {
      let near = [(0, 1), (0, -1), (1, 0), (-1, 0)].contains { dy, dx in
        inside.indices.contains(j + dy) && inside[j].indices.contains(i + dx) && inside[j + dy][i + dx] >= 0
      }
      if near { out[j][i] = bord }
    }
  }
  return out
}
// Drawn around its centre, on the 3-point grid.
func poser(_ cells: Grille, _ at: NSPoint, _ u: Double = 3, angle: Double = 0, bord: Int? = nil, alpha: Double = 1) {
  let t = tourner(cells, angle, bord)
  let x = at.x - Double(t[0].count) * u / 2, y = at.y - Double(t.count) * u / 2
  peindre(t, (x / 3).rounded() * 3, (y / 3).rounded() * 3, u, alpha)
}
