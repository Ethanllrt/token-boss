# Token Boss : installer et personnaliser

Quand quelqu’un ouvre ce dossier et veut l'installer ou l'adapter, fais-le en quelques minutes, dans sa langue.

1. Vérifie `swiftc --version`. S'il manque, demande-lui de lancer `xcode-select --install`.
2. Pose tout en **une seule fois** (chaque question est facultative) :
   - Ton prénom ?
   - Quelle IA tu utilises le plus, et quel abonnement (prix) ?
   - Deux petits mots ou expressions à toi, à glisser dans les répliques ?
   - Des répliques précises que ton perso ou ton IA doit dire ? Sinon, garde celles par défaut.
   - Ton avatar : envoie une photo, ou décris cheveux, peau, lunettes et tenue.
3. Écris `~/Library/Application Support/Token Boss/perso.json` à partir de `perso.exemple.json`. N'écris que ce que la personne a donné. Champs : `nom`, `ia`, `prix`, `tics` (2), `repliquesIA`, `cris` (dits quand on fouette l'IA), `bosse`, `fini`, `attend`, `couleurs`, `tete`, `haut`, `apps`. Dans les textes, `{nom} {a} {b} {prix} {ia}` sont remplacés.
   - Si son IA n’est ni Claude, ni ChatGPT, ni Codex (Gemini, Cursor, Le Chat…), mets le nom de l’app Mac dans `apps`, et son nom dans `ia`. Dis-lui que la veille automatique et les tokens ne suivent que Claude Code.
4. Avatar : commence par `couleurs`. Si la coiffure, les lunettes ou la tenue diffèrent, redessine `tete` (17 lignes, 19 caractères maximum) et `haut` (8 lignes, 18 caractères maximum), en partant de `defaultHead` et `defaultJacket` dans `Art.swift`, avec les mêmes lettres. Espace = transparent.
5. Quitte Token Boss s’il tourne, puis `bash build.sh`, puis `"/Applications/Token Boss.app/Contents/MacOS/TokenBoss" --apercu apercu.png`. Regarde l'image, corrige jusqu'à ce que ce soit ressemblant, et montre-la.
6. `open "/Applications/Token Boss.app"`. L'app relit `perso.json` à chaque lancement : après un changement, quitte-la et rouvre-la.

Ne tape jamais de mot de passe et ne clique pas « Autoriser » à sa place (micro, notifications, écran rabattu).
La photo sert seulement à dessiner : ne la copie pas dans le dépôt et ne la publie pas.
