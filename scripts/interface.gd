## L'interface : stock du Cœur, énergie, marée, objectif, barre d'outils, bulles d'aide, aide et menu.
class_name Interface
extends CanvasLayer

signal outil_demande(outil: String)
signal qualite_changee(haute: bool)
signal recommencer_demande
signal reglage_son(volume: float, musique: bool)
signal compte_demande
signal vitesse_demandee
signal taille_changee(grand: bool)
signal guide_change(oui: bool)
signal emplacement_demande(n: int)

const TURQUOISE := Color("3de0d0")
const CUIVRE := Color("d9a456")
const TEXTE := Color("e6f4f2")
const DISCRET := Color("8fa6ad")

var sim: Simulation
var construction: Construction
var sons: Sons
var qualite_haute := true

var _stock := {}
var _lignes_stock := {}
var _energie_barre: ProgressBar
var _energie_texte: Label
var _maree_titre: Label
var _maree_texte: Label
var _maree_barre: ProgressBar
var _objectif_texte: Label
var _objectif_barre: ProgressBar
var _boutons := {}
var _bulle: PanelContainer
var _bulle_texte: Label
var _messages: VBoxContainer
var _aide: PanelContainer
var _menu: PanelContainer
var _bouton_qualite: Button
var bouton_compte: Button
var texte_grand := false
var guide_oui := true
var vitesse := 1
## Rend le résumé de l'emplacement n (« objectif 5 / 18 », « vide »…), donné par main.
var resume_emplacement: Callable
var emplacement := 1
var _racine: Control
var _bouton_vitesse: Button
var _bouton_taille: Button
var _bouton_guide: Button
var _boutons_emplacements: Array = []
var _carte: TextureRect
var _viseur: Label
var _conseil_souris: Label
var _carte_image: Image
var _t_carte := 1.0
const CARTE_PX := 3
var _debits: PanelContainer
var _debits_objets: Label
var _debits_etats := {}           ## état → [ligne, label, bouton]
var _historique: Array = []        ## un relevé des livraisons par seconde (61 au plus)
var _t_releve := 0.0
var _suivant := {}                 ## état → rang de la dernière machine montrée
const ETATS_ARRET := ["noye", "energie", "bloque", "attend", "a_sec", "plein"]
var _confirmer := false
var _theme: Theme


func theme_jeu() -> Theme:
	return _theme


func _init(s: Simulation, c: Construction) -> void:
	sim = s
	construction = c


func _ready() -> void:
	_theme = _faire_theme()
	# Deux racines : les panneaux (agrandis avec « texte grand ») et la barre d'outils (toujours à la même taille).
	var racine := Control.new()
	racine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine.theme = _theme
	add_child(racine)
	_racine = racine
	var racine_barre := Control.new()
	racine_barre.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	racine_barre.theme = _theme
	add_child(racine_barre)
	get_viewport().size_changed.connect(_ajuster_taille)
	_ajuster_taille()
	_faire_stock(racine)
	_faire_maree(racine)
	_faire_objectif(racine)
	_faire_carte(racine)
	_faire_outils(racine_barre)
	_faire_bulle(racine)
	_messages = VBoxContainer.new()
	_messages.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_messages.position.y = 96
	_messages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_messages.grow_horizontal = Control.GROW_DIRECTION_BOTH
	racine.add_child(_messages)
	_faire_debits(racine)
	_faire_viseur(racine_barre)
	_faire_aide(racine)
	_faire_menu(racine)
	construction.outil_change.connect(_outil_change)
	construction.message.connect(dire)


func changer_sim(s: Simulation) -> void:
	sim = s
	_historique.clear()
	_regler_carte()


# --- Construction des panneaux --------------------------------------------------------------------

