## La simulation de l'usine, sans aucun affichage : marée, énergie, machines et filaments.
## Elle avance par pas fixes (PAS secondes) et donne toujours le même résultat pour les mêmes actions.
class_name Simulation
extends RefCounted

const PAS := 0.05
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
const MACHINES := ["foreuse", "four", "bobineuse", "coffre", "repartiteur", "assembleur", "nasse"]
## Ceux qui posent ce qu'ils produisent devant eux.
const AVEC_SORTIE := ["foreuse", "four", "bobineuse", "coffre", "assembleur", "nasse"]

var larg := 0
var haut := 0
var hauteur := PackedInt32Array()      ## hauteur actuelle (ROCHE pour une galerie fermée)
var hauteur_vraie := PackedInt32Array()
var zone := PackedByteArray()          ## 0 grotte de départ, 2 ou 3 : galerie à ouvrir
var gisement := PackedByteArray()      ## 0 rien, 1 cuivre, 2 fer, 3 nacre, 4 corail-lumière
var profond := PackedByteArray()       ## 1 : fond du phare (ne découvre qu'aux grandes marées)
var phare_case := Vector2i(-1, -1)
var grandes_marees := false            ## vrai quand le Phare englouti est ouvert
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
var _chargement := false


func _init(avec_coeur := true) -> void:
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
	if avec_coeur and coeur.x >= 0:
		_ajouter("coeur", coeur, 1)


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


func est_noye(b: Dictionary) -> bool:
	for c in cellules(b.type, b.c):
		if noyee(c):
			return true
	return false


# --- Construire et démolir ------------------------------------------------------------------------

func taille(type: String) -> Vector2i:
	return Vector2i(2, 2) if type == "coeur" or type == "phare" else Vector2i(1, 1)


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
	if not Donnees.BATIMENTS.has(type) or type == "coeur" or type == "phare":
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
	return _ajouter(type, c, dir)


func _ajouter(type: String, c: Vector2i, dir: int) -> int:
	var id := prochain_id
	prochain_id += 1
	var b := {
		"id": id, "type": type, "c": c, "dir": posmod(dir, 4), "entree": {}, "sortie": [], "depuis": [],
		"progres": 0.0, "en_cours": false, "recette": "", "etat": "", "objets": [], "tour": 0,
		"entree_dir": posmod(dir + 2, 4), "dest": "",
	}
	batiments[id] = b
	for k in cellules(type, c):
		cases[k] = id
	_changement()
	return id


## Démolit (sauf le Cœur). Le bâtiment retourne en réserve ; le contenu d'un coffre va au Cœur.
func retirer(id: int) -> bool:
	if not batiments.has(id):
		return false
	var b: Dictionary = batiments[id]
	if b.type == "coeur" or b.type == "phare":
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
	_changement()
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
	_recalculer_liens()


## Pour chaque filament, le côté par lequel les objets arrivent (pour le dessin et le trajet des objets).
func _recalculer_liens() -> void:
	for f in _filaments:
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
			if v.type == "repartiteur":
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
	for f in _filaments:
		_filament(f)
	if temps - _cycle_debut >= FENETRE:
		debit = _cycle_livres.duplicate()
		_cycle_livres.clear()
		_cycle_debut += FENETRE
	_verifier_objectif()


func _machine(b: Dictionary) -> void:
	_pousser(b)
	if b.type == "coffre":
		b.etat = "plein" if b.sortie.size() >= COFFRE_MAX else ("vide" if b.sortie.is_empty() else "marche")
		return
	if b.type == "nasse":
		if not est_noye(b):
			b.etat = "a_sec"
			return
	elif est_noye(b):
		b.etat = "noye"
		return
	if b.sortie.size() >= SORTIE_MAX:
		b.etat = "bloque"
		return
	var def: Dictionary = Donnees.BATIMENTS[b.type]
	if not b.en_cours:
		if def.has("recettes"):
			var choisie := ""
			for r in def.recettes:
				if _peut_faire(b, r):
					choisie = r
					break
			if choisie == "":
				b.etat = "attend"
				return
			var entree: Dictionary = Donnees.RECETTES[choisie].entree
			for t in entree:
				b.entree[t] = int(b.entree[t]) - int(entree[t])
			b.recette = choisie
		b.en_cours = true
		b.progres = 0.0
	var besoin: float = def.energie * PAS
	if energie < besoin:
		b.etat = "energie"
		return
	energie -= besoin
	consommation += def.energie
	b.etat = "marche"
	b.progres += PAS / duree(b)
	if b.progres >= 1.0 - 0.0001:
		b.progres = 0.0
		b.en_cours = false
		if b.type == "foreuse" or b.type == "nasse":
			b.sortie.append(Donnees.GISEMENTS[sorte_gisement(b.c)])
		else:
			var sortie: Dictionary = Donnees.RECETTES[b.recette].sortie
			for t in sortie:
				for i in int(sortie[t]):
					b.sortie.append(t)


