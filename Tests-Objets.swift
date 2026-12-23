import Cocoa

// objets lancés : `--test objets` ne lance que cette partie.
func testObjets() {
  assert(lancer("fouet").impact == 0.15 && lancer("neige").impact == 0.4 && lancer("inconnu").id == "fouet" && lancer(nil).id == "fouet")
  // The choice made before "lancer" existed is kept, and gives way to a new one.
  prefs.removeObject(forKey: "lancer")
  prefs.set(1, forKey: "throw")
  assert(monLancer.id == "neige")
  prefs.set(0, forKey: "throw")
  assert(monLancer.id == "fouet")
  monLancer = lancer("neige")
  assert(monLancer.id == "neige" && prefs.integer(forKey: "throw") == 0)
  prefs.removeObject(forKey: "throw")
  prefs.removeObject(forKey: "lancer")
  assert(monLancer.id == (season() == "noel" ? "neige" : "fouet"))
}
