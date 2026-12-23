import Cocoa

// The AI characters. The first three keep their place: settings and scores of older versions count on it.
// New ones go at the end: the menu stores a position in this list.
struct IA {
  let id, nom: String
  let couleur, ombre: Int
  let apps: [String]  // the first three: a piece of the app's name or identifier; the others: its exact identifier
  var yeux = paper
  var dessin = [String]()  // body, one letter per 4 px square; empty = drawn in sprite()
}
let ias = [
  IA(id: "claude", nom: "Claude", couleur: 0xff895d, ombre: 0xcb5039, apps: ["claude"], yeux: ink),
  IA(id: "chatgpt", nom: "ChatGPT", couleur: 0x53ebc1, ombre: 0x108e80, apps: ["chatgpt"]),
  IA(id: "codex", nom: "Codex", couleur: 0x7dbaff, ombre: 0x3558d8, apps: ["codex"]),
  // Twins who share a body and never agree.
  IA(id: "gemini", nom: "Gemini", couleur: 0x5b8cff, ombre: 0x3050b8, apps: ["com.google.geminimacos"],
    dessin: [
      "               ", "               ", "   hhh   mmm   ", "  hoooo mvvvv  ", " hooooo mvvvvu ", " hooooo mvvvvu ", " hoooooovvvvvu ",
      " hoooooovvvvvu ", " hoooooovvvvvu ", " hoooooovvvvvu ", " hoooooovvvvvu ", " hoooooovvvvvu ", " sssssssuuuuuu ",
    ]),
  // An inspired poet: laurels and heavy eyelids.
  IA(id: "muse", nom: "Muse", couleur: 0xb487f5, ombre: 0x7444b8, apps: ["com.meta.endo", "com.facebook.hatch"],
    dessin: [
      "               ", "               ", "               ", "  g         g  ", " gGghhhhhhhgGg ", "gGghoooooooogGg", " gGoooooooooGg ",
      "  hoooooooooos ", " hoooooooooooos", " hoooooooooooos", " hoooooooooooos", "  oooooooooooo ", "   ssssssssss  ",
    ]),
  // Used to be "Le Chat": a cat who takes it easy.
  IA(id: "vibe", nom: "Vibe", couleur: 0xffb224, ombre: 0xd4481f, apps: ["ai.mistral.lechat.desktop", "ai.mistral.chat"], yeux: ink,
    dessin: [
      "               ", " o           o ", " oo         oo ", " opo       opo ", " oppohhhhhoppo ", " hooooooooooos ", " hooooooooooos ",
      " hooooooooooos ", " hooooooooooos ", " ooooooooooooo ", " rrooooooooorr ", " rrrooooooorrr ", " sssssssssssss ",
    ]),
  // The rebel: a crest, one eyebrow up.
  IA(id: "grok", nom: "Grok", couleur: 0x666a82, ombre: 0x34364a, apps: ["com.anysphere.sand", "ai.x.grokapp"],
    dessin: [
      "      r  r     ", "    r rr rr    ", "    rrrrrrrr   ", "     RRRRRR    ", " hhhhhhhhhhhhh ", " hooooooooooos ", " hooooooooooos ",
      " hooooooooooos ", " hooooooooooos ", " hooooooooooos ", " hooooooooooos ", " hooooooooooos ", " sssssssssssss ",
    ]),
  // The curious one: a magnifying glass on one eye, a question mark for a curl.
  IA(id: "perplexity", nom: "Perplexity", couleur: 0x2fa3b5, ombre: 0x146070, apps: ["ai.perplexity.macv3", "ai.perplexity.mac", "ai.perplexity.app"],
    dessin: [
      "     hooo      ", "     o  oo     ", "       oo      ", "       o       ", "   hhhhhhhhh   ", "  hoooooooooo  ", " hoooooooooooos",
      " hoooooooooooos", " hoooooooooooos", " hoooooooooooos", " hoooooooooooos", "  oooooooooos  ", "   sssssssss   ",
    ]),
  // The pilot: leather cap, goggles, scarf.
  IA(id: "copilot", nom: "Copilot", couleur: 0xf583bd, ombre: 0xb23f86, apps: ["com.microsoft.m365copilot", "com.github.githubapp"], yeux: ink,
    dessin: [
      "               ", "               ", "    cccCccc    ", "  cccccCccccc  ", " ccccccCcccccc ", "cCCCCCCCCCCCCCc", "cchhhhhhhhhhhcc",
      "cchooooooooooCc", "CChooooooooosCC", " hooooooooooos ", " rrrrrrrrrrrrr ", " RRrrrrrrrrrRR ", " sssssssssssss ",
    ]),
  // The deep-sea diver: a riveted helmet with a porthole.
  IA(id: "deepseek", nom: "DeepSeek", couleur: 0x4a63f0, ombre: 0x26338f, apps: ["com.deepseek.dsh", "com.deepseek.chat"],
    dessin: [
      "               ", "               ", "      ggg      ", "    hhhhhhh    ", "  hhooooooooo  ", " hoggggggggoos ", " hgnnnnnnnngos ",
      "ggnnnnnnnnnngsg", "ggnnnnnnnnnngsg", " hgnnnnnnnngos ", " hoggggggggoos ", " hooooooooooos ", " sssssssssssss ",
    ]),
  // The typist: a folded corner and text carets for eyes. The app was renamed Grok Build in November 2026.
  IA(id: "cursor", nom: "Cursor", couleur: 0xd6d0e6, ombre: 0x7d7699, apps: ["com.todesktop.230313mzl4w4u92"], yeux: ink,
    dessin: [
      "               ", "               ", " o             ", " ooo           ", " ooooohhhhh    ", " ooooooooooS   ", " oooooooooooSS ",
      " oooooooooooos ", " oooooooooooos ", " oooooooooooos ", " oooooooooooos ", " oooooooooooos ", " sssssssssssss ",
    ]),
  // Any other AI the player named themselves.
  IA(id: "autre", nom: "Bot", couleur: 0xaab0c6, ombre: 0x666b85, apps: [],
    dessin: [
      "       r       ", "       r       ", "       s       ", "       s       ", " hhhhhhhhhhhhh ", " hooooooooooos ", "shkkkkkkkkkkkss",
      "shkkkkkkkkkkkss", "shkkkkkkkkkkkss", "shoooooooooooss", " hooookokokoos ", " hooooooooooos ", " sssssssssssss ",
    ]),
]
let autreIA = ias.firstIndex { $0.id == "autre" }!