func _faire_theme() -> Theme:
	var t := Theme.new()
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.055, 0.078, 0.125, 0.88)
	fond.border_color = Color(0.71, 0.54, 0.25, 0.7)
	fond.set_border_width_all(1)
	fond.set_corner_radius_all(10)
	fond.set_content_margin_all(12)
	t.set_stylebox("panel", "PanelContainer", fond)
	t.set_color("font_color", "Label", TEXTE)
	t.set_font_size("font_size", "Label", 16)
	var bouton := StyleBoxFlat.new()
	bouton.bg_color = Color("16202e")
	bouton.border_color = Color(0.24, 0.88, 0.82, 0.35)
	bouton.set_border_width_all(1)
	bouton.set_corner_radius_all(8)
	bouton.set_content_margin_all(8)
	var survol := bouton.duplicate() as StyleBoxFlat
	survol.bg_color = Color("1f2d40")
	var choisi := bouton.duplicate() as StyleBoxFlat
	choisi.bg_color = Color("1a4a4a")
	choisi.border_color = TURQUOISE
	choisi.set_border_width_all(2)
	t.set_stylebox("normal", "Button", bouton)
	t.set_stylebox("hover", "Button", survol)
	t.set_stylebox("pressed", "Button", choisi)
	t.set_stylebox("hover_pressed", "Button", choisi)
	t.set_stylebox("disabled", "Button", bouton)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXTE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.56, 0.6))
	t.set_font_size("font_size", "Button", 14)
	var barre := StyleBoxFlat.new()
	barre.bg_color = Color("0b111a")
	barre.set_corner_radius_all(5)
	t.set_stylebox("background", "ProgressBar", barre)
	return t


func _panneau(parent: Control, preset: Control.LayoutPreset, marge := Vector2(14, 14)) -> VBoxContainer:
	var p := PanelContainer.new()
	parent.add_child(p)
	p.set_anchors_and_offsets_preset(preset)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	match preset:
		Control.PRESET_TOP_LEFT: p.position = marge
		Control.PRESET_TOP_RIGHT:
			p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			p.position.x -= marge.x
			p.position.y = marge.y
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	return v


func _barre(couleur: Color, hauteur := 10.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, hauteur)
	var plein := StyleBoxFlat.new()
	plein.bg_color = couleur
	plein.set_corner_radius_all(5)
	b.add_theme_stylebox_override("fill", plein)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _label(texte: String, taille := 16, couleur := TEXTE) -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _faire_stock(racine: Control) -> void:
	var v := _panneau(racine, Control.PRESET_TOP_LEFT)
	v.custom_minimum_size = Vector2(230, 0)
	v.add_child(_label("CŒUR DE LA GROTTE", 13, CUIVRE))
	for t in Donnees.OBJETS:
		var ligne := HBoxContainer.new()
		ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pastille := ColorRect.new()
		pastille.color = Donnees.OBJETS[t].couleur
		pastille.custom_minimum_size = Vector2(12, 12)
		pastille.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pastille.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ligne.add_child(pastille)
		var nom := _label(Donnees.OBJETS[t].nom)
		nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ligne.add_child(nom)
		var n := _label("0")
		ligne.add_child(n)
		_stock[t] = n
		_lignes_stock[t] = ligne
		v.add_child(ligne)
	v.add_child(HSeparator.new())
	v.add_child(_label("ÉNERGIE", 13, CUIVRE))
	_energie_barre = _barre(Color("ffd23c"))
	v.add_child(_energie_barre)
	_energie_texte = _label("", 14, DISCRET)
	v.add_child(_energie_texte)


func _faire_maree(racine: Control) -> void:
	var v := _panneau(racine, Control.PRESET_TOP_RIGHT)
	v.custom_minimum_size = Vector2(260, 0)
	_maree_titre = _label("Marée basse", 20, TURQUOISE)
	v.add_child(_maree_titre)
	_maree_barre = _barre(Color("2a8fb0"), 8)
	v.add_child(_maree_barre)
	_maree_texte = _label("", 14, DISCRET)
	v.add_child(_maree_texte)


func _faire_objectif(racine: Control) -> void:
	var p := PanelContainer.new()
	racine.add_child(p)
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.position = Vector2(p.position.x - 14, 132)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	v.add_child(_label("OBJECTIF", 13, CUIVRE))
	_objectif_texte = _label("", 15)
	_objectif_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objectif_texte.custom_minimum_size = Vector2(260, 0)
	v.add_child(_objectif_texte)
	_objectif_barre = _barre(TURQUOISE, 8)
	v.add_child(_objectif_barre)


