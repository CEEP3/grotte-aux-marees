## La simulation de l'usine, sans aucun affichage : marée, énergie, machines et filaments.
## Elle avance par pas fixes (PAS secondes) et donne toujours le même résultat pour les mêmes actions.
class_name Simulation
extends RefCounted

const PAS := 0.1
const CYCLE := 150.0              ## durée d'une marée complète, en secondes
const T_BASSE := 55.0             ## marée basse : 0 → 55 s
const T_MONTEE := 20.0            ## la mer monte : 55 → 75 s
const T_HAUTE := 55.0             ## marée haute : 75 → 130 s, puis la mer descend jusqu'à 150 s
const EAU_BASSE := -0.35
const EAU_HAUTE := 0.4
const SEUIL_NOYE := 0.02          ## une case basse est noyée quand l'eau dépasse ce niveau
const EAU_GRANDE := -0.62         ## l'eau à une grande marée basse (une marée sur trois, galerie 4 ouverte)
const SEUIL_PROFOND := -0.45      ## un fond du phare est noyé quand l'eau dépasse ce niveau
const GRANDE_TOUS := 3            ## une marée sur trois est grande
const FENETRE := CYCLE * GRANDE_TOUS  ## le débit retenu pour l'absence couvre trois marées (dont une grande)
const NIVEAU := 0.5               ## hauteur d'un étage de la grotte
const VITESSE := 1.5              ## cases par seconde sur un filament
const ESPACE := 0.34              ## écart minimal entre deux objets sur un filament
const SORTIE_MAX := 4
const ENTREE_MAX := 4
const COFFRE_MAX := 40
const REPARTITEUR_MAX := 2
const QUAI_MAX := 100            ## objets en attente sur un quai des colis
const COLIS_MAX := 500           ## objets par colis (la limite du serveur)
const ENERGIE_COEUR := 2.0
const MOULIN_MOUVEMENT := 4.0
const MOULIN_HAUTE := 1.0
const ABSENCE_MAX := 8.0 * 3600.0
const ROCHE := -2
const MER := -1
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
## Les bâtiments qui travaillent à chaque pas (le moulin et le Cœur sont à part).
const MACHINES := ["foreuse", "four", "bobineuse", "coffre", "repartiteur", "assembleur", "nasse", "constructeur",
	"fusionneur", "passerelle"]
## Ceux qui posent ce qu'ils produisent devant eux.
const AVEC_SORTIE := ["foreuse", "four", "bobineuse", "coffre", "assembleur", "nasse", "constructeur", "fusionneur"]
const FUSION_MAX := 2              ## objets en attente dans un fusionneur
const PASSERELLE_MAX := 2          ## objets en attente sur chaque voie d'une passerelle

var larg := 0
var haut := 0
var hauteur := PackedInt32Array()      ## hauteur actuelle (ROCHE pour une galerie fermée)
var hauteur_vraie := PackedInt32Array()
var zone := PackedByteArray()          ## 0 grotte de départ, 2 ou 3 : galerie à ouvrir
var gisement := PackedByteArray()      ## 0 rien, 1 cuivre, 2 fer, 3 nacre, 4 corail-lumière
var profond := PackedByteArray()       ## 1 : fond du phare (ne découvre qu'aux grandes marées)
var purete := PackedByteArray()        ## 1 pauvre, 2 normal, 3 pur (Grand chantier ; la grotte : tout est normal)
var phare_case := Vector2i(-1, -1)
var grand_phare_case := Vector2i(-1, -1)
var grandes_marees := false            ## vrai quand le Phare englouti est ouvert (toujours dans le Grand chantier)
var monde := "grotte"                  ## « grotte » (la grotte aux marées) ou « chantier » (le Grand chantier)
var jalons: Array = []                 ## Grand chantier : les jalons débloqués au Socle
var phase := 0                         ## Grand chantier : phases du Grand Phare terminées
var phase_livre := {}                  ## Grand chantier : pièces déjà apportées pour la phase en cours
var batiments := {}        ## id → Dictionary
var cases := {}            ## Vector2i → id
var prochain_id := 1
var stock := {}            ## ce que le Cœur a reçu et pas encore dépensé
var livres := {}           ## tout ce qui a été livré depuis le début
var reserve := {}
var debloque: Array = []
var energie := 60.0
var energie_max := 200.0
var production := 0.0
var consommation := 0.0
var temps := 0.0
var objectif := 0
var debit := {}            ## livraisons des trois dernières marées complètes (pour le calcul hors ligne)
var version := 0           ## augmente à chaque changement de bâtiments (l'affichage se reconstruit)
var version_carte := 0     ## augmente quand une galerie s'ouvre
var evenements: Array[String] = []
var eau := EAU_BASSE

var _cycle_livres := {}
var _cycle_debut := 0.0
var _machines: Array = []
var _filaments: Array = []
var _moulins: Array = []
var _tic := 0
enum {K_AUTRE, K_COFFRE, K_NASSE, K_FOREUSE, K_RECETTE, K_FUSION, K_PASSERELLE}
var _echeances := {}       ## pas → filaments dont le premier objet arrive au bout à ce pas
var _eau_bas := false      ## l'eau couvre les cases basses (ce pas)
var _eau_profond := false  ## l'eau couvre les fonds du phare (ce pas)
var _chargement := false


func _init(avec_coeur := true, m := "grotte") -> void:
	monde = m
	if monde == "chantier":
		grandes_marees = true
		charger_carte(CarteChantier.CARTE, [], avec_coeur)
		for y in mini(haut, CarteChantier.PURETE.size()):
			var l := String(CarteChantier.PURETE[y])
			for x in mini(larg, l.length()):
				if l[x].is_valid_int():
					purete[y * larg + x] = int(l[x])
		reserve = Donnees.RESERVE_CHANTIER.duplicate()
	else:
		charger_carte(Donnees.CARTE, Donnees.ZONES, avec_coeur)
		reserve = Donnees.RESERVE_DEPART.duplicate()
	for t in Donnees.OBJETS:
		stock[t] = 0
		livres[t] = 0


# --- La carte -------------------------------------------------------------------------------------

func charger_carte(lignes: Array, zones: Array, avec_coeur := true) -> void:
	haut = lignes.size()
	larg = String(lignes[0]).length()
	hauteur.resize(larg * haut)
	hauteur_vraie.resize(larg * haut)
	zone.resize(larg * haut)
	gisement.resize(larg * haut)
	profond.resize(larg * haut)
	purete.resize(larg * haut)
	purete.fill(2)
	var coeur := Vector2i(-1, -1)
	for y in haut:
		var ligne := String(lignes[y])
		var lz := String(zones[y]) if y < zones.size() else ""
		for x in larg:
			var ch := ligne[x]
			var i := y * larg + x
			gisement[i] = 0
			profond[i] = 1 if ch == "p" or ch == "k" else 0
			match ch:
				"#": hauteur_vraie[i] = ROCHE
				"~": hauteur_vraie[i] = MER
				"0", "c", "f", "n", "p", "k": hauteur_vraie[i] = 0
				"2", "L": hauteur_vraie[i] = 2
				_: hauteur_vraie[i] = 1
			match ch:
				"c", "C": gisement[i] = 1
				"f", "F": gisement[i] = 2
				"n": gisement[i] = 3
				"k": gisement[i] = 4
			var zc := lz[x] if x < lz.length() else "."
			zone[i] = int(zc) if zc.is_valid_int() else 0
			hauteur[i] = hauteur_vraie[i] if zone[i] == 0 else ROCHE
			if ch == "H":
				coeur = Vector2i(x, y)
			if ch == "L" and phare_case.x < 0:
				phare_case = Vector2i(x, y)
			if ch == "G":
				grand_phare_case = Vector2i(x, y)
	if avec_coeur and coeur.x >= 0:
		_ajouter("coeur", coeur, 1)
	if avec_coeur and grand_phare_case.x >= 0:
		_ajouter("grand_phare", grand_phare_case, 1)


