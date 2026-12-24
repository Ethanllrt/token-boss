import Cocoa
import UserNotifications

// Claude's app starts the blocked chats again by itself once the usage limit resets. Two things can still ruin the
// night: a Mac put to sleep before that, and a sign-in that Claude wants renewed, which leaves every chat silent.
var resumeGrace = 600.0  // Claude's app restarts them one by one, 15 s apart, from a minute after the reset
let limitWindow = 6 * 3600.0  // the 5-hour limit; nobody keeps a Mac up for the weekly one
var announceStuck: (Int) -> Void = { count in
  NSSound(named: "Glass")?.play()
  let content = UNMutableNotificationContent()
  content.title = L("Claude n’a pas repris")
  content.body = L("Conversations bloquées : {0}. Ouvre Claude : il faut peut-être te reconnecter.", count)
  UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "reprise", content: content, trigger: nil))
}

// Claude's last word in these lines: when its limit resets, .distantPast if it is not a limit, nil if it said nothing.
func limitReset(_ text: String) -> Date? {
  guard let line = textLines(text).reversed().first(where: { $0.has("\"type\":\"assistant\"") }) else { return nil }
  guard line.has("\"rate_limit\""), let d = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
    d["error"] as? String == "rate_limit",
    let at = (d["quotaLimits"] as? [String: Any])?["resetsAt"] as? Double else { return .distantPast }
  return Date(timeIntervalSince1970: at)
}

extension Boss {
  var resumeAfterLimit: Bool { prefs.object(forKey: "resumeAfterLimit") as? Bool ?? true }

  // The resets of every chat whose last word is still a limit, even if a new message was sent since.
  func limitsSeen(_ resets: [Date], now: Date = Date()) {
    let next = resumeAfterLimit ? resets.filter { $0 + resumeGrace > now && $0 < now + limitWindow }.max() : nil
    if let next {
      guard next != resumeAt else { return }
      note("limite atteinte : reprise attendue à \(heure(next))")
      resumeTimer?.invalidate()
      let timer = Timer(fire: next + resumeGrace, interval: 0, repeats: false) { [weak self] _ in self?.monitor.evaluate() }
      RunLoop.main.add(timer, forMode: .common)
      resumeTimer = timer
    } else if let reset = resumeAt, resumeAfterLimit {
      let stuck = resets.filter { $0 == reset }.count  // not a chat given up at an earlier limit
      if now >= reset + resumeGrace && stuck > 0 {
        note("\(stuck) conversations n’ont pas repris")
        if notifyEnd { announceStuck(stuck) }
      } else {
        note("Claude a repris")
      }
    }
    if next == nil {
      resumeTimer?.invalidate()
      resumeTimer = nil
    }
    resumeAt = next
    if !awakePage.isHidden { awakePage.refresh() }
  }

  var resumeStatus: String {
    if !resumeAfterLimit { return L("Le Mac n’attend pas la réinitialisation.") }
    if let at = resumeAt { return L("Reprise attendue à {0}", heure(at)) }
    return L("Reste éveillé, puis t’alerte si ça bloque.")
  }
}
