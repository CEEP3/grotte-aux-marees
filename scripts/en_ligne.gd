## La partie en ligne (lot 3) : compte joueur du studio, sauvegarde en ligne, amis et quai des colis.
## Tout passe par le serveur CEEP3 (routes /api/grotte/… de PocketBase). Le serveur dort la nuit
## (2 h 30 → 12 h 30) : alors rien ne part et rien n'arrive, et la partie reste gardée sur l'appareil.
class_name EnLigne
extends CanvasLayer

## Le joueur reprend la partie trouvée en ligne : main remplace la simulation.
signal reprendre(partie: Dictionary)

const ENVOI_TOUTES := 15.0        ## un colis par quai prêt, au plus toutes les 15 s
const RECEPTION_TOUTES := 30.0
const SAUVER_TOUTES := 180.0
const REESSAYER_TOUTES := 60.0    ## serveur endormi : on redemande la partie en ligne
const AMIS_TOUTES := 120.0
const FICHIER := "user://en_ligne.cfg"

var sim: Simulation
var interface: Interface
var sons: Sons
var compte: Compte
## Rend la partie à sauvegarder en ligne (le même dictionnaire que la sauvegarde de l'appareil).
var partie_locale: Callable

var amis: Array = []              ## [{pseudo, me_suit}]
var etat := ""                    ## où en est la sauvegarde en ligne, en clair
var synchro_ok := false           ## vrai quand on sait quelle partie garder : la sauvegarde en ligne peut tourner
var actif := true                 ## faux quand on joue la partie 2 ou 3 : la sauvegarde en ligne suit la partie 1

var _envoi := {}                  ## le colis en route vers le serveur : {id, contenu, dest, sim}
var _tour_quai := 0
var _t_envoi := 0.0
var _t_reception := RECEPTION_TOUTES - 3.0
var _t_sauver := 0.0
var _t_reessayer := 0.0
var _t_amis := 0.0
var _t_hors_ligne := 0.0
var _trouvee := {}                ## la partie en ligne qui attend la décision du joueur
var _manuel := false              ## « Reprendre la partie en ligne » demandé depuis le panneau
var _reglages := ConfigFile.new()

var _panneau: PanelContainer
var _contenu: VBoxContainer
var _vue := ""                    ## "compte", "quai" ou "choix"
var _quai_id := 0
var _message := ""
var _champ_pseudo: LineEdit
var _champ_mdp: LineEdit
var _champ_ami: LineEdit


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS     # le panneau s'ouvre aussi depuis le menu (jeu en pause)
	_reglages.load(FICHIER)
	compte = Compte.new()
	add_child(compte)
	compte.fini.connect(_fini)
	compte.change.connect(_change)
	_panneau = PanelContainer.new()
	_panneau.theme = interface.theme_jeu() if interface else null
	_panneau.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panneau.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panneau.visible = false
	add_child(_panneau)
	_contenu = VBoxContainer.new()
	_contenu.add_theme_constant_override("separation", 10)
	_contenu.custom_minimum_size = Vector2(440, 0)
	_panneau.add_child(_contenu)
	if compte.connecte():
		_demander_partie()
		compte.appeler("amis")


func changer_sim(s: Simulation) -> void:
	sim = s
	_envoi = {}
	if _vue == "quai":
		fermer()


# --- Le temps qui passe ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sim == null or get_tree().paused:
		return
	if not compte.connecte():
		_t_hors_ligne += delta
		if _t_hors_ligne >= 1.0:
			_t_hors_ligne = 0.0
			for b in sim.batiments.values():
				if b.type == "quai":
					b.colis_msg = "Connecte-toi (Échap, puis « Compte joueur ») pour envoyer des colis"
		return
	_t_envoi += delta
	_t_reception += delta
	_t_amis += delta
	if _t_envoi >= ENVOI_TOUTES and _envoi.is_empty():
		_t_envoi = 0.0
		_envoyer_un_colis()
	if _t_reception >= RECEPTION_TOUTES:
		_t_reception = 0.0
		compte.appeler("recevoir")
	if _t_amis >= AMIS_TOUTES:
		_t_amis = 0.0
		compte.appeler("amis")
	if synchro_ok:
		_t_sauver += delta
		if _t_sauver >= SAUVER_TOUTES:
			sauver_en_ligne()
	elif _vue != "choix":
		_t_reessayer += delta
		if _t_reessayer >= REESSAYER_TOUTES:
			_demander_partie()