func _faire_outils(racine: Control) -> void:
	var p := PanelContainer.new()
	racine.add_child(p)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.position.y -= 14
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	for t in Donnees.OUTILS + ["demolir"]:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(90, 58)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): outil_demande.emit(t))
		b.mouse_entered.connect(func(): _aide_outil(t))
		b.mouse_exited.connect(func(): _bulle.visible = false)
		h.add_child(b)
		_boutons[t] = b
	_bouton_vitesse = Button.new()
	_bouton_vitesse.text = "×1"
	_bouton_vitesse.custom_minimum_size = Vector2(52, 58)
	_bouton_vitesse.focus_mode = Control.FOCUS_NONE
	_bouton_vitesse.pressed.connect(func(): vitesse_demandee.emit())
	_bouton_vitesse.mouse_entered.connect(func(): _montrer_bulle("Vitesse du jeu (F) : ×1, ×2 ou ×3"))
	_bouton_vitesse.mouse_exited.connect(func(): _bulle.visible = false)
	h.add_child(_bouton_vitesse)
	var aide := Button.new()
	aide.text = "?"
	aide.custom_minimum_size = Vector2(44, 58)
	aide.focus_mode = Control.FOCUS_NONE
	aide.pressed.connect(func(): _aide.visible = not _aide.visible)
	h.add_child(aide)


## Le viseur au centre de l'écran (première personne) et le rappel « clic pour reprendre la souris ».
func _faire_viseur(racine: Control) -> void:
	_viseur = _label("+", 26, Color(1, 1, 1, 0.85))
	_viseur.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_viseur.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_viseur.grow_vertical = Control.GROW_DIRECTION_BOTH
	_viseur.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_viseur.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_viseur.add_theme_constant_override("outline_size", 4)
	_viseur.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	racine.add_child(_viseur)
	_conseil_souris = _label("Clique dans la grotte pour regarder avec la souris   ·   Tab : vue de dessus", 15, TEXTE)
	_conseil_souris.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_conseil_souris.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_conseil_souris.position.y += 150
	_conseil_souris.add_theme_constant_override("outline_size", 5)
	_conseil_souris.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	racine.add_child(_conseil_souris)


func _mettre_viseur() -> void:
	var cam := construction.cam
	var personne := cam.mode == "personne"
	_viseur.visible = personne and not menu_ouvert()
	_conseil_souris.visible = personne and not cam.souris_capturee() and not menu_ouvert() and not _aide.visible \
		and DisplayServer.get_name() != "headless"


## La mini-carte (à droite, sous l'objectif) : galeries, eau, bâtiments, machines à l'arrêt en rouge.
## Un clic y emmène la caméra.
func _faire_carte(racine: Control) -> void:
	var p := PanelContainer.new()
	racine.add_child(p)
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.position = Vector2(p.position.x - 14, 262)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.078, 0.125, 0.88)
	style.border_color = Color(0.71, 0.54, 0.25, 0.7)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(6)
	p.add_theme_stylebox_override("panel", style)
	_carte = TextureRect.new()
	_carte.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_carte.stretch_mode = TextureRect.STRETCH_SCALE
	_carte.mouse_filter = Control.MOUSE_FILTER_STOP
	_carte.gui_input.connect(_clic_carte)
	_carte.tooltip_text = ""
	p.add_child(_carte)
	_regler_carte()


func _regler_carte() -> void:
	if sim == null or _carte == null:
		return
	_carte_image = Image.create(sim.larg, sim.haut, false, Image.FORMAT_RGBA8)
	_carte.custom_minimum_size = Vector2(sim.larg, sim.haut) * CARTE_PX
	_carte.texture = ImageTexture.create_from_image(_carte_image)
	_t_carte = 1.0


