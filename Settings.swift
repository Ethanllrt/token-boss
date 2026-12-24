import AppKit
import ServiceManagement

// The cog: what is rarely needed (updating, redoing the character) lives here, off the main pages.
let cogTab = [
  "    ###    ", " ## ### ## ", " ######### ", "  ##   ##  ", "###     ###", "###     ###", "###     ###",
  "  ##   ##  ", " ######### ", " ## ### ## ", "    ###    ",
]

// The global shortcuts (⌃⌥ + B X M S T) are off until someone asks for them.
var shortcutsOn: Bool { prefs.bool(forKey: "shortcuts") }
// Shortcuts can keep working while their on-screen legend is hidden.
var showHints: Bool { shortcutsOn && !prefs.bool(forKey: "hintHidden") }

// One line of the settings. Each list below lives in the file of the feature it belongs to; a section shows up
// as soon as a list names it. `aide` is the small grey sentence under the line.
struct Reglage {
  let section, titre: String
  var valeur: () -> String = { "" }
  var choix: () -> [(String, () -> Void)] = { [] }  // one choice = a switch; none = greyed out
  var vue: (() -> NSView)? = nil  // its own drawing instead, 324 points wide
  var aide: () -> String = { "" }
}
var reglages: [Reglage] {
  // What changes the game first, what is set once last. An update waiting to be installed goes on top.
  let rest = reglagesLancer + reglagesPersos + reglagesGeneral + reglagesClassement + reglagesLettre + reglagesLangue
  return b.updateKey.active ? reglagesMaj + rest + reglagesIdee : rest + reglagesMaj + reglagesIdee
}
var reglagesMaj: [Reglage] { [Reglage(section: "Token Boss", titre: "", vue: { b.updateKey })] }
var reglagesIdee: [Reglage] {
  [Reglage(section: L("Une idée pour Token Boss ?"), titre: "", vue: { b.settings.ideaBox },
    aide: { L("Elle m’arrive directement, avec ton pseudo. Rien d’autre ne part.") })]
}
var reglagesGeneral: [Reglage] {
  let section = L("Général"), persos = L("Persos")
  func onOff(_ on: Bool) -> String { on ? L("ON") : L("OFF") }
  return [
    Reglage(section: persos, titre: L("Décor de saison"), valeur: { onOff(!prefs.bool(forKey: "sansDecor")) },
      choix: { [("", { b.settle { prefs.set(!prefs.bool(forKey: "sansDecor"), forKey: "sansDecor") }; b.update() })] }),
    Reglage(section: persos, titre: L("Refaire mon perso et mes répliques"), choix: { [("", { b.redoPerso() })] }),
    Reglage(section: section, titre: L("Son"), valeur: { onOff(b.sound) }, choix: { [("", { b.toggleSound() })] }),
    Reglage(section: section, titre: L("Ouvrir au démarrage du Mac"), valeur: { loginTitle }, choix: { [("", { b.toggleLogin() })] }),
    Reglage(section: section, titre: L("Effets réduits"), valeur: { macReducesMotion ? L("Suit macOS") : onOff(effetsReduits) },
      choix: { macReducesMotion ? [] : [("", { prefs.set(!effetsReduits, forKey: "effetsReduits") })] },
      aide: { L("Moins de secousses et de flashs.") }),
    Reglage(section: section, titre: L("Raccourcis clavier"), valeur: { onOff(shortcutsOn) }, choix: { [("", { b.toggleShortcuts() })] },
      aide: { shortcutsOn ? L("⌃⌥B ON/OFF · X Clap · M Micro · S Son · T Menu") : L("Désactivés : ⌃⌥ + B, X, M, S, T ne font rien.") }),
  ] + (!shortcutsOn ? [] : [
    Reglage(section: section, titre: L("Barre des raccourcis"), valeur: { onOff(!prefs.bool(forKey: "hintHidden")) },
      choix: { [("", { b.toggleHint() })] }),
  ])
}
var macReducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
var effetsReduits: Bool { macReducesMotion || prefs.bool(forKey: "effetsReduits") }
// Asks macOS each time: the player can also change it in System Settings.
var loginTitle: String {
  guard !testing, #available(macOS 13, *) else { return L("OFF") }
  switch SMAppService.mainApp.status {
  case .enabled: return L("ON")
  case .requiresApproval: return L("À autoriser")
  default: return L("OFF")
  }
}

