import Cocoa

// mascottes et trappe : `--test persos` ne lance que cette partie.
func testPersos() {
  assert(ias.prefix(3).map(\.id) == ["claude", "chatgpt", "codex"] && Set(ias.map(\.id)).count == ias.count)
  assert(b.teams.count == ias.count)
  assert(knownAI("claude com.anthropic.claudefordesktop") == 0 && knownAI("chatgpt com.openai.chat") == 1 && knownAI("finder") == nil)
}
