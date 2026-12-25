## Les données du jeu : bâtiments, recettes, objets, objectifs et carte de la grotte.
## Tout ce qui se règle (coûts, durées, énergie) est ici, pas dans le code de la simulation.
class_name Donnees
extends RefCounted

## Dans l'ordre d'affichage du stock du Cœur.
const OBJETS := {
	"cuivre": {"nom": "Cuivre brut", "couleur": Color(0.95, 0.52, 0.22)},
	"fer": {"nom": "Fer brut", "couleur": Color(0.62, 0.36, 0.32)},
	"nacre": {"nom": "Nacre", "couleur": Color(0.93, 0.88, 0.95)},
	"lingot": {"nom": "Lingots", "couleur": Color(1.0, 0.78, 0.35)},
	"plaque": {"nom": "Plaques de fer", "couleur": Color(0.62, 0.7, 0.78)},
	"fil": {"nom": "Fils de cuivre", "couleur": Color(0.35, 0.95, 0.85)},
	"circuit": {"nom": "Circuits", "couleur": Color(0.45, 0.95, 0.55)},
	"lentille": {"nom": "Lentilles", "couleur": Color(0.6, 0.85, 1.0)},
	"lanterne": {"nom": "Lanternes de marée", "couleur": Color(1.0, 0.95, 0.6)},
	"corail": {"nom": "Corail-lumière", "couleur": Color(1.0, 0.45, 0.6)},
	"verre": {"nom": "Verre de mer", "couleur": Color(0.55, 1.0, 0.85)},
	"miroir": {"nom": "Miroirs au phare", "couleur": Color(0.95, 0.97, 1.0)},
}

## Les objets montrés dès le début dans le stock (les autres apparaissent quand on les découvre).
const OBJETS_DEPART := ["cuivre", "lingot"]

## Ce que donne chaque sorte de gisement (1 cuivre, 2 fer, 3 nacre, 4 corail-lumière).
const GISEMENTS := {1: "cuivre", 2: "fer", 3: "nacre", 4: "corail"}

## cout : payé en objets du Cœur quand la réserve de ce bâtiment est vide.
## energie : énergie consommée par seconde quand la machine travaille.
## recettes : dans l'ordre de préférence (la machine prend la première qu'elle peut faire).
const BATIMENTS := {
	"filament": {
		"nom": "Filament", "court": "Filament", "touche": 1, "cout": {},
		"aide": "Tapis lumineux. Glisse la souris pour le faire pousser. Il marche aussi sous l'eau.",
	},
	"foreuse": {
		"nom": "Foreuse", "court": "Foreuse", "touche": 2, "cout": {"lingot": 5}, "energie": 0.5,
		"aide": "Se pose sur un gisement de cuivre, de fer ou de corail-lumière. Deux fois plus rapide sur les gisements bas, qui sont noyés à marée haute.",
	},
	"four": {
		"nom": "Four-champignon", "court": "Four", "touche": 3, "cout": {"lingot": 8}, "energie": 1.0,
		"recettes": ["lingot", "plaque", "verre"],
		"aide": "Fond le cuivre brut en lingots, le fer brut en plaques et le corail en verre de mer. S'arrête s'il est noyé.",
	},
	"bobineuse": {
		"nom": "Bobineuse", "court": "Bobineuse", "touche": 4, "cout": {"lingot": 12}, "energie": 1.5,
		"recettes": ["fil"], "verrou": "bobineuse", "aide": "Étire un lingot en deux fils de cuivre.",
	},
	"moulin": {
		"nom": "Moulin à marée", "court": "Moulin", "touche": 5, "cout": {"lingot": 6},
		"aide": "Se pose sur une case basse. Produit beaucoup d'énergie quand la mer bouge, un peu à marée haute, rien à marée basse.",
	},
	"coffre": {
		"nom": "Coffre", "court": "Coffre", "touche": 6, "cout": {"lingot": 4},
		"aide": "Garde jusqu'à 40 objets et les renvoie devant lui. Utile pour passer la marée haute.",
	},
	"repartiteur": {
		"nom": "Répartiteur", "court": "Répartiteur", "touche": 7, "cout": {"lingot": 3}, "verrou": "repartiteur",
		"aide": "Reçoit d'un côté et partage chacun son tour vers les trois autres côtés.",
	},
	"assembleur": {
		"nom": "Assembleur", "court": "Assembleur", "touche": 8, "cout": {"lingot": 10, "plaque": 10}, "energie": 2.0,
		"recettes": ["miroir", "lanterne", "circuit", "lentille"], "verrou": "assembleur",
		"aide": "Assemble deux sortes d'objets : circuits (plaque + fils), lentilles (nacre + lingot), lanternes (circuits + lentille), miroirs (verres + lanterne).",
	},
	"nasse": {
		"nom": "Nasse à nacre", "court": "Nasse", "touche": 9, "cout": {"plaque": 6, "fil": 6}, "energie": 0.5,
		"verrou": "nasse",
		"aide": "Se pose sur un banc de nacre. Ne travaille que sous l'eau, à marée haute : l'inverse des autres machines.",
	},
	"quai": {
		"nom": "Quai des colis", "court": "Quai", "touche": 0, "cout": {"lingot": 20, "fil": 10}, "verrou": "quai",
		"aide": "Tout ce qui arrive ici part chez l'ami choisi (clic sur le quai). Il faut être connecté au compte du studio.",
	},
	"phare": {
		"nom": "Phare englouti", "court": "Phare", "cout": {},
		"aide": "Il ne prend que les miroirs. Chaque étape rallume un peu plus sa lumière.",
	},
	"coeur": {
		"nom": "Cœur de la grotte", "court": "Cœur", "cout": {},
		"aide": "Tout ce qui arrive ici est livré. Il donne un peu d'énergie.",
	},
}

