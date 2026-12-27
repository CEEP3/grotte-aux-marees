# Décisions

- **24/12/2026, 3D Godot, surtout PC** : choisi par le patron humain (proposition `Studio/propositions/2026-12-24-jeu-usine.md`,
  version C). Godot comme Bloomfall, pour réutiliser la chaîne du serveur (image, export web et Windows).
- **Rendu « Compatibilité »** : le même jeu tourne dans le navigateur et sur les vieux PC.
- **Simulation séparée de l'affichage**, à pas fixe de 0,05 s : les essais sans écran vérifient les règles, et la
  partie relue continue exactement pareil.
- **Un tapis = une file d'objets avec leur avancée** (0 → 1 dans la case), écart minimal 0,34 : pas de physique,
  quelques centaines d'objets coûtent presque rien. Affichage par MultiMesh.
- **La marée ne noie que les cases basses** (étage 0). Les machines noyées s'arrêtent, les filaments et les coffres
  continuent : on peut traverser la zone basse, mais pas y produire à marée haute. Les gisements bas vont deux
  fois plus vite, et les moulins ne se posent qu'en bas : la récompense du risque.
- **Énergie** : le Cœur donne 2/s (assez pour la première chaîne), un moulin 4/s quand la mer bouge, 1/s à marée
  haute, rien à marée basse (≈ 1,4/s en moyenne). Une machine sans énergie attend.
- **Réserve de départ** (2 foreuses, 1 four, 1 moulin, 1 coffre) : on commence sans rien payer. Démolir rend le
  bâtiment en réserve : on peut réorganiser sans peur.
- **Absence** : au retour, livraisons du dernier cycle de marée complet × temps passé, 8 h au plus. Simple et
  juste, sans rejouer des heures de simulation.
- **Touches physiques** pour se déplacer et choisir (ZQSD sur clavier français = WASD sur clavier anglais).
- **24/12/2026, lot 2** : validé par le patron humain (« fais tout ce que tu peux faire »).
- **Galeries fermées = roche** dans la simulation (tableau `ZONES` de la carte) : rien à part pour les galeries,
  les règles de construction restent les mêmes. Ouvrir une galerie refait le décor.
- **Nasse : l'inverse des autres machines** (ne travaille que noyée) : la marée haute devient utile, et la lagune
  pose la question « où stocker la nacre quand la mer redescend ? ».