// `app` is the name then the identifier of the app in front, in lower case.
// "Muse" or "Vibe" are everyday words: past the first three only the identifier counts.
func knownAI(_ app: String) -> Int? {
  let words = app.split(separator: " ").map(String.init)
  guard let bundle = words.last else { return nil }
  // A site added to the Dock is an app of its own, named after the site.
  let web = ["com.apple.safari.webapp.", "com.google.chrome.app.", "com.microsoft.edgemac.app."].contains(where: bundle.hasPrefix)
  return ias.indices.first { i in
    i < 3 ? ias[i].apps.contains(where: app.contains)
      : ias[i].apps.contains(bundle) || (web && i != autreIA && words.dropLast().contains(ias[i].nom.lowercased()))
  }
}
// Those the player uses, for the menu; every one until they say so.
var mesIAs: [Int] {
  let mine = ias.indices.filter { perso.ias?.contains(ias[$0].id) == true }
  return mine.isEmpty ? Array(ias.indices) : mine
}

// How they come back on screen after a while away.
enum Arrivee: String, CaseIterable {
  case parachute, trappe, aucune
  var nom: String { [.parachute: L("Parachute"), .trappe: L("Trappe"), .aucune: L("Aucune")][self]! }
}
var arrivee: Arrivee {
  get { Arrivee(rawValue: prefs.string(forKey: "arrivee") ?? "") ?? .parachute }
  set { prefs.set(newValue.rawValue, forKey: "arrivee") }
}
var reglagesPersos: [Reglage] {
  [Reglage(section: L("Persos"), titre: L("Arrivée des persos"), valeur: { arrivee.nom },
    choix: { Arrivee.allCases.map { choice in (choice.nom, { arrivee = choice }) } },
    aide: { L("Après une minute d’absence. Quand tu changes d’IA, la nouvelle sort toujours d’une trappe.") })]
}

// MARK: drawing