## Ordre de la barre d'outils.
const OUTILS := ["filament", "foreuse", "four", "bobineuse", "moulin", "coffre", "repartiteur", "assembleur", "nasse", "quai"]

const RECETTES := {
	"lingot": {"entree": {"cuivre": 1}, "sortie": {"lingot": 1}, "duree": 2.0},
	"plaque": {"entree": {"fer": 1}, "sortie": {"plaque": 1}, "duree": 3.0},
	"fil": {"entree": {"lingot": 1}, "sortie": {"fil": 2}, "duree": 3.0},
	"circuit": {"entree": {"plaque": 1, "fil": 3}, "sortie": {"circuit": 1}, "duree": 5.0},
	"lentille": {"entree": {"nacre": 2, "lingot": 1}, "sortie": {"lentille": 1}, "duree": 4.0},
	"lanterne": {"entree": {"circuit": 2, "lentille": 1}, "sortie": {"lanterne": 1}, "duree": 8.0},
	"verre": {"entree": {"corail": 1}, "sortie": {"verre": 1}, "duree": 3.0},
	"miroir": {"entree": {"verre": 2, "lanterne": 1}, "sortie": {"miroir": 1}, "duree": 10.0},
}

## Bâtiments offerts au départ (en réserve). Démolir un bâtiment le remet en réserve.
const RESERVE_DEPART := {"foreuse": 2, "four": 1, "moulin": 1, "coffre": 1}