func _clic_carte(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var c := (e as InputEventMouseButton).position / float(CARTE_PX)
		construction.cam.cible = Vector3(clampf(c.x, 2.0, sim.larg - 2.0), construction.cam.cible.y, clampf(c.y, 2.0, sim.haut - 2.0))
		_carte.accept_event()


func _mettre_carte(delta: float) -> void:
	_t_carte += delta
	if _t_carte < 0.5 or _carte_image == null:
		return
	_t_carte = 0.0
	if _carte_image.get_width() != sim.larg or _carte_image.get_height() != sim.haut:
		_regler_carte()
	for y in sim.haut:
		for x in sim.larg:
			var c := Vector2i(x, y)
			var hh := sim.h(c)
			var col: Color
			if hh == Simulation.ROCHE:
				col = Color(0.03, 0.04, 0.07, 0.9)
			elif hh == Simulation.MER:
				col = Color("1d5d78")
			elif sim.noyee(c):
				col = Color("2f7fa0")
			elif hh == 0:
				col = Color("4a5a66")
			else:
				col = Color("6b7385") if hh == 1 else Color("838a9c")
			var g := sim.sorte_gisement(c)
			if g > 0:
				col = col.lerp([Color.BLACK, Color("e08a3c"), Color("a0605a"), Color("e8e0f0"), Color("ff6f9a")][g], 0.7)
			var b := sim.a(c)
			if not b.is_empty():
				match b.type:
					"filament": col = Color("3de0d0")
					"coeur", "phare": col = Color.WHITE
					_:
						col = Color("ff5a4a") if b.etat in ["noye", "energie", "bloque", "plein"] else Color("e0b050")
			_carte_image.set_pixel(x, y, col)
	# La caméra : une petite croix blanche.
	var cc := Vector2i(int(construction.cam.cible.x), int(construction.cam.cible.z))
	for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var k: Vector2i = cc + d
		if sim.dans(k):
			_carte_image.set_pixelv(k, Color(1, 1, 1, 0.95))
	(_carte.texture as ImageTexture).update(_carte_image)


## Le tableau des débits (touche T) : ce qui arrive par minute, et les machines à l'arrêt, avec un bouton pour y aller.
func _faire_debits(racine: Control) -> void:
	_debits = PanelContainer.new()
	racine.add_child(_debits)
	_debits.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_debits.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# À gauche de la mini-carte, à la même hauteur.
	_debits.position = Vector2(_debits.position.x - 14 - 34 * CARTE_PX - 20, 262)
	_debits.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.custom_minimum_size = Vector2(260, 0)
	_debits.add_child(v)
	v.add_child(_label("DÉBITS (PAR MINUTE)   T", 13, CUIVRE))
	_debits_objets = _label("", 15)
	v.add_child(_debits_objets)
	v.add_child(HSeparator.new())
	v.add_child(_label("MACHINES À L'ARRÊT", 13, CUIVRE))
	for e in ETATS_ARRET:
		var h := HBoxContainer.new()
		var l := _label("", 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var b := Button.new()
		b.text = "Voir"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): _montrer_machine(e))
		h.add_child(b)
		v.add_child(h)
		_debits_etats[e] = [h, l, b]


func basculer_debits() -> void:
	_debits.visible = not _debits.visible
	_t_releve = 1.0              # remplir le tableau tout de suite


func _machines_en(e: String) -> Array:
	var res := []
	var ids := sim.batiments.keys()
	ids.sort()
	for id in ids:
		var b: Dictionary = sim.batiments[id]
		if b.etat == e and b.type != "filament" and b.type != "moulin":
			res.append(b)
	return res


func _montrer_machine(e: String) -> void:
	var liste := _machines_en(e)
	if liste.is_empty():
		return
	var i := (int(_suivant.get(e, -1)) + 1) % liste.size()
	_suivant[e] = i
	var b: Dictionary = liste[i]
	construction.cam.cible = Vector3(b.c.x + 0.5, construction.cam.cible.y, b.c.y + 0.5)


func _mettre_debits(delta: float) -> void:
	if get_tree().paused:
		return
	_t_releve += delta
	if _t_releve < 1.0 and not _historique.is_empty():
		return
	_t_releve = 0.0
	_historique.append({"t": sim.temps, "livres": sim.livres.duplicate()})
	while _historique.size() > 61:
		_historique.pop_front()
	if not _debits.visible:
		return
	var ancien: Dictionary = _historique[0]
	var duree := maxf(1.0, sim.temps - float(ancien.t))
	var lignes: Array[String] = []
	for t in Donnees.OBJETS:
		if not sim.decouvert(t):
			continue
		var n := int(sim.livres.get(t, 0)) - int(ancien.livres.get(t, 0))
		lignes.append("%s : %d" % [Donnees.OBJETS[t].nom, int(round(n * 60.0 / duree))])
	_debits_objets.text = "\n".join(lignes) if not lignes.is_empty() else "Rien n'arrive au Cœur pour l'instant."
	var noms := {"noye": "noyée(s)", "energie": "sans énergie", "bloque": "bloquée(s)", "attend": "en attente de matière",
		"a_sec": "nasse(s) à sec", "plein": "coffre(s) plein(s)"}
	for e in ETATS_ARRET:
		var n := _machines_en(e).size()
		var ligne: Array = _debits_etats[e]
		(ligne[0] as Control).visible = n > 0
		(ligne[1] as Label).text = "%d %s" % [n, noms[e]]


