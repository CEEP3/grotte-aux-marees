## Le Grand chantier dans le jeu, sans écran : nouvelle partie, Socle (J), jalons, Grand Phare, recommencer,
## et le temps d'une image avec une usine de 13 000 bâtiments.   godot --headless -s tests/chantier_jeu.gd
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


func touche(k: Key) -> void:
	for oui in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = oui
		Input.parse_input_event(e)
		await dors(2)


func _essais() -> void:
	for f in ["user://partie.json", "user://reglages.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	jeu = load("res://scenes/main.tscn").instantiate()
	root.add_child(jeu)
	await dors(5)
	jeu.interface.montrer_aide(false)
	var sim: Simulation = jeu.sim
	var cam: CameraGrotte = jeu.cam
	dit(sim.monde == "chantier", "une nouvelle partie commence le Grand chantier")
	dit(Vector2(cam.pieds.x, cam.pieds.z).distance_to(Vector2(sim.depart().x, sim.depart().z)) < 1.0, "l'explorateur arrive près du Grand Phare")
	dit(jeu.interface._carte.custom_minimum_size == Vector2(sim.larg, sim.haut) * 2, "la mini-carte de la grande grotte (2 pixels par case)")
	dit(jeu.resume_emplacement(1) == "Chantier : 1 / %d" % Donnees.OBJECTIFS_CHANTIER.size(), "le menu résume le chantier")

	await touche(KEY_J)
	dit(jeu.interface.socle_ouvert() and cam.ui_bloque.call(), "J ouvre le Socle (la souris est libérée)")
	var boutons := []
	_trouver_boutons(jeu.interface._socle, boutons)
	var bob: Button = null
	for b in boutons:
		if b.text.begins_with("Bobinage"):
			bob = b
	dit(bob != null and bob.disabled, "jalon Bobinage : il manque des lingots")
	sim.stock.lingot = 40
	await create_timer(0.7).timeout
	boutons.clear()
	_trouver_boutons(jeu.interface._socle, boutons)
	for b in boutons:
		if b.text.begins_with("Bobinage"):
			bob = b
	dit(not bob.disabled, "avec 40 lingots, le bouton s'allume")
	bob.pressed.emit()
	await dors(3)
	dit(sim.jalons.has("bobinage") and int(sim.stock.lingot) == 15 and not sim.verrouille("bobineuse"), "clic : jalon débloqué, payé avec le stock")
	await touche(KEY_J)
	dit(not jeu.interface.socle_ouvert(), "J referme le Socle")

	# Le Grand Phare : un clic sans outil ouvre le Socle.
	cam.changer_mode("dessus")
	jeu.construction.survol = sim.grand_phare_case + Vector2i(1, 1)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	jeu.construction._unhandled_input(e)
	await dors(2)
	dit(jeu.interface.socle_ouvert(), "clic sur le Grand Phare : le Socle s'ouvre")
	jeu.interface.basculer_socle()

	# Recommencer : la grotte aux marées, puis le Grand chantier.
	jeu._recommencer("grotte")
	await dors(3)
	dit(jeu.sim.monde == "grotte" and jeu.sim.larg == 34 and cam.limites.size.x == 30, "recommencer : la grotte aux marées")
	jeu.interface.basculer_socle()
	dit(not jeu.interface.socle_ouvert(), "pas de Socle dans la grotte aux marées")
	jeu._recommencer("chantier")
	await dors(3)
	dit(jeu.sim.monde == "chantier" and jeu.sim.jalons.is_empty(), "recommencer : un Grand chantier tout neuf")

	# Le temps d'une image avec une très grande usine (sans le dessin lui-même, que l'écran fait).
	var u: Simulation = load("res://tests/charge.gd").usine()
	jeu._changer_sim(u)
	cam.changer_mode("personne")
	await dors(10)
	u.avancer(20.0)
	var t0 := Time.get_ticks_usec()
	var n := 60
	await dors(n)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
	print("une image avec 13 000 bâtiments : %.1f ms (simulation comprise), %d modèles animés, %d zones de filaments" % [
		ms, jeu.monde._noeuds.size(), jeu.monde._zones_fil.size()])
	if OS.get_cmdline_user_args().has("profil"):
		for nom in ["monde", "interface", "construction", "sons", "en_ligne", "cam"]:
			var noeud: Node = jeu.get(nom)
			noeud.set_process(false)
			var t1 := Time.get_ticks_usec()
			await dors(30)
			print("  sans %s : %.1f ms" % [nom, (Time.get_ticks_usec() - t1) / 1000.0 / 30])
			noeud.set_process(true)
		jeu.vitesse = 0
		var t2 := Time.get_ticks_usec()
		await dors(30)
		print("  sans la simulation : %.1f ms" % ((Time.get_ticks_usec() - t2) / 1000.0 / 30))
		jeu.vitesse = 1
	dit(jeu.monde._noeuds.size() < 400, "seules les machines proches sont des modèles animés")
	var total := 0
	for t in jeu.monde._cuits:
		total += jeu.monde._cuits[t].ids.size()
	dit(total == 3000, "les 3 000 machines sont dessinées (%d)" % total)
	# Poser un filament ne redessine que sa zone.
	var avant := {}
	for z in jeu.monde._zones_fil:
		avant[z] = jeu.monde._zones_fil[z].mesh
	u._ajouter("filament", Vector2i(3, 2), 0)
	await dors(2)
	var changees := 0
	for z in jeu.monde._zones_fil:
		if avant.get(z) != jeu.monde._zones_fil[z].mesh:
			changees += 1
	dit(changees == 1, "un filament posé : une seule zone redessinée (%d)" % changees)
	jeu.sauver()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://partie.json"))
	print("Résultat : %s" % ("tout est bon" if echecs == 0 else "%d échec(s)" % echecs))
	quit(1 if echecs > 0 else 0)


func _trouver_boutons(n: Node, res: Array) -> void:
	for c in n.get_children():
		if c is Button:
			res.append(c)
		_trouver_boutons(c, res)