func _peut_faire(b: Dictionary, r: String) -> bool:
	var entree: Dictionary = Donnees.RECETTES[r].entree
	for t in entree:
		if int(b.entree.get(t, 0)) < int(entree[t]):
			return false
	return true


func duree(b: Dictionary) -> float:
	match b.type:
		"foreuse":
			if sorte_gisement(b.c) == 4:
				return 2.0
			var base := 2.5 if sorte_gisement(b.c) == 2 else 2.0
			return base * (0.5 if h(b.c) == 0 else 1.0)
		"nasse":
			return 1.5
	if b.recette != "":
		return Donnees.RECETTES[b.recette].duree
	return 1.0


## Une machine pose un objet de sa sortie sur la case devant elle (filament, ou machine qui l'accepte).
func _pousser(b: Dictionary) -> void:
	if b.sortie.is_empty():
		return
	if _donner(b.c, devant(b), b.dir, b.sortie[0]):
		b.sortie.pop_front()


## Donne l'objet t, depuis la case « de », à la case « vers » (dans la direction d). Rend vrai si c'est fait.
func _donner(de: Vector2i, vers: Vector2i, d: int, t: String) -> bool:
	var v := a(vers)
	if v.is_empty():
		return false
	if v.type == "filament":
		if v.dir == posmod(d + 2, 4):
			return false
		if v.objets.is_empty() or v.objets[0].p >= ESPACE:
			v.objets.insert(0, {"t": t, "p": 0.0, "q": -VITESSE * PAS, "n": _tic})
			return true
		return false
	if accepte(v, t, de):
		_livrer(v, t, de)
		return true
	return false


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


func _filament(f: Dictionary) -> void:
	var objets: Array = f.objets
	var limite := INF
	var i := objets.size() - 1
	while i >= 0:
		var o: Dictionary = objets[i]
		if int(o.get("n", -1)) == _tic:
			limite = o.p
			i -= 1
			continue
		o.q = o.p
		var cible: float = o.p + VITESSE * PAS
		if limite == INF:
			if cible >= 1.0:
				if _transferer(f, o, cible - 1.0):
					objets.remove_at(i)
					i -= 1
					continue
				cible = 1.0
		else:
			cible = minf(cible, limite - ESPACE)
		o.p = maxf(o.p, cible)
		limite = o.p
		i -= 1


func _transferer(f: Dictionary, o: Dictionary, reste: float) -> bool:
	var v := a(f.c + DIRS[f.dir])
	if v.is_empty():
		return false
	if v.type == "filament":
		if v.dir == posmod(f.dir + 2, 4):
			return false
		var p := reste
		if not v.objets.is_empty():
			p = minf(p, v.objets[0].p - ESPACE)
		if p < 0.0:
			return false
		var deja: float = o.p - o.q
		o.p = p
		o.q = p - maxf(deja, VITESSE * PAS)
		o.n = _tic
		v.objets.insert(0, o)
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
		"repartiteur":
			return b.sortie.size() < REPARTITEUR_MAX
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
		"coffre":
			b.sortie.append(t)
		"repartiteur":
			b.sortie.append(t)
			b.depuis.append(depuis)
		_:
			b.entree[t] = int(b.entree.get(t, 0)) + 1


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


func avancement_objectif() -> Vector2i:
	if objectif >= Donnees.OBJECTIFS.size():
		return Vector2i(1, 1)
	var o: Dictionary = Donnees.OBJECTIFS[objectif]
	var fait := compter(o.poser) if o.has("poser") else int(livres.get(o.livrer, 0))
	return Vector2i(mini(fait, o.nombre), o.nombre)


func _verifier_objectif() -> void:
	while objectif < Donnees.OBJECTIFS.size():
		var av := avancement_objectif()
		if av.x < av.y:
			return
		var o: Dictionary = Donnees.OBJECTIFS[objectif]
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


# --- Le guide de l'objectif -----------------------------------------------------------------------

## Pour chaque objectif « livrer », la sorte de gisement à exploiter d'abord (0 : aucune en particulier).
const GUIDE_GISEMENT := {"lingot": 1, "fil": 1, "plaque": 2, "circuit": 2, "lentille": 3, "lanterne": 3, "corail": 4, "verre": 4}