## debloque : une clé ou une liste de clés (bâtiments verrouillés, « galerie2 », « galerie3 »).
const OBJECTIFS := [
	{"texte": "Pose une foreuse sur un gisement de cuivre", "poser": "foreuse", "nombre": 1},
	{"texte": "Pose un four-champignon", "poser": "four", "nombre": 1},
	{"texte": "Relie foreuse → four → Cœur avec des filaments, et livre 5 lingots", "livrer": "lingot", "nombre": 5},
	{"texte": "Construis un moulin à marée sur une case basse", "poser": "moulin", "nombre": 1},
	{"texte": "Livre 40 lingots au Cœur", "livrer": "lingot", "nombre": 40, "debloque": "bobineuse",
		"bravo": "La bobineuse est débloquée (touche 4) !"},
	{"texte": "Livre 60 fils de cuivre au Cœur", "livrer": "fil", "nombre": 60, "debloque": ["galerie2", "repartiteur", "quai"],
		"bravo": "Les éboulis du sud s'effondrent : la Galerie du Fer est ouverte ! Répartiteur (touche 7) et quai des colis (touche 0) débloqués."},
	{"texte": "Fonds le fer de la Galerie du Fer dans un four, et livre 30 plaques de fer", "livrer": "plaque", "nombre": 30,
		"debloque": "assembleur", "bravo": "L'assembleur est débloqué (touche 8) !"},
	{"texte": "Assemble des circuits (1 plaque + 3 fils) et livres-en 20", "livrer": "circuit", "nombre": 20,
		"debloque": ["galerie3", "nasse"],
		"bravo": "La mer a creusé un passage : la Lagune de nacre est ouverte ! Nasse débloquée (touche 9)."},
	{"texte": "Pose une nasse sur un banc de nacre (elle ne travaille qu'à marée haute)", "poser": "nasse", "nombre": 1},
	{"texte": "Assemble des lentilles (2 nacres + 1 lingot) et livres-en 15", "livrer": "lentille", "nombre": 15},
	{"texte": "Assemble des lanternes de marée (2 circuits + 1 lentille) et livres-en 10", "livrer": "lanterne", "nombre": 10,
		"debloque": "galerie4",
		"bravo": "Les lanternes éclairent un passage sous la lagune : le Phare englouti est ouvert ! Désormais, une marée sur trois est une grande marée."},
	{"texte": "Aux grandes marées, le fond du phare découvre : pose une foreuse sur le corail-lumière et livres-en 10",
		"livrer": "corail", "nombre": 10},
	{"texte": "Fonds le corail dans un four et livre 10 verres de mer", "livrer": "verre", "nombre": 10},
	{"texte": "Assemble des miroirs (2 verres + 1 lanterne) et apporte-les au phare : 3 miroirs (étape 1 sur 5)",
		"livrer": "miroir", "nombre": 3, "bravo": "Une lueur au sommet du phare : étape 1 sur 5 !"},
	{"texte": "Rallume le phare : 8 miroirs (étape 2 sur 5)", "livrer": "miroir", "nombre": 8,
		"bravo": "Le phare tourne de nouveau : étape 2 sur 5 !"},
	{"texte": "Rallume le phare : 15 miroirs (étape 3 sur 5)", "livrer": "miroir", "nombre": 15,
		"bravo": "Le faisceau traverse la lagune : étape 3 sur 5 !"},
	{"texte": "Rallume le phare : 25 miroirs (étape 4 sur 5)", "livrer": "miroir", "nombre": 25,
		"bravo": "La grotte s'illumine : étape 4 sur 5 !"},
	{"texte": "Rallume le phare : 40 miroirs (dernière étape)", "livrer": "miroir", "nombre": 40,
		"bravo": "Le Phare englouti brille de nouveau sur toute la grotte. Bravo ! Chaque miroir de plus fait grandir sa lumière."},
]

## Les étapes du phare : miroirs livrés pour chacune.
const PHARE_ETAPES := [3, 8, 15, 25, 40]

