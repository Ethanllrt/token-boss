# Installer Token Boss

Il te faut un **Mac**. Ça ne marche ni sur Windows ni sur téléphone. Compte quelques minutes (plus la première fois, le temps de télécharger les outils d'Apple).

## Méthode 1 : ton IA le fait (Claude Code, Codex, Cursor)
Colle-lui ce message :

> Clone https://github.com/Ethanllrt/token-boss et installe-moi Token Boss.

Quand la fenêtre **Bienvenue** s'ouvre, passe à « Remplir l'accueil ».

## Méthode 2 : toi-même, sans IA
1. Ouvre **Terminal** : appuie sur `Cmd + Espace`, tape `Terminal`, puis Entrée.
2. Colle cette ligne et appuie sur Entrée. Si une fenêtre propose d'installer les outils, clique **Installer** et attends la fin. S'ils sont déjà là, Terminal le dit : continue.

```bash
xcode-select --install
```

3. Colle ensuite celle-ci :

```bash
git clone https://github.com/Ethanllrt/token-boss && cd token-boss && bash build.sh && open "/Applications/Token Boss.app"
```

## Remplir l'accueil
1. Langue, pays (facultatif), puis ton ou tes IA. Obligatoires : l’IA, le prénom et, si tu paies, le prix.
2. Les surnoms et expressions : choisis dans les listes ou écris les tiens.
3. Ton perso (facultatif) : glisse ta photo dans le cadre, puis **Dessiner via…** (ton IA). La photo part alors chez cette IA, sur ton compte.
4. Les répliques (facultatif) : **Répliques écrites par…**, modifiables ensuite.
5. Si l'app ne peut pas parler à ton IA, elle copie la demande et ouvre son site : colle-la là-bas, copie la réponse, colle-la dans l'accueil et clique **Utiliser la réponse**.
6. Clique **C'est parti !**.

## Ensuite
- L'icône est en haut de l'écran, dans la barre des menus. Les mascottes apparaissent quand une app d’IA est devant.
- macOS peut demander le micro ou les notifications : c'est toi qui choisis, l'app marche sans.

**Changer mes réglages** : quitte Token Boss depuis son menu, puis lance :

```bash
open -n "/Applications/Token Boss.app" --args --accueil
```

**Mettre à jour** : ouvre le menu de Token Boss et clique sur **Mettre à jour** (en bas). Quand une nouvelle version existe, le bouton devient « Nouvelle version : installer ». L'app redémarre seule, tes réglages et ton perso restent. N'installe pas pendant que Claude travaille capot fermé.

Si ta version n'a pas encore ce bouton, fais-le une dernière fois à la main.

**À la main** (ta personnalisation reste : pas besoin de refaire l'accueil)

```bash
cd token-boss && git pull && bash build.sh && { pkill -f "Token Boss.app/Contents/MacOS/TokenBoss"; sleep 1; open "/Applications/Token Boss.app"; }
```

Avec une IA : « Mets à jour Token Boss depuis son dépôt. » Tes réglages sont rangés dans `~/Library/Application Support/Token Boss/`, hors du projet : la mise à jour n'y touche pas.

**Désinstaller** : clique « Retirer » si tu as activé l'écran rabattu, quitte l'app, puis mets `/Applications/Token Boss.app` à la corbeille.

## Si ça bloque
| Message | Quoi faire |
| --- | --- |
| `command not found: swiftc` ou `git` | Termine l'étape 2, puis recommence l'étape 3. |
| `destination path 'token-boss' already exists` | Tu l'as déjà : utilise « Mettre à jour ». |
| `Permission denied` sur `/Applications` | Il faut un compte administrateur sur ce Mac. |
| Autre erreur | Copie tout le message et donne-le à ton IA. |
