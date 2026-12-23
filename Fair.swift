import Cocoa

// Clicks that no hand made do not count for the ranking or the boss fight. Two checks, both local:
// an event posted by another program, and a rhythm too regular or too fast for a human.
// shortcut: a hardware clicker with random jitter gets through, and anyone can call the server
// directly; the server only caps how fast a score can grow (supabase.sql, push_score).
var cheatUntil = 0.0
var recentClicks = [Double]()

func isRobotic(_ times: [Double]) -> Bool {
  guard times.count >= 24 else { return false }
  let gaps = zip(times.dropFirst(), times).map { $0 - $1 }
  let mean = gaps.reduce(0, +) / Double(gaps.count)
  let spread = (gaps.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(gaps.count)).squareRoot()
  return mean < 0.07 || (mean < 0.5 && spread < 0.012)
}

func postedByAnotherProgram(_ event: NSEvent?) -> Bool {
  guard let cg = event?.cgEvent else { return false }
  let sender = cg.getIntegerValueField(.eventSourceUnixProcessID)
  return sender != 0 && sender != Int64(ProcessInfo.processInfo.processIdentifier)
}

extension Boss {
  // True when this click may count; called once per click.
  func countsForRanking() -> Bool {
    if testing { return true }
    let t = now
    if t < cheatUntil { return false }
    recentClicks.append(t)
    if recentClicks.count > 24 { recentClicks.removeFirst() }
    if postedByAnotherProgram(NSApp.currentEvent) || isRobotic(recentClicks) {
      cheatUntil = t + 600
      recentClicks.removeAll()
      notice = L("Clics automatiques détectés : ils ne comptent plus au classement pendant 10 min.")
      return false
    }
    return true
  }
}
