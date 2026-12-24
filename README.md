# La Grotte aux marées (titre provisoire)

Un jeu d'usine en 3D dans une grotte marine. On fait pousser des **filaments lumineux** qui transportent le cuivre,
on installe des foreuses, des fours-champignons et des moulins à marée, et on livre au **Cœur de la grotte**.

Toutes les deux minutes et demie, **la mer entre puis ressort**. Les cases basses, riches en cuivre et seules à
accueillir les moulins, sont noyées à marée haute : les machines qui y sont s'arrêtent. Construire en bas ou à
l'abri en hauteur ? C'est le choix au cœur du jeu.

- **Jouer (navigateur)** : <https://serveur.tail43c9a7.ts.net/grotte-aux-marees/>
- **Windows** : `GrotteAuxMarees.exe`, à la même adresse
- Fait pour **PC** (souris et clavier). La partie est gardée sur l'appareil.

## Commandes

| Touche | Action |
| --- | --- |
| Z Q S D (W A S D) ou flèches | se déplacer (Maj = plus vite) |
| A / E (Q / E), clic droit glissé | tourner la vue |
| Molette, clic du milieu glissé | zoomer, déplacer la vue |
| 1 à 6 | choisir un bâtiment |
| Clic gauche | construire (filament : cliquer et glisser) |
| R (Maj + R) | tourner le bâtiment |
| X | démolir (clic ou glisser) |
| Ctrl + Z | annuler |
| Clic droit, Échap | reposer l'outil ; Échap : menu |
| H | aide |

## Le lot 1

- Une grotte de 34 × 22 cases sur trois étages, la mer à l'est.
- La marée : 55 s basse, 20 s de montée, 55 s haute, 20 s de descente.
- Bâtiments : filament, foreuse, four-champignon, bobineuse (débloquée par les objectifs), moulin à marée, coffre,
  et le Cœur de la grotte.
- Énergie : le Cœur en donne un peu, les moulins beaucoup quand la mer bouge.
- Six objectifs pour apprendre. Sauvegarde automatique ; au retour, l'usine a livré pendant l'absence (8 h au plus).
- Qualité graphique haute ou basse (menu Échap).

## Technique

- **Godot 4.8**, GDScript, rendu « Compatibilité » (marche aussi dans le navigateur).
- Tout est dessiné par le code : aucune image ni aucun modèle importé.
- `scripts/simulation.gd` : la simulation, **sans affichage**, à pas fixe (20 par seconde), déterministe.
  `scripts/donnees.gd` : bâtiments, recettes, objectifs et carte (tout ce qui se règle).
- `scripts/monde.gd` (3D), `camera.gd`, `construction.gd`, `interface.gd`, `main.gd` (sauvegarde, absence).

### Essais

```sh
sh outils/godot.sh godot --headless --import                 # une fois
sh outils/godot.sh godot --headless -s tests/simulation.gd   # les règles
sh outils/godot.sh godot --headless -s tests/commandes.gd    # souris et clavier
sh outils/godot.sh xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . -- capture build/cap/image.png 100
sh outils/exporter.sh                                         # build/web : version web + .exe Windows
```

Les scripts lancent Godot dans l'image du serveur (`ceep3/godot:4.8`), sur 4 cœurs au plus.

### Sur le serveur CEEP3

`docker compose up -d --build` → <http://127.0.0.1:3021> (le Caddy du serveur publie `/grotte-aux-marees/`).
Le déployeur reconstruit le jeu après chaque fusion sur `main`.
