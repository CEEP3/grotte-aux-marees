# La Grotte aux marées (titre provisoire)

Un jeu d'usine en 3D dans une grotte marine. On fait pousser des **filaments lumineux** qui transportent le cuivre,
on installe des foreuses, des fours-champignons et des moulins à marée, et on livre au **Cœur de la grotte**.

Toutes les deux minutes et demie, **la mer entre puis ressort**. Les cases basses, riches en cuivre et seules à
accueillir les moulins, sont noyées à marée haute : les machines qui y sont s'arrêtent. Construire en bas ou à
l'abri en hauteur ? C'est le choix au cœur du jeu.

- **Jouer (navigateur)** : <https://serveur.tail43c9a7.ts.net/grotte-aux-marees/>
- **Windows** : `GrotteAuxMarees.exe`, à la même adresse
- **Linux** : `GrotteAuxMarees.x86_64`, à la même adresse (le rendre exécutable : `chmod +x GrotteAuxMarees.x86_64`)
- Fait pour **PC** (souris et clavier). La partie est gardée sur l'appareil.

Deux mondes : le **Grand chantier** (le jeu long, par défaut pour une nouvelle partie) et la **grotte aux marées**
d'origine (plus courte), au choix dans le menu (« Recommencer »).

## Commandes

On joue à la **première personne** (comme Satisfactory) ; **Tab** passe en vue de dessus pour planifier.