final class SettingsPage: NSView {
  final class Page: NSView { override var isFlipped: Bool { true } }
  final class Card: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ rect: NSRect) { glass(0, 0, bounds.width, bounds.height) }
  }
  override var isFlipped: Bool { true }
  let scroll = NSScrollView(), ideaField = NSTextField(), ideaBox = Page(frame: NSRect(x: 0, y: 0, width: 324, height: 122))
  var rows = [(reglage: Reglage, key: Key, aide: NSTextField?)]()
  var note = "", count = 0
  override init(frame: NSRect) {
    super.init(frame: frame)
    scroll.frame = NSRect(x: 0, y: 44, width: frame.width, height: frame.height - 88)
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.scrollerStyle = .overlay
    addSubview(scroll)
    ideaField.frame = NSRect(x: 0, y: 0, width: 324, height: 76)
    ideaField.placeholderString = L("Une idée, une envie, un bug…")
    ideaField.font = police(13, .regular)
    ideaField.setAccessibilityLabel(L("Une idée pour Token Boss ?"))
    ideaField.isBezeled = true
    ideaField.bezelStyle = .roundedBezel
    ideaField.usesSingleLineMode = false
    ideaField.lineBreakMode = .byWordWrapping
    ideaField.cell?.wraps = true
    ideaField.cell?.isScrollable = false
    ideaBox.addSubview(ideaField)
    ideaBox.addSubview(Key(L("Envoyer mon idée"), 0, 84, 324, 36) { b.sendIdea() })
  }
  required init?(coder: NSCoder) { fatalError() }
  func say(_ text: String) {
    note = text
    needsDisplay = true
  }
  override func draw(_ rect: NSRect) {
    box(0, 0, bounds.width, bounds.height, 0x170e20, 0, 0.97)
    label(L("Réglages"), 190, 14, 16, lime, false, true)
    label(note, 190, bounds.height - 38, 11, gold, false, true)
    if !installedVersion.isEmpty { label("Token Boss · " + installedVersion.prefix(7), 190, bounds.height - 20, 10, 0x8a86a0, false, true) }
  }

  // Lays the lines out from `reglages`: called when the page opens, or when a choice adds or renames lines.
  // The page stays scrolled where it was.
  func rebuild() {
    let top = scroll.contentView.bounds.origin
    let page = Page(frame: NSRect(x: 0, y: 0, width: bounds.width, height: 0)), all = reglages
    var y = 4.0
    count = all.count
    rows = []
    func text(_ s: String, _ size: Double, _ color: Int, _ x: Double, _ width: Double, _ weight: NSFont.Weight, in view: NSView, at top: Double) -> NSTextField {
      let field = NSTextField(wrappingLabelWithString: s)
      field.font = police(size, weight)
      field.textColor = c(color)
      field.isSelectable = false
      if rtl { field.alignment = .right }
      field.frame = NSRect(x: x, y: top, width: width, height: field.sizeThatFits(NSSize(width: width, height: 200)).height)
      view.addSubview(field)
      return field
    }
    var sections = [String]()
    for r in all where !sections.contains(r.section) { sections.append(r.section) }
    for section in sections {
      y += text(section, 13, lime, 22, 336, .heavy, in: page, at: y).frame.height + 6
      let card = Card(frame: NSRect(x: 16, y: y, width: 348, height: 0))
      var line = 12.0
      for r in all where r.section == section {
        if let view = r.vue?() {
          if !r.titre.isEmpty { line += text(r.titre, 13, paper, 12, 324, .heavy, in: card, at: line).frame.height + 6 }
          view.setFrameOrigin(NSPoint(x: 12, y: line))
          card.addSubview(view)
          line += view.frame.height
        } else {
          let at = rows.count, wide = r.valeur().isEmpty  // nothing to show: the line is one big button
          let key = Key(wide ? r.titre : "", 12, Int(line), 324, wide ? 36 : 28) { [weak self] in self?.pressed(at) }
          if !wide {
            let title = text(r.titre, 13, paper, 12, 186, .semibold, in: card, at: line)
            // Both on the same middle, whether the title takes one line or two.
            let height = max(28, title.frame.height)
            title.setFrameOrigin(NSPoint(x: 12, y: line + (height - title.frame.height) / 2))
            key.setFrameOrigin(NSPoint(x: 12, y: line + (height - 28) / 2))
            line += height
          } else {
            line += 36
          }
          card.addSubview(key)
          rows.append((r, key, nil))
        }
        if !r.aide().isEmpty {
          let help = text(r.aide(), 11, 0xbab6ce, 12, 324, .regular, in: card, at: line + 4)
          line += help.frame.height + 4
          if r.vue == nil { rows[rows.count - 1].aide = help }
        }
        line += 10
      }
      card.setFrameSize(NSSize(width: 348, height: line + 2))
      card.retourner()
      page.addSubview(card)
      y += line + 14
    }
    page.setFrameSize(NSSize(width: bounds.width, height: y))
    scroll.documentView = page
    page.scroll(top)
    refresh()
  }
  // Values only, in place: the page does not jump under the pointer.
  func refresh() {
    for (r, key, aide) in rows {
      let value = r.valeur()
      if !value.isEmpty {
        let several = r.choix().count > 1
        key.title = value + (several ? "  ▾" : "")
        let width = max(64, min(180, ceil((key.title as NSString).size(withAttributes: [.font: police(12)]).width) + 24))
        key.frame = NSRect(x: rtl ? 12 : 336 - width, y: key.frame.minY, width: width, height: 28)
        key.setAccessibilityLabel(r.titre + ", " + value)
        key.active = value == L("ON")
        key.dim = r.choix().isEmpty
      }
      aide?.stringValue = r.aide()
      key.needsDisplay = true
    }
    // A choice may bring a longer help or another line: the ones below make room for it.
    let taller = rows.contains { $0.aide.map { $0.sizeThatFits(NSSize(width: 324, height: 200)).height != $0.frame.height } ?? false }
    if taller || reglages.count != count { rebuild() }
  }
  func pressed(_ row: Int) {
    let r = rows[row].reglage, choices = r.choix()
    if choices.count > 1 {
      popMenu(choices.map { choice in (choice.0, { choice.1(); self.refresh() }) }, current: r.valeur(), under: rows[row].key)
    } else {
      choices.first?.1()
      refresh()
    }
  }
}

