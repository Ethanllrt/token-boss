import Cocoa

// mascottes et trappe : `--test persos` ne lance que cette partie.
func testPersos() {
  assert(ias.prefix(3).map(\.id) == ["claude", "chatgpt", "codex"] && Set(ias.map(\.id)).count == ias.count)
  assert(b.teams.count == ias.count)
  assert(knownAI("claude com.anthropic.claudefordesktop") == 0 && knownAI("chatgpt com.openai.chat") == 1 && knownAI("finder") == nil)
  // The menu: Auto, or one AI from the list.
  assert(b.modeChoices.map(\.0) == ias.map(\.nom))
  b.modeChoices[1].1()
  assert(b.mode == 2 && b.id == 1 && b.iaKey.active && !b.autoKey.active && b.iaKey.title.hasPrefix("ChatGPT"))
  let menu = choiceMenu(b.modeChoices, current: "ChatGPT")
  assert(menu.items.map { $0.state == .on } == ias.indices.map { $0 == 1 })
  menu.performActionForItem(at: 2)
  assert(b.mode == 3 && b.id == 2)
  b.autoKey.performClick(nil)
  assert(b.mode == 0 && b.autoKey.active && !b.iaKey.active)
}