| Touche | Action |
| --- | --- |
| Z Q S D (W A S D) ou flèches | marcher (Maj = courir) ; vue de dessus : déplacer la vue |
| Souris | regarder ; on construit là où vise le viseur, au centre de l'écran |
| Espace | sauter, remonter à la surface de l'eau |
| Tab | première personne ↔ vue de dessus |
| Alt | montrer la souris (pour cliquer la barre d'outils) |
| Molette | changer d'outil ; vue de dessus : zoomer |
| A / E (Q / E), clic droit glissé | vue de dessus : tourner la vue |
| 0 à 9, G, B, N | choisir un bâtiment (G, B, N : constructeur, fusionneur, passerelle, dans le Grand chantier) |
| Clic gauche | construire (filament : cliquer et glisser) |
| R (Maj + R) | tourner le bâtiment |
| X | démolir (clic ou glisser) |
| Ctrl + Z | annuler |
| Clic droit, Échap | reposer l'outil ; Échap : menu |
| H | aide |

## Le Grand chantier (grand chantier, lots 1 et 2)

- Une **grande grotte** de 112 × 90 cases (5 400 cases ouvertes, 4 fois la grotte d'origine), fabriquée par
  `outils/carte_chantier.py` (toujours la même) : du cuivre près du centre, le fer loin, la nacre et les fonds à
  corail près de la mer. Une marée sur trois est grande dès le début.
- Au centre, le **Grand Phare** à reconstruire en **8 phases** (le but du jeu). Chaque phase demande beaucoup de
  pièces, apportées par des filaments, et ouvre un **palier**. Jouables : les phases 1 à 3 et les paliers 1 à 3.
- Le **Socle** (touche J, ou clic sur le Grand Phare) : les pièces de la phase en cours, et les **jalons** du palier,
  payés avec le stock du Cœur, dans l'ordre qu'on veut (bobineuse, fours, foreuses, logistique, moulins,
  assembleur, nasse, quai).
- **Pureté des gisements** : pauvre (2 fois plus lent), normal ou pur (2 fois plus rapide). Les gisements purs sont
  loin du Grand Phare ; la bulle d'un gisement dit sa pureté, et on les reconnaît à leurs gros cristaux.
- **Filaments Mk2 et Mk3** (2 et 3 fois plus rapides ; bleus, puis violets) : on améliore une ligne en la
  **retraçant** avec l'outil filament ; les objets en route gardent leur place. Ctrl+Z la remet comme avant.
- Nouvelles machines : le **constructeur** (G, 2 plaques → 1 poutre), le **fusionneur** (B, plusieurs lignes en
  une, chacune son tour) et la **passerelle** (N, deux lignes qui se croisent sans se mélanger).
- Nouvelles pièces : **poutres de fer**, **rotors** (2 poutres + 6 fils) et **cadres de nacre** (1 poutre + 3 nacres),
  à l'assembleur pour les deux derniers.
- Seize objectifs pour les premiers pas, puis le Grand Phare.

## La grotte aux marées (lots 1 à 5)

- Une grotte de 34 × 40 cases sur trois étages, la mer à l'est, et deux galeries qui s'ouvrent avec les objectifs :
  la **Galerie du Fer** (au sec, loin du Cœur) et la **Lagune de nacre** (presque tout est bas).
- La marée : 55 s basse, 20 s de montée, 55 s haute, 20 s de descente.
- Bâtiments : filament, foreuse, four-champignon, bobineuse, moulin à marée, coffre, répartiteur, assembleur,
  nasse à nacre (la seule machine qui ne travaille que sous l'eau), et le Cœur de la grotte.
- Objets : cuivre, fer, nacre → lingots, plaques, fils → circuits, lentilles → **lanternes de marée**.
- Énergie : le Cœur en donne un peu, les moulins beaucoup quand la mer bouge.
- Onze objectifs. Sauvegarde automatique ; au retour, l'usine a livré pendant l'absence (8 h au plus).
- Sons et musique fabriqués par le code ; qualité graphique, son et musique réglables (menu Échap).

## Technique

- **Godot 4.8**, GDScript, rendu « Compatibilité » (marche aussi dans le navigateur).
- Tout est dessiné par le code : aucune image ni aucun modèle importé.
- `scripts/simulation.gd` : la simulation, **sans affichage**, à pas fixe (10 par seconde), déterministe.
  Elle tient les très grandes usines : les objets des filaments ne sont suivis qu'au moment où ils arrivent au
  bout (leur position se calcule), les machines qui attendent leurs ingrédients dorment, et chaque bâtiment retient
  son voisin de devant. `scripts/carte_chantier.gd` : la grande grotte (fabriquée par l'outil).
- `scripts/monde.gd` dessine les machines en une fois par sorte de pièce (MultiMesh) ; seules celles proches de
  l'explorateur sont des modèles animés ; les filaments sont dessinés par zones de 16 × 16 cases.
  `scripts/donnees.gd` : bâtiments, recettes, objectifs et carte (tout ce qui se règle).
- `scripts/monde.gd` (3D), `camera.gd`, `construction.gd`, `interface.gd`, `sons.gd` (sons fabriqués au démarrage),
  `main.gd` (sauvegarde, absence), `compte.gd` (compte joueur du studio), `en_ligne.gd` (sauvegarde en ligne,
  amis, colis).
- `serveur/` : le code du jeu dans PocketBase (collections `grotte_parties` et `grotte_colis`, routes
  `/api/grotte/…`). Le déployeur du serveur le copie dans PocketBase après chaque fusion.

### Essais

```sh
sh outils/godot.sh godot --headless --import                 # une fois
sh outils/godot.sh godot --headless -s tests/simulation.gd   # les règles
sh outils/godot.sh godot --headless -s tests/commandes.gd    # souris et clavier (vue de dessus)
sh outils/godot.sh godot --headless -s tests/personne.gd     # la première personne
sh outils/godot.sh godot --headless -s tests/chantier.gd     # le Grand chantier (règles, sauvegarde compacte)
sh outils/godot.sh godot --headless -s tests/chantier2.gd    # le lot 2 : pureté, Mk2 et Mk3, fusionneur, passerelle, phases 2 et 3
sh outils/godot.sh godot --headless -s tests/chantier_jeu.gd # le Grand chantier dans le jeu, temps d'une image
sh outils/godot.sh godot --headless -s tests/charge.gd       # essai de charge : 3 000 machines, 10 000 filaments
sh outils/godot.sh xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . -- capture build/cap/image.png 100   # [lot2 | phare | compte | aide | personne | chantier | chantier-personne | socle] [x,z,distance]
sh outils/exporter.sh                                         # build/web : version web, .exe Windows, Linux
```

Essais de la partie en ligne, sur un **PocketBase d'essai** (jamais celui du serveur) : un `pb_data` vide, avec
les migrations et les hooks du Studio (`Studio/serveur/`) et de `serveur/`, lancé sur le port 8191
(image `socle-pocketbase`, `--network host`). Puis :

```sh
docker run --rm --network host -v "$PWD/tests":/e -w /e node:22-alpine node serveur.mjs      # les routes
docker run --rm --init --network host --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/projet -w /projet \
  ceep3/godot:4.8 godot --headless -s tests/en_ligne.gd -- http://127.0.0.1:8191/api            # le jeu
```

Les scripts lancent Godot dans l'image du serveur (`ceep3/godot:4.8`), sur 4 cœurs au plus.

### Sur le serveur CEEP3

`docker compose up -d --build` → <http://127.0.0.1:3021> (le Caddy du serveur publie `/grotte-aux-marees/`).
Le déployeur reconstruit le jeu après chaque fusion sur `main`.
