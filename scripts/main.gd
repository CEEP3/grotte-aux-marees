## Le jeu : relie la simulation, le monde 3D, la caméra, la construction et l'interface.
## Sauvegarde automatique sur l'appareil, calcul du temps d'absence au retour.
## Capture sans joueur : godot -- capture image.png [secondes de marée] [lot2 | phare | compte | aide | personne [x,z,lacet]]
extends Node3D

const FICHIER := "user://partie.json"     ## la partie 1 (les parties 2 et 3 : partie-2.json, partie-3.json)
const VITESSES := [1, 2, 3]
const REGLAGES := "user://reglages.cfg"
const SAUVER_TOUTES := 20.0

var sim: Simulation
var monde: Monde
var cam: CameraGrotte
var construction: Construction
var interface: Interface
var sons: Sons
var en_ligne: EnLigne

var _accu := 0.0
var vitesse := 1
var emplacement := 1
var _depuis_sauvegarde := 0.0
var _reglages := ConfigFile.new()
var _capture := ""


func _ready() -> void:
	_reglages.load(REGLAGES)
	emplacement = clampi(int(_reglages.get_value("jeu", "emplacement", 1)), 1, 3)
	var args := OS.get_cmdline_user_args()
	var absence := 0.0
	if args.size() >= 2 and args[0] == "capture":
		_capture = args[1]
		var chantier := args.size() >= 4 and args[3] in ["chantier", "chantier-personne", "socle"]
		sim = Simulation.new(true, "chantier" if chantier else "grotte")
		if chantier:
			demo_chantier(sim)
		else:
			demo(sim)
		if args.size() >= 4 and (args[3] == "lot2" or args[3] == "phare"):
			demo_lot2(sim)
		if args.size() >= 4 and args[3] == "phare":
			demo_phare(sim)
		sim.avancer(float(args[2]) if args.size() >= 3 else 40.0)
	else:
		var lu := _charger()
		sim = lu[0]
		absence = lu[1]
	monde = Monde.new(sim)
	add_child(monde)
	cam = CameraGrotte.new()
	cam.limites = Rect2(2, 2, sim.larg - 4, sim.haut - 4)
	cam.cible = sim.depart()
	cam.sim = sim
	cam.monde = monde
	cam.mode = String(_reglages.get_value("jeu", "vue", "personne"))
	if _capture != "":
		cam.mode = "personne" if args.size() >= 4 and args[3] in ["personne", "chantier-personne"] else "dessus"
	add_child(cam)
	construction = Construction.new(sim, monde, cam)
	add_child(construction)
	sons = Sons.new()
	sons.sim = sim
	sons.volume = float(_reglages.get_value("jeu", "son", 1.0))
	sons.musique = bool(_reglages.get_value("jeu", "musique", true))
	add_child(sons)
	construction.son.connect(func(nom): sons.jouer(nom))
	interface = Interface.new(sim, construction)
	interface.sons = sons
	interface.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(interface)
	interface.outil_demande.connect(construction.choisir)
	interface.qualite_changee.connect(_qualite)
	interface.recommencer_demande.connect(_recommencer)
	interface.reglage_son.connect(func(v, m):
		_reglages.set_value("jeu", "son", v)
		_reglages.set_value("jeu", "musique", m)
		_reglages.save(REGLAGES))
	en_ligne = EnLigne.new()
	en_ligne.sim = sim
	en_ligne.interface = interface
	en_ligne.sons = sons
	en_ligne.partie_locale = partie
	add_child(en_ligne)
	en_ligne.reprendre.connect(_reprendre_en_ligne)
	interface.compte_demande.connect(en_ligne.ouvrir_compte)
	construction.quai_clique.connect(en_ligne.ouvrir_quai)
	interface.vitesse_demandee.connect(changer_vitesse)
	interface.taille_changee.connect(func(g):
		_reglages.set_value("jeu", "texte_grand", g)
		_reglages.save(REGLAGES))
	interface.guide_change.connect(func(oui):
		monde.guide_actif = oui
		_reglages.set_value("jeu", "guide", oui)
		_reglages.save(REGLAGES))
	interface.emplacement_demande.connect(changer_emplacement)
	cam.ui_bloque = func(): return interface.menu_ouvert() or interface.aide_visible() or interface.socle_ouvert() \
		or (en_ligne != null and en_ligne.ouvert())
	construction.socle_clique.connect(func():
		if not interface.socle_ouvert():
			interface.basculer_socle())
	interface.resume_emplacement = resume_emplacement
	interface.emplacement = emplacement
	en_ligne.actif = emplacement == 1
	interface.texte_grand = bool(_reglages.get_value("jeu", "texte_grand", false))
	interface._ajuster_taille()
	interface.guide_oui = bool(_reglages.get_value("jeu", "guide", true))
	monde.guide_actif = interface.guide_oui
	interface.qualite_haute = bool(_reglages.get_value("jeu", "qualite_haute", true))
	interface._texte_qualite()
	monde.regler_qualite(interface.qualite_haute)
	get_tree().set_auto_accept_quit(false)
	if _capture != "":
		interface.montrer_aide(args.size() >= 4 and args[3] == "aide")
		cam.distance = 17.0
		cam.distance_cible = 17.0
		if args.size() >= 5:
			var v := args[4].split(",")
			cam.cible = Vector3(float(v[0]), 0.5, float(v[1]))
			cam.distance = float(v[2])
			cam.distance_cible = cam.distance
		elif args.size() >= 4 and args[3] == "personne":
			# Debout près de la chaîne du haut, face au nord : foreuse, four, filaments et Cœur.
			var x := float(args[4].split(",")[0]) if args.size() >= 5 else 15.5
			var z := float(args[4].split(",")[1]) if args.size() >= 5 else 11.5
			cam.pieds = Vector3(x, cam._hauteur_sous(Vector2(x, z)), z)
			cam.cible = Vector3(x, 0.5, z)
			cam._derniere_cible = cam.cible
			cam.lacet = float(args[4].split(",")[2]) if args.size() >= 5 else 0.25
			cam.tangage = -0.18
		elif args.size() >= 4 and args[3] == "chantier-personne":
			# Debout au sud du Grand Phare, face au nord.
			var p := sim.grand_phare_case
			var x := p.x + 1.5 - 1.0
			var z := p.y + 8.5
			cam.pieds = Vector3(x, cam._hauteur_sous(Vector2(x, z)), z)
			cam.cible = Vector3(x, 0.5, z)
			cam._derniere_cible = cam.cible
			cam.lacet = 0.1
			cam.tangage = -0.05
		elif args.size() >= 4 and (args[3] == "chantier" or args[3] == "socle"):
			cam.cible = Vector3(sim.grand_phare_case.x + 1.5, 0.5, sim.grand_phare_case.y + 1.5)
			cam.distance = 24.0
			cam.distance_cible = 24.0
			if args[3] == "socle":
				interface.basculer_socle()
		elif args.size() >= 4 and args[3] == "compte":
			sim.debloque.append("quai")
			sim.stock.lingot = 50
			sim.stock.fil = 50
			sim.placer("quai", Vector2i(18, 9), 0)
			en_ligne.ouvrir_compte()
		elif args.size() >= 4 and args[3] == "phare":
			cam.cible = Vector3(19, 0.5, 46)
			cam.distance = 20.0
			cam.distance_cible = 20.0
			interface.basculer_debits()
		elif args.size() >= 4 and args[3] == "lot2":
			cam.cible = Vector3(17, 0.5, 28)
			cam.distance = 22.0
			cam.distance_cible = 22.0
		_faire_capture.call_deferred()
		return
	interface.montrer_aide(not bool(_reglages.get_value("jeu", "aide_vue", false)))
	_reglages.set_value("jeu", "aide_vue", true)
	_reglages.save(REGLAGES)
	if absence > 60.0:
		_annoncer_absence(absence)


