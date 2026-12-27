## Les commandes du joueur, sans écran : construire à la souris, tracer un filament, annuler, démolir, menu, sauvegarde.
##   godot --headless -s tests/commandes.gd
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


## La position à l'écran d'une case, dans l'échelle des évènements de la fenêtre (sans écran, la fenêtre est minuscule).
func ecran(c: Vector2i) -> Vector2:
	return root.get_final_transform() * jeu.cam.camera.unproject_position(jeu.monde.centre(c))


func bouger(c: Vector2i) -> void:
	var e := InputEventMouseMotion.new()
	e.position = ecran(c)
	Input.parse_input_event(e)
	await dors()


func bouton(oui: bool, c: Vector2i, b := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = oui
	e.position = ecran(c)
	Input.parse_input_event(e)
	await dors()


func clic(c: Vector2i) -> void:
	await bouger(c)
	await bouton(true, c)
	await bouton(false, c)


func touche(k: Key, ctrl := false) -> void:
	for oui in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.ctrl_pressed = ctrl
		e.pressed = oui
		Input.parse_input_event(e)
		await dors(2)


func _essais() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://partie.json"))
	# Ces essais se jouent dans la grotte aux marées (une nouvelle partie commence sinon le Grand chantier).
	var cfg := ConfigFile.new()
	cfg.load("user://reglages.cfg")
	cfg.set_value("jeu", "monde_neuf", "grotte")
	cfg.save("user://reglages.cfg")
	jeu = load("res://scenes/main.tscn").instantiate()
	root.add_child(jeu)
	await dors(5)
	jeu.interface.montrer_aide(false)
	jeu.cam.changer_mode("dessus")         # les clics de ces essais visent des cases à l'écran
	await dors(2)
	var sim: Simulation = jeu.sim
	dit(sim.compter("coeur") == 1, "nouvelle partie avec le Cœur")

	await bouger(Vector2i(13, 8))
	dit(jeu.construction.survol == Vector2i(13, 8), "la souris vise la bonne case (%s)" % jeu.construction.survol)

	await touche(KEY_2)
	dit(jeu.construction.outil == "foreuse", "touche 2 : foreuse")
	await clic(Vector2i(13, 8))
	dit(sim.a(Vector2i(13, 8)).get("type", "") == "foreuse", "foreuse posée au clic")

	await touche(KEY_3)
	await clic(Vector2i(15, 8))
	dit(sim.a(Vector2i(15, 8)).get("type", "") == "four", "four posé")
	await clic(Vector2i(16, 2))
	dit(sim.compter("four") == 1, "pas de deuxième four sans lingots")

	await touche(KEY_1)
	await clic(Vector2i(14, 8))
	dit(sim.a(Vector2i(14, 8)).get("dir", -1) == 0, "filament d'une case, vers l'est")
	await bouger(Vector2i(16, 8))
	await bouton(true, Vector2i(16, 8))
	await bouger(Vector2i(17, 8))
	await bouger(Vector2i(17, 7))
	await bouton(false, Vector2i(17, 7))
	var f1 := sim.a(Vector2i(16, 8))
	var f2 := sim.a(Vector2i(17, 8))
	var f3 := sim.a(Vector2i(17, 7))
	dit(not f1.is_empty() and f1.dir == 0 and not f2.is_empty() and f2.dir == 3 and not f3.is_empty() and f3.dir == 3,
		"filament tracé en L jusqu'au Cœur")

	# Retracer la ligne avec un meilleur filament l'améliore ; Ctrl+Z la remet en Mk1.
	sim.debloque.append("filament2")
	var nb_fil := sim.compter("filament")
	await bouger(Vector2i(16, 8))
	await bouton(true, Vector2i(16, 8))
	await bouger(Vector2i(17, 8))
	await bouger(Vector2i(17, 7))
	await bouton(false, Vector2i(17, 7))
	dit(int(sim.a(Vector2i(16, 8)).niv) == 2 and int(sim.a(Vector2i(17, 7)).niv) == 2 and sim.compter("filament") == nb_fil,
		"retracer la ligne la passe en Mk2, sans filament en plus")
	await touche(KEY_Z, true)
	dit(int(sim.a(Vector2i(16, 8)).get("niv", 0)) == 1 and int(sim.a(Vector2i(17, 7)).get("niv", 0)) == 1, "Ctrl+Z la remet en Mk1")
	sim.debloque.erase("filament2")

	sim.avancer(20.0)
	dit(int(sim.livres.lingot) >= 6, "les lingots arrivent au Cœur (%d)" % int(sim.livres.lingot))

	await touche(KEY_Z, true)
	dit(sim.a(Vector2i(17, 7)).is_empty() and sim.a(Vector2i(16, 8)).is_empty(), "Ctrl+Z enlève le dernier tracé")
	await touche(KEY_Z, true)
	dit(sim.a(Vector2i(14, 8)).is_empty(), "Ctrl+Z encore : le filament d'une case")

	await touche(KEY_X)
	dit(jeu.construction.outil == "demolir", "X : démolir")
	await clic(Vector2i(13, 8))
	dit(sim.a(Vector2i(13, 8)).is_empty() and int(sim.reserve.foreuse) == 2, "foreuse démolie, rendue en réserve")
	await clic(Vector2i(17, 5))
	dit(sim.compter("coeur") == 1, "le Cœur résiste à la démolition")
	await touche(KEY_Z, true)
	dit(sim.a(Vector2i(13, 8)).get("type", "") == "foreuse", "Ctrl+Z rebâtit la foreuse")

	await bouton(true, Vector2i(10, 10), MOUSE_BUTTON_RIGHT)
	await bouton(false, Vector2i(10, 10), MOUSE_BUTTON_RIGHT)
	dit(jeu.construction.outil == "", "clic droit : outil reposé")

	await touche(KEY_ESCAPE)
	dit(paused and jeu.interface.menu_ouvert(), "Échap : menu et pause")
	await touche(KEY_ESCAPE)
	dit(not paused, "Échap : on reprend")

	# Copier (C, glisser) la foreuse et le four, puis coller (clic) plus loin.
	sim.stock.lingot = 100
	await touche(KEY_C)
	dit(jeu.construction.outil == "copier", "C : copier")
	await bouger(Vector2i(13, 8))
	await bouton(true, Vector2i(13, 8))
	await bouger(Vector2i(15, 8))
	await bouton(false, Vector2i(15, 8))
	dit(jeu.construction.presse_papier.size() == 2 and jeu.construction.outil == "coller", "zone copiée : 2 bâtiments, outil coller")
	dit(jeu.construction.info_survol().begins_with("Coller 2"), "la bulle donne le coût du collage")
	await clic(Vector2i(13, 2))
	dit(sim.a(Vector2i(13, 2)).get("type", "") == "foreuse" or sim.a(Vector2i(15, 2)).get("type", "") == "four",
		"collé : le four arrive (la foreuse a besoin d'un gisement)")
	dit(sim.a(Vector2i(15, 2)).get("type", "") == "four" and sim.compter("four") == 2, "le four collé est bien là")
	await touche(KEY_Z, true)
	dit(sim.compter("four") == 1, "Ctrl+Z annule le collage")
	await touche(KEY_ESCAPE)
	dit(jeu.construction.outil == "", "Échap : on arrête de coller")

	# Le tableau des débits.
	await touche(KEY_T)
	dit(jeu.interface._debits.visible, "T : tableau des débits")
	await dors(5)
	dit(jeu.interface._debits_objets.text.contains("Lingots"), "le tableau liste les lingots")
	await touche(KEY_T)
	dit(not jeu.interface._debits.visible, "T encore : il se referme")

	# Vitesse du jeu.
	await touche(KEY_F)
	dit(jeu.vitesse == 2 and jeu.interface._bouton_vitesse.text == "×2", "F : vitesse ×2")
	var t1 := sim.temps
	await dors(10)
	await touche(KEY_F)
	await touche(KEY_F)
	dit(jeu.vitesse == 1, "F encore : ×3 puis ×1")
	dit(sim.temps > t1, "le temps avance")

	# La mini-carte : un clic emmène la caméra.
	var clic_carte := InputEventMouseButton.new()
	clic_carte.button_index = MOUSE_BUTTON_LEFT
	clic_carte.pressed = true
	clic_carte.position = Vector2(20, 30) * jeu.interface.carte_px()
	jeu.interface._clic_carte(clic_carte)
	dit(absf(jeu.cam.cible.x - 20.0) < 0.1 and absf(jeu.cam.cible.z - 30.0) < 0.1, "clic sur la mini-carte : la caméra y va")
	jeu.interface._t_carte = 1.0
	await dors(2)
	dit(jeu.interface._carte_image.get_pixel(17, 5).is_equal_approx(Color.WHITE), "la mini-carte montre le Cœur")

	# Texte grand et flèche-guide.
	jeu.interface._bouton_taille.pressed.emit()
	dit(is_equal_approx(jeu.interface.echelle(), 1.25), "texte grand : panneaux agrandis")
	jeu.interface._bouton_taille.pressed.emit()
	dit(is_equal_approx(jeu.interface.echelle(), 1.0), "texte normal")
	jeu.interface._bouton_guide.pressed.emit()
	dit(not jeu.monde.guide_actif, "flèche-guide coupée")
	jeu.interface._bouton_guide.pressed.emit()
	dit(jeu.monde.guide_actif, "flèche-guide remise")

	# Les trois parties : passer à la 2 (vide), puis revenir à la 1.
	var objectif_1 := sim.objectif
	jeu.changer_emplacement(2)
	dit(jeu.emplacement == 2 and jeu.sim != sim and jeu.sim.compter("four") == 0, "partie 2 : une nouvelle grotte")
	dit(jeu.resume_emplacement(1) == "Grotte : %d / %d" % [objectif_1 + 1, Donnees.OBJECTIFS.size()], "le menu résume la partie 1")
	jeu.changer_emplacement(1)
	dit(jeu.emplacement == 1 and jeu.sim.compter("four") == 1, "retour à la partie 1, telle qu'on l'a laissée")
	dit(jeu.resume_emplacement(2) == "Grotte : 1 / %d" % Donnees.OBJECTIFS.size(), "la partie 2 est gardée")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://partie-2.json"))
	sim = jeu.sim

	jeu.sauver()
	var lu: Array = jeu._charger()
	var s2: Simulation = lu[0]
	dit(s2.a(Vector2i(13, 8)).get("type", "") == "foreuse" and s2.compter("four") == 1, "partie sauvegardée et relue")

	var t0 := Time.get_ticks_msec()
	for i in 60:
		await process_frame
	print("60 images en %d ms (sans écran)" % (Time.get_ticks_msec() - t0))
	print("Résultat : %s" % ("tout est bon" if echecs == 0 else "%d échec(s)" % echecs))
	quit(1 if echecs > 0 else 0)
