## Construire, démolir, annuler. Gère la souris et le clavier pour l'usine (pas la caméra).
class_name Construction
extends Node

signal message(texte: String)
signal outil_change(outil: String)
signal son(nom: String)
signal quai_clique(id: int)

const MAX_ANNULER := 60

var sim: Simulation
var monde: Monde
var cam: CameraGrotte
var outil := ""            ## "" = regarder, "demolir", ou un type de bâtiment
var dir := 0
var survol := Vector2i(-1, -1)

var _fantome: Node3D
var _fantome_type := ""
var _mat_ok: ShaderMaterial
var _mat_non: ShaderMaterial
var _trace: MeshInstance3D
var _cadre: MeshInstance3D
var _debut := Vector2i(-1, -1)
var _appuye := false
var _demolis: Array = []
var _annuler: Array = []
var _souris := Vector2(-1, -1)


func _init(s: Simulation, m: Monde, c: CameraGrotte) -> void:
	sim = s
	monde = m
	cam = c


func _ready() -> void:
	var sh := load("res://shaders/fantome.gdshader")
	_mat_ok = ShaderMaterial.new()
	_mat_ok.shader = sh
	_mat_ok.set_shader_parameter("couleur", Color(0.3, 1.0, 0.65))
	_mat_non = ShaderMaterial.new()
	_mat_non.shader = sh
	_mat_non.set_shader_parameter("couleur", Color(1.0, 0.3, 0.25))
	_trace = MeshInstance3D.new()
	monde.add_child(_trace)
	var cadre := BoxMesh.new()
	cadre.size = Vector3(1.0, 0.04, 1.0)
	_cadre = MeshInstance3D.new()
	_cadre.mesh = cadre
	_cadre.material_override = _mat_ok
	_cadre.visible = false
	monde.add_child(_cadre)


func changer_sim(s: Simulation) -> void:
	sim = s
	_annuler.clear()
	choisir("")


func choisir(o: String) -> void:
	if o != "" and o != "demolir" and sim.verrouille(o):
		message.emit("%s : pas encore débloqué" % Donnees.BATIMENTS[o].nom)
		son.emit("refus")
		return
	outil = "" if o == outil and o != "" else o
	_appuye = false
	_trace.mesh = null
	monde.montrer_grille(outil != "")
	if _fantome:
		_fantome.queue_free()
		_fantome = null
		_fantome_type = ""
	outil_change.emit(outil)
	son.emit("clic")


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_souris = (event as InputEventMouse).position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.ctrl_pressed and (k.keycode == KEY_Z or k.physical_keycode == KEY_Z):
			annuler()
			get_viewport().set_input_as_handled()
			return
		if k.ctrl_pressed:
			return
		for t in Donnees.OUTILS:
			if k.physical_keycode == KEY_0 + int(Donnees.BATIMENTS[t].touche):
				choisir(t)
				get_viewport().set_input_as_handled()
				return
		match k.physical_keycode:
			KEY_R:
				dir = posmod(dir + (3 if k.shift_pressed else 1), 4)
			KEY_X, KEY_DELETE:
				choisir("demolir")
			KEY_ESCAPE:
				if outil != "":
					choisir("")
					get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_appuye = true
				_debut = survol
				_demolis.clear()
				if outil == "" and sim.a(survol).get("type", "") == "quai":
					quai_clique.emit(int(sim.a(survol).id))
					_appuye = false
				elif outil == "demolir":
					_demolir_sous(survol)
				elif outil != "" and outil != "filament":
					_poser_un(survol)
			elif _appuye:
				if outil == "filament":
					_poser_trace()
				elif outil == "demolir" and not _demolis.is_empty():
					_memoriser(_demolis.duplicate())
					_demolis.clear()
				_appuye = false
		elif e.button_index == MOUSE_BUTTON_RIGHT and not e.pressed:
			if not cam.clic_droit_a_tourne() and outil != "":
				choisir("")
	elif event is InputEventMouseMotion:
		if _appuye and outil == "demolir":
			_demolir_sous(survol)


func _process(_delta: float) -> void:
	survol = cam.case_sous(_souris, sim, monde) if _souris.x >= 0 else Vector2i(-1, -1)
	_mettre_a_jour_apercu()


# --- Aperçu ---------------------------------------------------------------------------------------

