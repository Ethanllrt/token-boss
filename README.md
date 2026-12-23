# Token Boss

Deux mascottes en pixel art sur ton IA (Claude, ChatGPT, Codex, Gemini, Muse, Vibe, Grok, Perplexity, Copilot, DeepSeek, Cursor), en 12 langues, et une veille qui attend que Claude Code ait fini. App macOS dans la barre des menus, en Swift, sans dépendance.

**[Guide d’installation pas à pas](INSTALLER.md)**

## Installer et l'adapter avec ton IA
Ouvre Claude Code (ou Codex) et colle :

> Clone https://github.com/Ethanllrt/token-boss et installe Token Boss en le personnalisant pour moi.

Il compile l'app. Au premier lancement, un accueil en 5 étapes demande langue et pays, IA, prénom et abonnement, perso, objet à lancer. Seuls l’IA, le prénom et le prix d’un abonnement payant sont obligatoires. Glisse ta photo dans le cadre : « Dessiner via <ton IA> » la transforme en perso et « Répliques écrites par <ton IA> » les adapte à vos surnoms. Claude Code (et Codex pour ChatGPT) répondent directement ; pour les autres, l’app copie la demande et ouvre ton IA.

Pour changer à la main : `~/Library/Application Support/Token Boss/perso.json` (modèle : `perso.exemple.json`). Supprime le fichier pour revenir aux valeurs par défaut. Pour l’ouvrir au démarrage du Mac : menu, écrou, « Ouvrir au démarrage du Mac ».

## Installer sans IA
Ton IA ne peut pas lancer de commandes (ChatGPT ou Gemini dans le navigateur) ? Colle ceci dans l’app Terminal :

```bash
git clone https://github.com/Ethanllrt/token-boss && cd token-boss && bash build.sh && open "/Applications/Token Boss.app"
```

Il faut un Mac avec les outils de développement Apple (`xcode-select --install`).

```bash
bash build.sh
```

L'app est copiée dans `/Applications` et se trouve avec Spotlight. Elle est signée en local : sur un autre Mac, chacun la compile avec la même commande.

## Jouer
- Une IA qui n’est pas dans la liste : choisis « Autre » à l’accueil et écris le nom de son app. L’app ne voit que les applications, pas les onglets du navigateur ; un site ajouté au Dock (Safari) ou installé comme app (Chrome, Edge) est reconnu par son nom. La veille automatique et les tokens ne suivent que Claude Code.
- Les mascottes n'apparaissent que quand une app d’IA est au premier plan. Attrape-les à la souris : la place est mémorisée par application.
- Clique sur l'IA pour la fouetter, sur ton avatar pour qu'elle riposte. Celui qui frappe reprend la vie que l'autre perd (six points chacun).
- Cinq coups rapprochés d'un même côté donnent 8 secondes de turbo à la mascotte fouettée. Chaque coup d'une série va plus vite, jusqu'à trois fois.
- Environ 4 secondes de frappe ou de dictée dans une app IA rendent de la vie, sans lire ce que tu tapes.
- La règle « TAILLE » va de 50 à 160 %.

| Raccourci | Fonction |
| --- | --- |
| Ctrl Option B | Masquer ou réafficher (masquer coupe le micro) |
| Ctrl Option M | Micro : claquer des mains déclenche un coup |
| Ctrl Option S | Bruitages |
| Ctrl Option X | Coup manuel |
| Ctrl Option T | Ouvrir le menu |

## Mise à jour
Le bouton **Mettre à jour**, en bas du menu, télécharge la dernière version publiée ici, la compile sur ton Mac et relance l’app. Réglages et perso ne bougent pas. À l’ouverture du menu (au plus une fois par heure), l’app demande à GitHub s’il existe une nouvelle version ; rien d’installé sans ton clic.

## Claude Code
Token Boss lit les journaux de `~/.claude/projects`, sans rien modifier et sans rien envoyer.

## Classement
Deux vues : **Cette semaine**, remise à zéro chaque lundi (heure de Paris), et **Depuis toujours**.

L’onglet **Classement** compte les coups donnés, les coups reçus, les soins et la plus longue série. Il faut avoir son propre perso pour participer (bouton « Créer mon perso » sinon). Rien n’est envoyé tant que tu n’as pas cliqué « Participer ». Ensuite, partent en ligne ton pseudo, ton perso, ton pays si tu l’as choisi, ton objet, ton IA principale, ces quatre nombres et ceux de la semaine (gardés 8 semaines) ; ton code d’équipe aussi, à chaque clap. Les autres voient tout sauf le code ; « Quitter » efface tes scores et ton perso. La base est décrite dans `supabase.sql`. Les scores sont déclarés par chaque app : c’est un jeu entre amis, pas un classement infalsifiable.

- **Barre des menus** : `● 4 min` il travaille, `● ?` il attend ta réponse (question ou plan), `✓` fini.
- **Commandes en arrière-plan** (rendu, build) : elles comptent comme du travail ; au-delà d’une heure, seulement tant qu’elles calculent.
- **Temps** : `● 30 min · ≈5 restantes`. L’estimation vient de la durée de tes anciennes tâches, ce n’est qu’un ordre d’idée.
- **Alerte de fin** : son et notification. macOS demande l’autorisation une fois.
- **Pendant qu’il travaille**, le Mac ne s’endort pas tout seul. À la fin, avec « Veille quand Claude a fini », il se met en veille si le capot est fermé ou si personne n’y touche depuis 5 minutes (jamais pendant une vidéo ou un appel). Capot fermé pendant le travail : il faut l’option « Continuer écran rabattu ».
- **Tokens du jour**, en haut du menu, en chiffres complets : depuis minuit, envoyés plus écrits par Claude Code sur ce Mac (le cache relu n’est pas compté). Clique sur le chiffre : le détail par projet (ou par conversation quand il n’y a pas de dossier).