extension Boss {
  func makeSettings() -> SettingsPage {
    let page = SettingsPage(frame: NSRect(x: 0, y: 46, width: 380, height: 610))
    page.isHidden = true
    return page
  }

  func toggleShortcuts() {
    settle { prefs.set(!shortcutsOn, forKey: "shortcuts") }
    bindKeys()
    layoutLower()
    update()
  }
  // Hides the legend only: the keys keep working. Characters step down when the bar leaves, up when it returns.
  func toggleHint() {
    guard shortcutsOn else { return }
    settle { prefs.set(!prefs.bool(forKey: "hintHidden"), forKey: "hintHidden") }
    layoutLower()
    update()
  }
  func toggleLogin() {
    guard !testing, #available(macOS 13, *) else { return }
    let app = SMAppService.mainApp
    do {
      switch app.status {
      case .enabled: try app.unregister()
      case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
      default: try app.register()
      }
    } catch { settings.say(L("macOS a refusé : {0}", error.localizedDescription)) }
  }

  // Each page gets the height of its content: no empty band under it.
  func fitPopover() {
    guard !testing else { return }
    let height: Double
    if !settings.isHidden {
      height = 656
    } else {
      switch prefs.integer(forKey: "tab") {
      case 0: height = 620 - shift
      case 1: height = 620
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
    // The page of the tab leaves for good: still there behind, it was drawn and took the clicks.
    for (n, page) in [ui, awakePage, scorePage].enumerated() { page.isHidden = on || n != prefs.integer(forKey: "tab") }
    fitPopover()
    gearKey.active = on
    gearKey.needsDisplay = true
    // One page at a time: while the cog is open, the current tab does not look selected too.
    for (n, tab) in tabs.enumerated() {
      tab.active = !on && n == prefs.integer(forKey: "tab")
      tab.needsDisplay = true
    }
    if on {
      settings.rebuild()
      if NSApp.mainMenu == nil { installEditMenu() }  // without an Edit menu, ⌘V does nothing here
      checkUpdate(asked: false)
    }
  }
  // Escape: one step back, then the menu closes.
  func escape() {
    if !settings.isHidden { showTab(prefs.integer(forKey: "tab")) } else if !details.isHidden { showDetails(false) } else { toggle() }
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
    welcome.cancel = { [weak self] in
      self?.accueil = nil
      self?.update()
    }
    welcome.build()  // its first button now says "Annuler"
    welcome.message.stringValue = L("Tes anciennes réponses sont gardées au cas où.")
    accueil = welcome
    update()
    welcome.show()
  }
}