func _faire_bulle(racine: Control) -> void:
	_bulle = PanelContainer.new()
	_bulle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bulle.visible = false
	racine.add_child(_bulle)
	_bulle_texte = _label("", 14)
	_bulle_texte.autowrap_mode = TextServer.AUTOWRAP_OFF
	_bulle.add_child(_bulle_texte)


func _faire_aide(racine: Control) -> void:
	_aide = PanelContainer.new()
	racine.add_child(_aide)
	_aide.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_aide.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_aide.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_aide.add_child(v)
	v.add_child(_label("Bienvenue dans la Grotte aux marées", 24, TURQUOISE))
	var texte := _label("La mer entre et ressort de la grotte. En bas, le cuivre est riche, mais tout y est noyé\n" +
		"à marée haute. En haut, c'est à l'abri, mais plus lent. À toi de choisir !\n\n" +
		"Fais pousser des filaments de la foreuse au four, puis du four au Cœur de la grotte.", 16)
	v.add_child(texte)
	v.add_child(HSeparator.new())
	var touches := [
		[_touches_deplacement(), "marcher (Maj = courir)"],
		["Souris", "regarder ; viser au centre pour construire"],
		["Espace", "sauter, remonter à la surface"],
		["Tab", "vue de dessus (pour planifier) ou première personne"],
		["Alt", "montrer la souris (barre d'outils)"],
		[_touches_rotation(), "vue de dessus : tourner la vue"],
		["Molette", "changer d'outil (vue de dessus : zoomer)"],
		["0 à 9", "choisir un bâtiment"],
		["Clic sur un quai", "choisir l'ami qui reçoit les colis"],
		["Clic gauche", "construire (filament : clic et glisser)"],
		["R (Maj + R)", "tourner le bâtiment"],
		["X", "démolir (clic ou glisser)"],
		["C puis V", "copier une zone (glisser), puis la coller (clic)"],
		["T", "tableau des débits et des machines à l'arrêt"],
		["F", "vitesse du jeu (×1, ×2, ×3)"],
		["Clic sur la mini-carte", "y aller"],
		["Ctrl + Z", "annuler"],
		["Clic droit ou Échap", "reposer l'outil"],
		["Échap", "menu"],
	]
	# Deux colonnes de commandes, pour que l'aide tienne au-dessus de la barre d'outils.
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 2)
	var moitie := int(ceil(touches.size() / 2.0))
	for i in moitie:
		for l in [touches[i], touches[i + moitie] if i + moitie < touches.size() else ["", ""]]:
			g.add_child(_label(l[0], 14, CUIVRE))
			var d := _label(l[1], 14)
			d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d.custom_minimum_size = Vector2(250, 0)
			g.add_child(d)
	v.add_child(g)
	var ok := Button.new()
	ok.text = "C'est parti !"
	ok.custom_minimum_size = Vector2(200, 44)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(func(): _aide.visible = false)
	v.add_child(ok)


## Le navigateur ne dit pas quel clavier a le joueur : on montre alors les deux dispositions.
func _clavier_connu() -> bool:
	return OS.has_feature("pc") and DisplayServer.get_name() != "headless"


func _touches_deplacement() -> String:
	if _clavier_connu():
		return "%s %s %s %s ou flèches" % [_touche(KEY_W), _touche(KEY_A), _touche(KEY_S), _touche(KEY_D)]
	return "Z Q S D (W A S D) ou flèches"


func _touches_rotation() -> String:
	if _clavier_connu():
		return "%s / %s, ou clic droit glissé" % [_touche(KEY_Q), _touche(KEY_E)]
	return "A / E (Q / E), ou clic droit glissé"


func _touche(physique: Key) -> String:
	# Le nom de la touche selon le clavier du joueur (Z sur un clavier français, W sur un clavier anglais).
	var s := ""
	if _clavier_connu():
		var k := DisplayServer.keyboard_get_keycode_from_physical(physique)
		s = OS.get_keycode_string(k) if k != KEY_NONE else ""
	return s if s != "" and s.length() <= 2 else OS.get_keycode_string(physique)


