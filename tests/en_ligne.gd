## La partie en ligne, sans écran, contre un PocketBase d'ESSAI (jamais celui du serveur) :
##   docker run … --network host … godot --headless -s tests/en_ligne.gd -- http://127.0.0.1:8191/api
## Le PocketBase d'essai doit avoir les migrations et les hooks du Studio et de ce jeu (voir README).
extends SceneTree

var echecs := 0
var jeu: Node
var api := ""
var _recu := {}           ## nom de la demande → [ok, données, message], pour chaque Compte suivi


func dit(ok: bool, t: String) -> void:
	print("%s %s" % ["OK" if ok else "ÉCHEC", t])
	if not ok:
		echecs += 1


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	api = args[0] if args.size() > 0 else "http://127.0.0.1:8191/api"
	_essais.call_deferred()


func dors(images := 3) -> void:
	for i in images:
		await process_frame


func suivre(c: Compte, nom: String) -> void:
	c.fini.connect(func(quoi, ok, d, msg): _recu[nom + ":" + quoi] = [ok, d, msg])


## Attend la réponse « quoi » du compte « nom » (10 s au plus).
func attendre(nom: String, quoi: String) -> Array:
	var cle := nom + ":" + quoi
	for i in 600:
		if _recu.has(cle):
			var r: Array = _recu[cle]
			_recu.erase(cle)
			return r
		await process_frame
	return [false, null, "pas de réponse"]


