import Cocoa

// mascottes et trappe : `--test persos` ne lance que cette partie.
func testPersos() {
  assert(ias.prefix(3).map(\.id) == ["claude", "chatgpt", "codex"] && Set(ias.map(\.id)).count == ias.count)
  assert(b.teams.count == ias.count)
  assert(knownAI("claude com.anthropic.claudefordesktop") == 0 && knownAI("chatgpt com.openai.chat") == 1 && knownAI("finder") == nil)
  // A perso.json from before V7 opens as it was; the new fields are read when they are there.
  let old = try! JSONDecoder().decode(Perso.self, from: Data(#"{"nom":"Camille","ia":"Claude","tics":["a","b"],"apps":["Zed"]}"#.utf8))
  assert(old.nom == "Camille" && old.ia == "Claude" && old.apps == ["Zed"] && old.pays == nil && old.lancer == nil && old.ias == nil)
  let new = try! JSONDecoder().decode(Perso.self, from: Data(#"{"pays":"FR","lancer":"neige","ias":["claude","codex"]}"#.utf8))
  assert(new.pays == "FR" && new.lancer == "neige" && new.ias == ["claude", "codex"])
  // The menu: Auto, or one AI from the list.
  assert(b.modeChoices.map(\.0) == ias.map(\.nom))
  b.modeChoices[1].1()
  assert(b.mode == 2 && b.id == 1 && b.iaKey.active && !b.autoKey.active && b.iaKey.title.hasPrefix("ChatGPT"))
  let menu = choiceMenu(b.modeChoices, current: "ChatGPT")
  assert(menu.items.map { $0.state == .on } == ias.indices.map { $0 == 1 })
  menu.performActionForItem(at: 2)
  assert(b.mode == 3 && b.id == 2)
  let picture = b.ui.bitmapImageRepForCachingDisplay(in: b.ui.bounds)!
  b.ui.cacheDisplay(in: b.ui.bounds, to: picture)
  try! picture.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "Menu.png"))
  b.autoKey.performClick(nil)
  assert(b.mode == 0 && b.autoKey.active && !b.iaKey.active)
}