func mix(_ a: Int, _ b: Int, _ part: Double) -> Int {
  [16, 8, 0].reduce(0) { sum, shift in
    let x = Double((a >> shift) & 255), y = Double((b >> shift) & 255)
    return sum | Int((x + (y - x) * part).rounded()) << shift
  }
}
let couleursIA: [Character: Int] = [
  "w": paper, "k": 0x2a2b3d, "g": gold, "G": 0xc98a1e, "p": 0xff7f8f, "r": 0xf0523a, "R": 0xb8301f, "c": 0x8a5a3c, "C": 0x5f3a26, "n": 0x141b52,
  "v": 0xa06bf0, "u": 0x6a3bb0, "m": 0xc3a0fa, "S": 0xb6aecb,
]
// Body of the newer mascots: same box and same attachment points as Claude's, so the bonnet, the arms,
// the snow and the hits need nothing special.
func corpsIA(_ id: Int, _ body: Double, _ t: Double) {
  let ia = ias[id]
  if ia.id == "vibe" {  // the tail, behind
    let up = (sin(t * 3) * 1.5).rounded() * 4
    box(-34, 4, 8, 4, ia.ombre)
    box(-38, -14 + up, 4, 20 - up, ia.ombre)
    box(-38 - up / 4, -18 + up, 4, 4, ia.couleur)
  }
  var colors = couleursIA
  (colors["o"], colors["s"], colors["h"]) = (ia.couleur, ia.ombre, mix(ia.couleur, 0xffffff, 0.3))
  // Tilted by a hit, smoothed squares would show their joints as a grid.
  let g = NSGraphicsContext.current!.cgContext
  g.setShouldAntialias(false)
  pixel(ia.dessin, -30, body - 16, 4, colors)
  g.setShouldAntialias(true)
  if ia.id == "copilot" {  // the scarf flies behind
    for k in 0..<3 { box(-30 - Double(k) * 4, 9 + (sin(t * 5 + Double(k)) * 1.5).rounded(), 4, 6, k == 2 ? 0xb8301f : 0xf0523a) }
  }
}
// Awake and well: each its own look. Otherwise sprite() draws the same crosses and closed eyes for all.
func visageIA(_ id: Int, _ t: Double) {
  let eye = ias[id].yeux
  switch ias[id].id {
  case "gemini":  // one looks up while the other looks down
    box(-18, -11, 8, 10, eye)
    box(-14, -11, 4, 4, ink)
    box(12, -7, 8, 10, eye)
    box(16, -1, 4, 4, ink)
    box(-14, 5, 6, 3, ink)
    box(12, 7, 6, 3, ink)
  case "muse":
    for x in [-18.0, 8] {
      box(x, -4, 10, 7, eye)
      box(x + 4, -4, 5, 6, ink)
      box(x - 2, -7, 13, 3, ias[id].ombre)
      box(x < 0 ? x - 4 : x + 11, -9, 3, 3, ias[id].ombre)
    }
    box(-6, 6, 3, 3, ink)
    box(-3, 8, 7, 3, ink)
    box(4, 6, 3, 3, ink)
  case "vibe":
    for x in [-18.0, 8] {
      box(x, -7, 11, 9, 0xd9ff8a)
      box(x + 4, -7, 4, 9, eye)
      box(x, -7, 11, 3, ias[id].ombre)
    }
    box(-3, 4, 6, 3, 0xff7f8f)
    box(-6, 8, 5, 2, ink)
    box(1, 8, 5, 2, ink)
    for side in [-1.0, 1] { for y in [4.0, 9] { box(side > 0 ? 20 : -32, y, 12, 2, paper) } }
  case "grok":
    box(-18, -4, 11, 5, eye)
    box(8, -5, 11, 7, eye)
    box(-12, -4, 4, 5, ink)
    box(14, -5, 4, 6, ink)
    box(-20, -8, 14, 3, ink)
    box(7, -13, 7, 3, ink)
    box(13, -15, 7, 3, ink)
    box(-4, 8, 12, 3, eye)
    box(8, 5, 3, 4, eye)
  case "perplexity":
    box(-16, -6, 5, 9, eye)
    box(3, -11, 20, 18, gold)
    box(5, -13, 16, 22, gold)
    box(6, -10, 14, 16, 0xd8f6ff)
    box(10, -6, 7, 9, ink)
    box(8, -9, 4, 4, 0xffffff)
    box(20, 8, 5, 5, gold)
    box(23, 12, 6, 7, 0x8a5a3c)
    box(-9, 8, 5, 4, ink)
  case "copilot":
    box(-24, -9, 48, 4, 0x5f3a26)
    for x in [-20.0, 3] {
      box(x, -12, 17, 14, 0xd9b36a)
      box(x + 3, -9, 11, 8, 0xbdf3ff)
      box(x + 8, -9, 4, 7, eye)
      box(x + 3, -9, 3, 3, 0xffffff)
    }
    box(-5, 4, 10, 3, ink)
    box(4, 2, 3, 3, ink)
  case "deepseek":
    for x in [-14.0, 6] {
      box(x, -4, 6, 7, eye)
      box(x + 3, -2, 3, 4, ink)
    }
    box(-16, -10, 6, 3, 0x6f86ff)
    let up = (t * 6).truncatingRemainder(dividingBy: 12).rounded()
    box(20, -27 - up, 5, 5, 0xbdf3ff)
    box(27, -20 - up / 2, 3, 3, 0xbdf3ff)
  case "cursor":
    for x in [-14.0, 10] {
      box(x, -8, 4, 13, eye)
      box(x - 3, -10, 10, 3, eye)
      box(x - 3, 4, 10, 3, eye)
    }
    box(-4, 9, 12, 3, 0x7a5cff)
  default:
    for x in [-15.0, 7] { box(x, -7, 8, 8, 0x8dffd9) }
  }
}