func _faire_menu(racine: Control) -> void:
	_menu = PanelContainer.new()
	racine.add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	_menu.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size = Vector2(300, 0)
	_menu.add_child(v)
	v.add_child(_label("Pause", 24, TURQUOISE))
	var reprendre := Button.new()
	reprendre.text = "Reprendre"
	reprendre.pressed.connect(fermer_menu)
	v.add_child(reprendre)
	bouton_compte = Button.new()
	bouton_compte.text = "Compte joueur et amis"
	bouton_compte.pressed.connect(func(): compte_demande.emit())
	v.add_child(bouton_compte)
	_bouton_qualite = Button.new()
	_bouton_qualite.pressed.connect(func():
		qualite_haute = not qualite_haute
		_texte_qualite()
		qualite_changee.emit(qualite_haute))
	v.add_child(_bouton_qualite)
	_texte_qualite()
	var son := Button.new()
	var musique_b := Button.new()
	son.pressed.connect(func():
		var niveaux := [1.0, 0.5, 0.0]
		var i := niveaux.find(sons.volume)
		sons.volume = niveaux[(i + 1) % niveaux.size()]
		_texte_son(son, musique_b)
		reglage_son.emit(sons.volume, sons.musique))
	musique_b.pressed.connect(func():
		sons.musique = not sons.musique
		_texte_son(son, musique_b)
		reglage_son.emit(sons.volume, sons.musique))
	v.add_child(son)
	v.add_child(musique_b)
	_texte_son.call_deferred(son, musique_b)
	_bouton_taille = Button.new()
	_bouton_taille.pressed.connect(func():
		texte_grand = not texte_grand
		_textes_menu()
		_ajuster_taille()
		taille_changee.emit(texte_grand))
	v.add_child(_bouton_taille)
	_bouton_guide = Button.new()
	_bouton_guide.pressed.connect(func():
		guide_oui = not guide_oui
		_textes_menu()
		guide_change.emit(guide_oui))
	v.add_child(_bouton_guide)
	v.add_child(_label("PARTIES (la sauvegarde en ligne suit la partie 1)", 13, CUIVRE))
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 6)
	v.add_child(ligne)
	for n in [1, 2, 3]:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(120, 52)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			if n != emplacement:
				fermer_menu()
				emplacement_demande.emit(n)
			_textes_menu())
		ligne.add_child(b)
		_boutons_emplacements.append(b)
	_textes_menu.call_deferred()
	var plein := Button.new()
	plein.text = "Plein écran"
	plein.pressed.connect(func():
		var w := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if w == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN))
	v.add_child(plein)
	var aide := Button.new()
	aide.text = "Commandes"
	aide.pressed.connect(func():
		fermer_menu()
		_aide.visible = true)
	v.add_child(aide)
	var recommencer := Button.new()
	recommencer.text = "Recommencer la partie"
	recommencer.pressed.connect(func():
		if not _confirmer:
			_confirmer = true
			recommencer.text = "Sûr ? Tout sera effacé. Recliquer"
			return
		_confirmer = false
		recommencer.text = "Recommencer la partie"
		fermer_menu()
		recommencer_demande.emit())
	v.add_child(recommencer)
	if not OS.has_feature("web"):
		var quitter := Button.new()
		quitter.text = "Quitter (la partie est gardée)"
		quitter.pressed.connect(func(): get_tree().root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST))
		v.add_child(quitter)


func _texte_son(son: Button, musique_b: Button) -> void:
	if sons == null:
		return
	son.text = "Son : %d %%" % int(round(sons.volume * 100.0))
	musique_b.text = "Musique : %s" % ("oui" if sons.musique else "non")


func _textes_menu() -> void:
	if _bouton_taille == null:
		return
	_bouton_taille.text = "Taille du texte : %s" % ("grande" if texte_grand else "normale")
	_bouton_guide.text = "Flèche-guide de l'objectif : %s" % ("oui" if guide_oui else "non")
	for i in _boutons_emplacements.size():
		var b: Button = _boutons_emplacements[i]
		var resume: String = resume_emplacement.call(i + 1) if resume_emplacement.is_valid() else ""
		b.text = "Partie %d\n%s" % [i + 1, resume]
		b.set_pressed_no_signal(i + 1 == emplacement)