func ouvrir_galerie(n: int) -> void:
	for i in zone.size():
		if zone[i] == n:
			hauteur[i] = hauteur_vraie[i]
	if n == 4:
		grandes_marees = true
	version_carte += 1


## Le Phare englouti : un bâtiment fixe, comme le Cœur, qui apparaît avec sa galerie.
func _assurer_phare() -> void:
	if galerie_ouverte(4) and phare_case.x >= 0 and compter("phare") == 0:
		_ajouter("phare", phare_case, 1)


func est_profond(c: Vector2i) -> bool:
	return dans(c) and profond[c.y * larg + c.x] == 1


## L'étape du phare (0 à 5), selon les miroirs livrés.
func etape_phare() -> int:
	var n := 0
	for seuil in Donnees.PHARE_ETAPES:
		if int(livres.get("miroir", 0)) >= int(seuil):
			n += 1
	return n


func galerie_ouverte(n: int) -> bool:
	return debloque.has("galerie%d" % n)


func dans(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < larg and c.y < haut


func h(c: Vector2i) -> int:
	return hauteur[c.y * larg + c.x] if dans(c) else ROCHE


func sorte_gisement(c: Vector2i) -> int:
	return gisement[c.y * larg + c.x] if dans(c) and h(c) >= 0 else 0


## Vitesse de chaque niveau de filament (appelée très souvent : un tableau, pas de calcul).
var _vitesses := PackedFloat32Array([0.0] + Donnees.FILAMENTS.map(func(n): return VITESSE * float(n.vitesse)))


## La pureté du gisement de cette case (1 pauvre, 2 normal, 3 pur).
func purete_de(c: Vector2i) -> int:
	return purete[c.y * larg + c.x] if dans(c) else 2


## Les outils de la barre, selon le monde.
func outils() -> Array:
	return Donnees.OUTILS + Donnees.OUTILS_CHANTIER if monde == "chantier" else Donnees.OUTILS


## Le meilleur niveau de filament débloqué (1 à 3) : c'est celui qu'on pose.
func niveau_filament() -> int:
	var n := 1
	for i in Donnees.FILAMENTS.size():
		var cle: String = Donnees.FILAMENTS[i].cle
		if cle == "" or debloque.has(cle):
			n = i + 1
	return n


func vitesse_filament(f: Dictionary) -> float:
	return _vitesses[f.niv]


## Améliore un filament (les objets en route gardent leur place et vont plus vite).
func ameliorer(id: int, niv: int) -> bool:
	var f: Dictionary = batiments.get(id, {})
	if f.is_empty() or f.type != "filament" or int(f.get("niv", 1)) == niv:
		return false
	var pos := positions(f, _tic)
	for j in pos.size():
		f.objets[j].b = pos[j]
		f.objets[j].k = _tic
	f["niv"] = niv
	version += 1
	_planifier(f)
	return true


func a_gisement(c: Vector2i) -> bool:
	return sorte_gisement(c) != 0


# --- La marée -------------------------------------------------------------------------------------

## Le numéro de la marée à l'instant t (0, 1, 2…).
static func numero_maree(t: float) -> int:
	return int(floor(t / CYCLE))


## Est-ce que la marée n est une grande marée (sa marée basse descend plus bas) ?
func grande(n: int) -> bool:
	return grandes_marees and posmod(n, GRANDE_TOUS) == GRANDE_TOUS - 1


func eau_basse(n: int) -> float:
	return EAU_GRANDE if grande(n) else EAU_BASSE


func niveau_eau(t := temps) -> float:
	var n := numero_maree(t)
	var m := t - n * CYCLE
	var basse := eau_basse(n)
	if m < T_BASSE:
		return basse
	m -= T_BASSE
	if m < T_MONTEE:
		return lerpf(basse, EAU_HAUTE, smoothstep(0.0, 1.0, m / T_MONTEE))
	m -= T_MONTEE
	if m < T_HAUTE:
		return EAU_HAUTE
	m -= T_HAUTE
	return lerpf(EAU_HAUTE, eau_basse(n + 1), smoothstep(0.0, 1.0, m / (CYCLE - T_BASSE - T_MONTEE - T_HAUTE)))


## Les secondes avant la prochaine grande marée basse (0 si on y est, -1 s'il n'y en a pas encore).
func avant_grande() -> float:
	if not grandes_marees:
		return -1.0
	var n := numero_maree(temps)
	var m := temps - n * CYCLE
	if grande(n) and m < T_BASSE:
		return 0.0
	for k in range(1, GRANDE_TOUS + 1):
		if grande(n + k):
			return (n + k) * CYCLE - temps
	return -1.0


## La phase de la marée : « basse », « montee », « haute » ou « descente », et les secondes avant la suivante.
func maree() -> Dictionary:
	var m := fmod(temps, CYCLE)
	var bornes := [T_BASSE, T_BASSE + T_MONTEE, T_BASSE + T_MONTEE + T_HAUTE, CYCLE]
	var noms := ["basse", "montee", "haute", "descente"]
	for i in 4:
		if m < bornes[i]:
			var debut: float = 0.0 if i == 0 else bornes[i - 1]
			return {"phase": noms[i], "reste": bornes[i] - m, "avance": (m - debut) / (bornes[i] - debut),
				"grande": grande(numero_maree(temps))}
	return {"phase": "basse", "reste": T_BASSE, "avance": 0.0, "grande": false}


## Les secondes avant que les cases basses soient noyées (0 si elles le sont déjà).
func avant_noyade() -> float:
	if eau > SEUIL_NOYE:
		return 0.0
	var m := fmod(temps, CYCLE)
	var t := m
	while t < m + CYCLE:
		t += 0.25
		if niveau_eau(t) > SEUIL_NOYE:
			return t - m
	return 0.0


func noyee(c: Vector2i) -> bool:
	return h(c) == 0 and eau > (SEUIL_PROFOND if est_profond(c) else SEUIL_NOYE)


## Noyé ou pas, d'après ce que le bâtiment a retenu (cases basses, fond du phare) et l'eau de ce pas.
func _noye_vite(b: Dictionary) -> bool:
	var bas: int = b._bas
	return (bas == 1 and _eau_bas) or (bas == 2 and _eau_profond)


func est_noye(b: Dictionary) -> bool:
	for c in cellules(b.type, b.c):
		if noyee(c):
			return true
	return false


# --- Construire et démolir ------------------------------------------------------------------------

func taille(type: String) -> Vector2i:
	if type == "grand_phare":
		return Vector2i(3, 3)
	return Vector2i(2, 2) if type == "coeur" or type == "phare" else Vector2i(1, 1)


## Les bâtiments fixes, qu'on ne pose ni ne démolit.
static func fixe(type: String) -> bool:
	return type == "coeur" or type == "phare" or type == "grand_phare"


## Où l'explorateur arrive dans une nouvelle partie.
func depart() -> Vector3:
	if monde == "chantier":
		for b in batiments.values():
			if b.type == "coeur":
				return Vector3(b.c.x + 1.0, 0.5, b.c.y + 4.5)
	return Vector3(17.5, 0.5, 9.5)


func cellules(type: String, c: Vector2i) -> Array[Vector2i]:
	var t := taille(type)
	var res: Array[Vector2i] = []
	for dy in t.y:
		for dx in t.x:
			res.append(c + Vector2i(dx, dy))
	return res


func cout_de(type: String) -> Dictionary:
	if int(reserve.get(type, 0)) > 0:
		return {}
	return Donnees.BATIMENTS[type].cout


func verrouille(type: String) -> bool:
	var v: String = Donnees.BATIMENTS[type].get("verrou", "")
	return v != "" and not debloque.has(v)


## Rend "" si on peut construire ici, sinon la raison, à montrer au joueur.
func peut_placer(type: String, c: Vector2i) -> String:
	if not Donnees.BATIMENTS.has(type) or fixe(type):
		return "Impossible"
	if verrouille(type):
		return "Pas encore débloqué"
	for k in cellules(type, c):
		if not dans(k) or h(k) == ROCHE:
			return "De la roche"
		if h(k) == MER:
			return "La mer est trop profonde ici"
		if cases.has(k):
			return "Place déjà prise"
	var g := sorte_gisement(c)
	if type == "foreuse" and g != 1 and g != 2 and g != 4:
		return "Il faut un gisement de cuivre, de fer ou de corail" if g != 3 else "La nacre se récolte avec une nasse"
	if type == "nasse" and g != 3:
		return "Il faut un banc de nacre"
	if type != "foreuse" and type != "nasse" and g != 0:
		return "Garde les gisements pour les foreuses et les nasses"
	if type == "moulin" and h(c) != 0:
		return "Le moulin va sur une case basse, là où la mer monte"
	var cout := cout_de(type)
	for t in cout:
		if int(stock.get(t, 0)) < int(cout[t]):
			return "Il manque %d %s" % [int(cout[t]) - int(stock.get(t, 0)), String(Donnees.OBJETS[t].nom).to_lower()]
	return ""


## Construit et rend l'identifiant du bâtiment, ou 0 si c'est impossible.
func placer(type: String, c: Vector2i, dir: int) -> int:
	if peut_placer(type, c) != "":
		return 0
	if int(reserve.get(type, 0)) > 0:
		reserve[type] = int(reserve[type]) - 1
	else:
		var cout: Dictionary = Donnees.BATIMENTS[type].cout
		for t in cout:
			stock[t] = int(stock[t]) - int(cout[t])
	var id := _ajouter(type, c, dir)
	if type == "filament":
		batiments[id]["niv"] = niveau_filament()
	return id


func _ajouter(type: String, c: Vector2i, dir: int) -> int:
	var id := prochain_id
	prochain_id += 1
	var b := _nouveau(id, type, c, dir)
	batiments[id] = b
	for k in cellules(type, c):
		cases[k] = id
	version += 1
	_liste_de(type).append(b)   # les identifiants croissent : la liste reste dans l'ordre
	_preparer(b)
	_liens_autour(type, c)
	return id


## Démolit (sauf le Cœur). Le bâtiment retourne en réserve ; le contenu d'un coffre va au Cœur.
func retirer(id: int) -> bool:
	if not batiments.has(id):
		return false
	var b: Dictionary = batiments[id]
	if fixe(b.type):
		return false
	if b.type == "coffre":
		for t in b.sortie:
			_livrer_coeur(t)
	if b.type == "quai":
		for t in b.entree:
			for i in int(b.entree[t]):
				_livrer_coeur(t)
	if b.type != "filament":
		reserve[b.type] = int(reserve.get(b.type, 0)) + 1
	for k in cellules(b.type, b.c):
		cases.erase(k)
	batiments.erase(id)
	version += 1
	var liste := _liste_de(b.type)
	for i in liste.size():
		if liste[i].id == id:
			liste.remove_at(i)
			break
	_liens_autour(b.type, b.c)
	return true


func a(c: Vector2i) -> Dictionary:
	var id: int = cases.get(c, 0)
	return batiments[id] if id != 0 else {}


func devant(b: Dictionary) -> Vector2i:
	return b.c + DIRS[b.dir]


func _changement() -> void:
	version += 1
	_machines.clear()
	_filaments.clear()
	_moulins.clear()
	_autres.clear()
	var ids := batiments.keys()
	ids.sort()
	for id in ids:
		var b: Dictionary = batiments[id]
		if b.type == "filament":
			_filaments.append(b)
		elif b.type == "moulin":
			_moulins.append(b)
		elif MACHINES.has(b.type):
			_machines.append(b)
		else:
			_autres.append(b)
	_recalculer_liens()


## La liste des bâtiments qui travaillent à chaque pas, selon leur sorte (une liste à part pour le reste).
var _autres: Array = []
func _liste_de(type: String) -> Array:
	if type == "filament":
		return _filaments
	if type == "moulin":
		return _moulins
	return _machines if MACHINES.has(type) else _autres


## Un bâtiment posé ou démoli ne change que les liens des bâtiments sur ses cases et autour.
func _liens_autour(type: String, c: Vector2i) -> void:
	var vus := {}
	for k0 in cellules(type, c):
		for k in [k0, k0 + DIRS[0], k0 + DIRS[1], k0 + DIRS[2], k0 + DIRS[3]]:
			var v := a(k)
			if v.is_empty() or vus.has(v.id):
				continue
			vus[v.id] = true
			v["_v"] = cases.get(devant(v), 0)
			if v.type == "filament":
				_lien(v)


## Ce qui ne change presque jamais, gardé dans le bâtiment pour aller vite à chaque pas :
## sa définition, son énergie, sa durée de travail (foreuse, nasse) et s'il peut être noyé.
func _preparer(b: Dictionary) -> void:
	var def: Dictionary = Donnees.BATIMENTS.get(b.type, {})
	b["_def"] = def
	b["_e"] = float(def.get("energie", 0.0))
	var bas := 0
	for k in cellules(b.type, b.c):
		if h(k) == 0:
			bas = 2 if est_profond(k) and bas != 1 else 1
	b["_bas"] = bas
	b["_duree"] = duree(b)
	b["_k"] = {"coffre": K_COFFRE, "nasse": K_NASSE, "foreuse": K_FOREUSE, "fusionneur": K_FUSION, "passerelle": K_PASSERELLE}.get(
		b.type, K_RECETTE if def.has("recettes") else K_AUTRE)
	b["_dort"] = false
	var g := sorte_gisement(b.c)
	b["_produit"] = Donnees.GISEMENTS.get(g, "")
	b["_v"] = cases.get(devant(b), 0)   # le numéro du voisin de devant (0 : personne)


## Pour chaque filament, le côté par lequel les objets arrivent (pour le dessin et le trajet des objets).
func _recalculer_liens() -> void:
	for b in batiments.values():
		_preparer(b)
	for f in _filaments:
		_lien(f)


func _lien(f: Dictionary) -> void:
	var arriere := posmod(f.dir + 2, 4)
	var choix := -1
	for d in [arriere, posmod(f.dir + 1, 4), posmod(f.dir + 3, 4)]:
		var v := a(f.c + DIRS[d])
		if v.is_empty():
			continue
		if v.type == "filament" and v.c + DIRS[v.dir] == f.c:
			choix = d
			break
		if AVEC_SORTIE.has(v.type) and devant(v) == f.c:
			choix = d
			break
		if v.type == "repartiteur" or v.type == "passerelle":
			choix = d
			break
	f.entree_dir = choix if choix >= 0 else arriere


# --- Le temps qui passe ---------------------------------------------------------------------------

func avancer(secondes: float) -> void:
	var n := int(round(secondes / PAS))
	for i in n:
		pas()


func pas() -> void:
	_tic += 1
	temps += PAS
	eau = niveau_eau()
	_eau_bas = eau > SEUIL_NOYE
	_eau_profond = eau > SEUIL_PROFOND
	var ph: String = maree().phase
	production = ENERGIE_COEUR
	for m in _moulins:
		var p := 0.0
		if ph == "montee" or ph == "descente":
			p = MOULIN_MOUVEMENT
		elif ph == "haute":
			p = MOULIN_HAUTE
		m.etat = "marche" if p > 0.0 else "arret"
		m.progres = p
		production += p
	energie = minf(energie_max, energie + production * PAS)
	consommation = 0.0
	for b in _machines:
		if b.type == "repartiteur":
			_repartir(b)
		else:
			_machine(b)
	_filaments_du_pas()
	if temps - _cycle_debut >= FENETRE:
		debit = _cycle_livres.duplicate()
		_cycle_livres.clear()
		_cycle_debut += FENETRE
	_verifier_objectif()


func _machine(b: Dictionary) -> void:
	var sortie_b: Array = b.sortie
	if not sortie_b.is_empty():
		var id: int = b._v
		if id != 0 and _donner_a(b.c, batiments[id], b.dir, sortie_b[0]):
			sortie_b.pop_front()
	var k: int = b._k
	if k == K_FUSION:
		b.etat = "marche" if not sortie_b.is_empty() else "attend"
		return
	if k == K_PASSERELLE:
		_passerelle(b)
		return
	if k == K_COFFRE:
		b.etat = "plein" if sortie_b.size() >= COFFRE_MAX else ("vide" if sortie_b.is_empty() else "marche")
		return
	if k == K_NASSE:
		if not _noye_vite(b):
			b.etat = "a_sec"
			return
	elif _noye_vite(b):
		b.etat = "noye"
		return
	if sortie_b.size() >= SORTIE_MAX:
		b.etat = "bloque"
		return
	if not b.en_cours:
		if k == K_RECETTE:
			if b._dort:          # rien de nouveau n'est arrivé depuis la dernière fois : inutile de chercher
				b.etat = "attend"
				return
			var def: Dictionary = b._def
			var choisie := ""
			for r in def.recettes:
				if _peut_faire(b, r):
					choisie = r
					break
			if choisie == "":
				b.etat = "attend"
				b._dort = true
				return
			var entree: Dictionary = Donnees.RECETTES[choisie].entree
			for t in entree:
				b.entree[t] = int(b.entree[t]) - int(entree[t])
			b.recette = choisie
			b._duree = Donnees.RECETTES[choisie].duree
		b.en_cours = true
		b.progres = 0.0
	var e: float = b._e
	var besoin: float = e * PAS
	if energie < besoin:
		b.etat = "energie"
		return
	energie -= besoin
	consommation += e
	b.etat = "marche"
	b.progres += PAS / float(b._duree)
	if b.progres >= 1.0 - 0.0001:
		b.progres = 0.0
		b.en_cours = false
		if k != K_RECETTE:
			sortie_b.append(b._produit)
		else:
			var sortie: Dictionary = Donnees.RECETTES[b.recette].sortie
			for t in sortie:
				for i in int(sortie[t]):
					sortie_b.append(t)


func _peut_faire(b: Dictionary, r: String) -> bool:
	var entree: Dictionary = Donnees.RECETTES[r].entree
	for t in entree:
		if int(b.entree.get(t, 0)) < int(entree[t]):
			return false
	return true


func duree(b: Dictionary) -> float:
	match b.type:
		"foreuse":
			var p := float(Donnees.PURETES[purete_de(b.c)].vitesse)
			if sorte_gisement(b.c) == 4:
				return 2.0 / p
			var base := 2.5 if sorte_gisement(b.c) == 2 else 2.0
			return base * (0.5 if h(b.c) == 0 else 1.0) / p
		"nasse":
			return 1.5 / float(Donnees.PURETES[purete_de(b.c)].vitesse)
	if b.recette != "":
		return Donnees.RECETTES[b.recette].duree
	return 1.0


## Une machine pose un objet de sa sortie sur la case devant elle (filament, ou machine qui l'accepte).
func _pousser(b: Dictionary) -> void:
	if b.sortie.is_empty():
		return
	var id: int = b._v
	if id != 0 and _donner_a(b.c, batiments[id], b.dir, b.sortie[0]):
		b.sortie.pop_front()


## Donne l'objet t, depuis la case « de », à la case « vers » (dans la direction d). Rend vrai si c'est fait.
func _donner(de: Vector2i, vers: Vector2i, d: int, t: String) -> bool:
	return _donner_a(de, a(vers), d, t)


func _donner_a(de: Vector2i, v: Dictionary, d: int, t: String) -> bool:
	if v.is_empty():
		return false
	if v.type == "filament":
		if v.dir == posmod(d + 2, 4):
			return false
		if _place_entree(v) >= ESPACE:
			var vide: bool = v.objets.is_empty()
			v.objets.insert(0, {"t": t, "b": 0.0, "k": _tic})
			if vide:
				_planifier(v)
			return true
		return false
	if accepte(v, t, de):
		_livrer(v, t, de)
		return true
	return false


## La passerelle : chaque voie pousse son premier objet tout droit, vers la case d'en face.
func _passerelle(b: Dictionary) -> void:
	var voies: Array = b.voies
	var bouge := false
	for d in 4:
		var v: Array = voies[d]
		if v.is_empty():
			continue
		if _donner(b.c, b.c + DIRS[d], d, v[0]):
			v.pop_front()
			bouge = true
	b.etat = "marche" if bouge else ("attend" if voies.all(func(v): return v.is_empty()) else "bloque")


## Le répartiteur donne chacun son tour aux trois côtés d'où l'objet n'est pas venu.
func _repartir(b: Dictionary) -> void:
	if b.sortie.is_empty():
		b.etat = "attend"
		return
	var t: String = b.sortie[0]
	var source: Vector2i = b.depuis[0]
	for k in 4:
		var d := posmod(int(b.tour) + k, 4)
		var vers: Vector2i = b.c + DIRS[d]
		if vers == source:
			continue
		if _donner(b.c, vers, d, t):
			b.sortie.pop_front()
			b.depuis.pop_front()
			b.tour = posmod(d + 1, 4)
			b.etat = "marche"
			return
	b.etat = "bloque"


# Les objets sur les filaments ne sont pas déplacés à chaque pas : chacun retient où il était (b) au pas k,
# et sa position s'en déduit (il avance à VITESSE, sans rattraper celui de devant ni dépasser le bout).
# La simulation ne s'occupe d'un filament qu'au pas où son premier objet arrive au bout (son « échéance »),
# puis à chaque pas tant que ce premier objet ne peut pas passer (filament bouché).

## Les positions des objets d'un filament au pas t (qui peut être fractionnaire, pour le dessin).
func positions(f: Dictionary, t: float) -> PackedFloat32Array:
	var objets: Array = f.objets
	var n := objets.size()
	var res := PackedFloat32Array()
	res.resize(n)
	var av := vitesse_filament(f) * PAS
	var limite := 1.0 + ESPACE
	var j := n - 1
	while j >= 0:
		var o: Dictionary = objets[j]
		var p := minf(float(o.b) + (t - float(o.k)) * av, limite - ESPACE)
		res[j] = p
		limite = p
		j -= 1
	return res


## La position de l'objet le plus en arrière (pour savoir s'il y a de la place à l'entrée).
func _place_entree(v: Dictionary) -> float:
	if v.objets.is_empty():
		return INF
	return positions(v, _tic)[0]


## Prévoit le pas où le premier objet du filament arrivera au bout.
func _planifier(f: Dictionary, au_plus_tot := 0) -> void:
	if f.objets.is_empty():
		return
	var o: Dictionary = f.objets[f.objets.size() - 1]
	var t := int(o.k) + int(ceil((1.0 - float(o.b)) / (vitesse_filament(f) * PAS) - 0.0001))
	t = maxi(t, maxi(au_plus_tot, _tic + 1))
	f["_ech"] = t
	if _echeances.has(t):
		_echeances[t].append(f.id)
	else:
		_echeances[t] = [f.id]


## Les filaments dont c'est l'échéance : le premier objet passe à la case suivante, ou attend.
func _filaments_du_pas() -> void:
	var liste: Array = _echeances.get(_tic, [])
	if liste.is_empty():
		return
	_echeances.erase(_tic)
	liste.sort()
	for id in liste:
		var f: Dictionary = batiments.get(id, {})
		if f.is_empty() or int(f.get("_ech", -1)) != _tic or f.objets.is_empty():
			continue
		var av := vitesse_filament(f) * PAS
		var objets: Array = f.objets
		var der := objets.size() - 1
		var o: Dictionary = objets[der]
		var libre := float(o.b) + (_tic - float(o.k)) * av
		var pos := positions(f, _tic)
		if _transferer(f, o, clampf(libre - 1.0, 0.0, av)):
			objets.remove_at(der)
			for j in der:
				objets[j].b = pos[j]
				objets[j].k = _tic
			_planifier(f)
		else:
			_planifier(f, _tic + 1)


func _transferer(f: Dictionary, o: Dictionary, reste: float) -> bool:
	var id: int = f._v
	if id == 0:
		return false
	var v: Dictionary = batiments[id]
	if v.type == "filament":
		if v.dir == posmod(f.dir + 2, 4):
			return false
		var p := minf(minf(reste, vitesse_filament(v) * PAS), _place_entree(v) - ESPACE)
		if p < 0.0:
			return false
		var vide: bool = v.objets.is_empty()
		v.objets.insert(0, {"t": o.t, "b": p, "k": _tic})
		if vide:
			_planifier(v)
		return true
	if accepte(v, o.t, f.c):
		_livrer(v, o.t, f.c)
		return true
	return false


## Ce que ce bâtiment peut contenir de cet objet à l'entrée (0 s'il n'en veut pas).
func capacite(b: Dictionary, t: String) -> int:
	var def: Dictionary = Donnees.BATIMENTS[b.type]
	var cap := 0
	for r in def.get("recettes", []):
		var n := int(Donnees.RECETTES[r].entree.get(t, 0))
		if n > 0:
			cap = maxi(cap, maxi(ENTREE_MAX, n * 2))
	return cap


## Est-ce que ce bâtiment prend cet objet venant de la case « depuis » ?
func accepte(b: Dictionary, t: String, depuis: Vector2i) -> bool:
	match b.type:
		"coeur":
			return t != "miroir"
		"phare":
			return t == "miroir"
		"grand_phare":
			return int(phase_demande().get(t, 0)) > int(phase_livre.get(t, 0))
		"repartiteur":
			return b.sortie.size() < REPARTITEUR_MAX
		"passerelle":
			var d := DIRS.find(depuis - b.c)
			return d >= 0 and b.voies[posmod(d + 2, 4)].size() < PASSERELLE_MAX
		"fusionneur":
			# Chacun son tour : le côté qui vient de donner attend si un autre côté attend aussi.
			var cote := DIRS.find(depuis - b.c)
			if cote < 0 or devant(b) == depuis:
				return false
			var attente: Dictionary = b.get("_attente", {})
			b["_attente"] = attente
			if b.sortie.size() >= FUSION_MAX:
				attente[cote] = _tic
				return false
			if cote == int(b.get("_dernier", -1)):
				for autre in attente:
					if autre != cote and _tic - int(attente[autre]) <= 2:
						attente[cote] = _tic
						return false
			return true
		"coffre":
			return devant(b) != depuis and b.sortie.size() < COFFRE_MAX
		"quai":
			return Donnees.OBJETS.has(t) and contenu_quai(b) < QUAI_MAX
	if not AVEC_SORTIE.has(b.type) or devant(b) == depuis:
		return false
	return int(b.entree.get(t, 0)) < capacite(b, t)


func _livrer(b: Dictionary, t: String, depuis: Vector2i) -> void:
	match b.type:
		"coeur":
			_livrer_coeur(t)
			b.progres = 1.0  # l'affichage fait briller le Cœur
		"phare":
			livres[t] = int(livres.get(t, 0)) + 1
			_cycle_livres[t] = int(_cycle_livres.get(t, 0)) + 1
			b.progres = 1.0
		"grand_phare":
			phase_livre[t] = int(phase_livre.get(t, 0)) + 1
			b.progres = 1.0
		"coffre":
			b.sortie.append(t)
		"repartiteur":
			b.sortie.append(t)
			b.depuis.append(depuis)
		"fusionneur":
			b.sortie.append(t)
			var cote := DIRS.find(depuis - b.c)
			b["_dernier"] = cote
			b.get("_attente", {}).erase(cote)
		"passerelle":
			b.voies[posmod(DIRS.find(depuis - b.c) + 2, 4)].append(t)
		_:
			b.entree[t] = int(b.entree.get(t, 0)) + 1
			b._dort = false


func _livrer_coeur(t: String) -> void:
	stock[t] = int(stock.get(t, 0)) + 1
	livres[t] = int(livres.get(t, 0)) + 1
	_cycle_livres[t] = int(_cycle_livres.get(t, 0)) + 1


# --- Le quai des colis ----------------------------------------------------------------------------

## Le nombre d'objets qui attendent sur ce quai.
func contenu_quai(b: Dictionary) -> int:
	var n := 0
	for t in b.entree:
		n += int(b.entree[t])
	return n


## Les quais prêts à envoyer : ceux qui ont un destinataire et au moins un objet.
func quais_prets() -> Array:
	var res := []
	var ids := batiments.keys()
	ids.sort()
	for id in ids:
		var b: Dictionary = batiments[id]
		if b.type == "quai" and b.dest != "" and contenu_quai(b) > 0:
			res.append(id)
	return res


## Vide le quai dans un colis (500 objets au plus) : {} s'il n'y a rien à envoyer.
func prendre_colis(id: int) -> Dictionary:
	if not batiments.has(id) or batiments[id].type != "quai":
		return {}
	var b: Dictionary = batiments[id]
	var contenu := {}
	var total := 0
	for t in Donnees.OBJETS:
		var n := mini(int(b.entree.get(t, 0)), COLIS_MAX - total)
		if n > 0:
			contenu[t] = n
			total += n
			b.entree[t] = int(b.entree[t]) - n
			if int(b.entree[t]) == 0:
				b.entree.erase(t)
	return contenu


## Le colis n'est pas parti (serveur endormi, ami qui ne nous suit plus…) : il revient sur son quai,
## ou au Cœur si le quai a été démoli entre-temps.
func rendre_colis(id: int, contenu: Dictionary) -> void:
	var b: Dictionary = batiments.get(id, {})
	for t in contenu:
		if not Donnees.OBJETS.has(t):
			continue
		if not b.is_empty() and b.type == "quai":
			b.entree[t] = int(b.entree.get(t, 0)) + int(contenu[t])
		else:
			stock[t] = int(stock.get(t, 0)) + int(contenu[t])


## Un colis reçu d'un ami arrive dans le Cœur (il ne compte pas pour les objectifs, qu'on gagne avec sa propre usine).
func recevoir_colis(contenu: Dictionary) -> Dictionary:
	var propre := {}
	for t in contenu:
		var n := int(contenu[t]) if (contenu[t] is int or contenu[t] is float) else 0
		if Donnees.OBJETS.has(t) and n > 0:
			n = mini(n, COLIS_MAX)
			stock[t] = int(stock.get(t, 0)) + n
			propre[t] = n
	return propre


# --- Objectifs ------------------------------------------------------------------------------------

func compter(type: String) -> int:
	var n := 0
	for b in batiments.values():
		if b.type == type:
			n += 1
	return n


## La liste des objectifs de ce monde.
func objectifs() -> Array:
	return Donnees.OBJECTIFS_CHANTIER if monde == "chantier" else Donnees.OBJECTIFS


func avancement_objectif() -> Vector2i:
	var liste := objectifs()
	if objectif >= liste.size():
		return Vector2i(1, 1)
	var o: Dictionary = liste[objectif]
	var fait := 0
	var nombre := int(o.nombre)
	if o.has("poser"):
		fait = compter(o.poser)
	elif o.has("jalons"):
		fait = jalons.size()
	elif o.has("jalon"):
		fait = 1 if jalons.has(o.jalon) else 0
	elif o.has("pur"):
		for b in batiments.values():
			if (b.type == "foreuse" or b.type == "nasse") and purete_de(b.c) == 3:
				fait += 1
	elif o.has("phase"):
		# Les pièces apportées pour la phase demandée (toutes, si elle est déjà terminée).
		var dem := phase_demande(int(o.phase) - 1)
		nombre = 0
		for t in dem:
			nombre += int(dem[t])
			fait += int(dem[t]) if phase >= int(o.phase) else mini(int(phase_livre.get(t, 0)), int(dem[t]))
		nombre = maxi(nombre, 1)
	else:
		fait = int(livres.get(o.livrer, 0))
	return Vector2i(mini(fait, nombre), nombre)


func _verifier_objectif() -> void:
	_verifier_phase()
	var liste := objectifs()
	while objectif < liste.size():
		var av := avancement_objectif()
		if av.x < av.y:
			return
		var o: Dictionary = liste[objectif]
		_debloquer(o)
		evenements.append(o.get("bravo", "Objectif atteint : %s" % o.texte))
		objectif += 1


func _debloquer(o: Dictionary) -> void:
	if not o.has("debloque"):
		return
	var cles: Array = o.debloque if o.debloque is Array else [o.debloque]
	for cle in cles:
		if debloque.has(cle):
			continue
		debloque.append(cle)
		if String(cle).begins_with("galerie"):
			ouvrir_galerie(int(String(cle).substr(7)))
			if not _chargement:
				_assurer_phare()


## Un objet est « découvert » quand on l'a déjà eu au Cœur (le stock ne montre que ceux-là).
func decouvert(t: String) -> bool:
	return Donnees.OBJETS_DEPART.has(t) or int(livres.get(t, 0)) > 0 or int(stock.get(t, 0)) > 0


# --- Le Grand Phare et les jalons (Grand chantier) ------------------------------------------------

## Les pièces demandées pour la phase n (par défaut celle en cours) ; {} si elle n'existe pas encore.
func phase_demande(n := -1) -> Dictionary:
	var k := phase if n < 0 else n
	if monde != "chantier" or k >= Donnees.PHASES.size():
		return {}
	return Donnees.PHASES[k].get("demande", {})


## Le palier le plus haut ouvert : le palier 1 au départ, un de plus à chaque phase terminée.
func palier() -> int:
	return phase + 1


func _verifier_phase() -> void:
	var dem := phase_demande()
	if dem.is_empty():
		return
	for t in dem:
		if int(phase_livre.get(t, 0)) < int(dem[t]):
			return
	var p: Dictionary = Donnees.PHASES[phase]
	phase += 1
	phase_livre = {}
	evenements.append(String(p.get("bravo", "Phase %d du Grand Phare terminée !" % phase)))


func jalon(id: String) -> Dictionary:
	for j in Donnees.JALONS:
		if j.id == id:
			return j
	return {}


## Rend "" si on peut débloquer ce jalon maintenant, sinon la raison.
func peut_jalon(id: String) -> String:
	var j := jalon(id)
	if j.is_empty() or monde != "chantier":
		return "Impossible"
	if jalons.has(id):
		return "Déjà débloqué"
	if int(j.palier) > palier():
		return "Palier %d : termine d'abord la phase %d du Grand Phare" % [int(j.palier), int(j.palier) - 1]
	var cout: Dictionary = j.cout
	for t in cout:
		if int(stock.get(t, 0)) < int(cout[t]):
			return "Il manque %d %s" % [int(cout[t]) - int(stock.get(t, 0)), String(Donnees.OBJETS[t].nom).to_lower()]
	return ""


## Paie le jalon avec le stock du Cœur et applique ce qu'il débloque.
func acheter_jalon(id: String) -> bool:
	if peut_jalon(id) != "":
		return false
	var j := jalon(id)
	for t in j.cout:
		stock[t] = int(stock[t]) - int(j.cout[t])
	jalons.append(id)
	_effet_jalon(j, true)
	evenements.append("Jalon débloqué : %s. %s" % [j.nom, j.texte])
	_verifier_objectif()
	return true


## Ce que donne un jalon. Au chargement d'une partie, les cadeaux (déjà dans la réserve) ne sont pas redonnés.
func _effet_jalon(j: Dictionary, cadeaux: bool) -> void:
	for cle in j.get("debloque", []):
		if not debloque.has(cle):
			debloque.append(cle)
	energie_max += float(j.get("energie_max", 0.0))
	if cadeaux:
		var r: Dictionary = j.get("reserve", {})
		for t in r:
			reserve[t] = int(reserve.get(t, 0)) + int(r[t])


# --- Le guide de l'objectif -----------------------------------------------------------------------

## Pour chaque objectif « livrer », la sorte de gisement à exploiter d'abord (0 : aucune en particulier).
const GUIDE_GISEMENT := {"lingot": 1, "fil": 1, "plaque": 2, "circuit": 2, "lentille": 3, "lanterne": 3, "corail": 4, "verre": 4}


## La case où aller pour l'objectif en cours, ou (-1, -1) si le joueur n'a pas besoin d'aide pour le trouver :
## un gisement libre de la bonne sorte (le plus proche du Cœur) tant qu'aucune machine n'en exploite, ou le phare.
func cible_guide() -> Vector2i:
	var liste := objectifs()
	if objectif >= liste.size():
		return Vector2i(-1, -1)
	var o: Dictionary = liste[objectif]
	var g := 0
	if o.has("phase"):
		return grand_phare_case + Vector2i(1, 1) if grand_phare_case.x >= 0 else Vector2i(-1, -1)
	if o.has("poser"):
		g = {"foreuse": 1, "nasse": 3}.get(o.poser, 0)
	elif o.has("livrer"):
		if o.livrer == "miroir":
			return phare_case if compter("phare") > 0 else Vector2i(-1, -1)
		g = int(GUIDE_GISEMENT.get(o.livrer, 0))
	if g == 0:
		return Vector2i(-1, -1)
	for b in batiments.values():
		if (b.type == "foreuse" or b.type == "nasse") and sorte_gisement(b.c) == g:
			return Vector2i(-1, -1)
	var coeur := Vector2i(17, 5) if monde == "grotte" else grand_phare_case
	for b in batiments.values():
		if b.type == "coeur":
			coeur = b.c
	var meilleure := Vector2i(-1, -1)
	var dist := INF
	for y in haut:
		for x in larg:
			var c := Vector2i(x, y)
			if sorte_gisement(c) == g and not cases.has(c):
				var d := Vector2(c - coeur).length()
				if d < dist:
					dist = d
					meilleure = c
	return meilleure


# --- Absence (calcul hors ligne) ------------------------------------------------------------------

## Pendant l'absence du joueur, l'usine livre au rythme des trois dernières marées complètes.
func appliquer_absence(secondes: float) -> Dictionary:
	var s := clampf(secondes, 0.0, ABSENCE_MAX)
	var gains := {}
	for t in debit:
		var n := int(floor(float(debit[t]) * s / FENETRE))
		if n > 0:
			gains[t] = n
			if t != "miroir":            # les miroirs vont au phare, pas au stock
				stock[t] = int(stock.get(t, 0)) + n
			livres[t] = int(livres.get(t, 0)) + n
	temps += s
	_cycle_debut = temps - fmod(temps - _cycle_debut, FENETRE)
	eau = niveau_eau()
	_verifier_objectif()
	return gains


# --- Sauvegarde -----------------------------------------------------------------------------------

## Format 2 (compact, lot 1 du grand chantier) : un bâtiment = [id, type, x, y, dir], suivi seulement de ce qui
## n'est pas vide ; les filaments à part (id, x, y, dir à la suite), et les objets en route à part.
## Le format 1 (lots 1 à 5 de la grotte) se lit toujours.
const FORMAT := 2


func vers_dict() -> Dictionary:
	var bats := []
	var fils := []
	var nivs := []
	var objs := []
	var ids := batiments.keys()
	ids.sort()
	for id in ids:
		var b: Dictionary = batiments[id]
		if b.type == "filament":
			fils.append_array([b.id, b.c.x, b.c.y, b.dir])
			if int(b.get("niv", 1)) > 1:
				nivs.append_array([b.id, int(b.niv)])
			if not b.objets.is_empty():
				var pos := positions(b, _tic)
				for j in pos.size():
					objs.append([b.id, b.objets[j].t, snappedf(pos[j], 0.001)])
			continue
		var e := [b.id, b.type, b.c.x, b.c.y, b.dir]
		var plus := {}
		var ent := {}
		for t in b.entree:
			if int(b.entree[t]) > 0:
				ent[t] = int(b.entree[t])
		if not ent.is_empty():
			plus["e"] = ent
		if not b.sortie.is_empty():
			plus["s"] = b.sortie
		if b.type == "repartiteur" and not b.depuis.is_empty():
			plus["d"] = b.depuis.map(func(v): return [v.x, v.y])
		if b.en_cours:
			plus["c"] = 1
			plus["p"] = snappedf(float(b.progres), 0.0001)
		if b.recette != "":
			plus["r"] = b.recette
		if int(b.tour) != 0:
			plus["t"] = b.tour
		if String(b.get("dest", "")) != "":
			plus["q"] = b.dest
		if b.type == "passerelle" and not b.voies.all(func(v): return v.is_empty()):
			plus["v"] = b.voies
		if not plus.is_empty():
			e.append(plus)
		bats.append(e)
	var d := {
		"version": FORMAT, "monde": monde, "temps": temps, "stock": stock, "livres": livres, "reserve": reserve,
		"debloque": debloque, "energie": energie, "objectif": objectif, "debit": debit,
		"cycle_livres": _cycle_livres, "cycle_debut": _cycle_debut, "prochain_id": prochain_id, "fenetre": FENETRE,
		"batiments": bats, "filaments": fils, "niveaux": nivs, "objets": objs,
	}
	if monde == "chantier":
		d["jalons"] = jalons
		d["phase"] = phase
		d["phase_livre"] = phase_livre
	return d


## Le nombre de bâtiments d'une partie sauvegardée (pour les résumés, sans la charger).
static func compter_sauvegarde(d: Dictionary) -> int:
	return Array(d.get("batiments", [])).size() + Array(d.get("filaments", [])).size() / 4


static func _nouveau(id: int, type: String, c: Vector2i, dir: int) -> Dictionary:
	return {
		"id": id, "type": type, "c": c, "dir": posmod(dir, 4), "entree": {}, "sortie": [], "depuis": [],
		"progres": 0.0, "en_cours": false, "recette": "", "etat": "", "objets": [], "tour": 0,
		"entree_dir": posmod(dir + 2, 4), "dest": "", "niv": 1, "voies": [[], [], [], []] if type == "passerelle" else [],
	}


static func depuis_dict(d: Dictionary) -> Simulation:
	var m := String(d.get("monde", "grotte"))
	var s := Simulation.new(false, "chantier" if m == "chantier" else "grotte")
	s._chargement = true
	s.temps = float(d.get("temps", 0.0))
	for cle in ["stock", "livres"]:
		var src: Dictionary = d.get(cle, {})
		var dst: Dictionary = s.get(cle)
		for t in src:
			dst[t] = int(src[t])
	s.reserve = {}
	var r: Dictionary = d.get("reserve", {})
	for t in r:
		s.reserve[t] = int(r[t])
	s.energie = float(d.get("energie", 60.0))
	s.objectif = int(d.get("objectif", 0))
	var liste := s.objectifs()
	# Les déblocages des objectifs déjà atteints (y compris ceux ajoutés depuis la sauvegarde).
	for cle in d.get("debloque", []):
		s.debloque.append(String(cle))
	var avant: Array = s.debloque.duplicate()
	for i in mini(s.objectif, liste.size()):
		var o: Dictionary = liste[i]
		s._debloquer(o)
		# Un déblocage ajouté par une mise à jour (objectif déjà atteint) : on l'annonce.
		if o.has("debloque") and o.has("bravo"):
			var cles: Array = o.debloque if o.debloque is Array else [o.debloque]
			for cle in cles:
				if not avant.has(cle):
					s.evenements.append(o.bravo)
					break
	for cle in s.debloque:
		if String(cle).begins_with("galerie"):
			s.ouvrir_galerie(int(String(cle).substr(7)))
	if s.monde == "chantier":
		for id in d.get("jalons", []):
			var j := s.jalon(String(id))
			if not j.is_empty() and not s.jalons.has(j.id):
				s.jalons.append(j.id)
				s._effet_jalon(j, false)
		s.phase = int(d.get("phase", 0))
		var pl: Dictionary = d.get("phase_livre", {})
		for t in pl:
			s.phase_livre[t] = int(pl[t])
	s.debit = {}
	var db: Dictionary = d.get("debit", {})
	var fois := 1 if d.has("fenetre") else GRANDE_TOUS   # avant le lot 4, le débit couvrait une seule marée
	for t in db:
		s.debit[t] = int(db[t]) * fois
	var cl: Dictionary = d.get("cycle_livres", {})
	for t in cl:
		s._cycle_livres[t] = int(cl[t])
	s._cycle_debut = float(d.get("cycle_debut", 0.0))
	var format := int(d.get("version", 1))
	for e in d.get("batiments", []):
		var b := _lire_v2(e) if format >= 2 else _lire_v1(e)
		if b.is_empty() or not Donnees.BATIMENTS.has(b.type):
			continue
		# Partie du lot 1 : chaque machine ne connaissait qu'une recette.
		if b.en_cours and b.recette == "" and Donnees.BATIMENTS[b.type].has("recettes"):
			b.recette = Donnees.BATIMENTS[b.type].recettes[0]
		while b.depuis.size() < b.sortie.size():
			b.depuis.append(b.c)
		s.batiments[b.id] = b
		for k in s.cellules(b.type, b.c):
			s.cases[k] = b.id
	if format >= 2:
		var f: Array = d.get("filaments", [])
		for i in range(0, f.size() - 3, 4):
			var b := _nouveau(int(f[i]), "filament", Vector2i(int(f[i + 1]), int(f[i + 2])), int(f[i + 3]))
			s.batiments[b.id] = b
			s.cases[b.c] = b.id
		var nv: Array = d.get("niveaux", [])
		for i in range(0, nv.size() - 1, 2):
			var fb: Dictionary = s.batiments.get(int(nv[i]), {})
			if not fb.is_empty() and fb.type == "filament":
				fb["niv"] = clampi(int(nv[i + 1]), 1, 3)
		for o in d.get("objets", []):
			var fb: Dictionary = s.batiments.get(int(o[0]), {})
			if not fb.is_empty() and fb.type == "filament":
				fb.objets.append({"t": String(o[1]), "b": float(o[2]), "k": 0})
	s.prochain_id = maxi(int(d.get("prochain_id", 1)), s.batiments.size() + 1)
	for id in s.batiments:
		s.prochain_id = maxi(s.prochain_id, int(id) + 1)
	if s.compter("coeur") == 0:
		var neuve := Simulation.new(true, s.monde)
		for id in neuve.batiments:
			var b: Dictionary = neuve.batiments[id]
			if b.type == "coeur":
				s._ajouter("coeur", b.c, 1)
	if s.grand_phare_case.x >= 0 and s.compter("grand_phare") == 0:
		s._ajouter("grand_phare", s.grand_phare_case, 1)
	s._chargement = false
	s._assurer_phare()
	s.eau = s.niveau_eau()
	s._changement()
	for f in s._filaments:
		s._planifier(f)
	return s


static func _lire_v1(e: Dictionary) -> Dictionary:
	var b := _nouveau(int(e.id), String(e.type), Vector2i(int(e.x), int(e.y)), int(e.dir))
	b.sortie = Array(e.get("sortie", []))
	b.progres = float(e.get("progres", 0.0))
	b.en_cours = bool(e.get("en_cours", false))
	b.recette = String(e.get("recette", ""))
	b.tour = int(e.get("tour", 0))
	b.dest = String(e.get("dest", ""))
	for v in e.get("depuis", []):
		b.depuis.append(Vector2i(int(v[0]), int(v[1])))
	var ent: Dictionary = e.get("entree", {})
	for t in ent:
		b.entree[t] = int(ent[t])
	for o in e.get("objets", []):
		b.objets.append({"t": String(o[0]), "b": float(o[1]), "k": 0})
	return b


static func _lire_v2(e) -> Dictionary:
	if not (e is Array) or e.size() < 5:
		return {}
	var b := _nouveau(int(e[0]), String(e[1]), Vector2i(int(e[2]), int(e[3])), int(e[4]))
	var plus: Dictionary = e[5] if e.size() > 5 and e[5] is Dictionary else {}
	var ent: Dictionary = plus.get("e", {})
	for t in ent:
		b.entree[t] = int(ent[t])
	b.sortie = Array(plus.get("s", []))
	for v in plus.get("d", []):
		b.depuis.append(Vector2i(int(v[0]), int(v[1])))
	b.en_cours = int(plus.get("c", 0)) == 1
	b.progres = float(plus.get("p", 0.0))
	b.recette = String(plus.get("r", ""))
	b.tour = int(plus.get("t", 0))
	b.dest = String(plus.get("q", ""))
	var vo: Array = plus.get("v", [])
	if b.type == "passerelle" and vo.size() == 4:
		for d in 4:
			b.voies[d] = Array(vo[d]).map(func(t): return String(t))
	return b
