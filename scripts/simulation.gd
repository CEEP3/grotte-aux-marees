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
const NIVEAU := 0.5               ## hauteur d'un étage de la grotte
const VITESSE := 1.5              ## cases par seconde sur un filament
const ESPACE := 0.34              ## écart minimal entre deux objets sur un filament
const SORTIE_MAX := 4
const ENTREE_MAX := 4
const COFFRE_MAX := 40
const ENERGIE_COEUR := 2.0
const MOULIN_MOUVEMENT := 4.0
const MOULIN_HAUTE := 1.0
const ABSENCE_MAX := 8.0 * 3600.0
const ROCHE := -2
const MER := -1
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const MACHINES := ["foreuse", "four", "bobineuse", "coffre"]

var larg := 0
var haut := 0
var hauteur := PackedInt32Array()
var gisement := PackedByteArray()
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
var debit := {}            ## livraisons du dernier cycle de marée complet (pour le calcul hors ligne)
var version := 0           ## augmente à chaque changement de bâtiments (l'affichage se reconstruit)
var evenements: Array[String] = []
var eau := EAU_BASSE

var _cycle_livres := {}
var _cycle_debut := 0.0
var _machines: Array = []
var _filaments: Array = []
var _moulins: Array = []
var _tic := 0


func _init(avec_coeur := true) -> void:
	charger_carte(Donnees.CARTE, avec_coeur)
	reserve = Donnees.RESERVE_DEPART.duplicate()
	for t in Donnees.OBJETS:
		stock[t] = 0
		livres[t] = 0


# --- La carte -------------------------------------------------------------------------------------

func charger_carte(lignes: Array, avec_coeur := true) -> void:
	haut = lignes.size()
	larg = String(lignes[0]).length()
	hauteur.resize(larg * haut)
	gisement.resize(larg * haut)
	var coeur := Vector2i(-1, -1)
	for y in haut:
		var ligne := String(lignes[y])
		for x in larg:
			var ch := ligne[x]
			var i := y * larg + x
			gisement[i] = 0
			match ch:
				"#": hauteur[i] = ROCHE
				"~": hauteur[i] = MER
				"0", "c": hauteur[i] = 0
				"2": hauteur[i] = 2
				_: hauteur[i] = 1
			if ch == "c" or ch == "C":
				gisement[i] = 1
			if ch == "H":
				coeur = Vector2i(x, y)
	if avec_coeur and coeur.x >= 0:
		_ajouter("coeur", coeur, 1)