func _process(delta: float) -> void:
	if _capture != "":
		return
	_accu += minf(delta, 0.25) * vitesse
	while _accu >= Simulation.PAS:
		sim.pas()
		_accu -= Simulation.PAS
	monde.alpha = _accu / Simulation.PAS
	_depuis_sauvegarde += delta
	if _depuis_sauvegarde >= SAUVER_TOUTES:
		sauver()


func _unhandled_input(event: InputEvent) -> void:
	if en_ligne and en_ligne.ouvert():
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		interface.ouvrir_menu()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_H:
		interface.montrer_aide(true)
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_F \
			and not (event as InputEventKey).ctrl_pressed:
		changer_vitesse()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			if _capture == "":
				sauver()
			get_tree().quit()
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			if sim and _capture == "":
				sauver()


# --- Sauvegarde -----------------------------------------------------------------------------------

## La partie telle qu'on la garde (sur l'appareil comme en ligne).
func partie() -> Dictionary:
	var d := sim.vers_dict()
	d["date"] = Time.get_unix_time_from_system()
	return d


static func fichier(n: int) -> String:
	return FICHIER if n == 1 else "user://partie-%d.json" % n


func sauver() -> void:
	_depuis_sauvegarde = 0.0
	if cam and _capture == "":
		_reglages.set_value("jeu", "vue", cam.mode)
		_reglages.save(REGLAGES)
	var d := partie()
	var f := FileAccess.open(fichier(emplacement), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
		f.close()


## Rend [simulation, secondes d'absence].
func _charger() -> Array:
	var nom := fichier(emplacement)
	if FileAccess.file_exists(nom):
		var texte := FileAccess.get_file_as_string(nom)
		var d = JSON.parse_string(texte)
		if d is Dictionary and int(d.get("version", 0)) in [1, 2]:
			var s := Simulation.depuis_dict(d)
			var absence := Time.get_unix_time_from_system() - float(d.get("date", Time.get_unix_time_from_system()))
			return [s, maxf(0.0, absence)]
		push_warning("Sauvegarde illisible : nouvelle partie")
	return [Simulation.new(true, monde_neuf()), 0.0]


## Le monde d'une nouvelle partie : le Grand chantier (réglable pour les essais : jeu/monde_neuf).
func monde_neuf() -> String:
	return String(_reglages.get_value("jeu", "monde_neuf", "chantier"))


func _annoncer_absence(secondes: float) -> void:
	var gains := sim.appliquer_absence(secondes)
	var duree := minf(secondes, Simulation.ABSENCE_MAX)
	var h := int(duree / 3600.0)
	var m := int(fmod(duree, 3600.0) / 60.0)
	var quand := ("%d h %02d" % [h, m]) if h > 0 else ("%d min" % m)
	if gains.is_empty():
		interface.dire("Te revoilà ! (absent %s)" % quand, 5.0)
		return
	var parts: Array[String] = []
	for t in gains:
		parts.append("+%d %s" % [gains[t], String(Donnees.OBJETS[t].nom).to_lower()])
	interface.dire("Pendant ton absence (%s), ton usine a livré : %s" % [quand, ", ".join(parts)], 8.0)
	if secondes > Simulation.ABSENCE_MAX:
		interface.dire("L'usine s'arrête au bout de 8 h sans toi.", 8.0)


func _qualite(haute: bool) -> void:
	monde.regler_qualite(haute)
	_reglages.set_value("jeu", "qualite_haute", haute)
	_reglages.save(REGLAGES)


func _changer_sim(s: Simulation) -> void:
	var autre_monde := sim == null or s.monde != sim.monde or s.larg != sim.larg
	sim = s
	cam.sim = sim
	cam.limites = Rect2(2, 2, sim.larg - 4, sim.haut - 4)
	if autre_monde:
		cam.cible = sim.depart()
	monde.changer_sim(sim)
	construction.changer_sim(sim)
	interface.changer_sim(sim)
	sons.sim = sim
	if en_ligne:
		en_ligne.changer_sim(sim)
	sauver()


## ×1 → ×2 → ×3 → ×1. La simulation reste à pas fixe : elle fait simplement plus de pas par image.
func changer_vitesse() -> void:
	vitesse = VITESSES[(VITESSES.find(vitesse) + 1) % VITESSES.size()]
	interface.montrer_vitesse(vitesse)
	interface.dire("Vitesse ×%d" % vitesse, 1.5)


## « objectif 5 / 18 », « vide » ou « terminée » : pour les boutons des parties du menu.
func resume_emplacement(n: int) -> String:
	var obj := -1
	var m := "grotte"
	if n == emplacement:
		obj = sim.objectif
		m = sim.monde
	elif FileAccess.file_exists(fichier(n)):
		var d = JSON.parse_string(FileAccess.get_file_as_string(fichier(n)))
		if d is Dictionary:
			obj = int(d.get("objectif", 0))
			m = String(d.get("monde", "grotte"))
	if obj < 0:
		return "vide"
	var nb := (Donnees.OBJECTIFS_CHANTIER if m == "chantier" else Donnees.OBJECTIFS).size()
	var nom := "Chantier" if m == "chantier" else "Grotte"
	return "%s : %s" % [nom, "terminée" if obj >= nb else "%d / %d" % [obj + 1, nb]]


## Passer à une autre partie : celle-ci est sauvegardée, l'autre reprend (ou commence si elle est vide).
func changer_emplacement(n: int) -> void:
	if n == emplacement or n < 1 or n > 3:
		return
	sauver()
	var vide := not FileAccess.file_exists(fichier(n))
	emplacement = n
	_reglages.set_value("jeu", "emplacement", n)
	_reglages.save(REGLAGES)
	var lu := _charger()
	_changer_sim(lu[0])
	interface.emplacement = n
	en_ligne.actif = n == 1
	if n == 1:
		en_ligne.reverifier()
	interface.dire("Partie %d%s" % [n, " : un nouveau Grand chantier" if vide and sim.monde == "chantier" else (" : nouvelle grotte" if vide else "")], 3.0)
	if float(lu[1]) > 60.0:
		_annoncer_absence(float(lu[1]))


func _recommencer(m := "chantier") -> void:
	_changer_sim(Simulation.new(true, m))
	if m == "chantier":
		interface.dire("Le Grand chantier commence : reconstruis le Grand Phare. Touche J : le Socle et ses jalons.", 6.0)
	else:
		interface.dire("Nouvelle partie : la grotte est à toi.")


## La partie trouvée en ligne remplace celle de l'appareil ; le temps écoulé depuis compte comme une absence.
func _reprendre_en_ligne(d: Dictionary) -> void:
	if not int(d.get("version", 0)) in [1, 2]:
		interface.dire("La partie en ligne est illisible : on garde celle-ci.")
		return
	if emplacement != 1:              # la partie en ligne est celle de la partie 1
		sauver()
		emplacement = 1
		_reglages.set_value("jeu", "emplacement", 1)
		_reglages.save(REGLAGES)
		interface.emplacement = 1
		en_ligne.actif = true
	var absence := Time.get_unix_time_from_system() - float(d.get("date", Time.get_unix_time_from_system()))
	_changer_sim(Simulation.depuis_dict(d))
	interface.dire("Partie en ligne reprise.", 4.0)
	if absence > 60.0:
		_annoncer_absence(absence)


# --- Démonstration (captures et essais) -----------------------------------------------------------

## Le Grand chantier en cours : quelques chaînes foreuse → four → Cœur tracées toutes seules, et le Socle entamé.
static func demo_chantier(s: Simulation) -> void:
	s.stock.lingot = 300
	s.stock.fil = 120
	s.stock.plaque = 60
	s.acheter_jalon("bobinage")
	s.acheter_jalon("fonderie")
	s.acheter_jalon("marees")
	s.reserve["four"] = 12
	s.reserve["foreuse"] = 12
	var coeur := Vector2i(-1, -1)
	for b in s.batiments.values():
		if b.type == "coeur":
			coeur = b.c
	var gisements := []
	for y in s.haut:
		for x in s.larg:
			var c := Vector2i(x, y)
			if s.sorte_gisement(c) == 1 and not s.cases.has(c):
				gisements.append(c)
	gisements.sort_custom(func(a, b): return Vector2(a - coeur).length() < Vector2(b - coeur).length())
	var faites := 0
	# Lot 2 : la phase 1 est faite, le palier 2 commencé ; les lignes en Mk1, Mk2 et Mk3.
	s.phase = 1
	s.stock.plaque = 300
	s.stock.circuit = 100
	s.stock.fil = 300
	s.acheter_jalon("construction")
	s.acheter_jalon("filaments2")
	s.debloque.append("filament3")
	for g in gisements:
		if faites >= 5:
			break
		var avant := s.batiments.keys()
		if _chaine(s, g, coeur):
			for id in s.batiments.keys():
				if not avant.has(id) and s.batiments[id].type == "filament":
					s.ameliorer(id, 1 + faites % 3)
			faites += 1
	# Les nouvelles machines, posées près du Cœur pour qu'on les voie.
	var poses := 0
	for r in range(3, 9):
		for d in Simulation.DIRS:
			var c: Vector2i = coeur + d * r + Vector2i(d.y, d.x) * 2
			if poses < 3 and s.peut_placer("four", c) == "":
				s._ajouter(["constructeur", "fusionneur", "passerelle"][poses], c, 0)
				poses += 1
	# Des moulins sur les cases basses les plus proches du Cœur.
	var basses := []
	for y in s.haut:
		for x in s.larg:
			var c := Vector2i(x, y)
			if s.peut_placer("moulin", c) == "":
				basses.append(c)
	basses.sort_custom(func(a, b): return Vector2(a - coeur).length() < Vector2(b - coeur).length())
	for i in mini(5, basses.size()):
		s.placer("moulin", basses[i], 0)
	s.phase_livre = {"poutre": 46, "circuit": 12}
	s.objectif = Donnees.OBJECTIFS_CHANTIER.find_custom(func(o): return o.get("livrer", "") == "poutre")
	s.evenements.clear()


## Une foreuse sur le gisement g, puis un chemin de filaments jusqu'au Cœur avec un four au milieu.
static func _chaine(s: Simulation, g: Vector2i, coeur: Vector2i) -> bool:
	var cibles := {}
	for c in s.cellules("coeur", coeur):
		cibles[c] = true
	var libre := func(c: Vector2i) -> bool:
		return s.dans(c) and s.h(c) >= 0 and not s.cases.has(c) and s.sorte_gisement(c) == 0
	for d in 4:
		var depart: Vector2i = g + Simulation.DIRS[d]
		if not libre.call(depart):
			continue
		# Le plus court chemin de cases libres jusqu'à une case voisine du Cœur.
		var avant := {depart: depart}
		var file: Array[Vector2i] = [depart]
		var fin := Vector2i(-1, -1)
		while not file.is_empty() and fin.x < 0:
			var c: Vector2i = file.pop_front()
			for k in Simulation.DIRS:
				if cibles.has(c + k):
					fin = c
					break
				var n: Vector2i = c + k
				if not avant.has(n) and libre.call(n) and avant.size() < 4000:
					avant[n] = c
					file.append(n)
		if fin.x < 0:
			continue
		var chemin: Array[Vector2i] = [fin]
		while chemin[0] != depart:
			chemin.push_front(avant[chemin[0]])
		if chemin.size() < 4 or chemin.size() > 40:
			continue
		s.placer("foreuse", g, d)
		var milieu := chemin.size() / 2
		for i in chemin.size():
			var c: Vector2i = chemin[i]
			var suivant: Vector2i
			if i + 1 < chemin.size():
				suivant = chemin[i + 1]
			else:
				for k in Simulation.DIRS:
					if cibles.has(c + k):
						suivant = c + k
			var dir := Simulation.DIRS.find(suivant - c)
			s.placer("four" if i == milieu else "filament", c, dir)
		return true
	return false

## Une petite usine toute faite : chaîne sûre en haut, chaîne riche en bas, moulin et coffre.
static func demo(s: Simulation) -> void:
	s.stock.lingot = 200
	s.debloque.append("bobineuse")
	s.placer("foreuse", Vector2i(13, 8), 0)
	s.placer("filament", Vector2i(14, 8), 0)
	s.placer("four", Vector2i(15, 8), 0)
	s.placer("filament", Vector2i(16, 8), 0)
	s.placer("filament", Vector2i(17, 8), 3)
	s.placer("filament", Vector2i(17, 7), 3)
	# En bas : la foreuse riche remplit un coffre, qui envoie vers un four puis une bobineuse.
	s.placer("foreuse", Vector2i(23, 10), 3)
	s.placer("coffre", Vector2i(23, 9), 2)
	for x in [22, 21]:
		s.placer("filament", Vector2i(x, 9), 2)
	s.placer("four", Vector2i(20, 9), 3)
	s.placer("filament", Vector2i(20, 8), 3)
	s.placer("bobineuse", Vector2i(20, 7), 2)
	s.placer("filament", Vector2i(19, 7), 3)
	s.placer("filament", Vector2i(19, 6), 2)
	s.placer("moulin", Vector2i(22, 11), 0)
	s.placer("moulin", Vector2i(24, 12), 0)
	s.stock.lingot = 0


## Les galeries ouvertes, une chaîne de fer et une nasse dans la lagune.
static func demo_lot2(s: Simulation) -> void:
	for cle in ["repartiteur", "assembleur", "nasse", "galerie2", "galerie3"]:
		if not s.debloque.has(cle):
			s.debloque.append(cle)
	s.ouvrir_galerie(2)
	s.ouvrir_galerie(3)
	for t in s.stock:
		s.stock[t] = 300
	s.placer("foreuse", Vector2i(10, 29), 0)
	s.placer("four", Vector2i(11, 29), 0)
	for x in [12, 13]:
		s.placer("filament", Vector2i(x, 29), 0)
	s.placer("assembleur", Vector2i(14, 29), 0)
	s.placer("filament", Vector2i(15, 29), 0)
	s.placer("nasse", Vector2i(19, 26), 0)
	for x in [20, 21]:
		s.placer("filament", Vector2i(x, 26), 0)
	s.placer("repartiteur", Vector2i(22, 26), 0)
	s.placer("coffre", Vector2i(22, 25), 3)
	s.placer("coffre", Vector2i(23, 26), 0)
	s.placer("coffre", Vector2i(22, 27), 1)
	s.placer("moulin", Vector2i(24, 30), 0)
	s.placer("moulin", Vector2i(25, 30), 0)
	for t in s.stock:
		s.stock[t] = 0


## Le Phare englouti ouvert, à l'étape 3, avec une récolte de corail ; la capture tombe à la grande marée basse.
static func demo_phare(s: Simulation) -> void:
	s.debloque.append("galerie4")
	s.ouvrir_galerie(4)
	s._assurer_phare()
	s.livres.miroir = 15
	for t in s.stock:
		s.stock[t] = 300
	s.placer("foreuse", Vector2i(27, 43), 2)
	s.placer("filament", Vector2i(26, 43), 2)
	s.placer("four", Vector2i(25, 43), 2)
	for x in [24, 23]:
		s.placer("filament", Vector2i(x, 43), 2)
	s.placer("assembleur", Vector2i(22, 43), 3)
	for y in [42, 41]:
		s.placer("filament", Vector2i(22, y), 3)
	for t in s.stock:
		s.stock[t] = 0
	while not s.grande(Simulation.numero_maree(s.temps)):
		s.temps += Simulation.CYCLE
	s.temps = Simulation.numero_maree(s.temps) * Simulation.CYCLE


func _faire_capture() -> void:
	for i in 30:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(_capture)
	print("Capture enregistrée : ", _capture)
	get_tree().quit()