func _envoyer_un_colis() -> void:
	var prets := sim.quais_prets()
	if prets.is_empty():
		return
	_tour_quai = (_tour_quai + 1) % prets.size()
	var id: int = prets[_tour_quai]
	var dest: String = sim.batiments[id].dest
	var contenu := sim.prendre_colis(id)
	if contenu.is_empty():
		return
	_envoi = {"id": id, "contenu": contenu, "dest": dest, "sim": sim}
	compte.appeler("envoyer_colis", {"p": dest, "contenu": contenu})


## La sauvegarde en ligne (automatique toutes les 3 min, ou depuis le panneau).
func sauver_en_ligne() -> void:
	_t_sauver = 0.0
	if not compte.connecte() or not partie_locale.is_valid():
		return
	if not actif:
		etat = "Sauvegarde en ligne en pause : elle suit la partie 1."
		return
	etat = "Sauvegarde en ligne…"
	compte.appeler("sauver", {"partie": partie_locale.call()})


## De retour sur la partie 1 : on revérifie quelle partie est en ligne avant de la remplacer.
func reverifier() -> void:
	synchro_ok = false
	if compte.connecte():
		_demander_partie()


func _demander_partie() -> void:
	_t_reessayer = 0.0
	compte.appeler("charger")


# --- Les réponses du serveur ----------------------------------------------------------------------

func _change() -> void:
	synchro_ok = false
	_trouvee = {}
	_envoi = {}
	if compte.connecte():
		_message = "Connecté. Bienvenue, %s !" % compte.pseudo
		_demander_partie()
		compte.appeler("amis")
	else:
		amis = []
		etat = ""
	_rafraichir()


func _fini(quoi: String, ok: bool, d: Variant, msg: String) -> void:
	match quoi:
		"connexion", "creation":
			if not ok:
				_message = msg
		"charger":
			if not ok:
				etat = msg
				_manuel = false
			elif d == null or not (d is Dictionary) or not (d.get("partie") is Dictionary):
				if _manuel:
					_message = "Pas encore de partie en ligne : elle sera sauvegardée dans un instant."
				_manuel = false
				synchro_ok = true
				sauver_en_ligne()
			else:
				var quand := String(d.get("quand", ""))
				if not _manuel and quand == _derniere_synchro():
					synchro_ok = true            # c'est la partie qu'on a nous-mêmes envoyée : rien à demander
					etat = "Sauvegardée en ligne (%s)" % _heure(quand)
				else:
					_trouvee = d
					_afficher("choix")
				_manuel = false
		"sauver":
			if ok and d is Dictionary:
				_garder_synchro(String(d.get("quand", "")))
				etat = "Sauvegardée en ligne à %s" % _heure(String(d.get("quand", "")))
			elif not ok:
				etat = msg
		"amis":
			if ok and d is Array:
				amis = d
		"ajouter_ami":
			_message = ("%s est dans tes amis." % str(d)) if ok else msg
			compte.appeler("amis")
		"retirer_ami":
			compte.appeler("amis")
		"envoyer_colis":
			_fin_envoi(ok, d, msg)
		"recevoir":
			if ok and d is Array:
				for c in d:
					if c is Dictionary and c.get("contenu") is Dictionary:
						var recu := sim.recevoir_colis(c.contenu)
						if not recu.is_empty():
							interface.dire("Colis de %s : %s" % [str(c.get("de", "?")), texte_objets(recu)], 6.0)
							if sons:
								sons.jouer("objectif", 1.3, -6.0)
	if quoi != "recevoir" and quoi != "envoyer_colis":
		_rafraichir()