## La case où aller pour l'objectif en cours, ou (-1, -1) si le joueur n'a pas besoin d'aide pour le trouver :
## un gisement libre de la bonne sorte (le plus proche du Cœur) tant qu'aucune machine n'en exploite, ou le phare.
func cible_guide() -> Vector2i:
	if objectif >= Donnees.OBJECTIFS.size():
		return Vector2i(-1, -1)
	var o: Dictionary = Donnees.OBJECTIFS[objectif]
	var g := 0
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
	var coeur := Vector2i(17, 5)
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

func vers_dict() -> Dictionary:
	var bats := []
	for id in batiments:
		var b: Dictionary = batiments[id]
		bats.append({
			"id": b.id, "type": b.type, "x": b.c.x, "y": b.c.y, "dir": b.dir, "entree": b.entree,
			"sortie": b.sortie, "depuis": b.depuis.map(func(v): return [v.x, v.y]), "progres": b.progres,
			"en_cours": b.en_cours, "recette": b.recette, "tour": b.tour, "dest": b.get("dest", ""),
			"objets": b.objets.map(func(o): return [o.t, o.p]),
		})
	return {
		"version": 1, "temps": temps, "stock": stock, "livres": livres, "reserve": reserve,
		"debloque": debloque, "energie": energie, "objectif": objectif, "debit": debit,
		"cycle_livres": _cycle_livres, "cycle_debut": _cycle_debut, "prochain_id": prochain_id, "fenetre": FENETRE,
		"batiments": bats,
	}


static func depuis_dict(d: Dictionary) -> Simulation:
	var s := Simulation.new(false)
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
	# Les déblocages des objectifs déjà atteints (y compris ceux ajoutés depuis la sauvegarde).
	for cle in d.get("debloque", []):
		s.debloque.append(String(cle))
	var avant: Array = s.debloque.duplicate()
	for i in mini(s.objectif, Donnees.OBJECTIFS.size()):
		var o: Dictionary = Donnees.OBJECTIFS[i]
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
	s.debit = {}
	var db: Dictionary = d.get("debit", {})
	var fois := 1 if d.has("fenetre") else GRANDE_TOUS   # avant le lot 4, le débit couvrait une seule marée
	for t in db:
		s.debit[t] = int(db[t]) * fois
	var cl: Dictionary = d.get("cycle_livres", {})
	for t in cl:
		s._cycle_livres[t] = int(cl[t])
	s._cycle_debut = float(d.get("cycle_debut", 0.0))
	for e in d.get("batiments", []):
		var id := int(e.id)
		var b := {
			"id": id, "type": String(e.type), "c": Vector2i(int(e.x), int(e.y)), "dir": int(e.dir),
			"entree": {}, "sortie": Array(e.get("sortie", [])), "depuis": [], "progres": float(e.get("progres", 0.0)),
			"en_cours": bool(e.get("en_cours", false)), "recette": String(e.get("recette", "")), "etat": "",
			"objets": [], "tour": int(e.get("tour", 0)), "entree_dir": 0, "dest": String(e.get("dest", "")),
		}
		# Partie du lot 1 : chaque machine ne connaissait qu'une recette.
		if b.en_cours and b.recette == "" and Donnees.BATIMENTS.has(b.type) and Donnees.BATIMENTS[b.type].has("recettes"):
			b.recette = Donnees.BATIMENTS[b.type].recettes[0]
		for v in e.get("depuis", []):
			b.depuis.append(Vector2i(int(v[0]), int(v[1])))
		while b.depuis.size() < b.sortie.size():
			b.depuis.append(b.c)
		var ent: Dictionary = e.get("entree", {})
		for t in ent:
			b.entree[t] = int(ent[t])
		for o in e.get("objets", []):
			b.objets.append({"t": String(o[0]), "p": float(o[1]), "q": float(o[1]), "n": -1})
		s.batiments[id] = b
		for k in s.cellules(b.type, b.c):
			s.cases[k] = id
	s.prochain_id = maxi(int(d.get("prochain_id", 1)), s.batiments.size() + 1)
	for id in s.batiments:
		s.prochain_id = maxi(s.prochain_id, int(id) + 1)
	if s.compter("coeur") == 0:
		var neuve := Simulation.new(true)
		for id in neuve.batiments:
			var b: Dictionary = neuve.batiments[id]
			s._ajouter("coeur", b.c, 1)
	s._chargement = false
	s._assurer_phare()
	s.eau = s.niveau_eau()
	s._changement()
	return s
