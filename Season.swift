import Foundation

// The season follows this Mac's calendar: nothing is downloaded or generated, so it costs no tokens
// and needs no update. Add a season here and its decoration in sprite().
func season(_ date: Date = Date()) -> String? {
  let cal = Calendar.current
  let month = cal.component(.month, from: date), day = cal.component(.day, from: date)
  if (month == 12 && day >= 1) || (month == 1 && day <= 6) { return "noel" }
  return nil
}
// The blow the player chooses: 0 lash, 1 snowball. Until they choose, winter means snowballs.
var throwMode: Int { prefs.object(forKey: "throw") != nil ? prefs.integer(forKey: "throw") : (christmas ? 1 : 0) }
var christmas: Bool { season() == "noel" }

let santaHat = [
  "    ww   ",
  "   rrr   ",
  "  rrrrr  ",
  " rrrrrrr ",
  "rrrrrrrrr",
  "wwwwwwwww",
]
let santaColors: [Character: Int] = ["r": 0xe0343f, "w": paper]
