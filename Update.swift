import Cocoa
import UserNotifications

// The button that updates the app from the public GitHub repository. An update rebuilds the app on
// this Mac from the published sources. Settings live outside the app, so nothing personal changes.
let repoAPI = "https://api.github.com/repos/Ethanllrt/token-boss"
let repoArchive = "https://github.com/Ethanllrt/token-boss/archive/"
let updateLog = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/TokenBoss-update.log")
var installedVersion = Bundle.main.object(forInfoDictionaryKey: "TBVersion") as? String ?? ""

var fetch: (String, String, @escaping (Int, Data) -> Void) -> Void = { address, accept, done in
  var request = URLRequest(url: URL(string: address)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
  request.setValue(accept, forHTTPHeaderField: "Accept")
  URLSession.shared.dataTask(with: request) { data, response, _ in
    DispatchQueue.main.async { done((response as? HTTPURLResponse)?.statusCode ?? 0, data ?? Data()) }
  }.resume()
}

func announceUpdate() {
  let center = UNUserNotificationCenter.current()
  center.requestAuthorization(options: [.alert]) { _, _ in
    let content = UNMutableNotificationContent()
    content.title = L("Token Boss : fais la mise à jour")
    content.body = L("Une nouvelle version est prête. Ouvre le menu, l’écrou, puis « Mettre à jour ».")
    center.add(UNNotificationRequest(identifier: "maj", content: content, trigger: nil))
  }
}

// The commit to install, "" if already up to date, nil if GitHub could not be reached.
func findUpdate(done: @escaping (String?) -> Void) {
  fetch(repoAPI + "/commits/main", "application/vnd.github.sha") { code, data in
    let latest = String(decoding: data, as: UTF8.self)
    // It goes into an address and a command: nothing but a commit id gets through.
    guard code == 200, latest.count == 40, latest.allSatisfy(\.isHexDigit) else { return done(nil) }
    let mine = installedVersion
    if mine == latest { return done("") }
    if mine.isEmpty { return done(latest) }
    fetch(repoAPI + "/compare/\(mine)...\(latest)", "application/vnd.github+json") { code, data in
      if code == 404 { return done("") }  // built from changes that were never published
      let status = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["status"] as? String
      guard code == 200, let status else { return done(nil) }
      done(status == "ahead" || status == "diverged" ? latest : "")
    }
  }
}

// The old app is only touched once the new one is built and signed; a failure leaves it as it was.
// $1 sources, $2 version, $3 installed app, $4 its process, $5 the command that reopens it.
let updateScript = """
  set -euo pipefail
  xcrun -f swiftc >/dev/null || exit 2
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  cd "$work"
  curl -fsSL "$1" | tar xz --strip-components 1
  TB_VERSION="$2" TB_NOINSTALL=1 bash build.sh
  codesign --verify "Token Boss.app"
  kill "$4" 2>/dev/null || true
  for i in {1..50}; do kill -0 "$4" 2>/dev/null || break; sleep 0.2; done
  rm -rf "$3.old"
  if [ -e "$3" ]; then mv "$3" "$3.old"; fi
  if ditto "Token Boss.app" "$3"; then rm -rf "$3.old"; else rm -rf "$3"; mv "$3.old" "$3"; fi
  $5 "$3"
  """

func runUpdate(_ source: String, _ version: String, app: String, pid: Int32, reopen: String, done: @escaping (Int32) -> Void) {
  FileManager.default.createFile(atPath: updateLog.path, contents: nil)
  let p = Process()
  p.executableURL = URL(fileURLWithPath: "/bin/zsh")
  p.arguments = ["-c", updateScript, "update", source, version, app, "\(pid)", reopen]
  if let log = try? FileHandle(forWritingTo: updateLog) { (p.standardOutput, p.standardError) = (log, log) }
  p.terminationHandler = { p in DispatchQueue.main.async { done(p.terminationStatus) } }
  do { try p.run() } catch { done(1) }
}

extension Boss {
  func makeUpdateKey() -> Key {
    let key = Key(L("Mettre à jour"), 16, 64, 348, 40) { [weak self] in self?.updatePressed() }
    key.toolTip = L("Tes réglages et ton perso ne changent pas.")
    return key
  }
  func showUpdate(_ title: String, ready: Bool = false) {
    updateKey.title = title
    updateKey.active = ready
    updateKey.needsDisplay = true
    // A dot on the cog says there is something to install.
    gearKey.badge = ready
    gearKey.needsDisplay = true
  }
  // Also run quietly when the menu opens, at most once an hour.
  func checkUpdate(asked: Bool) {
    guard !updating, asked || Date().timeIntervalSince(updateChecked) > 3600 else { return }
    updateChecked = Date()
    if asked { showUpdate(L("Recherche…")) }
    findUpdate { [weak self] found in
      guard let self, !self.updating else { return }
      self.pending = found?.isEmpty == false ? found : nil
      if let ready = self.pending {
        self.showUpdate(L("Nouvelle version : installer"), ready: true)
        // Once per version, the day it comes out.
        if !testing && prefs.string(forKey: "notifiedUpdate") != ready {
          prefs.set(ready, forKey: "notifiedUpdate")
          announceUpdate()
        }
      } else if asked {
        self.showUpdate(found == nil ? L("Pas de connexion à GitHub : réessaie") : L("Tu as la dernière version ✓"))
      }
    }
  }
  func updatePressed() {
    if updating { return }
    guard let version = pending else { return checkUpdate(asked: true) }
    updating = true
    showUpdate(L("Installation… l’app va redémarrer"))
    runUpdate(repoArchive + version + ".tar.gz", version, app: Bundle.main.bundlePath,
      pid: ProcessInfo.processInfo.processIdentifier, reopen: "open") { [weak self] status in
      // Only reached when it failed: success closes this app first.
      self?.updating = false
      self?.showUpdate(status == 2 ? L("Outils Apple manquants : xcode-select --install") : L("Échec, rien n’a changé : réessaie"), ready: true)
    }
  }
}