func _mettre_a_jour_apercu() -> void:
	_cadre.visible = false
	if outil == "" or not sim.dans(survol):
		if _fantome:
			_fantome.visible = false
		_trace.mesh = null
		return
	if outil == "demolir":
		var b := sim.a(survol)
		_cadre.visible = not b.is_empty() and b.type != "coeur"
		if _cadre.visible:
			_cadre.material_override = _mat_non
			var t := sim.taille(b.type)
			_cadre.scale = Vector3(t.x, 1, t.y)
			_cadre.position = Vector3(b.c.x + t.x * 0.5, monde.y_case(b.c) + 0.05, b.c.y + t.y * 0.5)
		return
	if outil == "filament":
		var chemin := _chemin()
		var liste := []
		var tout_ok := true
		for i in chemin.size():
			var e: Dictionary = chemin[i]
			liste.append({"c": e.c, "dir": e.dir, "entree_dir": posmod(e.dir + 2, 4) if i == 0 else posmod(chemin[i - 1].dir + 2, 4)})
			tout_ok = tout_ok and e.ok
		_trace.mesh = monde.maillage_filaments(liste)
		_trace.material_override = _mat_ok if tout_ok else _mat_non
		return
	_trace.mesh = null
	if _fantome_type != outil:
		if _fantome:
			_fantome.queue_free()
		_fantome = Monde.modele(outil)
		_fantome_type = outil
		monde.add_child(_fantome)
	var ok := sim.peut_placer(outil, survol) == ""
	_appliquer_mat(_fantome, _mat_ok if ok else _mat_non)
	_fantome.visible = true
	_fantome.position = monde.centre(survol) + Vector3(0, 0.02, 0)
	_fantome.rotation.y = Monde.angle(dir)