func montrer_vitesse(v: int) -> void:
	vitesse = v
	if _bouton_vitesse:
		_bouton_vitesse.text = "×%d" % v
		_bouton_vitesse.set_pressed_no_signal(v > 1)


## « Texte grand » agrandit les panneaux (pas la barre d'outils, qui doit tenir dans la largeur).
func _ajuster_taille() -> void:
	if _racine == null:
		return
	var f := 1.25 if texte_grand else 1.0
	_racine.scale = Vector2(f, f)
	_racine.position = Vector2.ZERO
	_racine.size = get_viewport().get_visible_rect().size / f


func echelle() -> float:
	return _racine.scale.x if _racine else 1.0


func _texte_qualite() -> void:
	_bouton_qualite.text = "Qualité graphique : %s" % ("haute" if qualite_haute else "basse")


## Le jeu est en pause quand le menu est ouvert : c'est donc l'interface qui le referme avec Échap.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		if menu_ouvert():
			fermer_menu()
			get_viewport().set_input_as_handled()
		elif _aide.visible:
			_aide.visible = false
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_T \
			and not (event as InputEventKey).ctrl_pressed and not menu_ouvert():
		basculer_debits()
		get_viewport().set_input_as_handled()


func montrer_aide(oui: bool) -> void:
	_aide.visible = oui


func aide_visible() -> bool:
	return _aide.visible


func menu_ouvert() -> bool:
	return _menu.visible


func ouvrir_menu() -> void:
	_textes_menu()
	_menu.visible = true
	_confirmer = false
	get_tree().paused = true


func fermer_menu() -> void:
	_menu.visible = false
	get_tree().paused = false


# --- Messages et bulles ---------------------------------------------------------------------------

func dire(texte: String, duree := 3.0) -> void:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(texte, 17)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	_messages.add_child(p)
	while _messages.get_child_count() > 4:
		_messages.get_child(0).free()
	var tw := p.create_tween()
	tw.tween_interval(duree)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


func _aide_outil(t: String) -> void:
	if t == "demolir":
		_montrer_bulle("Démolir (X)\nLe bâtiment retourne en réserve.")
		return
	var def: Dictionary = Donnees.BATIMENTS[t]
	var cout := sim.cout_de(t)
	var prix := "Gratuit" if cout.is_empty() else ", ".join(cout.keys().map(func(k): return "%d %s" % [cout[k], String(Donnees.OBJETS[k].nom).to_lower()]))
	if int(sim.reserve.get(t, 0)) > 0:
		prix = "%d en réserve" % int(sim.reserve[t])
	var texte := "%s (%d)\n%s\n%s" % [def.nom, def.touche, def.aide, prix]
	if sim.verrouille(t):
		texte += "\nVerrouillé : se débloque avec les objectifs"
	_montrer_bulle(texte)


func _montrer_bulle(texte: String) -> void:
	_bulle_texte.text = texte
	_bulle_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if texte.length() > 60 else TextServer.AUTOWRAP_OFF
	_bulle_texte.custom_minimum_size = Vector2(320, 0) if texte.length() > 60 else Vector2.ZERO
	_bulle.reset_size()
	_bulle.visible = true


func _outil_change(o: String) -> void:
	for t in _boutons:
		(_boutons[t] as Button).set_pressed_no_signal(t == o)


