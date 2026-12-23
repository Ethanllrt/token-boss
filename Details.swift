import Cocoa

typealias ProjectTokens = (name: String, sent: Int, written: Int, cached: Int)

// A folder names its project. Chats without one are named after their title.
func projectName(_ cwd: String?, _ title: String?) -> String {
  guard let cwd, !cwd.contains("/scratch-workspaces/"), cwd != NSHomeDirectory() else {
    return title ?? L("Conversation sans titre")
  }
  return URL(fileURLWithPath: cwd.components(separatedBy: "/.claude/worktrees/")[0]).lastPathComponent
}

private final class Rows: NSView {
  override var isFlipped: Bool { true }
  var rows = [ProjectTokens]() {
    didSet {
      setFrameSize(.init(width: 348, height: max(410, Double(rows.count) * 52)))
      needsDisplay = true
    }
  }
  override func draw(_ rect: NSRect) {
    miroir = rtl ? bounds.width : nil
    defer { miroir = nil }
    if rows.isEmpty { label(L("Rien pour l’instant aujourd’hui."), 174, 30, 12, paper, false, true) }
    let total = max(1, rows.reduce(0) { $0 + $1.sent + $1.written })
    for (i, row) in rows.enumerated() {
      let y = Double(i) * 52, used = row.sent + row.written, share = Double(used) / Double(total)
      glass(0, y, 348, 46, 9)
      let name = row.name.count > 28 ? row.name.prefix(27) + "…" : Substring(row.name)
      label(String(name), 10, y + 6, 12, paper, false)
      let number = exact(used)
      label(number, 338 - Double(number.count) * 6.8, y + 7, 11, lime)
      box(10, y + 27, 328, 4, 0x512d58, 2)
      box(10, y + 27, max(4, 328 * share), 4, lime, 2)
      label(L("{0} %  ·  {1} écrits", Int((share * 100).rounded()), exact(row.written)), 10, y + 33, 9, 0xbab6ce)
    }
  }
}

// Opened by clicking the day's token count: where those tokens went.
final class TokenDetails: NSView {
  override var isFlipped: Bool { true }
  private let list = Rows(frame: NSRect(x: 0, y: 0, width: 348, height: 410))
  var rows: [ProjectTokens] {
    get { list.rows }
    set {
      list.rows = newValue
      needsDisplay = true
    }
  }
  var close: () -> Void = {}

  override init(frame: NSRect) {
    super.init(frame: frame)
    addSubview(Key(L("‹ Retour"), 16, 14, 90, 30) { [weak self] in self?.close() })
    let scroll = NSScrollView(frame: NSRect(x: 16, y: 106, width: 348, height: 410))
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.scrollerStyle = .overlay
    scroll.documentView = list
    addSubview(scroll)
  }
  required init?(coder: NSCoder) { fatalError() }

  override func draw(_ rect: NSRect) {
    miroir = rtl ? bounds.width : nil
    defer { miroir = nil }
    box(0, 0, bounds.width, bounds.height, 0x170e20)
    label(L("PAR PROJET"), 120, 20, 16, paper, false)
    let total = rows.reduce(0) { $0 + $1.sent + $1.written }
    label(L("{0} TOKENS AUJOURD’HUI", exact(total)), 190, 62, 13, lime, true, true)
    label(L("Claude Code sur ce Mac, depuis minuit"), 190, 84, 10, 0xbab6ce, false, true)
    label(L("Écrits + envoyés · cache relu non compté"), 190, 530, 10, 0xbab6ce, false, true)
  }
}