### Méga clap

Si au moins deux participants (huit au plus) claquent dans la même seconde environ, chaque Mac concerné affiche un méga clap plein écran avec les persos de la coalition. Réglages, « Méga clap avec » : mon équipe (un code à partager), le monde (20 minutes au moins entre deux) ou coupé. Seuls l’instant du clap et l’équipe sont envoyés (effacés après une heure au plus, au prochain clap reçu), et seulement si tu participes au classement. L’effet arrive environ 2 secondes après. Le serveur ne sait pas où vous êtes : deux claps simultanés à deux endroits comptent aussi.

## Onglet « Éveil »
- Durées de 15 min à 8 h, **Auto** (sans limite, jusqu'à la fin de Claude) ou jusqu'à une heure choisie.
- **Veille quand Claude a fini** (activée par défaut) : chaque minute, l'app regarde si Claude travaille encore, commandes en cours comprises. S'il a fini, elle coupe l'éveil, puis met le Mac en veille si le capot est fermé ou si personne n'y touche depuis 2 minutes (1 à 2 minutes après la fin). Le journal est dans `~/Library/Logs/TokenBoss.log`.
- **Continuer écran rabattu** : le mot de passe administrateur est demandé une fois et installe `/etc/sudoers.d/tokenboss`, qui autorise uniquement `pmset -a disablesleep 0` et `1`. Tout programme de ta session peut alors les lancer sans mot de passe. « Retirer » supprime la règle. La veille normale revient à la fin, au seuil de batterie ou si l'app se ferme. Ne range pas le Mac dans un sac pendant ce temps : il chauffe.

## Batterie
Au repos, l’app ne fait presque rien. Le micro des claps se coupe après 2 minutes sans toi, car allumé il empêche le Mac de dormir. Pour économiser pendant l’éveil, laisse « Écran » sur « Peut s’éteindre ».

## Limites
- Seul Claude Code est suivi, pas le chat Claude classique ni ChatGPT.
- Une demande d'autorisation d'outil n'est pas distinguée d'un travail en cours.
- Une session muette depuis 30 minutes, ou une commande de plus d'une heure, ne compte plus.

## Tester
```bash
"Token Boss.app/Contents/MacOS/TokenBoss" --test
```
La mise en veille est remplacée pendant les tests. Une seule partie : `--test objets` (ou `langues`, `persos`, `classement`, `danses`, `base`, `veille`, `suivi`, `maj`, `accueil`, `repos`).

## Lanceur facultatif
`claude-boss` démarre Claude Code avec des hooks (`hooks.json`) qui animent la mascotte pour cette session.

## Désinstaller
Clique « Retirer » si tu as activé l'écran rabattu, quitte l'app, puis supprime-la de `/Applications`.

Copie personnelle : adapte-la pour toi, ne la redistribue pas. Projet personnel, sans affiliation avec Anthropic, OpenAI ni aucune autre marque citée.

### Combat de boss

Un méga clap lance un combat contre Claude sur l’écran de chaque participant. Le serveur garde les instants des claps de la coalition ; chaque Mac en déduit le même combat : 3 phases, 10 attaques (« rate limit », « hallucination »…), vie = 26 par joueur. Pendant une attaque il faut arrêter de claquer : chaque clap soigne alors Claude. Claude ne frappe que ceux qui arrêtent de le fouetter. On fouette en claquant ou en cliquant n’importe où ; chaque coup envoie ton perso autour de Claude (saut, salto, tour à 360°, fouets de couleurs différentes) et, à la victoire, tous sautent sur sa tête et l’aplatissent. Chaque joueur a 100 de vie : Claude le frappe s’il se tait plus d’une seconde (hors attaques) ou s’il claque pendant une attaque. K.O. = il regarde ; tout le monde K.O. = défaite. Échap ou le bouton « Quitter le combat » pour sortir. Victoire : +1 ♥ de lien avec Claude et l’équipe récupère de l’énergie. Les décisions sont dans `Fight.swift`, la base dans `supabase.sql`.

### Animations

Un perso que l’app déplace (fenêtre redimensionnée, retour à l’écran) descend en parachute ou monte sur des fusées, et atterrit dans la poussière. Là où tu poses ton perso à la main, il reste.

## Combo, écrou et boîte à idées

- **Combat :** c'est ton rythme qui décide. Des coups rapprochés (moins de 0,45 s) construisent un combo, chaque série de 3 ajoute des dégâts (jusqu'à ×5). À 3 clics par seconde ou plus tu gagnes ; à 1 ou 2, Claude te met KO.
- **Écrou (réglages) :** l’objet lancé, le son, l’ouverture au démarrage du Mac, les effets réduits, le décor de saison, les raccourcis et leur barre, « Mettre à jour », « Refaire mon perso et mes répliques » (anciennes réponses gardées) et la boîte à idées. Un point doré sur l’écrou signale une nouvelle version.
- **Boîte à idées :** envoyée avec ton pseudo, 5 par jour au maximum, lisible seulement par le propriétaire du projet (table `ideas`, `supabase.sql`).
- **Gentils :** chaque prompt envoyé à Claude compte, en plus des soins.