func _essais() -> void:
	var suffixe := str(Time.get_ticks_usec() % 100000)
	var pa := "godot_a" + suffixe
	var pb := "godot_b" + suffixe
	# Ces essais se jouent dans la grotte aux marées (une nouvelle partie commence sinon le Grand chantier).
	var cfg := ConfigFile.new()
	cfg.load("user://reglages.cfg")
	cfg.set_value("jeu", "monde_neuf", "grotte")
	cfg.save("user://reglages.cfg")
	jeu = load("res://scenes/main.tscn").instantiate()
	root.add_child(jeu)
	await dors(5)
	var el: EnLigne = jeu.en_ligne
	dit(el != null, "le module en ligne est là")
	el.compte.api = api
	suivre(el.compte, "a")
	jeu.interface.montrer_aide(false)

	# Création du compte depuis le jeu : connexion, pas de partie en ligne, première sauvegarde.
	el.compte.creer(pa, "secret123")
	var r := await attendre("a", "connexion")
	dit(r[0] and el.compte.connecte(), "compte créé et connecté (%s)" % r[2])
	r = await attendre("a", "charger")
	r = await attendre("a", "sauver")
	dit(r[0] and el.synchro_ok and el.etat.begins_with("Sauvegardée en ligne"), "première sauvegarde en ligne (%s)" % el.etat)

	# Un deuxième joueur (un autre Compte, comme sur un autre PC) ; amis dans les deux sens.
	var b := Compte.new()
	root.add_child(b)
	b.api = api
	suivre(b, "b")
	b.creer(pb, "secret123")
	await attendre("b", "connexion")
	b.appeler("ajouter_ami", {"p": pa})
	r = await attendre("b", "ajouter_ami")
	dit(r[0], "b ajoute a")
	el.compte.appeler("ajouter_ami", {"p": pb})
	await attendre("a", "ajouter_ami")
	_recu.erase("a:amis")                  # une réponse plus ancienne (celle de la connexion) ne compte pas
	await attendre("a", "amis")
	dit(el.amis.size() == 1 and el.amis[0].me_suit, "a voit b dans ses amis, qui peut recevoir ses colis")

	# Un quai chez a, plein de lingots, vers b.
	var sim: Simulation = jeu.sim
	sim.debloque.append("quai")
	sim.stock.lingot = 100
	sim.stock.fil = 100
	var id := sim.placer("quai", Vector2i(15, 8), 0)
	dit(id > 0, "quai posé")
	el.ouvrir_quai(id)
	await dors()
	var choix: Button = null
	for n in _boutons(el):
		if n.text == pb:
			choix = n
	dit(choix != null and not choix.disabled, "le panneau du quai propose b")
	if choix:
		choix.pressed.emit()
	dit(String(sim.batiments[id].dest) == pb and not el.ouvert(), "b choisi comme destinataire")
	sim.batiments[id].entree = {"lingot": 12, "fil": 3}
	el._envoyer_un_colis()
	r = await attendre("a", "envoyer_colis")
	dit(r[0] and sim.contenu_quai(sim.batiments[id]) == 0, "le colis part (%s)" % r[2])
	dit(String(sim.batiments[id].get("colis_msg", "")).begins_with("Dernier colis"), "le quai le dit")
	b.appeler("recevoir")
	r = await attendre("b", "recevoir")
	dit(r[0] and r[1].size() == 1 and r[1][0].de == pa and int(r[1][0].contenu.lingot) == 12, "b reçoit le colis de a")

	# Un colis vers un inconnu revient sur le quai.
	sim.batiments[id].dest = "personne_" + suffixe
	sim.batiments[id].entree = {"lingot": 4}
	el._envoyer_un_colis()
	r = await attendre("a", "envoyer_colis")
	dit(not r[0] and sim.contenu_quai(sim.batiments[id]) == 4, "colis refusé : il revient sur le quai")
	dit(String(sim.batiments[id].colis_msg).contains("Aucun joueur"), "le quai dit pourquoi (%s)" % sim.batiments[id].colis_msg)

	# b envoie des fils à a : ils arrivent au Cœur de a.
	b.appeler("envoyer_colis", {"p": pa, "contenu": {"fil": 4}})
	await attendre("b", "envoyer_colis")
	var fils := int(sim.stock.fil)
	_recu.erase("a:recevoir")
	el.compte.appeler("recevoir")
	await attendre("a", "recevoir")
	dit(int(sim.stock.fil) == fils + 4, "a reçoit les fils de b dans son Cœur")

	# Sur un « autre appareil » : la partie en ligne est proposée, puis reprise.
	sim.objectif = 3
	await create_timer(10.5).timeout       # le serveur refuse deux sauvegardes à moins de 10 s
	el.sauver_en_ligne()
	await attendre("a", "sauver")
	var autre := Simulation.new()
	jeu._changer_sim(autre)
	el._reglages.set_value("synchro", pa.to_lower(), "")
	el.synchro_ok = false
	el._demander_partie()
	await attendre("a", "charger")
	await dors()
	dit(el.ouvert() and el._vue == "choix", "la partie en ligne est proposée")
	var reprendre: Button = null
	for n in _boutons(el):
		if n.text == "Reprendre la partie en ligne":
			reprendre = n
	if reprendre:
		reprendre.pressed.emit()
	await dors()
	dit(jeu.sim != autre and jeu.sim.objectif == 3 and jeu.sim.compter("quai") == 1, "partie en ligne reprise (objectif, quai)")
	dit(el.synchro_ok and el.sim == jeu.sim, "la sauvegarde en ligne repart sur la partie reprise")

	# Déconnexion : plus d'envois, le quai le dit.
	el.compte.deconnecter()
	await create_timer(1.5).timeout
	var q: Dictionary = {}
	for bt in jeu.sim.batiments.values():
		if bt.type == "quai":
			q = bt
	dit(not el.compte.connecte() and String(q.get("colis_msg", "")).begins_with("Connecte-toi"), "déconnecté : le quai demande de se connecter")
	print("Résultat : %s" % ("tout est bon" if echecs == 0 else "%d échec(s)" % echecs))
	quit(1 if echecs > 0 else 0)


func _boutons(n: Node) -> Array:
	var res := []
	for c in n.get_children():
		if c is Button:
			res.append(c)
		res.append_array(_boutons(c))
	return res
