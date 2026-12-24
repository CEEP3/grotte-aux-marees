## Les données du jeu : bâtiments, recettes, objets, objectifs et carte de la grotte.
## Tout ce qui se règle (coûts, durées, énergie) est ici, pas dans le code de la simulation.
class_name Donnees
extends RefCounted

const OBJETS := {
	"cuivre": {"nom": "Cuivre brut", "couleur": Color(0.95, 0.52, 0.22)},
	"lingot": {"nom": "Lingots", "couleur": Color(1.0, 0.78, 0.35)},
	"fil": {"nom": "Fils de cuivre", "couleur": Color(0.35, 0.95, 0.85)},
}

## cout : payé en objets du Cœur quand la réserve de ce bâtiment est vide.
## energie : énergie consommée par seconde quand la machine travaille.
const BATIMENTS := {
	"filament": {
		"nom": "Filament", "touche": 1, "cout": {},
		"aide": "Tapis lumineux. Glisse la souris pour le faire pousser. Il marche aussi sous l'eau.",
	},
	"foreuse": {
		"nom": "Foreuse", "touche": 2, "cout": {"lingot": 5}, "energie": 0.5,
		"aide": "Se pose sur un gisement de cuivre. Deux fois plus rapide sur les gisements bas, qui sont noyés à marée haute.",
	},
	"four": {
		"nom": "Four-champignon", "touche": 3, "cout": {"lingot": 8}, "energie": 1.0, "recette": "lingot",
		"aide": "Fond le cuivre brut en lingots. S'arrête s'il est noyé.",
	},
	"bobineuse": {
		"nom": "Bobineuse", "touche": 4, "cout": {"lingot": 12}, "energie": 1.5, "recette": "fil",
		"verrou": "bobineuse", "aide": "Étire un lingot en deux fils de cuivre.",
	},
	"moulin": {
		"nom": "Moulin à marée", "touche": 5, "cout": {"lingot": 6},
		"aide": "Se pose sur une case basse. Produit beaucoup d'énergie quand la mer bouge, un peu à marée haute, rien à marée basse.",
	},
	"coffre": {
		"nom": "Coffre", "touche": 6, "cout": {"lingot": 4},
		"aide": "Garde jusqu'à 40 objets et les renvoie devant lui. Utile pour passer la marée haute.",
	},
	"coeur": {
		"nom": "Cœur de la grotte", "cout": {},
		"aide": "Tout ce qui arrive ici est livré. Il donne un peu d'énergie.",
	},
}

## Ordre de la barre d'outils.
const OUTILS := ["filament", "foreuse", "four", "bobineuse", "moulin", "coffre"]

const RECETTES := {
	"lingot": {"entree": {"cuivre": 1}, "sortie": {"lingot": 1}, "duree": 2.0},
	"fil": {"entree": {"lingot": 1}, "sortie": {"fil": 2}, "duree": 3.0},
}

## Bâtiments offerts au départ (en réserve). Démolir un bâtiment le remet en réserve.
const RESERVE_DEPART := {"foreuse": 2, "four": 1, "moulin": 1, "coffre": 1}

const OBJECTIFS := [
	{"texte": "Pose une foreuse sur un gisement de cuivre", "poser": "foreuse", "nombre": 1},
	{"texte": "Pose un four-champignon", "poser": "four", "nombre": 1},
	{"texte": "Relie foreuse → four → Cœur avec des filaments, et livre 5 lingots", "livrer": "lingot", "nombre": 5},
	{"texte": "Construis un moulin à marée sur une case basse", "poser": "moulin", "nombre": 1},
	{"texte": "Livre 40 lingots au Cœur", "livrer": "lingot", "nombre": 40, "debloque": "bobineuse",
		"bravo": "La bobineuse est débloquée (touche 4) !"},
	{"texte": "Livre 60 fils de cuivre au Cœur", "livrer": "fil", "nombre": 60,
		"bravo": "Bravo ! La grotte respire. La galerie suivante arrive avec le prochain lot."},
]

## La grotte. # roche, ~ mer profonde, 0 case basse (noyée à marée haute), 1 et 2 cases hautes,
## c gisement bas (riche), C gisement haut (lent mais à l'abri), H Cœur (2 × 2, les autres cases en « . »).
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
	"#############0000000######~~~~~~~#",
	"###################~~~~~~~~~~~~~##",
	"##################################",
]
