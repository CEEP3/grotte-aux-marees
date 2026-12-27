## La première personne, sans écran : marcher, les murs, la chute, l'eau, viser et construire, la touche Tab.
##   godot --headless -s tests/personne.gd
extends SceneTree

var echecs := 0
var jeu: Node


func dit(ok: bool, t: String) -> void:
	print("%s %s" % ["OK" if ok else "ÉCHEC", t])
	if not ok:
		echecs += 1


func _init() -> void:
	_essais.call_deferred()


func dors(images := 3) -> void:
	for i in images:
		await process_frame


func tenir(k: Key, secondes: float) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await create_timer(secondes).timeout
	var r := e.duplicate() as InputEventKey
	r.pressed = false
	Input.parse_input_event(r)
	await dors(2)


func touche(k: Key) -> void:
	await tenir(k, 0.05)


func clic() -> void:
	for oui in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = oui
		e.position = Vector2(640, 360)
		Input.parse_input_event(e)
		await dors(2)


func placer(cam: CameraGrotte, x: float, z: float) -> void:
	cam.pieds = Vector3(x, cam._hauteur_sous(Vector2(x, z)), z)
	cam.vitesse_y = 0.0
	cam.cible = Vector3(x, 0.5, z)
	cam._derniere_cible = cam.cible
	await dors(3)


func _essais() -> void:
	for f in ["user://partie.json", "user://reglages.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	# Ces essais se jouent dans la grotte aux marées (une nouvelle partie commence sinon le Grand chantier).
	var cfg := ConfigFile.new()
	cfg.load("user://reglages.cfg")
	cfg.set_value("jeu", "monde_neuf", "grotte")
	cfg.save("user://reglages.cfg")
	jeu = load("res://scenes/main.tscn").instantiate()
	root.add_child(jeu)
	await dors(5)
	jeu.interface.montrer_aide(false)
	var cam: CameraGrotte = jeu.cam
	var sim: Simulation = jeu.sim
	dit(cam.mode == "personne", "on commence à la première personne")
	dit(jeu.interface._viseur.visible, "le viseur est au centre")

	# Marcher tout droit (vers le nord, -z).
	await placer(cam, 17.5, 9.5)
	cam.lacet = 0.0
	var z0 := cam.pieds.z
	await tenir(KEY_W, 0.6)
	dit(cam.pieds.z < z0 - 0.8, "Z/W : on avance (%.2f → %.2f)" % [z0, cam.pieds.z])

	# La roche arrête : on marche vers l'ouest depuis (3.5, 6.5), la roche est en x = 2.
	await placer(cam, 3.5, 6.5)
	cam.lacet = PI / 2.0               # regarder vers -x
	await tenir(KEY_W, 1.5)
	dit(cam.pieds.x > 2.0 + CameraGrotte.RAYON - 0.01, "la roche arrête (x = %.2f)" % cam.pieds.x)

	# On tombe jusqu'au sol.
	await placer(cam, 17.5, 9.5)
	cam.pieds.y = 3.0
	await create_timer(1.2).timeout
	dit(absf(cam.pieds.y - cam._hauteur_sous(Vector2(17.5, 9.5))) < 0.02 and cam.au_sol, "on retombe sur le sol")

	# On saute.
	await dors(2)
	var y0 := cam.pieds.y
	await tenir(KEY_SPACE, 0.12)
	dit(cam.pieds.y > y0 + 0.1, "Espace : on saute")
	await create_timer(1.0).timeout

	# Viser et construire : une foreuse sur le cuivre en (13, 8), depuis (13.5, 10.5) en regardant au nord.
	await placer(cam, 13.5, 10.6)
	cam.lacet = 0.0
	var trouve := false
	for i in 60:
		cam.tangage = -0.05 - i * 0.02
		await dors(1)
		if cam.case_sous(Vector2.ZERO, sim, jeu.monde) == Vector2i(13, 8):
			trouve = true
			break
	dit(trouve, "on vise la case du gisement")
	await touche(KEY_2)
	dit(jeu.construction.outil == "foreuse", "touche 2 : foreuse")
	await dors(2)
	dit(jeu.construction.survol == Vector2i(13, 8), "la construction vise au centre de l'écran (%s)" % jeu.construction.survol)
	await clic()
	dit(sim.a(Vector2i(13, 8)).get("type", "") == "foreuse", "clic : foreuse posée là où l'on vise")

	# Les machines sont solides, mais on peut monter dessus.
	dit(not cam._libre(Vector2(13.5, 8.5), cam.pieds.y), "on ne traverse pas une machine")

	# La molette change d'outil.
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_DOWN
	e.pressed = true
	Input.parse_input_event(e)
	await dors(2)
	dit(jeu.construction.outil == "four", "molette : outil suivant (four)")

	# L'eau : à marée haute, sur une case basse, on nage.
	await placer(cam, 22.5, 12.5)
	sim.temps = Simulation.T_BASSE + Simulation.T_MONTEE + 5.0
	sim.pas()
	await dors(10)
	dit(cam.dans_eau, "marée haute sur une case basse : on nage")
	# Dans la mer profonde, la tête est sous l'eau.
	await placer(cam, 29.5, 4.5)
	await create_timer(1.0).timeout
	dit(jeu.monde._sous_eau, "dans la mer profonde : brouillard bleu")

	# Tab : vue de dessus et retour.
	await touche(KEY_TAB)
	dit(cam.mode == "dessus" and not jeu.monde._plafond.visible, "Tab : vue de dessus, sans plafond")
	await touche(KEY_TAB)
	dit(cam.mode == "personne" and jeu.monde._plafond.visible, "Tab encore : première personne, avec le plafond")

	# La mini-carte téléporte.
	cam.cible = Vector3(20.5, 0.5, 30.5)
	await dors(3)
	dit(Vector2(cam.pieds.x, cam.pieds.z).distance_to(Vector2(20.5, 30.5)) < 3.0, "clic sur la mini-carte : on y va")

	jeu.sauver()
	var r := ConfigFile.new()
	r.load("user://reglages.cfg")
	dit(r.get_value("jeu", "vue", "") == "personne", "la vue choisie est gardée")
	print("Résultat : %s" % ("tout est bon" if echecs == 0 else "%d échec(s)" % echecs))
	quit(1 if echecs > 0 else 0)
