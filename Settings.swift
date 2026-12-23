import AppKit

// The cog: what is rarely needed (updating, redoing the character) lives here, off the main pages.
let cogTab = [
  "    ###    ", " ## ### ## ", " ######### ", "  ##   ##  ", "###     ###", "###     ###", "###     ###",
  "  ##   ##  ", " ######### ", " ## ### ## ", "    ###    ",
]

// The global shortcuts (⌃⌥ + B X M S T) are off until someone asks for them.
var shortcutsOn: Bool { prefs.bool(forKey: "shortcuts") }
// Shortcuts can keep working while their on-screen legend is hidden.
var showHints: Bool { shortcutsOn && !prefs.bool(forKey: "hintHidden") }

final class SettingsPage: NSView {
  override var isFlipped: Bool { true }
  let ideaField = NSTextField()
  var shortcutKey: Key!, hintKey: Key!, throwKey: Key!
  var note = ""
  func say(_ text: String) {
    note = text
    needsDisplay = true
  }
  override func draw(_ rect: NSRect) {
    box(0, 0, bounds.width, bounds.height, 0x170e20, 0, 0.97)
    label(L("Réglages"), 190, 22, 16, lime, false, true)
    label(L("Une mise à jour ne touche ni tes réglages ni ton perso."), 190, 112, 10, 0xbab6ce, false, true)
    label(L("Tes anciennes réponses sont gardées si tu refais ton perso."), 190, 198, 10, 0xbab6ce, false, true)
    label(
      shortcutsOn ? L("⌃⌥B ON/OFF · X Clap · M Micro · S Son · T Menu") : L("Désactivés : ⌃⌥ + B, X, M, S, T ne font rien."),
      190, 284, 10, 0xbab6ce, false, true)
    label(L("Une idée pour Token Boss ?"), 190, 370, 13, lime, false, true)
    label(L("Elle m’arrive directement, avec ton pseudo. Rien d’autre ne part."), 190, 542, 10, 0xbab6ce, false, true)
    label(note, 190, 560, 11, gold, false, true)
    if !installedVersion.isEmpty { label("Token Boss · " + installedVersion.prefix(7), 190, 582, 10, 0x8a86a0, false, true) }
  }
}

extension Boss {
  func makeSettings() -> SettingsPage {
    let page = SettingsPage(frame: NSRect(x: 0, y: 46, width: 380, height: 646))
    page.isHidden = true
    updateKey.frame = NSRect(x: 16, y: 64, width: 348, height: 40)
    page.addSubview(updateKey)
    let redo = Key(L("Refaire mon perso et mes répliques"), 16, 150, 348, 40) { [weak self] in self?.redoPerso() }
    page.addSubview(redo)
    let idea = page.ideaField
    idea.frame = NSRect(x: 16, y: 398, width: 348, height: 86)
    idea.placeholderString = L("Une idée, une envie, un bug…")
    idea.font = .systemFont(ofSize: 13)
    idea.isBezeled = true
    idea.bezelStyle = .roundedBezel
    idea.usesSingleLineMode = false
    idea.lineBreakMode = .byWordWrapping
    idea.cell?.wraps = true
    idea.cell?.isScrollable = false
    page.addSubview(idea)
    page.addSubview(Key(L("Envoyer mon idée"), 16, 494, 348, 40) { [weak self] in self?.sendIdea() })
    let throwing = Key("", 16, 304, 348, 40) { [weak self] in self?.toggleThrow() }
    page.throwKey = throwing
    page.addSubview(throwing)
    throwing.title = throwTitle
    throwing.active = monLancer.id == "neige"
    let shortcuts = Key("", 16, 236, 170, 40) { [weak self] in self?.toggleShortcuts() }
    page.shortcutKey = shortcuts
    page.addSubview(shortcuts)
    let hint = Key("", 194, 236, 170, 40) { [weak self] in self?.toggleHint() }
    page.hintKey = hint
    page.addSubview(hint)
    shortcuts.title = shortcutTitle
    shortcuts.active = shortcutsOn
    hint.title = hintTitle
    hint.active = !prefs.bool(forKey: "hintHidden")
    hint.dim = !shortcutsOn
    return page
  }

