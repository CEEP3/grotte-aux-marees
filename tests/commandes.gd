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
	jeu = load("res://scenes/main.tscn").instantiate()
	root.add_child(jeu)
	await dors(5)
	jeu.interface.montrer_aide(false)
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
