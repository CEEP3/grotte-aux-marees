## L'interface : stock du Cœur, énergie, marée, objectif, barre d'outils, bulles d'aide, aide et menu.
class_name Interface
extends CanvasLayer

signal outil_demande(outil: String)
signal qualite_changee(haute: bool)
signal recommencer_demande(monde: String)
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
var _barre_outils: HBoxContainer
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
var _carte_fond: Image             ## le terrain seul, refait quand la marée noie ou découvre des cases
var _carte_cle := []
var _socle: PanelContainer
var _socle_v: VBoxContainer
var _t_socle := 0.0
var _debits: PanelContainer
var _debits_objets: Label
var _debits_etats := {}           ## état → [ligne, label, bouton]
var _historique: Array = []        ## un relevé des livraisons par seconde (61 au plus)
var _t_releve := 0.0
var _suivant := {}                 ## état → rang de la dernière machine montrée
const ETATS_ARRET := ["noye", "energie", "bloque", "attend", "a_sec", "plein"]
var _confirmer := false
var _boutons_recommencer: Array = []
var _aide_intro: Label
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
	_placer_debits.call_deferred()
	_faire_viseur(racine_barre)
	_faire_aide(racine)
	_faire_socle(racine)
	_faire_menu(racine)
	construction.outil_change.connect(_outil_change)
	construction.message.connect(dire)


func changer_sim(s: Simulation) -> void:
	sim = s
	_historique.clear()
	_regler_carte()
	_socle.visible = false


## Les pixels par case de la mini-carte : 3 pour la grotte, 2 pour la grande grotte du chantier.
func carte_px() -> int:
	return 3 if sim.larg <= 40 else 2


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
	_barre_outils = h
	p.add_child(h)
	for t in Donnees.OUTILS + Donnees.OUTILS_CHANTIER + ["demolir"]:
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
	_carte_fond = Image.create(sim.larg, sim.haut, false, Image.FORMAT_RGBA8)
	_carte_cle = []
	_carte.custom_minimum_size = Vector2(sim.larg, sim.haut) * carte_px()
	(_carte.get_parent() as Control).reset_size()
	_carte.texture = ImageTexture.create_from_image(_carte_image)
	_t_carte = 1.0
	_placer_debits()


## Le tableau des débits se place à gauche de la mini-carte, à la même hauteur.
func _placer_debits() -> void:
	if _debits == null:
		return
	_debits.offset_right = -(14 + sim.larg * carte_px() + 12 + 20)
	_debits.offset_left = _debits.offset_right - _debits.size.x