# --- Chaque image ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sim == null:
		return
	_mettre_debits(delta)
	_mettre_viseur()
	_mettre_carte(delta)
	for t in _stock:
		(_stock[t] as Label).text = str(int(sim.livres.get(t, 0) if t == "miroir" else sim.stock.get(t, 0)))
		(_lignes_stock[t] as Control).visible = sim.decouvert(t)
	_energie_barre.max_value = sim.energie_max
	_energie_barre.value = sim.energie
	_energie_texte.text = "%d / %d   +%.1f   −%.1f par s" % [int(sim.energie), int(sim.energie_max), sim.production, sim.consommation]
	_mettre_maree()
	var av := sim.avancement_objectif()
	if sim.objectif < Donnees.OBJECTIFS.size():
		_objectif_texte.text = "%s\n%d / %d" % [Donnees.OBJECTIFS[sim.objectif].texte, av.x, av.y]
	else:
		_objectif_texte.text = "Le phare brille : %d miroirs. Chaque miroir de plus fait grandir sa lumière !" % int(sim.livres.get("miroir", 0))
	_objectif_barre.max_value = av.y
	_objectif_barre.value = av.x
	for t in Donnees.OUTILS:
		var b: Button = _boutons[t]
		var def: Dictionary = Donnees.BATIMENTS[t]
		var bas := ""
		if sim.verrouille(t):
			bas = "verrouillé"
		elif int(sim.reserve.get(t, 0)) > 0:
			bas = "×%d" % int(sim.reserve[t])
		elif not def.cout.is_empty():
			var parts: Array[String] = []
			for k in def.cout:
				parts.append("%d %s" % [int(def.cout[k]), {"lingot": "lingots", "plaque": "plaques", "fil": "fils"}.get(k, k)])
			bas = "\n".join(parts)
		b.text = "%d %s\n%s" % [def.touche, def.court, bas]
		b.disabled = sim.verrouille(t)
	(_boutons["demolir"] as Button).text = "X  Démolir\n "
	while not sim.evenements.is_empty():
		dire(sim.evenements.pop_front(), 5.0)
		if sons:
			sons.jouer("objectif", 1.0, -4.0)
	_placer_bulle()


func _mettre_maree() -> void:
	var m := sim.maree()
	var reste := int(ceil(float(m.reste)))
	var temps := "%d:%02d" % [reste / 60, reste % 60]
	match m.phase:
		"basse" when m.grande:
			_maree_titre.text = "Grande marée basse"
			_maree_titre.modulate = Color(1.0, 0.75, 0.85)
			_maree_texte.text = "Le fond du phare est à sec :\nle corail-lumière se récolte. Encore %s" % temps
		"basse":
			_maree_titre.text = "Marée basse"
			var avant := int(ceil(sim.avant_noyade()))
			_maree_texte.text = "Les cases basses sont sèches.\nLa mer monte dans %s" % temps
			_maree_titre.modulate = Color.WHITE if reste > 10 or int(Time.get_ticks_msec() / 300) % 2 == 0 else Color(1, 0.6, 0.5)
			if avant <= 0:
				_maree_texte.text = "La mer arrive !"
		"montee":
			_maree_titre.text = "La mer monte"
			_maree_titre.modulate = Color(0.7, 0.9, 1.0)
			var av := sim.avant_noyade()
			_maree_texte.text = ("Cases basses noyées dans %d s" % int(ceil(av))) if av > 0.0 else "Cases basses sous l'eau.\nLes moulins tournent à fond."
		"haute":
			_maree_titre.text = "Marée haute"
			_maree_titre.modulate = Color.WHITE
			_maree_texte.text = "Les cases basses sont noyées.\nLa mer redescend dans %s" % temps
		"descente":
			_maree_titre.text = "La mer descend"
			_maree_titre.modulate = Color(0.7, 0.9, 1.0)
			_maree_texte.text = "Les moulins tournent à fond.\nMarée basse dans %s" % temps
	var ag := sim.avant_grande()
	if ag > 0.0:
		var g := int(ceil(ag))
		_maree_texte.text += "\nGrande marée dans %d:%02d" % [g / 60, g % 60]
	_maree_barre.max_value = 1.0
	_maree_barre.value = clampf(inverse_lerp(Simulation.EAU_BASSE, Simulation.EAU_HAUTE, sim.eau), 0.0, 1.0)


func _placer_bulle() -> void:
	var souris := get_viewport().get_mouse_position()
	if construction.cam.mode == "personne" and construction.cam.souris_capturee():
		souris = get_viewport().get_visible_rect().size * 0.5      # on vise au centre
	var survol_ui := get_viewport().gui_get_hovered_control()
	if survol_ui == null or survol_ui.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		var info := construction.info_survol()
		if info == "" or menu_ouvert() or _aide.visible:
			_bulle.visible = false
			return
		if _bulle_texte.text != info:
			_montrer_bulle(info)
		_bulle.visible = true
	if _bulle.visible:
		var taille := get_viewport().get_visible_rect().size / echelle()
		var pos := souris / echelle() + Vector2(18, 18)
		pos.x = minf(pos.x, taille.x - _bulle.size.x - 6)
		pos.y = minf(pos.y, taille.y - _bulle.size.y - 6)
		_bulle.position = pos