func _appliquer_mat(n: Node, m: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = m
	for c in n.get_children():
		_appliquer_mat(c, m)


## Le trajet du filament en L : d'abord le long du plus grand écart, puis l'autre.
## Chaque élément : {c, dir, ok}. Il s'arrête devant un bâtiment (pour s'y brancher).
func _chemin() -> Array:
	var a := _debut if _appuye else survol
	var b := survol
	var res := []
	if not sim.dans(a):
		return res
	var cases: Array[Vector2i] = [a]
	var d := b - a
	var premier_x := absi(d.x) >= absi(d.y)
	var p := a
	for etape in 2:
		var en_x := premier_x if etape == 0 else not premier_x
		var n := d.x if en_x else d.y
		var pas_v := Vector2i(signi(n), 0) if en_x else Vector2i(0, signi(n))
		for i in absi(n):
			p += pas_v
			cases.append(p)
	for i in cases.size():
		var c := cases[i]
		var dd := dir
		if i + 1 < cases.size():
			dd = Simulation.DIRS.find(cases[i + 1] - c)
		elif i > 0:
			dd = Simulation.DIRS.find(c - cases[i - 1])
		var occupe := sim.a(c)
		if not occupe.is_empty() and occupe.type != "filament":
			if i > 0:
				res[i - 1].dir = Simulation.DIRS.find(c - cases[i - 1])
			break
		var ok := sim.dans(c) and sim.h(c) >= 0
		res.append({"c": c, "dir": dd, "ok": ok})
	return res


# --- Actions --------------------------------------------------------------------------------------

func _poser_un(c: Vector2i) -> void:
	if not sim.dans(c):
		return
	var raison := sim.peut_placer(outil, c)
	if raison != "":
		message.emit(raison)
		son.emit("refus")
		return
	var id := sim.placer(outil, c, dir)
	if id > 0:
		_memoriser([{"op": "pose", "type": outil, "c": c, "dir": dir}])
		son.emit("pose")


func _poser_trace() -> void:
	var chemin := _chemin()
	var etapes := []
	var refus := ""
	for e in chemin:
		if not e.ok:
			refus = "Les filaments ne poussent pas dans la roche ni dans la mer profonde"
			continue
		var avant := sim.a(e.c)
		if not avant.is_empty():
			if avant.dir == e.dir:
				continue
			etapes.append({"op": "retrait", "type": "filament", "c": e.c, "dir": avant.dir})
			sim.retirer(avant.id)
		var r := sim.peut_placer("filament", e.c)
		if r != "":
			refus = r
			continue
		sim.placer("filament", e.c, e.dir)
		etapes.append({"op": "pose", "type": "filament", "c": e.c, "dir": e.dir})
	if refus != "":
		message.emit(refus)
		if etapes.is_empty():
			son.emit("refus")
	if not etapes.is_empty():
		_memoriser(etapes)
		son.emit("pose")
	_trace.mesh = null


func _demolir_sous(c: Vector2i) -> void:
	var b := sim.a(c)
	if b.is_empty():
		return
	if b.type == "coeur":
		message.emit("Le Cœur de la grotte ne se démolit pas")
		son.emit("refus")
		return
	_demolis.append({"op": "retrait", "type": b.type, "c": b.c, "dir": b.dir})
	sim.retirer(b.id)
	son.emit("retrait")


func _memoriser(etapes: Array) -> void:
	_annuler.append(etapes)
	if _annuler.size() > MAX_ANNULER:
		_annuler.pop_front()


func annuler() -> void:
	if _annuler.is_empty():
		message.emit("Rien à annuler")
		return
	var etapes: Array = _annuler.pop_back()
	var rate := false
	for i in range(etapes.size() - 1, -1, -1):
		var e: Dictionary = etapes[i]
		if e.op == "pose":
			var b := sim.a(e.c)
			if not b.is_empty() and b.type == e.type:
				sim.retirer(b.id)
		else:
			if sim.placer(e.type, e.c, e.dir) == 0:
				rate = true
	message.emit("Annulé" if not rate else "Annulé en partie (il manque des lingots)")
	son.emit("retrait")


## Le texte d'aide pour la case survolée (vide s'il n'y a rien d'intéressant).
func info_survol() -> String:
	if not sim.dans(survol):
		return ""
	var b := sim.a(survol)
	if b.is_empty():
		if outil != "" and outil != "demolir" and outil != "filament":
			var r := sim.peut_placer(outil, survol)
			return r
		match sim.sorte_gisement(survol):
			1, 2:
				var nom := "cuivre" if sim.sorte_gisement(survol) == 1 else "fer"
				return "Gisement de %s %s" % [nom, "bas : riche, mais noyé à marée haute" if sim.h(survol) == 0 else "haut : lent, mais à l'abri"]
			3:
				return "Banc de nacre : pour une nasse, qui ne pêche qu'à marée haute"
		if sim.h(survol) == 0:
			return "Case basse : noyée à marée haute" if not sim.noyee(survol) else "Sous l'eau (marée haute)"
		return ""
	var def: Dictionary = Donnees.BATIMENTS[b.type]
	var lignes: Array[String] = [def.nom]
	match b.type:
		"filament":
			lignes.append("%d objet(s) en route" % b.objets.size())
		"coeur":
			lignes.append("Reçoit tout ce qu'on lui livre")
		"moulin":
			lignes.append("Produit %.1f énergie/s" % float(b.progres) if float(b.progres) > 0.0 else "À l'arrêt : la mer doit bouger")
		"coffre":
			lignes.append("%d / %d objets" % [b.sortie.size(), Simulation.COFFRE_MAX])
		"repartiteur":
			lignes.append("%d objet(s) à partager" % b.sortie.size())
		"quai":
			lignes.append("%d / %d objets en attente" % [sim.contenu_quai(b), Simulation.QUAI_MAX])
			lignes.append(("Destinataire : %s" % b.dest) if b.dest != "" else "Pas de destinataire : clic pour choisir un ami")
			if String(b.get("colis_msg", "")) != "":
				lignes.append(String(b.colis_msg))
		_:
			lignes.append(etat_texte(b.etat))
			if b.en_cours and b.recette != "":
				lignes.append("Fabrique : %s (%d %%)" % [String(Donnees.OBJETS[Donnees.RECETTES[b.recette].sortie.keys()[0]].nom).to_lower(), int(float(b.progres) * 100.0)])
			var attente: Array[String] = []
			for t in Donnees.OBJETS:
				if int(b.entree.get(t, 0)) > 0:
					attente.append("%d %s" % [int(b.entree[t]), String(Donnees.OBJETS[t].nom).to_lower()])
			if not attente.is_empty():
				lignes.append("Reçu : " + ", ".join(attente))
	return "\n".join(lignes)


static func etat_texte(e: String) -> String:
	match e:
		"marche": return "Au travail"
		"noye": return "Noyée : attend la marée basse"
		"energie": return "Pas assez d'énergie"
		"bloque": return "Bloquée : rien ne prend ce qu'elle produit"
		"attend": return "Attend de la matière"
		"a_sec": return "À sec : attend la marée haute pour pêcher"
	return "…"