## La grotte. # roche, ~ mer profonde, 0 case basse (noyée à marée haute), 1 et 2 cases hautes,
## c / C gisement de cuivre bas / haut, f / F gisement de fer bas / haut, n banc de nacre (toujours bas),
## p fond du phare (case basse qui ne découvre qu'aux grandes marées), k corail-lumière (sur un fond du phare),
## H Cœur (2 × 2, les autres cases en « . »), L Phare englouti (2 × 2, quatre « L », case haute).
## ZONES : les cases marquées 2, 3 ou 4 restent de la roche tant que la galerie n'est pas ouverte.
const CARTE := [
	"##################################",
	"##########11111111111#####~~~~~###",
	"#####111111111C111111111##~~~~~~##",
	"####1111112221111111111111~~~~~~##",
	"###111122222111111111111000~~~~~~#",
	"###11122222211111H.111110000~~~~~#",
	"##111122222111111..1111000c0~~~~~#",
	"##1C11112221111111111100000~~~~~~#",
	"##11111111111C111111100000c00~~~~#",
	"###111111111111111110000000000~~~#",
	"###11111111111111100000cc000000~~#",
	"####111111111111000000000000c00~~#",
	"####111111111000000000000000000~~#",
	"#####1111100000c0000000000000000~#",
	"#####111000000000000##0000c00000~#",
	"######10000000000000##0000000000~#",
	"#######000000c0000000000000000~~~#",
	"########0000000000000000000000~~~#",
	"##########00000000000##0000~~~~~~#",
	"############0000000#############~#",
	"############0000000#############~#",
	"#######111111111000#############~#",
	"#####11111111111000#############~#",
	"####11111111111#000#############~#",
	"###111F111F11111#####0000n00####~#",
	"###1111122211111####000000000###~#",
	"##111112222211111##n0000000000##~#",
	"##11112222222F111#0000000n0000~###",
	"##11F122222221111#000000000000~###",
	"##11112222F22111100000110000n0~~##",
	"##11112222222111100n0011000000~~##",
	"##111122F22221111000000000n000~~##",
	"##1111122222111110000n00000000~~##",
	"###100112221F111#0000000000000~~##",
	"###1000111111111##000000000110~###",
	"####10111111111###001100n00110~###",
	"#####11F111111#####00000000000####",
	"#######11111########00000000~~~~~#",
	"#####################0000000~~~~~#",
	"###################00000000000~~~#",
	"#################0000000000000~~~#",
	"###############000001100000000~~##",
	"#############0000011110000ppp0~~##",
	"###########000000111110000pkpp~~##",
	"##########00ppp00011100000pppp~~##",
	"#########00pkpp0000000000000000~##",
	"#########0pppp0000111110000ppp0~##",
	"########00pp00001111LL1100pkpp0~##",
	"########000000001112LL21100pp00~##",
	"########000ppp001112221100000~~~##",
	"#########0pkkp000111111000ppp~~###",
	"#########0pppp0000000000ppkp0~####",
	"##########0000000ppp0000pppp~~####",
	"############00000pkp00000000~#####",
	"##############000ppp000000~~######",
	"##################~~~~~~~~~#######",
	"##################################",
]
const ZONES := [
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"..................................",
	"............2222333.............3.",
	"............2222333.............3.",
	".......222222222333.............3.",
	".....22222222222333.............3.",
	"....22222222222.333.............3.",
	"...2222222222222.....3333333....3.",
	"...2222222222222....333333333...3.",
	"..222222222222222..33333333333..3.",
	"..222222222222222.3333333333333...",
	"..222222222222222.3333333333333...",
	"..222222222222222333333333333333..",
	"..222222222222222333333333333333..",
	"..222222222222222333333333333333..",
	"..222222222222222333333333333333..",
	"...2222222222222.333333333333333..",
	"...2222222222222..3333333333333...",
	"....22222222222...3333333333333...",
	".....222222222.....33333333333....",
	".......22222........3333333333333.",
	".....................333333333333.",
	"...................44444444444444.",
	".................4444444444444444.",
	"...............44444444444444444..",
	".............4444444444444444444..",
	"...........444444444444444444444..",
	"..........4444444444444444444444..",
	".........44444444444444444444444..",
	".........44444444444444444444444..",
	"........444444444444444444444444..",
	"........444444444444444444444444..",
	"........444444444444444444444444..",
	".........4444444444444444444444...",
	".........444444444444444444444....",
	"..........44444444444444444444....",
	"............44444444444444444.....",
	"..............44444444444444......",
	"..................444444444.......",
	"..................................",
]