func _fin_envoi(ok: bool, d: Variant, msg: String) -> void:
	if _envoi.is_empty():
		return
	var e := _envoi
	_envoi = {}
	if e.sim != sim:
		return                       # la partie a changé entre-temps
	var b: Dictionary = sim.batiments.get(e.id, {})
	if ok:
		if not b.is_empty():
			b.progres = 1.0          # la bouée saute
			b.colis_msg = "Dernier colis : %s pour %s" % [texte_objets(e.contenu), e.dest]
	else:
		sim.rendre_colis(e.id, e.contenu)
		if not b.is_empty():
			b.colis_msg = msg


static func texte_objets(contenu: Dictionary) -> String:
	var parts: Array[String] = []
	for t in Donnees.OBJETS:
		if int(contenu.get(t, 0)) > 0:
			parts.append("%d %s" % [int(contenu[t]), String(Donnees.OBJETS[t].nom).to_lower()])
	return ", ".join(parts)


## « 2026-12-24T21:15:39.461Z » → « 24/12 à 22:15 », à l'heure de l'appareil.
static func _heure(iso: String) -> String:
	if iso.length() < 19:
		return "?"
	var unix := Time.get_unix_time_from_datetime_string(iso.substr(0, 19))
	unix += int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var t := Time.get_datetime_dict_from_unix_time(unix)
	return "%02d/%02d à %02d:%02d" % [t.day, t.month, t.hour, t.minute]


func _derniere_synchro() -> String:
	return String(_reglages.get_value("synchro", compte.pseudo.to_lower(), ""))


func _garder_synchro(quand: String) -> void:
	_reglages.set_value("synchro", compte.pseudo.to_lower(), quand)
	_reglages.save(FICHIER)


# --- Le panneau -----------------------------------------------------------------------------------

func ouvrir_compte() -> void:
	_message = ""
	_afficher("compte")


func ouvrir_quai(id: int) -> void:
	_quai_id = id
	_message = ""
	if compte.connecte():
		compte.appeler("amis")
	_afficher("quai")


func fermer() -> void:
	_panneau.visible = false
	_vue = ""


func ouvert() -> bool:
	return _panneau.visible


func _input(event: InputEvent) -> void:
	if _panneau.visible and event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).physical_keycode == KEY_ESCAPE and _vue != "choix":
		fermer()
		get_viewport().set_input_as_handled()


func _afficher(vue: String) -> void:
	_vue = vue
	_panneau.visible = true
	_rafraichir()


func _rafraichir() -> void:
	if not _panneau.visible:
		return
	# On garde ce que le joueur est en train de taper.
	var p := _champ_pseudo.text if is_instance_valid(_champ_pseudo) else ""
	var m := _champ_mdp.text if is_instance_valid(_champ_mdp) else ""
	var a := _champ_ami.text if is_instance_valid(_champ_ami) else ""
	var focus := get_viewport().gui_get_focus_owner()
	var garde := 1 if focus == _champ_pseudo and focus != null else (2 if focus == _champ_mdp and focus != null else (3 if focus == _champ_ami and focus != null else 0))
	for c in _contenu.get_children():
		c.queue_free()
		_contenu.remove_child(c)
	_champ_pseudo = null
	_champ_mdp = null
	_champ_ami = null
	match _vue:
		"compte":
			if compte.connecte():
				_vue_connecte(a)
			else:
				_vue_connexion(p, m)
		"quai":
			_vue_quai()
		"choix":
			_vue_choix()
	_panneau.reset_size()
	var c: LineEdit = [null, _champ_pseudo, _champ_mdp, _champ_ami][garde]
	if c:
		c.grab_focus()
		c.caret_column = c.text.length()


