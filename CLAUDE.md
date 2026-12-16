# Token Boss : installer et personnaliser

Quand quelqu’un ouvre ce dossier et veut l'installer ou l'adapter, fais-le en quelques minutes, dans sa langue.

1. Vérifie `swiftc --version`. S'il manque, demande-lui de lancer `xcode-select --install`.
2. `bash build.sh`, puis `open "/Applications/Token Boss.app"`. Au premier lancement, l'app affiche un accueil obligatoire (prénom, IA, abonnement, surnoms, avatar, répliques) : laisse la personne le remplir, n’écris pas `perso.json` à sa place. Termine en lui disant de remplir la fenêtre « Bienvenue » qui vient de s’ouvrir.
3. Pour l'avatar, elle peut t'envoyer sa photo avec le texte copié par « Copier la demande » : réponds avec le JSON demandé, qu'elle collera dans l'accueil.
4. Pour changer ensuite : édite `~/Library/Application Support/Token Boss/perso.json` (modèle : `perso.exemple.json`), puis quitte et rouvre l'app. `open -n "/Applications/Token Boss.app" --args --accueil` rouvre l'accueil.

Mise à jour : `git pull`, `bash build.sh`, puis quitte et rouvre l’app. Ne supprime et ne réécris jamais `perso.json` : la personne ne doit rien refaire.

Ne tape jamais de mot de passe et ne clique pas « Autoriser » à sa place (micro, notifications, écran rabattu).
La photo sert seulement à dessiner : ne la copie pas dans le dépôt et ne la publie pas.