func _clic_carte(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var c := (e as InputEventMouseButton).position / float(carte_px())
		construction.cam.cible = Vector3(clampf(c.x, 2.0, sim.larg - 2.0), construction.cam.cible.y, clampf(c.y, 2.0, sim.haut - 2.0))
		_carte.accept_event()


func _mettre_carte(delta: float) -> void:
	_t_carte += delta
	if _t_carte < 0.5 or _carte_image == null:
		return
	_t_carte = 0.0
	if _carte_image.get_width() != sim.larg or _carte_image.get_height() != sim.haut:
		_regler_carte()
	# Le terrain ne change qu'avec la marée et les galeries : on le garde, et on y pose les bâtiments.
	var cle := [sim.version_carte, sim.eau > Simulation.SEUIL_NOYE, sim.eau > Simulation.SEUIL_PROFOND]
	if cle != _carte_cle:
		_carte_cle = cle
		_dessiner_fond()
	_carte_image.copy_from(_carte_fond)
	for id in sim.batiments:
		var b: Dictionary = sim.batiments[id]
		var col: Color
		match b.type:
			"filament": col = Color("3de0d0")
			"coeur", "phare", "grand_phare": col = Color.WHITE
			_:
				col = Color("ff5a4a") if b.etat in ["noye", "energie", "bloque", "plein"] else Color("e0b050")
		for k in sim.cellules(b.type, b.c):
			if sim.dans(k):
				_carte_image.set_pixelv(k, col)
	# La caméra : une petite croix blanche.
	var cc := Vector2i(int(construction.cam.cible.x), int(construction.cam.cible.z))
	for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var k: Vector2i = cc + d
		if sim.dans(k):
			_carte_image.set_pixelv(k, Color(1, 1, 1, 0.95))
	(_carte.texture as ImageTexture).update(_carte_image)


func _dessiner_fond() -> void:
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
			_carte_fond.set_pixel(x, y, col)


## Le tableau des débits (touche T) : ce qui arrive par minute, et les machines à l'arrêt, avec un bouton pour y aller.
func _faire_debits(racine: Control) -> void:
	_debits = PanelContainer.new()
	racine.add_child(_debits)
	_debits.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_debits.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# À gauche de la mini-carte, à la même hauteur.
	_debits.position.y = 262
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
	_aide_intro = _label("", 16)
	v.add_child(_aide_intro)
	_texte_aide()
	v.add_child(HSeparator.new())
	var touches := [
		[_touches_deplacement(), "marcher (Maj = courir)"],
		["Souris", "regarder ; viser au centre pour construire"],
		["Espace", "sauter, remonter à la surface"],
		["Tab", "vue de dessus (pour planifier) ou première personne"],
		["Alt", "montrer la souris (barre d'outils)"],
		[_touches_rotation(), "vue de dessus : tourner la vue"],
		["Molette", "changer d'outil (vue de dessus : zoomer)"],
		["0 à 9 (G, B, N)", "choisir un bâtiment"],
		["Clic sur un quai", "choisir l'ami qui reçoit les colis"],
		["Clic gauche", "construire (filament : clic et glisser)"],
		["R (Maj + R)", "tourner le bâtiment"],
		["X", "démolir (clic ou glisser)"],
		["C puis V", "copier une zone (glisser), puis la coller (clic)"],
		["T", "tableau des débits et des machines à l'arrêt"],
		["F", "vitesse du jeu (×1, ×2, ×3)"],
		["J", "le Socle du Grand Phare : jalons et pièces (Grand chantier)"],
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
	# Recommencer cette partie, au choix : le Grand chantier (le jeu long) ou la grotte aux marées (plus courte).
	for choix in [["chantier", "Recommencer : le Grand chantier"], ["grotte", "Recommencer : la grotte aux marées"]]:
		var recommencer := Button.new()
		recommencer.text = choix[1]
		recommencer.pressed.connect(func():
			if not recommencer.has_meta("sur"):
				recommencer.set_meta("sur", true)
				recommencer.text = "Sûr ? Cette partie sera effacée. Recliquer"
				return
			recommencer.remove_meta("sur")
			recommencer.text = choix[1]
			fermer_menu()
			recommencer_demande.emit(choix[0]))
		_boutons_recommencer.append(recommencer)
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
		elif _socle.visible:
			_socle.visible = false
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_T \
			and not (event as InputEventKey).ctrl_pressed and not menu_ouvert():
		basculer_debits()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_J \
			and not menu_ouvert():
		basculer_socle()
		get_viewport().set_input_as_handled()


func montrer_aide(oui: bool) -> void:
	_texte_aide()
	_aide.visible = oui


func _texte_aide() -> void:
	if sim.monde == "chantier":
		_aide_intro.text = "Le Grand chantier : au centre de la grotte, le Grand Phare est en ruine. Reconstruis-le en 8 phases.\n" + \
			"La mer entre et ressort : en bas, c'est riche mais noyé à marée haute ; en haut, à l'abri mais plus lent.\n\n" + \
			"Fais pousser des filaments de la foreuse au four, puis du four au Cœur. Touche J : le Socle et ses jalons.\n" + \
			"Un gisement pur va 2 fois plus vite. Retrace une ligne avec un meilleur filament pour l'améliorer."
	else:
		_aide_intro.text = "La mer entre et ressort de la grotte. En bas, le cuivre est riche, mais tout y est noyé\n" + \
			"à marée haute. En haut, c'est à l'abri, mais plus lent. À toi de choisir !\n\n" + \
			"Fais pousser des filaments de la foreuse au four, puis du four au Cœur de la grotte."


func aide_visible() -> bool:
	return _aide.visible


# --- Le Socle du Grand Phare (Grand chantier) -----------------------------------------------------

## Le Socle (touche J, ou clic sur le Grand Phare) : les pièces de la phase en cours, et les jalons à débloquer.
func _faire_socle(racine: Control) -> void:
	_socle = PanelContainer.new()
	racine.add_child(_socle)
	_socle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_socle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_socle.position.y = 40
	_socle.visible = false
	_socle_v = VBoxContainer.new()
	_socle_v.add_theme_constant_override("separation", 6)
	_socle_v.custom_minimum_size = Vector2(660, 0)
	_socle.add_child(_socle_v)


func socle_ouvert() -> bool:
	return _socle.visible


func basculer_socle() -> void:
	if sim.monde != "chantier":
		dire("Le Socle et le Grand Phare sont dans le Grand chantier (menu : Recommencer).", 4.0)
		return
	_socle.visible = not _socle.visible
	if _socle.visible:
		_remplir_socle()


func _mettre_socle(delta: float) -> void:
	if not _socle.visible:
		return
	_t_socle += delta
	if _t_socle >= 0.5:
		_remplir_socle()


func _remplir_socle() -> void:
	_t_socle = 0.0
	for e in _socle_v.get_children():
		_socle_v.remove_child(e)
		e.queue_free()
	_socle_v.add_child(_label("Le Socle du Grand Phare", 22, TURQUOISE))
	# Le Grand Phare : la phase en cours et ses pièces.
	var nb := Donnees.PHASES.size()
	if sim.phase >= nb:
		_socle_v.add_child(_label("Le Grand Phare brille sur toute la grotte !", 16))
	else:
		var ph: Dictionary = Donnees.PHASES[sim.phase]
		_socle_v.add_child(_label("GRAND PHARE · PHASE %d SUR %d : %s · amène-lui ces pièces avec des filaments" % [
			sim.phase + 1, nb, String(ph.nom).to_upper()], 13, CUIVRE))
		var dem := sim.phase_demande()
		if dem.is_empty():
			_socle_v.add_child(_label("Cette phase arrive dans une prochaine mise à jour.", 15))
		else:
			for t in dem:
				var ligne := HBoxContainer.new()
				ligne.add_theme_constant_override("separation", 8)
				var nom := _label(String(Donnees.OBJETS[t].nom), 15)
				nom.custom_minimum_size = Vector2(170, 0)
				ligne.add_child(nom)
				var barre := _barre(Donnees.OBJETS[t].couleur, 10)
				barre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				barre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				barre.max_value = int(dem[t])
				barre.value = int(sim.phase_livre.get(t, 0))
				ligne.add_child(barre)
				var n := _label("%d / %d" % [int(sim.phase_livre.get(t, 0)), int(dem[t])], 15)
				n.custom_minimum_size = Vector2(90, 0)
				n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				ligne.add_child(n)
				_socle_v.add_child(ligne)
	# Les jalons, palier par palier ; chacun se paie avec le stock du Cœur.
	var paliers := {}
	for j in Donnees.JALONS:
		paliers[int(j.palier)] = true
	# Les paliers défilent (ils ne tiendraient pas tous à l'écran) ; un palier terminé tient sur une ligne.
	var defile := ScrollContainer.new()
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defile.custom_minimum_size = Vector2(0, 300)
	_socle_v.add_child(defile)
	var liste := VBoxContainer.new()
	liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	liste.add_theme_constant_override("separation", 6)
	defile.add_child(liste)
	var gris := Color(0.6, 0.65, 0.7)
	for p in paliers:
		if p > sim.palier():
			liste.add_child(_label("PALIER %d : s'ouvre avec la phase %d du Grand Phare" % [p, p - 1], 13, gris))
			continue
		var du_palier := Donnees.JALONS.filter(func(j): return int(j.palier) == p)
		if du_palier.all(func(j): return sim.jalons.has(j.id)):
			liste.add_child(_label("✓ PALIER %d : tous ses jalons sont débloqués" % p, 13, gris))
			continue
		liste.add_child(_label("JALONS DU PALIER %d · paye avec le stock du Cœur, dans l'ordre que tu veux" % p, 13, CUIVRE))
		var grille := GridContainer.new()
		grille.columns = 2
		grille.add_theme_constant_override("h_separation", 8)
		grille.add_theme_constant_override("v_separation", 6)
		liste.add_child(grille)
		for j in du_palier:
			grille.add_child(_bouton_jalon(j))
	if sim.palier() > paliers.size():
		liste.add_child(_label("PALIER %d : ses jalons arrivent avec la prochaine mise à jour." % sim.palier(), 13, gris))
	var deja := float(_socle_v.get_meta("defile", 0.0))
	defile.set_deferred("scroll_vertical", int(deja))
	defile.get_v_scroll_bar().value_changed.connect(func(v): _socle_v.set_meta("defile", v))
	var fermer := Button.new()
	fermer.text = "Fermer (J)"
	fermer.pressed.connect(func(): _socle.visible = false)
	_socle_v.add_child(fermer)


func _bouton_jalon(j: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(320, 50)
	b.add_theme_font_size_override("font_size", 13)
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var fait: bool = sim.jalons.has(j.id)
	var raison := sim.peut_jalon(j.id)
	var cout := ", ".join(j.cout.keys().map(func(k): return "%d %s" % [int(j.cout[k]), String(Donnees.OBJETS[k].nom).to_lower()]))
	if fait:
		b.text = "✓ %s\n%s" % [j.nom, j.texte]
		b.disabled = true
	else:
		b.text = "%s · %s\n%s" % [j.nom, cout, j.texte]
		b.disabled = raison != ""
		b.tooltip_text = raison
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.pressed.connect(func():
		if sim.acheter_jalon(j.id):
			if sons:
				sons.jouer("objectif", 1.2, -4.0)
			_remplir_socle())
	return b


func menu_ouvert() -> bool:
	return _menu.visible


func ouvrir_menu() -> void:
	_textes_menu()
	_menu.visible = true
	_confirmer = false
	for i in _boutons_recommencer.size():
		var b: Button = _boutons_recommencer[i]
		b.remove_meta("sur")
		b.text = ["Recommencer : le Grand chantier", "Recommencer : la grotte aux marées"][i]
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
	var texte := "%s (%s)\n%s\n%s" % [def.nom, Donnees.touche(t), def.aide, prix]
	if t == "filament" and sim.monde == "chantier":
		texte += "\nNiveau posé : %s (vitesse ×%d). Retracer une ligne l'améliore." % [Donnees.FILAMENTS[sim.niveau_filament() - 1].nom, sim.niveau_filament()]
	if sim.verrouille(t):
		texte += "\nVerrouillé : se débloque au Socle du Grand Phare (J)" if sim.monde == "chantier" else "\nVerrouillé : se débloque avec les objectifs"
	_montrer_bulle(texte)


func _montrer_bulle(texte: String) -> void:
	_bulle_texte.text = texte
	_bulle_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if texte.length() > 60 else TextServer.AUTOWRAP_OFF
	_bulle_texte.custom_minimum_size = Vector2(320, 0) if texte.length() > 60 else Vector2.ZERO
	_bulle.reset_size()
	# Un texte qui passe à la ligne n'a sa vraie hauteur qu'une fois sa largeur connue : on remesure à l'image suivante.
	_bulle.call_deferred("reset_size")
	_bulle.visible = true


func _outil_change(o: String) -> void:
	for t in _boutons:
		(_boutons[t] as Button).set_pressed_no_signal(t == o)


# --- Chaque image ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sim == null:
		return
	_mettre_debits(delta)
	_mettre_socle(delta)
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
	var liste := sim.objectifs()
	if sim.objectif < liste.size():
		_objectif_texte.text = "%s\n%d / %d" % [liste[sim.objectif].texte, av.x, av.y]
	elif sim.monde == "chantier":
		_objectif_texte.text = "Phase %d sur 8 du Grand Phare terminée. La suite arrive dans les prochaines mises à jour : en attendant, agrandis ton usine !" % sim.phase
	else:
		_objectif_texte.text = "Le phare brille : %d miroirs. Chaque miroir de plus fait grandir sa lumière !" % int(sim.livres.get("miroir", 0))
	_objectif_barre.max_value = av.y
	_objectif_barre.value = av.x
	var outils := sim.outils()
	var serre := outils.size() > 10
	for t in Donnees.OUTILS + Donnees.OUTILS_CHANTIER:
		var b: Button = _boutons[t]
		b.visible = outils.has(t)
		b.custom_minimum_size = Vector2(80 if serre else 90, 58)
		b.add_theme_font_size_override("font_size", 10 if serre else 14)
		b.clip_text = serre
		if not b.visible:
			continue
		var def: Dictionary = Donnees.BATIMENTS[t]
		var bas := ""
		if sim.verrouille(t):
			bas = "fermé" if serre else "verrouillé"
		elif int(sim.reserve.get(t, 0)) > 0:
			bas = "×%d" % int(sim.reserve[t])
		elif not def.cout.is_empty():
			var parts: Array[String] = []
			for k in def.cout:
				parts.append("%d %s" % [int(def.cout[k]), {"lingot": "lingots", "plaque": "plaques", "fil": "fils"}.get(k, k)])
			bas = parts[0].replace("lingots", "ling.").replace("plaques", "plaq.") if serre else "\n".join(parts)
		# Barre serrée (Grand chantier) : le nom sur une ligne, la touche et le prix dessous.
		b.text = (("%s\n%s · %s" if bas != "" else "%s\n%s%s") if serre else "%s %s\n%s") % ([def.court, Donnees.touche(t), bas] if serre else [Donnees.touche(t), def.court, bas])
		b.disabled = sim.verrouille(t)
	(_boutons["demolir"] as Button).text = "Démolir\nX" if serre else "X  Démolir\n "
	(_boutons["demolir"] as Button).custom_minimum_size.x = 56 if serre else 90
	(_boutons["demolir"] as Button).add_theme_font_size_override("font_size", 10 if serre else 14)
	_barre_outils.add_theme_constant_override("separation", 3 if serre else 6)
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