func _titre(t: String) -> void:
	var l := _texte(t, 22)
	l.add_theme_color_override("font_color", Interface.TURQUOISE)


func _texte(t: String, taille := 15, couleur := Interface.TEXTE) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(440, 0)
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	_contenu.add_child(l)
	return l


func _bouton(t: String, action: Callable, parent: Control = null) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	(parent if parent else _contenu).add_child(b)
	return b


func _ligne() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_contenu.add_child(h)
	return h


func _champ(indice: String, texte: String, secret := false) -> LineEdit:
	var c := LineEdit.new()
	c.placeholder_text = indice
	c.text = texte
	c.secret = secret
	c.custom_minimum_size = Vector2(0, 36)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func _vue_connexion(p: String, m: String) -> void:
	_titre("Compte joueur")
	_texte("Le même compte que les autres jeux du studio (Ricochet, Bloomfall…) : un pseudo et un mot de passe, " +
		"sans e-mail. Il garde ta grotte en ligne et te permet d'envoyer des colis à tes amis.", 15, Interface.DISCRET)
	_champ_pseudo = _champ("Pseudo", p)
	_contenu.add_child(_champ_pseudo)
	_champ_mdp = _champ("Mot de passe (6 caractères au moins)", m, true)
	_contenu.add_child(_champ_mdp)
	_champ_mdp.text_submitted.connect(func(_t): compte.connecter(_champ_pseudo.text, _champ_mdp.text))
	var h := _ligne()
	_bouton("Se connecter", func():
		_message = "Connexion…"
		compte.connecter(_champ_pseudo.text, _champ_mdp.text)
		_rafraichir(), h)
	_bouton("Créer le compte", func():
		_message = "Création du compte…"
		compte.creer(_champ_pseudo.text, _champ_mdp.text)
		_rafraichir(), h)
	if _message != "":
		_texte(_message, 15, Interface.CUIVRE)
	_bouton("Fermer", fermer)


func _vue_connecte(a: String) -> void:
	_titre("Compte : %s" % compte.pseudo)
	_texte(etat if etat != "" else "La partie sera sauvegardée en ligne toutes les 3 minutes.", 15, Interface.DISCRET)
	var h := _ligne()
	_bouton("Sauvegarder en ligne", func():
		if synchro_ok:
			sauver_en_ligne()
		else:
			_message = "Choisis d'abord quelle partie garder."
		_rafraichir(), h).disabled = not synchro_ok
	_bouton("Reprendre la partie en ligne", func():
		_manuel = true
		_message = "Recherche de ta partie en ligne…"
		compte.appeler("charger")
		_rafraichir(), h)
	_contenu.add_child(HSeparator.new())
	_texte("AMIS", 13, Interface.CUIVRE)
	if amis.is_empty():
		_texte("Pas encore d'amis. Ajoute leur pseudo : ils pourront recevoir tes colis quand ils t'auront ajouté aussi.", 14, Interface.DISCRET)
	for ami in amis:
		var l := _ligne()
		var nom := Label.new()
		nom.text = String(ami.get("pseudo", ""))
		nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_child(nom)
		var st := Label.new()
		st.text = "reçoit tes colis" if ami.get("me_suit", false) else "doit t'ajouter aussi"
		st.add_theme_color_override("font_color", Interface.TURQUOISE if ami.get("me_suit", false) else Interface.DISCRET)
		st.add_theme_font_size_override("font_size", 13)
		l.add_child(st)
		var pseudo_ami := String(ami.get("pseudo", ""))
		_bouton("Retirer", func(): compte.appeler("retirer_ami", {"p": pseudo_ami}), l)
	var h2 := _ligne()
	_champ_ami = _champ("Pseudo d'un ami", a)
	h2.add_child(_champ_ami)
	var ajouter := func():
		if _champ_ami.text.strip_edges() != "":
			compte.appeler("ajouter_ami", {"p": _champ_ami.text.strip_edges()})
			_champ_ami.text = ""
	_champ_ami.text_submitted.connect(func(_t): ajouter.call())
	_bouton("Ajouter", ajouter, h2)
	if _message != "":
		_texte(_message, 15, Interface.CUIVRE)
	var h3 := _ligne()
	_bouton("Se déconnecter", func():
		compte.deconnecter()
		_message = "Déconnecté. Ta partie reste sur cet appareil.", h3)
	_bouton("Fermer", fermer, h3)