  var shortcutTitle: String { shortcutsOn ? L("Raccourcis · ON") : L("Raccourcis · OFF") }
  var hintTitle: String { !shortcutsOn ? L("Barre · inutile") : prefs.bool(forKey: "hintHidden") ? L("Barre · masquée") : L("Barre · visible") }
  func refreshShortcutKey() {
    settings.shortcutKey.title = shortcutTitle
    settings.shortcutKey.active = shortcutsOn
    settings.shortcutKey.needsDisplay = true
    settings.needsDisplay = true
  }
  func refreshHintKey() {
    settings.hintKey.title = hintTitle
    settings.hintKey.active = !prefs.bool(forKey: "hintHidden")
    settings.hintKey.dim = !shortcutsOn
    settings.hintKey.needsDisplay = true
  }
  func toggleShortcuts() {
    settle { prefs.set(!shortcutsOn, forKey: "shortcuts") }
    bindKeys()
    layoutLower()
    refreshShortcutKey()
    refreshHintKey()
    update()
  }
  // Hides the legend only: the keys keep working. Characters step down when the bar leaves, up when it returns.
  func toggleHint() {
    guard shortcutsOn else { return }
    settle { prefs.set(!prefs.bool(forKey: "hintHidden"), forKey: "hintHidden") }
    layoutLower()
    refreshHintKey()
    update()
  }
  func toggleThrow() {
    monLancer = lancer(monLancer.id == "neige" ? "fouet" : "neige")
    refreshThrowKey()
  }
  func refreshThrowKey() {
    settings.throwKey.title = throwTitle
    settings.throwKey.needsDisplay = true
  }
  var throwTitle: String { monLancer.id == "neige" ? L("Coup · Boule de neige") : L("Coup · Fouet") }

  // Each page gets the height of its content: no empty band under it.
  func fitPopover() {
    guard !testing else { return }
    let height: Double
    if !settings.isHidden {
      height = 656
    } else {
      switch prefs.integer(forKey: "tab") {
      case 0: height = 620 - shift
      case 1: height = 578
      default: height = 620
      }
    }
    pop.contentSize = NSSize(width: 380, height: height)
  }
  // Without the shortcut legend, the rows below move up.
  var shift: Double { showHints ? 0 : 28 }
  func layoutLower() {
    for (view, y) in lower { view.setFrameOrigin(NSPoint(x: view.frame.minX, y: y - shift)) }
    ui.needsDisplay = true
    fitPopover()
  }

  func showSettings(_ on: Bool) {
    settings.isHidden = !on
    fitPopover()
    gearKey.active = on
    gearKey.needsDisplay = true
    // One page at a time: while the cog is open, the current tab does not look selected too.
    for (n, tab) in tabs.enumerated() {
      tab.active = !on && n == prefs.integer(forKey: "tab")
      tab.needsDisplay = true
    }
    if on {
      if NSApp.mainMenu == nil { installEditMenu() }  // without an Edit menu, ⌘V does nothing here
      checkUpdate(asked: false)
    }
  }

  // The suggestion box: one closed table on the server, read only by me. Five a day per person.
  func sendIdea() {
    let text = settings.ideaField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.count >= 3 else { return settings.say(L("Écris au moins quelques mots.")) }
    settings.say(L("Envoi…"))
    let who = scorePage.pseudo ?? perso.surnom ?? ""
    boardCall("suggest", ["p_owner": scorePage.owner, "p_pseudo": who, "p_text": text, "p_version": String(installedVersion.prefix(7))]) {
      [weak self] code, _ in
      guard let page = self?.settings else { return }
      if (200..<300).contains(code) {
        page.ideaField.stringValue = ""
        page.say(L("Merci ! Ton idée est bien arrivée ✓"))
      } else {
        page.say(L("Pas envoyé : 5 idées par jour au maximum, ou pas de connexion."))
      }
    }
  }

  // The welcome again, with a way back; the old answers stay in perso.avant.json.
  func redoPerso() {
    guard accueil == nil else { return }
    pop.performClose(nil)
    let welcome = Accueil()
    welcome.done = restartApp
    welcome.window.contentView?.subviews.compactMap { $0 as? NSButton }.first { $0.title == L("Quitter") }?.title = L("Annuler")
    welcome.message.stringValue = L("Tes anciennes réponses sont gardées au cas où.")
    welcome.cancel = { [weak self] in
      self?.accueil = nil
      self?.update()
    }
    accueil = welcome
    update()
    welcome.show()
  }
}