func dans(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < larg and c.y < haut


func h(c: Vector2i) -> int:
	return hauteur[c.y * larg + c.x] if dans(c) else ROCHE


func a_gisement(c: Vector2i) -> bool:
	return dans(c) and gisement[c.y * larg + c.x] == 1


# --- La marée -------------------------------------------------------------------------------------

func niveau_eau(t := temps) -> float:
	var m := fmod(t, CYCLE)
	if m < T_BASSE:
		return EAU_BASSE
	m -= T_BASSE
	if m < T_MONTEE:
		return lerpf(EAU_BASSE, EAU_HAUTE, smoothstep(0.0, 1.0, m / T_MONTEE))
	m -= T_MONTEE
	if m < T_HAUTE:
		return EAU_HAUTE
	m -= T_HAUTE
	return lerpf(EAU_HAUTE, EAU_BASSE, smoothstep(0.0, 1.0, m / (CYCLE - T_BASSE - T_MONTEE - T_HAUTE)))


## La phase de la marée : « basse », « montee », « haute » ou « descente », et les secondes avant la suivante.
func maree() -> Dictionary:
	var m := fmod(temps, CYCLE)
	var bornes := [T_BASSE, T_BASSE + T_MONTEE, T_BASSE + T_MONTEE + T_HAUTE, CYCLE]
	var noms := ["basse", "montee", "haute", "descente"]
	for i in 4:
		if m < bornes[i]:
			var debut: float = 0.0 if i == 0 else bornes[i - 1]
			return {"phase": noms[i], "reste": bornes[i] - m, "avance": (m - debut) / (bornes[i] - debut)}
	return {"phase": "basse", "reste": T_BASSE, "avance": 0.0}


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
	return h(c) == 0 and eau > SEUIL_NOYE


func est_noye(b: Dictionary) -> bool:
	for c in cellules(b.type, b.c):
		if noyee(c):
			return true
	return false


# --- Construire et démolir ------------------------------------------------------------------------

func taille(type: String) -> Vector2i:
	return Vector2i(2, 2) if type == "coeur" else Vector2i(1, 1)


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
	if not Donnees.BATIMENTS.has(type) or type == "coeur":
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
	if type == "foreuse" and not a_gisement(c):
		return "Il faut un gisement de cuivre"
	if type != "foreuse" and a_gisement(c):
		return "Garde les gisements pour les foreuses"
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
		"id": id, "type": type, "c": c, "dir": posmod(dir, 4), "entree": {}, "sortie": [],
		"progres": 0.0, "en_cours": false, "etat": "", "objets": [], "entree_dir": posmod(dir + 2, 4),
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
	if b.type == "coeur":
		return false
	if b.type == "coffre":
		for t in b.sortie:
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
			if (MACHINES.has(v.type)) and devant(v) == f.c:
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
		_machine(b)
	for f in _filaments:
		_filament(f)
	if temps - _cycle_debut >= CYCLE:
		debit = _cycle_livres.duplicate()
		_cycle_livres.clear()
		_cycle_debut += CYCLE
	_verifier_objectif()


func _machine(b: Dictionary) -> void:
	_pousser(b)
	if b.type == "coffre":
		b.etat = "plein" if b.sortie.size() >= COFFRE_MAX else ("vide" if b.sortie.is_empty() else "marche")
		return
	if est_noye(b):
		b.etat = "noye"
		return
	if b.sortie.size() >= SORTIE_MAX:
		b.etat = "bloque"
		return
	var def: Dictionary = Donnees.BATIMENTS[b.type]
	if not b.en_cours:
		if b.type != "foreuse":
			var entree: Dictionary = Donnees.RECETTES[def.recette].entree
			for t in entree:
				if int(b.entree.get(t, 0)) < int(entree[t]):
					b.etat = "attend"
					return
			for t in entree:
				b.entree[t] = int(b.entree[t]) - int(entree[t])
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
		if b.type == "foreuse":
			b.sortie.append("cuivre")
		else:
			var sortie: Dictionary = Donnees.RECETTES[def.recette].sortie
			for t in sortie:
				for i in int(sortie[t]):
					b.sortie.append(t)


func duree(b: Dictionary) -> float:
	if b.type == "foreuse":
		return 1.0 if h(b.c) == 0 else 2.0
	if Donnees.BATIMENTS[b.type].has("recette"):
		return Donnees.RECETTES[Donnees.BATIMENTS[b.type].recette].duree
	return 1.0


## Une machine pose un objet de sa sortie sur la case devant elle (filament, ou machine qui l'accepte).
func _pousser(b: Dictionary) -> void:
	if b.sortie.is_empty():
		return
	var v := a(devant(b))
	if v.is_empty():
		return
	if v.type == "filament":
		if v.dir == posmod(b.dir + 2, 4):
			return
		if v.objets.is_empty() or v.objets[0].p >= ESPACE:
			var t: String = b.sortie.pop_front()
			v.objets.insert(0, {"t": t, "p": 0.0, "q": -VITESSE * PAS, "n": _tic})
	elif accepte(v, b.sortie[0], b.c):
		_livrer(v, b.sortie.pop_front())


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
		_livrer(v, o.t)
		return true
	return false


## Est-ce que ce bâtiment prend cet objet venant de la case « depuis » ?
func accepte(b: Dictionary, t: String, depuis: Vector2i) -> bool:
	if b.type == "coeur":
		return true
	if not MACHINES.has(b.type) or b.type == "foreuse":
		return false
	if devant(b) == depuis:
		return false
	if b.type == "coffre":
		return b.sortie.size() < COFFRE_MAX
	var entree: Dictionary = Donnees.RECETTES[Donnees.BATIMENTS[b.type].recette].entree
	return entree.has(t) and int(b.entree.get(t, 0)) < ENTREE_MAX


func _livrer(b: Dictionary, t: String) -> void:
	match b.type:
		"coeur":
			_livrer_coeur(t)
			b.progres = 1.0  # l'affichage fait briller le Cœur
		"coffre":
			b.sortie.append(t)
		_:
			b.entree[t] = int(b.entree.get(t, 0)) + 1


func _livrer_coeur(t: String) -> void:
	stock[t] = int(stock.get(t, 0)) + 1
	livres[t] = int(livres.get(t, 0)) + 1
	_cycle_livres[t] = int(_cycle_livres.get(t, 0)) + 1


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
		if o.has("debloque") and not debloque.has(o.debloque):
			debloque.append(o.debloque)
		evenements.append(o.get("bravo", "Objectif atteint : %s" % o.texte))
		objectif += 1


# --- Absence (calcul hors ligne) ------------------------------------------------------------------

## Pendant l'absence du joueur, l'usine livre au rythme du dernier cycle de marée complet.
func appliquer_absence(secondes: float) -> Dictionary:
	var s := clampf(secondes, 0.0, ABSENCE_MAX)
	var gains := {}
	for t in debit:
		var n := int(floor(float(debit[t]) * s / CYCLE))
		if n > 0:
			gains[t] = n
			stock[t] = int(stock.get(t, 0)) + n
			livres[t] = int(livres.get(t, 0)) + n
	temps += s
	_cycle_debut = temps - fmod(temps - _cycle_debut, CYCLE)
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
			"sortie": b.sortie, "progres": b.progres, "en_cours": b.en_cours,
			"objets": b.objets.map(func(o): return [o.t, o.p]),
		})
	return {
		"version": 1, "temps": temps, "stock": stock, "livres": livres, "reserve": reserve,
		"debloque": debloque, "energie": energie, "objectif": objectif, "debit": debit,
		"cycle_livres": _cycle_livres, "cycle_debut": _cycle_debut, "prochain_id": prochain_id,
		"batiments": bats,
	}


static func depuis_dict(d: Dictionary) -> Simulation:
	var s := Simulation.new(false)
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
	s.debloque = Array(d.get("debloque", []))
	s.energie = float(d.get("energie", 60.0))
	s.objectif = int(d.get("objectif", 0))
	s.debit = {}
	var db: Dictionary = d.get("debit", {})
	for t in db:
		s.debit[t] = int(db[t])
	var cl: Dictionary = d.get("cycle_livres", {})
	for t in cl:
		s._cycle_livres[t] = int(cl[t])
	s._cycle_debut = float(d.get("cycle_debut", 0.0))
	for e in d.get("batiments", []):
		var id := int(e.id)
		var b := {
			"id": id, "type": String(e.type), "c": Vector2i(int(e.x), int(e.y)), "dir": int(e.dir),
			"entree": {}, "sortie": Array(e.get("sortie", [])), "progres": float(e.get("progres", 0.0)),
			"en_cours": bool(e.get("en_cours", false)), "etat": "", "objets": [], "entree_dir": 0,
		}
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
	s.eau = s.niveau_eau()
	s._changement()
	return s