func _vue_quai() -> void:
	var b: Dictionary = sim.batiments.get(_quai_id, {})
	if b.is_empty():
		fermer()
		return
	_titre("Quai des colis")
	_texte("Tout ce qui arrive sur ce quai part chez l'ami choisi, un colis toutes les 15 secondes (500 objets au plus). " +
		"Il le reçoit dans le Cœur de sa grotte, même s'il n'est pas là en ce moment.", 15, Interface.DISCRET)
	if not compte.connecte():
		_texte("Connecte-toi au compte joueur pour envoyer des colis.", 15, Interface.CUIVRE)
		_bouton("Compte joueur", ouvrir_compte)
		_bouton("Fermer", fermer)
		return
	_texte("Destinataire : %s" % (b.dest if b.dest != "" else "personne"), 16)
	var peut := 0
	for ami in amis:
		var pseudo_ami := String(ami.get("pseudo", ""))
		var suit: bool = ami.get("me_suit", false)
		var bt := _bouton(pseudo_ami if suit else "%s (doit t'ajouter aussi)" % pseudo_ami, func():
			b.dest = pseudo_ami
			b.colis_msg = ""
			interface.dire("Ce quai envoie maintenant ses colis à %s." % pseudo_ami)
			fermer())
		bt.disabled = not suit
		if suit:
			peut += 1
	if amis.is_empty():
		_texte("Tu n'as pas encore d'amis dans le compte du studio.", 14, Interface.DISCRET)
	elif peut == 0:
		_texte("Aucun ami ne t'a encore ajouté : il doit le faire dans un jeu du studio.", 14, Interface.DISCRET)
	if b.dest != "":
		_bouton("Personne : garder les objets sur le quai", func():
			b.dest = ""
			b.colis_msg = ""
			fermer())
	var h := _ligne()
	_bouton("Gérer mes amis", ouvrir_compte, h)
	_bouton("Fermer", fermer, h)


func _vue_choix() -> void:
	var p: Dictionary = _trouvee.get("partie", {})
	_titre("Une partie en ligne t'attend")
	var nb_l := (Donnees.OBJECTIFS_CHANTIER if String(p.get("monde", "grotte")) == "chantier" else Donnees.OBJECTIFS).size()
	var nb := sim.objectifs().size()
	_texte("En ligne : %s, objectif %d / %d, %d bâtiments, sauvegardée le %s." % [
		"Grand chantier" if String(p.get("monde", "grotte")) == "chantier" else "grotte aux marées",
		mini(int(p.get("objectif", 0)), nb_l), nb_l, Simulation.compter_sauvegarde(p), _heure(String(_trouvee.get("quand", "")))], 16)
	_texte("Sur cet appareil : %s, objectif %d / %d, %d bâtiments." % [
		"Grand chantier" if sim.monde == "chantier" else "grotte aux marées", mini(sim.objectif, nb), nb, sim.batiments.size()], 16)
	_bouton("Reprendre la partie en ligne", func():
		var quand := String(_trouvee.get("quand", ""))
		var partie: Dictionary = _trouvee.get("partie", {})
		_trouvee = {}
		_garder_synchro(quand)
		synchro_ok = true
		_t_sauver = 0.0
		etat = "Partie en ligne reprise (%s)" % _heure(quand)
		fermer()
		reprendre.emit(partie))
	_bouton("Garder celle de cet appareil (elle remplacera celle en ligne)", func():
		_trouvee = {}
		synchro_ok = true
		fermer()
		sauver_en_ligne())