- **Machines à plusieurs recettes** : la machine prend la première recette qu'elle peut faire, dans l'ordre des
  données (l'assembleur préfère les lanternes). Pas de choix de recette à régler : moins de clics.
- **Répartiteur** : chacun son tour vers les trois côtés d'où l'objet n'est pas venu, en sautant ceux qui sont pleins.
- **Sons fabriqués par le code** (petits échantillons calculés au démarrage, une cloche transposée pour la musique) :
  aucun fichier, aucune licence, quelques centaines de millisecondes au lancement.
- **24/12/2026, lot 3** : validé par le patron humain (« c'est fusionné, continue »).
- **Le compte du studio, pas un compte du jeu** : mêmes pseudo, mot de passe et amis que Ricochet ou Bloomfall
  (`compte.gd` repris de Bloomfall). Les collections du jeu sont fermées : tout passe par les routes `/api/grotte/…`,
  qui vérifient et limitent (partie de 1,5 million de caractères au plus, une sauvegarde par 10 s ; colis de 1 à
  500 objets connus, 60 par heure, 100 en attente chez un même joueur).
- **Colis seulement vers un ami qui nous a ajouté aussi** : personne ne reçoit de colis non désirés.
- **Un colis reçu va au stock du Cœur, pas aux livraisons** : les objectifs se gagnent avec sa propre usine,
  les colis servent à construire.
- **Colis refusé = retour sur le quai** (ou au Cœur si le quai a été démoli) : rien ne se perd quand le serveur dort.
- **Pas de sauvegarde en ligne tant que le joueur n'a pas choisi** quelle partie garder, quand celle trouvée en
  ligne n'est pas la dernière qu'il a lui-même envoyée (`user://en_ligne.cfg`) : on n'écrase jamais une partie
  d'un autre appareil sans demander.
- **25/12/2026, lot 4** : validé par le patron humain (« c'est fusionné, continue »).
- **Grandes marées seulement après l'ouverture du phare** : le rythme connu des joueurs ne change pas avant ; le
  panneau de la marée annonce la prochaine grande marée.
- **Fond du phare = case basse plus profonde** (seuil de noyade à -0,45 au lieu de 0,02) : les règles restent
  celles des cases basses, la foreuse sert aussi pour le corail (pas de nouvelle machine à apprendre).
- **Le phare ne prend que les miroirs, et le Cœur les refuse** : impossible de se tromper de destination sans le
  voir (la chaîne se bloque et la bulle explique pourquoi).
- **Débit pour l'absence sur trois marées** (dont une grande) au lieu d'une : sinon le corail compterait trop ou
  pas du tout. Les anciennes parties gardent leur débit (multiplié par trois).
- **Copier-coller sans rotation** : plus simple à comprendre ; les machines sont posées avant les filaments, et ce
  qui ne peut pas être posé est sauté (avec la raison).
- **25/12/2026, lot 5** : validé par le patron humain (« ok pour le lot 5, continue »).
- **Vitesse = plus de pas par image** : la simulation reste à pas fixe et donne les mêmes résultats à ×1 ou ×3.
- **Flèche-guide seulement quand elle aide** : vers un gisement libre de la bonne sorte tant qu'aucune machine ne
  l'exploite, ou vers le phare pour les miroirs ; sinon rien, pour ne pas encombrer.
- **Partie 1 = `user://partie.json`** (les anciennes parties restent la partie 1) ; parties 2 et 3 à côté. La
  sauvegarde en ligne ne suit que la partie 1, pour ne jamais remplacer la partie en ligne par une partie d'essai.
- **« Texte grand » agrandit les panneaux, pas la barre d'outils**, qui doit tenir dans la largeur de l'écran.
- **27/12/2026, grand chantier** : validé par le patron humain, **en première personne** (« vue première personne
  si c'est possible »). Lot 0 : la première personne, sur la grotte actuelle.
- **Un petit explorateur** (yeux à 0,62 case) plutôt qu'une grotte agrandie : les machines (1 case) paraissent à
  la bonne taille, sans changer la simulation ni les sauvegardes.
- **Collisions calculées sur la grille** (roche = mur, machine = bloc d'une case de haut, filament = sol), sans moteur
  physique : simple, rapide, et pareil dans le navigateur. On monte une marche d'un étage sans sauter.
- **La vue de dessus reste** (Tab) : pour planifier une grande usine, rien ne remplace une vue d'ensemble.
- **Souris capturée seulement après un clic** dans la grotte (obligatoire dans le navigateur), et libérée dès qu'un
  panneau s'ouvre ou qu'on tient Alt.
- **27/12/2026, grand chantier lot 1** (validé : « Ok pour le lot 1 »). **Deux mondes** dans le même jeu : le Grand
  chantier pour toute nouvelle partie, la grotte aux marées gardée telle quelle (les anciennes parties s'y
  poursuivent, « Recommencer » propose les deux).
- **Grande grotte fabriquée une fois** par un outil (graine fixe) et rangée dans le jeu, plutôt que tirée au hasard
  à chaque partie : tout le monde a la même, on peut la tester, et les essais vérifient qu'on peut marcher partout.
- **Pas de 0,1 s** (au lieu de 0,05) : deux fois moins de calcul ; l'affichage reste fluide (il glisse entre deux pas).
- **Objets des filaments calculés, pas déplacés** : chaque objet retient où et quand il est entré ; la simulation
  ne s'en occupe qu'à son arrivée au bout. C'est le plus gros gain des grandes usines.
- **Les machines lointaines sont dessinées ensemble** (MultiMesh), les proches (16 cases) restent animées ; les
  objets en route ne sont dessinés qu'autour de ce qu'on regarde (30 à 70 cases selon la hauteur de la caméra).
- **Jalons payés avec le stock du Cœur** (comme le HUB de Satisfactory) ; **phases du Grand Phare livrées par
  filaments** (comme l'ascenseur spatial). Les phases 2 à 8 sont nommées mais arrivent aux lots suivants.
- **Format de sauvegarde 2** (compact) ; le format 1 se lit toujours. Le serveur accepte les deux.
- **27/12/2026, grand chantier lot 2** (validé : « Ok pour le lot 2, continue »).
- **Améliorer une ligne = la retracer** avec l'outil filament, sans outil de plus : le filament posé est toujours
  le meilleur débloqué ; repasser sur une ligne plus lente du même sens l'améliore et garde les objets en route.
- **La passerelle est un croisement sur une case** (ce qui entre d'un côté ressort en face), pas un vrai étage :
  les filaments montent déjà les marches de la grotte, et empiler des étages demanderait de refaire la grille, les
  collisions et la mini-carte. Le vrai empilement reste possible plus tard, si les usines en ont besoin.
- **Pureté fixée par amas** dans la carte (hasard à part, carte inchangée) : pauvre près du phare, pur au loin ;
  la grotte aux marées d'origine reste toute « normale ».
- **Fusionneur équitable** : chaque côté donne à son tour ; un côté seul passe à pleine vitesse.
- Les phases 4 à 8 et leurs paliers arrivent aux lots suivants (liquides, digues et écluses au lot 3).
