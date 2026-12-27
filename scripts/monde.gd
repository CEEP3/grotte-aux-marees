## L'affichage 3D de la grotte. Il lit la simulation et ne la modifie jamais (sauf l'éclat du Cœur).
## Tout est dessiné par le code : aucune image ni aucun modèle importé.
class_name Monde
extends Node3D

const HAUT_ROCHE := 1.9
const FOND_MER := -1.0
const FOND_PHARE := -0.52      ## les fonds du phare : sous la marée basse, au-dessus d'une grande marée basse
const LARGEUR_FILAMENT := 0.24

var sim: Simulation
var alpha := 0.0           ## avancement entre deux pas de simulation, pour des mouvements fluides

var _terrain: MeshInstance3D
var _mat_terrain: ShaderMaterial
var _eau: MeshInstance3D
var _mat_filament: ShaderMaterial
var _noeuds := {}          ## id → Node3D (les bâtiments fixes, et les machines proches de l'explorateur)
## Les grandes usines : les machines sont dessinées en une fois par sorte de pièce (MultiMesh) ;
## seules celles proches de l'explorateur deviennent de vrais modèles animés.
const RAYON_DETAIL := 16.0
const ZONE := 16           ## les filaments sont dessinés par zones de 16 × 16 cases
var _cuits := {}           ## type → {pieces: [[MultiMeshInstance3D, Transform3D local]], ids: [], pos: {id → n°}}
var _proches := {}         ## id → vrai : machines dessinées en modèle animé
var _foyer := Vector2(-999, -999)
var _zones_fil := {}       ## zone → MeshInstance3D
var _fil_zone := {}        ## zone → filaments de la zone
var _sig_fil := {}         ## zone → empreinte de ses filaments (pour ne redessiner que ce qui change)
var _version := -1
var _version_carte := -1
var _decor: Node3D
var _objets := {}          ## type d'objet → MultiMeshInstance3D
var _spores: CPUParticles3D
var _env: Environment
var _soleil: DirectionalLight3D
var _plafond: MeshInstance3D
var _personne := false
var _sous_eau := false
var guide_actif := true    ## la flèche lumineuse vers l'objectif (réglable dans le menu)
var _guide: Node3D
var _guide_case := Vector2i(-1, -1)
var _t_guide := 1.0

static var _mats := {}


func _init(s: Simulation) -> void:
	sim = s


func _ready() -> void:
	_faire_ambiance()
	_faire_decor()
	_faire_eau()
	_mat_filament = ShaderMaterial.new()
	_mat_filament.shader = load("res://shaders/filament.gdshader")
	_mat_filament.set_shader_parameter("vitesse", Simulation.VITESSE)
	_faire_objets()
	_faire_spores()


func changer_sim(s: Simulation) -> void:
	sim = s
	_version = -1
	_faire_decor()
	for id in _noeuds:
		_noeuds[id].queue_free()
	_noeuds.clear()
	for z in _zones_fil:
		_zones_fil[z].queue_free()
	_zones_fil.clear()
	_sig_fil.clear()
	_fil_zone.clear()
	for t in _cuits:
		_cuits[t].ids = []
		_cuits[t].pos = {}
		for piece in _cuits[t].pieces:
			(piece[0] as MultiMeshInstance3D).multimesh.instance_count = 0
	_proches.clear()


func regler_qualite(haute: bool) -> void:
	_env.glow_enabled = haute
	_env.fog_enabled = true
	_spores.emitting = haute
	_spores.visible = haute
	_soleil.shadow_enabled = haute
	get_viewport().msaa_3d = Viewport.MSAA_2X if haute else Viewport.MSAA_DISABLED


func montrer_grille(oui: bool) -> void:
	_mat_terrain.set_shader_parameter("grille", 1.0 if oui else 0.0)


# --- Positions ------------------------------------------------------------------------------------

func y_case(c: Vector2i) -> float:
	var hh := sim.h(c)
	if hh == Simulation.ROCHE:
		# Plus on s'éloigne du sol, plus la roche monte : la grotte se referme sur les bords.
		var loin := 0
		for r in range(1, 4):
			var proche := false
			for v in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
				if sim.h(c + v) >= Simulation.MER:
					proche = true
			if proche:
				break
			loin = r
		return HAUT_ROCHE + loin * 0.7 + _bruit(c) * 1.1
	if hh == Simulation.MER:
		return FOND_MER
	if hh == 0 and sim.est_profond(c):
		return FOND_PHARE
	return hh * Simulation.NIVEAU


func centre(c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, y_case(c), c.y + 0.5)


func _bruit(c: Vector2i) -> float:
	var n := sin(c.x * 12.9898 + c.y * 78.233) * 43758.5453
	return n - floor(n)


## Le bord de la case c du côté d (à mi-hauteur s'il y a une pente vers une autre case de sol).
func _bord(c: Vector2i, d: int) -> Vector3:
	var v: Vector2i = Simulation.DIRS[d]
	var p := centre(c) + Vector3(v.x, 0, v.y) * 0.5
	var voisin := c + v
	if sim.h(voisin) >= 0:
		p.y = (y_case(c) + y_case(voisin)) * 0.5
	return p


## La position d'un objet sur un filament : il entre par un bord, passe au centre et sort par l'autre bord.
func sur_filament(f: Dictionary, pos: float) -> Vector3:
	var ctr := centre(f.c)
	if pos < 0.5:
		return _bord(f.c, f.entree_dir).lerp(ctr, pos * 2.0)
	return ctr.lerp(_bord(f.c, f.dir), (pos - 0.5) * 2.0)


# --- Ambiance -------------------------------------------------------------------------------------

func _faire_ambiance() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("0b1019")
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("3a5266")
	_env.ambient_light_energy = 0.55
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.fog_enabled = true
	_env.fog_light_color = Color("0d1a26")
	_env.fog_density = 0.012
	_env.glow_enabled = true
	_env.glow_intensity = 0.9
	_env.glow_strength = 1.0
	_env.glow_bloom = 0.05
	_env.glow_hdr_threshold = 0.85
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_soleil = DirectionalLight3D.new()
	_soleil.light_color = Color("9fc4dd")
	_soleil.light_energy = 0.55
	_soleil.rotation_degrees = Vector3(-62, -35, 0)
	_soleil.shadow_enabled = true
	add_child(_soleil)
	# Lumière turquoise du Cœur et reflet de la mer à l'entrée de la grotte.
	for l in [[Vector3(18, 2.2, 6), Color("3de0d0"), 2.2, 9.0], [Vector3(29, 1.5, 9), Color("2a8fb0"), 1.6, 12.0]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_color = l[1]
		o.light_energy = l[2]
		o.omni_range = l[3]
		add_child(o)


func _faire_spores() -> void:
	_spores = CPUParticles3D.new()
	_spores.amount = 140
	_spores.lifetime = 9.0
	_spores.preprocess = 9.0
	_spores.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spores.emission_box_extents = Vector3(sim.larg * 0.45, 0.8, sim.haut * 0.45)
	_spores.position = Vector3(sim.larg * 0.5, 1.4, sim.haut * 0.5)
	_spores.direction = Vector3(0, 1, 0)
	_spores.spread = 60.0
	_spores.gravity = Vector3(0, 0.02, 0)
	_spores.initial_velocity_min = 0.05
	_spores.initial_velocity_max = 0.2
	_spores.scale_amount_min = 0.5
	_spores.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.55, 1.0, 0.9, 0.8)
	m.emission_enabled = true
	m.emission = Color(0.4, 1.0, 0.9)
	m.emission_energy_multiplier = 2.0
	q.material = m
	_spores.mesh = q
	var courbe := Curve.new()
	courbe.add_point(Vector2(0, 0))
	courbe.add_point(Vector2(0.2, 1))
	courbe.add_point(Vector2(0.8, 1))
	courbe.add_point(Vector2(1, 0))
	_spores.scale_amount_curve = courbe
	add_child(_spores)


# --- Le sol ---------------------------------------------------------------------------------------

func _couleur(c: Vector2i) -> Color:
	var hh := sim.h(c)
	var base: Color
	match hh:
		Simulation.ROCHE: base = Color("161c29")
		Simulation.MER: base = Color("0e2a33")
		0: base = Color("2c3c47")
		1: base = Color("3f4757")
		_: base = Color("4e5264")
	match sim.sorte_gisement(c):
		1: base = base.lerp(Color("6a4a32"), 0.55)
		2: base = base.lerp(Color("5a3534"), 0.6)
		3: base = base.lerp(Color("5f7078"), 0.5)
		4: base = base.lerp(Color("7a3550"), 0.55)
	if hh == 0 and sim.est_profond(c) and sim.sorte_gisement(c) == 0:
		base = base.lerp(Color("1f3a4a"), 0.5)
	return base.lightened((_bruit(c) - 0.5) * 0.08)


## Le sol, les cristaux, les pointes de roche et les lumières des galeries : refait quand une galerie s'ouvre.
func _faire_decor() -> void:
	_version_carte = sim.version_carte
	if _decor:
		_decor.queue_free()
	_decor = Node3D.new()
	add_child(_decor)
	_faire_terrain()
	_faire_cristaux()
	_faire_stalagmites()
	for g in [[2, Vector3(9, 2.4, 29), Color("ff9a72"), 0.9, 10.0], [3, Vector3(24, 2.0, 31), Color("8fd8ff"), 1.8, 11.0],
			[4, Vector3(15, 2.2, 47), Color("ff8fb8"), 1.2, 12.0]]:
		if sim.galerie_ouverte(g[0]):
			var o := OmniLight3D.new()
			o.position = g[1]
			o.light_color = g[2]
			o.light_energy = g[3]
			o.omni_range = g[4]
			_decor.add_child(o)


func _faire_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in sim.haut:
		for x in sim.larg:
			var c := Vector2i(x, y)
			var haut_c := y_case(c)
			var col := _couleur(c)
			var x0 := float(x)
			var z0 := float(y)
			_quad(st, Vector3(x0, haut_c, z0), Vector3(x0 + 1, haut_c, z0), Vector3(x0 + 1, haut_c, z0 + 1),
				Vector3(x0, haut_c, z0 + 1), Vector3.UP, col, col)
			for d in 4:
				var v: Vector2i = Simulation.DIRS[d]
				var n := c + v
				var haut_n := y_case(n) if sim.dans(n) else HAUT_ROCHE + 1.0
				if haut_n >= haut_c:
					continue
				var bas := col.darkened(0.45)
				var a: Vector3
				var b: Vector3
				match d:
					0: a = Vector3(x0 + 1, 0, z0 + 1); b = Vector3(x0 + 1, 0, z0)
					1: a = Vector3(x0, 0, z0 + 1); b = Vector3(x0 + 1, 0, z0 + 1)
					2: a = Vector3(x0, 0, z0); b = Vector3(x0, 0, z0 + 1)
					_: a = Vector3(x0 + 1, 0, z0); b = Vector3(x0, 0, z0)
				_quad(st, Vector3(a.x, haut_c, a.z), Vector3(b.x, haut_c, b.z), Vector3(b.x, haut_n, b.z),
					Vector3(a.x, haut_n, a.z), Vector3(v.x, 0, v.y), col.darkened(0.15), bas)
	_terrain = MeshInstance3D.new()
	_terrain.mesh = st.commit()
	if _mat_terrain == null:
		_mat_terrain = ShaderMaterial.new()
		_mat_terrain.shader = load("res://shaders/terrain.gdshader")
	_terrain.material_override = _mat_terrain
	_mat_terrain.set_shader_parameter("personne", 1.0 if _personne else 0.0)
	_decor.add_child(_terrain)


## Un quadrilatère a b c d (sens des aiguilles vu de devant), couleur « haut » sur a b et « bas » sur c d.
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col_haut: Color, col_bas: Color) -> void:
	for p in [[a, col_haut], [b, col_haut], [c, col_bas], [a, col_haut], [c, col_bas], [d, col_bas]]:
		st.set_normal(n)
		st.set_color(p[1])
		st.add_vertex(p[0])


func _faire_cristaux() -> void:
	var formes := {}
	var prisme := CylinderMesh.new()
	prisme.top_radius = 0.0
	prisme.bottom_radius = 0.09
	prisme.height = 0.38
	prisme.radial_segments = 5
	prisme.rings = 1
	var p_cuivre := prisme.duplicate() as CylinderMesh
	p_cuivre.material = mat("cristal")
	var p_fer := prisme.duplicate() as CylinderMesh
	p_fer.bottom_radius = 0.11
	p_fer.radial_segments = 4
	p_fer.material = mat("cristal_fer")
	var coquille := SphereMesh.new()
	coquille.radius = 0.12
	coquille.height = 0.08
	coquille.radial_segments = 10
	coquille.rings = 4
	coquille.material = mat("nacre")
	formes[1] = p_cuivre
	formes[2] = p_fer
	formes[3] = coquille
	var branche := CylinderMesh.new()
	branche.top_radius = 0.025
	branche.bottom_radius = 0.05
	branche.height = 0.34
	branche.radial_segments = 5
	branche.rings = 1
	branche.material = mat("corail")
	formes[4] = branche
	var listes := {1: [], 2: [], 3: [], 4: []}
	for y in sim.haut:
		for x in sim.larg:
			var c := Vector2i(x, y)
			var g := sim.sorte_gisement(c)
			if g == 0:
				continue
			var pur := sim.purete_de(c)
			var nb: int = [0, 2, 4, 6][pur]
			var gros: float = [1.0, 0.75, 1.0, 1.35][pur]
			for k in nb:
				var a: int = (x * 7 + y * 13 + k * 5) % 17
				var off := Vector3(cos(a) * 0.3, 0, sin(a * 1.7) * 0.3)
				var t: Transform3D
				if g == 3:
					t = Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * (0.8 + 0.15 * k)), centre(c) + off + Vector3(0, 0.03, 0))
				elif g == 4:
					t = Transform3D(Basis(Vector3(cos(a), 0, sin(a)).normalized(), 0.5).scaled(Vector3.ONE * (0.8 + 0.2 * k)), centre(c) + off + Vector3(0, 0.15, 0))
				else:
					t = Transform3D(Basis(Vector3(sin(a), 0, cos(a)).normalized(), 0.35).scaled(Vector3.ONE * (0.7 + 0.12 * k)), centre(c) + off + Vector3(0, 0.12, 0))
				t.basis = t.basis.scaled(Vector3.ONE * gros)
				listes[g].append(t)
	for g in listes:
		var liste: Array = listes[g]
		if liste.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = formes[g]
		mm.instance_count = liste.size()
		for i in liste.size():
			mm.set_instance_transform(i, liste[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		_decor.add_child(mmi)


## Des pointes de roche sur les parois et quelques-unes au bord du sol, pour que la grotte ait l'air naturelle.
func _faire_stalagmites() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.32
	cone.height = 1.0
	cone.radial_segments = 6
	cone.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("1d2534")
	m.roughness = 0.95
	cone.material = m
	var liste: Array[Transform3D] = []
	for y in sim.haut:
		for x in sim.larg:
			var c := Vector2i(x, y)
			if sim.h(c) != Simulation.ROCHE or _bruit(c + Vector2i(7, 3)) > 0.55:
				continue
			var n := 1 + int(_bruit(c + Vector2i(1, 9)) * 3.0)
			for k in n:
				var a := _bruit(c + Vector2i(k * 5, k * 11)) * TAU
				var off := Vector3(cos(a), 0, sin(a)) * 0.3
				var haut := 0.6 + _bruit(c + Vector2i(k, 2 * k)) * 1.4
				var t := Transform3D(Basis().scaled(Vector3(1, haut, 1)), centre(c) + off + Vector3(0, haut * 0.5 - 0.05, 0))
				liste.append(t)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone
	mm.instance_count = liste.size()
	for i in liste.size():
		mm.set_instance_transform(i, liste[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	_decor.add_child(mmi)


func _faire_eau() -> void:
	var plan := PlaneMesh.new()
	plan.size = Vector2(sim.larg + 10, sim.haut + 10)
	plan.subdivide_width = 60
	plan.subdivide_depth = 40
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/eau.gdshader")
	plan.material = m
	_eau = MeshInstance3D.new()
	_eau.mesh = plan
	_eau.position = Vector3(sim.larg * 0.5, sim.eau, sim.haut * 0.5)
	_eau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_eau)


# --- Matériaux et modèles -------------------------------------------------------------------------

static func mat(nom: String) -> Material:
	if _mats.has(nom):
		return _mats[nom]
	var m := StandardMaterial3D.new()
	match nom:
		"laiton":
			m.albedo_color = Color("b5893f"); m.metallic = 0.8; m.roughness = 0.35
		"laiton_sombre":
			m.albedo_color = Color("6e5226"); m.metallic = 0.7; m.roughness = 0.5
		"pierre":
			m.albedo_color = Color("2a3140"); m.roughness = 0.9
		"cristal":
			m.albedo_color = Color("ff9a3c"); m.emission_enabled = true; m.emission = Color("ff8a2c")
			m.emission_energy_multiplier = 1.6; m.roughness = 0.3
		"turquoise":
			m.albedo_color = Color("3de0d0"); m.emission_enabled = true; m.emission = Color("2fe6d2")
			m.emission_energy_multiplier = 2.2
		"cristal_fer":
			m.albedo_color = Color("8a3b32"); m.emission_enabled = true; m.emission = Color("c2412c")
			m.emission_energy_multiplier = 1.1; m.metallic = 0.5; m.roughness = 0.35
		"nacre":
			m.albedo_color = Color("eae2f2"); m.emission_enabled = true; m.emission = Color("b8c8ff")
			m.emission_energy_multiplier = 0.9; m.metallic = 0.3; m.roughness = 0.15
		"fer":
			m.albedo_color = Color("6b4038"); m.roughness = 0.85; m.metallic = 0.3
		"plaque":
			m.albedo_color = Color("9fb0bf"); m.metallic = 0.9; m.roughness = 0.3
		"circuit":
			m.albedo_color = Color("2f8f58"); m.emission_enabled = true; m.emission = Color("63ff9a")
			m.emission_energy_multiplier = 1.3
		"lentille":
			m.albedo_color = Color(0.6, 0.88, 1.0, 0.75); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.emission_enabled = true; m.emission = Color("7fd4ff"); m.emission_energy_multiplier = 1.6; m.roughness = 0.05
		"lanterne":
			m.albedo_color = Color("ffe9a0"); m.emission_enabled = true; m.emission = Color("ffe07a")
			m.emission_energy_multiplier = 3.0
		"tige":
			m.albedo_color = Color("d9cdb4"); m.roughness = 0.8
		"cuivre":
			m.albedo_color = Color("f08a3a"); m.emission_enabled = true; m.emission = Color("c8581a")
			m.emission_energy_multiplier = 0.8; m.roughness = 0.6
		"lingot":
			m.albedo_color = Color("ffc65a"); m.metallic = 0.9; m.roughness = 0.25; m.emission_enabled = true
			m.emission = Color("ffb030"); m.emission_energy_multiplier = 0.9
		"fil":
			m.albedo_color = Color("5af2d8"); m.emission_enabled = true; m.emission = Color("2fd6c0")
			m.emission_energy_multiplier = 1.4
		"corail":
			m.albedo_color = Color("ff6f9a"); m.emission_enabled = true; m.emission = Color("ff4f88")
			m.emission_energy_multiplier = 1.5; m.roughness = 0.6
		"verre":
			m.albedo_color = Color(0.55, 1.0, 0.85, 0.7); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.emission_enabled = true; m.emission = Color("6fffd0"); m.emission_energy_multiplier = 0.9; m.roughness = 0.05
		"miroir":
			m.albedo_color = Color("f2f6ff"); m.metallic = 1.0; m.roughness = 0.05; m.emission_enabled = true
			m.emission = Color("dfe8ff"); m.emission_energy_multiplier = 0.8
		"guide":
			m.albedo_color = Color(0.4, 1.0, 0.85, 0.85); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.emission_enabled = true; m.emission = Color("4dffd8"); m.emission_energy_multiplier = 2.5
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"faisceau":
			m.albedo_color = Color(1.0, 0.95, 0.7, 0.18); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"noye":
			m.albedo_color = Color("3c8cff"); m.emission_enabled = true; m.emission = Color("3c8cff"); m.emission_energy_multiplier = 3.0
		"energie":
			m.albedo_color = Color("ffd23c"); m.emission_enabled = true; m.emission = Color("ffd23c"); m.emission_energy_multiplier = 3.0
		"bloque":
			m.albedo_color = Color("ff5a4a"); m.emission_enabled = true; m.emission = Color("ff5a4a"); m.emission_energy_multiplier = 3.0
	_mats[nom] = m
	return m


static func _boite(taille: Vector3, m: String, pos := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = taille
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat(m)
	mi.position = pos
	return mi


static func _cylindre(r_haut: float, r_bas: float, hauteur: float, m: String, pos := Vector3.ZERO, segments := 16) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_haut
	c.bottom_radius = r_bas
	c.height = hauteur
	c.radial_segments = segments
	c.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = mat(m)
	mi.position = pos
	return mi


static func _sphere(r: float, m: String, pos := Vector3.ZERO, aplati := 1.0) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 * aplati
	s.radial_segments = 16
	s.rings = 8
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = mat(m)
	mi.position = pos
	return mi


## Le modèle d'un bâtiment, tourné vers +X (sa sortie), posé sur y = 0.
static func modele(type: String) -> Node3D:
	var n := Node3D.new()
	var rotor := Node3D.new()
	rotor.name = "rotor"
	match type:
		"foreuse":
			n.add_child(_boite(Vector3(0.78, 0.22, 0.78), "laiton_sombre", Vector3(0, 0.11, 0)))
			n.add_child(_cylindre(0.08, 0.08, 0.9, "laiton", Vector3(-0.28, 0.55, -0.28)))
			n.add_child(_cylindre(0.08, 0.08, 0.9, "laiton", Vector3(-0.28, 0.55, 0.28)))
			n.add_child(_boite(Vector3(0.2, 0.12, 0.7), "laiton", Vector3(-0.28, 0.95, 0)))
			rotor.position = Vector3(0, 0.5, 0)
			rotor.add_child(_cylindre(0.12, 0.12, 0.5, "laiton"))
			rotor.add_child(_cylindre(0.0, 0.16, 0.3, "cristal", Vector3(0, -0.35, 0)))
			for k in 3:
				var pale := _boite(Vector3(0.36, 0.05, 0.07), "laiton")
				pale.rotation.y = k * TAU / 3.0
				pale.position = Vector3(0, 0.12, 0)
				rotor.add_child(pale)
		"four":
			n.add_child(_cylindre(0.3, 0.36, 0.14, "laiton_sombre", Vector3(0, 0.07, 0)))
			n.add_child(_cylindre(0.13, 0.18, 0.5, "tige", Vector3(0, 0.38, 0)))
			var chapeau := _sphere(0.4, "laiton", Vector3(0, 0.66, 0), 0.55)
			chapeau.name = "chapeau"
			var m := StandardMaterial3D.new()
			m.albedo_color = Color("c2702a")
			m.emission_enabled = true
			m.emission = Color("ffb347")
			m.emission_energy_multiplier = 0.2
			m.roughness = 0.5
			chapeau.material_override = m
			n.add_child(chapeau)
			n.add_child(_cylindre(0.06, 0.06, 0.3, "laiton", Vector3(0.3, 0.22, 0)))
		"bobineuse":
			n.add_child(_boite(Vector3(0.8, 0.2, 0.7), "laiton_sombre", Vector3(0, 0.1, 0)))
			n.add_child(_boite(Vector3(0.1, 0.7, 0.1), "laiton", Vector3(0, 0.45, -0.3)))
			n.add_child(_boite(Vector3(0.1, 0.7, 0.1), "laiton", Vector3(0, 0.45, 0.3)))
			rotor.position = Vector3(0, 0.62, 0)
			var tore := TorusMesh.new()
			tore.inner_radius = 0.14
			tore.outer_radius = 0.24
			var mi := MeshInstance3D.new()
			mi.mesh = tore
			mi.material_override = mat("turquoise")
			mi.rotation.x = PI / 2
			rotor.add_child(mi)
			rotor.add_child(_cylindre(0.04, 0.04, 0.64, "laiton", Vector3.ZERO, 8))
			rotor.get_child(1).rotation.x = PI / 2
		"moulin":
			n.add_child(_boite(Vector3(0.12, 0.7, 0.12), "laiton_sombre", Vector3(0, 0.35, -0.38)))
			n.add_child(_boite(Vector3(0.12, 0.7, 0.12), "laiton_sombre", Vector3(0, 0.35, 0.38)))
			rotor.position = Vector3(0, 0.5, 0)
			var axe := _cylindre(0.06, 0.06, 0.8, "laiton", Vector3.ZERO, 8)
			axe.rotation.x = PI / 2
			rotor.add_child(axe)
			for k in 6:
				var pale := _boite(Vector3(0.08, 0.42, 0.5), "laiton")
				var ang := k * TAU / 6.0
				pale.rotation.z = ang
				pale.position = Vector3(-sin(ang), cos(ang), 0) * 0.24
				rotor.add_child(pale)
		"coffre":
			n.add_child(_boite(Vector3(0.74, 0.46, 0.66), "laiton_sombre", Vector3(0, 0.23, 0)))
			n.add_child(_boite(Vector3(0.78, 0.08, 0.7), "laiton", Vector3(0, 0.5, 0)))
			n.add_child(_boite(Vector3(0.06, 0.2, 0.6), "turquoise", Vector3(0.38, 0.28, 0)))
		"repartiteur":
			n.add_child(_cylindre(0.3, 0.34, 0.16, "laiton_sombre", Vector3(0, 0.08, 0), 8))
			rotor.position = Vector3(0, 0.24, 0)
			rotor.add_child(_cylindre(0.12, 0.16, 0.14, "turquoise", Vector3.ZERO, 8))
			for k in 4:
				var bras := _boite(Vector3(0.36, 0.05, 0.06), "laiton")
				bras.rotation.y = k * PI / 2
				bras.position = Vector3(cos(k * PI / 2), 0, -sin(k * PI / 2)) * 0.18
				rotor.add_child(bras)
		"assembleur":
			n.add_child(_boite(Vector3(0.86, 0.3, 0.86), "laiton_sombre", Vector3(0, 0.15, 0)))
			n.add_child(_boite(Vector3(0.7, 0.08, 0.7), "laiton", Vector3(0, 0.34, 0)))
			n.add_child(_sphere(0.17, "turquoise", Vector3(0, 0.5, 0)))
			rotor.position = Vector3(0, 0.5, 0)
			for k in 2:
				var bras := _boite(Vector3(0.06, 0.06, 0.42), "laiton", Vector3(0, 0.12, 0))
				bras.rotation.y = k * PI / 2
				rotor.add_child(bras)
				var pince := _cylindre(0.03, 0.05, 0.2, "laiton", Vector3(0, 0.02, 0.21).rotated(Vector3.UP, k * PI / 2), 6)
				rotor.add_child(pince)
		"nasse":
			n.add_child(_cylindre(0.32, 0.32, 0.05, "laiton_sombre", Vector3(0, 0.03, 0), 10))
			rotor.position = Vector3(0, 0.0, 0)
			for k in 8:
				var ang := k * TAU / 8.0
				var barre := _cylindre(0.02, 0.02, 0.5, "laiton", Vector3(cos(ang) * 0.28, 0.27, sin(ang) * 0.28), 4)
				rotor.add_child(barre)
			rotor.add_child(_cylindre(0.3, 0.3, 0.04, "laiton", Vector3(0, 0.52, 0), 10))
			rotor.add_child(_sphere(0.08, "nacre", Vector3(0, 0.15, 0), 0.6))
		"quai":
			# Une petite jetée de bois sur pilotis, une caisse et une bouée qui monte quand un colis part.
			n.add_child(_boite(Vector3(0.84, 0.08, 0.84), "laiton_sombre", Vector3(0, 0.24, 0)))
			for k in 4:
				var px := -0.34 if k % 2 == 0 else 0.34
				var pz := -0.34 if k < 2 else 0.34
				n.add_child(_cylindre(0.05, 0.05, 0.28, "laiton", Vector3(px, 0.12, pz), 6))
			n.add_child(_boite(Vector3(0.36, 0.3, 0.36), "laiton", Vector3(-0.12, 0.43, -0.1)))
			n.add_child(_boite(Vector3(0.38, 0.05, 0.38), "turquoise", Vector3(-0.12, 0.6, -0.1)))
			rotor.position = Vector3(0.22, 0.3, 0.22)
			rotor.add_child(_cylindre(0.02, 0.02, 0.5, "laiton", Vector3(0, 0.25, 0), 4))
			rotor.add_child(_sphere(0.09, "turquoise", Vector3(0, 0.55, 0)))
		"phare":
			# Une tour de pierre penchée par la mer, la lanterne en haut ; le rotor porte le faisceau.
			n.add_child(_cylindre(0.75, 0.9, 0.3, "pierre", Vector3(0, 0.15, 0), 10))
			n.add_child(_cylindre(0.42, 0.62, 2.2, "pierre", Vector3(0, 1.4, 0), 10))
			n.add_child(_cylindre(0.5, 0.5, 0.1, "laiton", Vector3(0, 2.55, 0), 10))
			var lampe := _sphere(0.3, "lanterne", Vector3(0, 2.85, 0))
			lampe.name = "lampe"
			lampe.material_override = (mat("lanterne") as StandardMaterial3D).duplicate()
			n.add_child(lampe)
			n.add_child(_cylindre(0.0, 0.42, 0.35, "laiton_sombre", Vector3(0, 3.3, 0), 10))
			rotor.position = Vector3(0, 2.85, 0)
			var faisceau := _cylindre(1.6, 0.15, 7.0, "faisceau", Vector3(0, 3.5, 0), 12)
			faisceau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var bras := Node3D.new()
			bras.rotation.z = -PI / 2
			bras.add_child(faisceau)
			rotor.add_child(bras)
			var feu := OmniLight3D.new()
			feu.name = "feu"
			feu.light_color = Color("ffe9a8")
			feu.light_energy = 0.0
			feu.omni_range = 6.0
			n.add_child(feu)
			feu.position = Vector3(0, 3.0, 0)
		"constructeur":
			# Une presse : un socle, deux colonnes et un marteau qui descend.
			n.add_child(_boite(Vector3(0.84, 0.24, 0.8), "laiton_sombre", Vector3(0, 0.12, 0)))
			n.add_child(_boite(Vector3(0.12, 0.8, 0.12), "laiton", Vector3(-0.3, 0.6, 0)))
			n.add_child(_boite(Vector3(0.12, 0.8, 0.12), "laiton", Vector3(0.3, 0.6, 0)))
			n.add_child(_boite(Vector3(0.78, 0.1, 0.2), "laiton", Vector3(0, 1.0, 0)))
			n.add_child(_boite(Vector3(0.4, 0.04, 0.4), "turquoise", Vector3(0, 0.26, 0)))
			rotor.position = Vector3(0, 0.62, 0)
			rotor.add_child(_boite(Vector3(0.44, 0.16, 0.36), "pierre"))
		"fusionneur":
			# Un entonnoir de laiton : trois bouches, une sortie.
			n.add_child(_cylindre(0.34, 0.26, 0.2, "laiton_sombre", Vector3(0, 0.1, 0), 8))
			n.add_child(_cylindre(0.32, 0.12, 0.26, "laiton", Vector3(0, 0.33, 0), 8))
			rotor.position = Vector3(0, 0.5, 0)
			rotor.add_child(_sphere(0.1, "turquoise"))
		"passerelle":
			# Deux rubans qui se croisent, l'un passant en arche au-dessus de l'autre.
			n.add_child(_boite(Vector3(0.9, 0.06, 0.26), "turquoise", Vector3(0, 0.05, 0)))
			n.add_child(_boite(Vector3(0.26, 0.06, 0.36), "turquoise", Vector3(0, 0.34, 0)))
			for k in 2:
				var z := -0.32 if k == 0 else 0.32
				var pente := _boite(Vector3(0.26, 0.05, 0.38), "turquoise", Vector3(0, 0.19, z * 1.05))
				pente.rotation.x = 0.75 if k == 0 else -0.75
				n.add_child(pente)
			for k in 4:
				var px := -0.17 if k % 2 == 0 else 0.17
				var pz := -0.12 if k < 2 else 0.12
				n.add_child(_cylindre(0.025, 0.025, 0.32, "laiton", Vector3(px, 0.16, pz), 6))
		"grand_phare":
			# Une tour en ruine dans ses échafaudages : elle monte à chaque phase terminée.
			n.add_child(_cylindre(1.4, 1.5, 0.35, "pierre", Vector3(0, 0.17, 0), 14))
			for k in 4:
				var ang := k * TAU / 4.0 + PI / 4.0
				n.add_child(_cylindre(0.06, 0.06, 3.4, "laiton_sombre", Vector3(cos(ang) * 1.25, 1.7, sin(ang) * 1.25), 6))
			n.add_child(_cylindre(1.3, 1.3, 0.06, "laiton_sombre", Vector3(0, 1.6, 0), 14))
			var tour := Node3D.new()
			tour.name = "tour"
			tour.position = Vector3(0, 0.35, 0)
			tour.add_child(_cylindre(0.7, 1.0, 3.6, "pierre", Vector3(0, 1.8, 0), 14))
			tour.scale = Vector3(1, 0.3, 1)
			n.add_child(tour)
			var lampe := _sphere(0.42, "lanterne", Vector3(0, 1.8, 0))
			lampe.name = "lampe"
			lampe.material_override = (mat("lanterne") as StandardMaterial3D).duplicate()
			n.add_child(lampe)
			var feu := OmniLight3D.new()
			feu.name = "feu"
			feu.light_color = Color("ffe9a8")
			feu.light_energy = 0.6
			feu.omni_range = 9.0
			n.add_child(feu)
			feu.position = Vector3(0, 2.2, 0)
		"coeur":
			n.add_child(_cylindre(0.85, 0.95, 0.25, "pierre", Vector3(0, 0.12, 0), 8))
			for k in 3:
				var ang := k * TAU / 3.0
				n.add_child(_cylindre(0.05, 0.08, 1.1, "laiton", Vector3(cos(ang) * 0.7, 0.6, sin(ang) * 0.7), 6))
			rotor.position = Vector3(0, 1.35, 0)
			var haut_c := _cylindre(0.0, 0.42, 0.75, "turquoise", Vector3(0, 0.37, 0), 6)
			var bas_c := _cylindre(0.42, 0.0, 0.55, "turquoise", Vector3(0, -0.27, 0), 6)
			var m2 := (mat("turquoise") as StandardMaterial3D).duplicate()
			haut_c.material_override = m2
			bas_c.material_override = m2
			rotor.add_child(haut_c)
			rotor.add_child(bas_c)
	if rotor.get_child_count() > 0:
		n.add_child(rotor)
	# La flèche de sortie : on voit toujours où va ce que la machine produit.
	if type in Simulation.AVEC_SORTIE:
		var fleche := _cylindre(0.0, 0.1, 0.22, "turquoise", Vector3(0.5, 0.12, 0), 4)
		fleche.rotation.z = -PI / 2
		n.add_child(fleche)
	return n


static func angle(dir: int) -> float:
	return -dir * PI / 2.0


func _faire_noeud(b: Dictionary) -> Node3D:
	var n := modele(b.type)
	if b.type == "grand_phare":
		n.position = Vector3(b.c.x + 1.5, y_case(b.c), b.c.y + 1.5)
	elif b.type == "coeur" or b.type == "phare":
		n.position = Vector3(b.c.x + 1.0, y_case(b.c), b.c.y + 1.0)
	else:
		n.position = centre(b.c)
		n.rotation.y = angle(b.dir)
	if not Simulation.fixe(b.type):
		var marque := _sphere(0.09, "bloque", Vector3(0, 1.25, 0))
		marque.name = "marque"
		marque.visible = false
		n.add_child(marque)
	add_child(n)
	return n


# --- Filaments ------------------------------------------------------------------------------------

## Le ruban lumineux de plusieurs filaments ; chaque élément : {c, dir, entree_dir}.
func maillage_filaments(liste: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vide := true
	for f in liste:
		var ctr := centre(f.c) + Vector3(0, 0.035, 0)
		var e := _bord(f.c, f.entree_dir) + Vector3(0, 0.035, 0)
		var s := _bord(f.c, f.dir) + Vector3(0, 0.035, 0)
		# Le niveau du filament (Mk1 à Mk3) passe au shader par la couleur des sommets : vitesse et teinte.
		var col := Color(clampi(int(f.get("niv", 1)), 1, 3) / 3.0, 0, 0)
		_ruban(st, e, ctr, 0.0, 0.5, col)
		_ruban(st, ctr, s, 0.5, 1.0, col)
		var w := LARGEUR_FILAMENT * 0.5
		_ruban(st, ctr - Vector3(w, 0, 0), ctr + Vector3(w, 0, 0), 0.5, 0.5, col)
		vide = false
	if vide:
		return null
	return st.commit()


func _ruban(st: SurfaceTool, a: Vector3, b: Vector3, u0: float, u1: float, col := Color(1.0 / 3.0, 0, 0)) -> void:
	var dirv := (b - a)
	if dirv.length() < 0.001:
		return
	var p := dirv.cross(Vector3.UP).normalized() * LARGEUR_FILAMENT * 0.5
	var pts := [[a + p, Vector2(u0, 0)], [b + p, Vector2(u1, 0)], [b - p, Vector2(u1, 1)],
		[a + p, Vector2(u0, 0)], [b - p, Vector2(u1, 1)], [a - p, Vector2(u0, 1)]]
	for q in pts:
		st.set_normal(Vector3.UP)
		st.set_color(col)
		st.set_uv(q[1])
		st.add_vertex(q[0])


# --- Objets qui circulent -------------------------------------------------------------------------

func _faire_objets() -> void:
	for t in Donnees.OBJETS:
		var forme: Mesh
		match t:
			"cuivre":
				var s := SphereMesh.new()
				s.radius = 0.085
				s.height = 0.15
				s.radial_segments = 8
				s.rings = 4
				forme = s
			"lingot":
				var b := BoxMesh.new()
				b.size = Vector3(0.2, 0.08, 0.11)
				forme = b
			"fer":
				var b := BoxMesh.new()
				b.size = Vector3(0.13, 0.11, 0.13)
				forme = b
			"nacre":
				var sp := SphereMesh.new()
				sp.radius = 0.08
				sp.height = 0.07
				sp.radial_segments = 8
				sp.rings = 3
				forme = sp
			"plaque":
				var b := BoxMesh.new()
				b.size = Vector3(0.22, 0.03, 0.16)
				forme = b
			"circuit":
				var b := BoxMesh.new()
				b.size = Vector3(0.17, 0.04, 0.17)
				forme = b
			"lentille":
				var cy := CylinderMesh.new()
				cy.top_radius = 0.1
				cy.bottom_radius = 0.1
				cy.height = 0.04
				cy.radial_segments = 10
				cy.rings = 1
				forme = cy
			"corail":
				var cy := CylinderMesh.new()
				cy.top_radius = 0.02
				cy.bottom_radius = 0.06
				cy.height = 0.16
				cy.radial_segments = 5
				cy.rings = 1
				forme = cy
			"verre":
				var b := BoxMesh.new()
				b.size = Vector3(0.14, 0.1, 0.14)
				forme = b
			"miroir":
				var cy := CylinderMesh.new()
				cy.top_radius = 0.12
				cy.bottom_radius = 0.12
				cy.height = 0.03
				cy.radial_segments = 12
				cy.rings = 1
				forme = cy
			"lanterne":
				var cy := CylinderMesh.new()
				cy.top_radius = 0.06
				cy.bottom_radius = 0.08
				cy.height = 0.2
				cy.radial_segments = 8
				cy.rings = 1
				forme = cy
			_:
				var tr := TorusMesh.new()
				tr.inner_radius = 0.04
				tr.outer_radius = 0.09
				tr.rings = 12
				tr.ring_segments = 6
				forme = tr
		forme.surface_set_material(0, mat(t))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = forme
		mm.instance_count = 256
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_objets[t] = mmi


# --- Chaque image ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sim == null:
		return
	if sim.version_carte != _version_carte:
		_faire_decor()
	if sim.version != _version:
		_synchroniser()
	_maj_proches()
	_eau.position.y = lerpf(_eau.position.y, sim.eau, minf(1.0, delta * 8.0))
	_mat_terrain.set_shader_parameter("eau", sim.eau)
	_animer(delta)
	_dessiner_objets()
	_mettre_guide(delta)
	# Sous l'eau (première personne) : un brouillard bleu, épais.
	var cam3d := get_viewport().get_camera_3d()
	var dessous := cam3d != null and cam3d.global_position.y < _eau.position.y
	if dessous != _sous_eau:
		_sous_eau = dessous
		_env.fog_light_color = Color("12506a") if dessous else Color("0d1a26")
		_env.fog_density = 0.35 if dessous else 0.012


## Le plafond de la grotte : seulement à la première personne (il cacherait tout en vue de dessus).
func montrer_plafond(oui: bool) -> void:
	if _plafond == null:
		var plan := PlaneMesh.new()
		plan.size = Vector2(sim.larg + 40, sim.haut + 40)
		plan.flip_faces = true
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("141a26")
		m.roughness = 1.0
		plan.material = m
		_plafond = MeshInstance3D.new()
		_plafond.mesh = plan
		_plafond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_plafond)
	_plafond.position = Vector3(sim.larg * 0.5, 4.6, sim.haut * 0.5)
	_plafond.visible = oui
	if _mat_terrain:
		_mat_terrain.set_shader_parameter("personne", 1.0 if oui else 0.0)
	_personne = oui
	if _soleil:
		_soleil.light_energy = 0.3 if oui else 0.55      # une grotte, vue de l'intérieur, est plus sombre


## La flèche-guide : une pointe lumineuse qui flotte au-dessus de l'endroit utile pour l'objectif en cours.
func _mettre_guide(delta: float) -> void:
	if _guide == null:
		_guide = Node3D.new()
		var pointe := _cylindre(0.22, 0.0, 0.5, "guide", Vector3(0, 0.25, 0), 6)
		_guide.add_child(pointe)
		_guide.add_child(_cylindre(0.08, 0.08, 0.45, "guide", Vector3(0, 0.72, 0), 6))
		var anneau := _cylindre(0.45, 0.45, 0.02, "guide", Vector3(0, -0.85, 0), 16)
		anneau.name = "anneau"
		_guide.add_child(anneau)
		_guide.visible = false
		add_child(_guide)
	_t_guide += delta
	if _t_guide >= 1.0:
		_t_guide = 0.0
		_guide_case = sim.cible_guide() if guide_actif else Vector2i(-1, -1)
	_guide.visible = _guide_case.x >= 0
	if _guide.visible:
		var t := Time.get_ticks_msec() / 1000.0
		var haut_g := 2.2 if _guide_case == sim.phare_case else 0.0
		var p := centre(_guide_case) if _guide_case != sim.phare_case else Vector3(_guide_case.x + 1.0, y_case(_guide_case), _guide_case.y + 1.0)
		_guide.position = p + Vector3(0, 1.0 + haut_g + sin(t * 3.0) * 0.12, 0)
		_guide.rotation.y += delta * 1.5
		(_guide.get_node("anneau") as Node3D).position.y = -0.85 - haut_g - sin(t * 3.0) * 0.12


func _synchroniser() -> void:
	_version = sim.version
	for id in _noeuds.keys():
		if not sim.batiments.has(id):
			_noeuds[id].queue_free()
			_noeuds.erase(id)
			_proches.erase(id)
	var par_zone := {}
	var par_type := {}
	for id in sim.batiments:
		var b: Dictionary = sim.batiments[id]
		if b.type == "filament":
			var z := Vector2i(b.c.x / ZONE, b.c.y / ZONE)
			if par_zone.has(z):
				par_zone[z].append(b)
			else:
				par_zone[z] = [b]
		elif Simulation.fixe(b.type):
			if not _noeuds.has(id):
				_noeuds[id] = _faire_noeud(b)
		elif par_type.has(b.type):
			par_type[b.type].append(b)
		else:
			par_type[b.type] = [b]
	_fil_zone = par_zone
	_filaments_par_zones(par_zone)
	for t in _cuits.keys():
		if not par_type.has(t) and not _cuits[t].ids.is_empty():
			_cuire(t, [])
	for t in par_type:
		var liste: Array = par_type[t]
		var avant: Array = _cuits[t].ids if _cuits.has(t) else []
		if avant.size() != liste.size() or not _memes_ids(avant, liste):
			_cuire(t, liste)
	_foyer = Vector2(-999, -999)   # les machines proches sont recalculées tout de suite


func _memes_ids(ids: Array, liste: Array) -> bool:
	for i in liste.size():
		if ids[i] != liste[i].id:
			return false
	return true


## Les filaments : un maillage par zone, refait seulement si un filament de la zone a changé.
func _filaments_par_zones(par_zone: Dictionary) -> void:
	for z in _zones_fil.keys():
		if not par_zone.has(z):
			_zones_fil[z].queue_free()
			_zones_fil.erase(z)
			_sig_fil.erase(z)
	for z in par_zone:
		var sig := []
		for f in par_zone[z]:
			sig.append(f.id * 64 + int(f.get("niv", 1)) * 16 + f.dir * 4 + f.entree_dir)
		var e := hash(sig)
		if _sig_fil.get(z, 0) == e and _zones_fil.has(z):
			continue
		_sig_fil[z] = e
		if not _zones_fil.has(z):
			var mi := MeshInstance3D.new()
			mi.material_override = _mat_filament
			add_child(mi)
			_zones_fil[z] = mi
		_zones_fil[z].mesh = maillage_filaments(par_zone[z])


## Les pièces d'un modèle (maillage, matière, place dans le modèle), pour les MultiMesh.
func _pieces(n: Node3D, base: Transform3D, res: Array) -> void:
	for enfant in n.get_children():
		if not (enfant is Node3D) or enfant.name == "marque":
			continue
		var x := base * (enfant as Node3D).transform
		if enfant is MeshInstance3D:
			var mi := enfant as MeshInstance3D
			res.append([mi.mesh, mi.material_override, x])
		_pieces(enfant, x, res)


## Redessine toutes les machines d'une sorte, en une fois.
func _cuire(type: String, liste: Array) -> void:
	if not _cuits.has(type):
		var m := modele(type)
		var res := []
		_pieces(m, Transform3D.IDENTITY, res)
		m.free()
		var pieces := []
		for p in res:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = p[0]
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = p[1]
			add_child(mmi)
			pieces.append([mmi, p[2]])
		_cuits[type] = {"pieces": pieces, "ids": [], "pos": {}}
	var c: Dictionary = _cuits[type]
	c.ids = []
	c.pos = {}
	var bases := []
	for i in liste.size():
		var b: Dictionary = liste[i]
		c.ids.append(b.id)
		c.pos[b.id] = i
		bases.append(_place(b) if not _proches.has(b.id) else CACHE)
	for piece in c.pieces:
		var mm := (piece[0] as MultiMeshInstance3D).multimesh
		var local: Transform3D = piece[1]
		var buf := PackedFloat32Array()
		buf.resize(liste.size() * 12)
		for i in liste.size():
			var x: Transform3D = bases[i] * local
			var k := i * 12
			buf[k] = x.basis.x.x; buf[k + 1] = x.basis.y.x; buf[k + 2] = x.basis.z.x; buf[k + 3] = x.origin.x
			buf[k + 4] = x.basis.x.y; buf[k + 5] = x.basis.y.y; buf[k + 6] = x.basis.z.y; buf[k + 7] = x.origin.y
			buf[k + 8] = x.basis.x.z; buf[k + 9] = x.basis.y.z; buf[k + 10] = x.basis.z.z; buf[k + 11] = x.origin.z
		mm.instance_count = liste.size()
		if liste.size() > 0:
			mm.buffer = buf


const CACHE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -50, 0))


func _place(b: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, angle(b.dir)), centre(b.c))


## Une machine passe de « dessinée avec les autres » à « modèle animé », ou l'inverse.
func _montrer_proche(b: Dictionary, proche: bool) -> void:
	var c: Dictionary = _cuits.get(b.type, {})
	if c.is_empty() or not c.pos.has(b.id):
		return
	var i: int = c.pos[b.id]
	var base := CACHE if proche else _place(b)
	for piece in c.pieces:
		(piece[0] as MultiMeshInstance3D).multimesh.set_instance_transform(i, base * piece[1] if not proche else CACHE)
	if proche:
		_proches[b.id] = true
		if not _noeuds.has(b.id):
			_noeuds[b.id] = _faire_noeud(b)
	else:
		_proches.erase(b.id)
		if _noeuds.has(b.id):
			_noeuds[b.id].queue_free()
			_noeuds.erase(b.id)


## Le point qu'on regarde : devant l'explorateur, ou le centre de la vue de dessus.
func foyer() -> Vector2:
	var cam3d := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam3d == null:
		return Vector2(sim.larg * 0.5, sim.haut * 0.5)
	var o := cam3d.global_position
	var f := -cam3d.global_transform.basis.z
	if f.y < -0.35 and o.y > 0.5:
		var t := (o.y - 0.5) / -f.y
		var p := o + f * t
		return Vector2(p.x, p.z)
	var plat := Vector2(f.x, f.z).normalized() * 5.0
	return Vector2(o.x, o.z) + plat


## Quand le regard s'est déplacé de 3 cases, les machines proches sont recalculées.
func _maj_proches() -> void:
	var fy := foyer()
	if fy.distance_to(_foyer) < 3.0:
		return
	_foyer = fy
	var r2 := RAYON_DETAIL * RAYON_DETAIL
	var voulu := {}
	for t in _cuits:
		for id in _cuits[t].ids:
			var b: Dictionary = sim.batiments.get(id, {})
			if not b.is_empty() and (Vector2(b.c) + Vector2(0.5, 0.5)).distance_squared_to(fy) < r2:
				voulu[id] = true
	for id in _proches.keys():
		if not voulu.has(id):
			var b: Dictionary = sim.batiments.get(id, {})
			if b.is_empty():
				_proches.erase(id)
			else:
				_montrer_proche(b, false)
	for id in voulu:
		if not _proches.has(id):
			_montrer_proche(sim.batiments[id], true)


func _animer(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for id in _noeuds:
		if not sim.batiments.has(id):
			continue
		var b: Dictionary = sim.batiments[id]
		var n: Node3D = _noeuds[id]
		var marche: bool = b.etat == "marche"
		var rotor := n.get_node_or_null("rotor") as Node3D
		match b.type:
			"foreuse":
				if marche:
					rotor.rotation.y += delta * 9.0
					rotor.position.y = 0.5 + sin(t * 18.0) * 0.02
			"bobineuse":
				if marche:
					rotor.rotation.z -= delta * 6.0
			"assembleur":
				if marche:
					rotor.rotation.y += delta * 3.0
					rotor.position.y = 0.5 + absf(sin(t * 5.0)) * 0.06
			"repartiteur":
				if marche:
					rotor.rotation.y += delta * 4.0
			"constructeur":
				rotor.position.y = 0.62 + (absf(sin(t * 4.0)) * 0.22 if marche else 0.22)
			"fusionneur":
				rotor.position.y = 0.5 + (sin(t * 6.0) * 0.04 if marche else 0.0)
			"nasse":
				rotor.position.y = sin(t * 2.0) * 0.03 if marche else 0.0
			"quai":
				# La bouée saute à chaque colis envoyé (b.progres passe à 1), puis redescend doucement.
				var p := float(b.progres)
				rotor.position.y = 0.3 + p * 0.25 + sin(t * 2.0) * 0.015
				b.progres = maxf(0.0, p - delta * 0.8)
			"moulin":
				rotor.rotation.z -= delta * float(b.progres) * 0.8
			"four":
				var chapeau := n.get_node("chapeau") as MeshInstance3D
				var m := chapeau.material_override as StandardMaterial3D
				var cible := 2.2 + sin(t * 6.0) * 0.6 if marche else 0.15
				m.emission_energy_multiplier = lerpf(m.emission_energy_multiplier, cible, minf(1.0, delta * 5.0))
				var g := 1.0 + (sin(t * 4.0) * 0.05 if marche else 0.0)
				chapeau.scale = Vector3(g, 1.0 / g, g)
			"phare":
				# Chaque étape : plus de lumière, un faisceau plus long et plus rapide.
				var etape := sim.etape_phare()
				var feu := n.get_node("feu") as OmniLight3D
				feu.light_energy = lerpf(feu.light_energy, etape * 1.1 + float(b.progres) * 2.0, minf(1.0, delta * 3.0))
				feu.omni_range = 6.0 + etape * 3.5
				rotor.visible = etape >= 2
				rotor.rotation.y += delta * (0.4 + etape * 0.15)
				rotor.scale = Vector3.ONE * (0.6 + etape * 0.12)
				var lm := (n.get_node("lampe") as MeshInstance3D).material_override as StandardMaterial3D
				lm.emission_energy_multiplier = 0.3 + etape * 1.0 + sin(t * 2.0) * 0.1
				b.progres = maxf(0.0, float(b.progres) - delta)
			"grand_phare":
				# La tour monte d'un huitième à chaque phase ; la lanterne brille à chaque pièce apportée.
				var tour := n.get_node("tour") as Node3D
				var cible_h := 0.3 + 0.7 * minf(1.0, sim.phase / 8.0)
				tour.scale.y = lerpf(tour.scale.y, cible_h, minf(1.0, delta * 1.5))
				var haut_t := 0.35 + 3.6 * tour.scale.y
				var lampe := n.get_node("lampe") as MeshInstance3D
				lampe.position.y = haut_t + 0.3
				var feu2 := n.get_node("feu") as OmniLight3D
				feu2.position.y = haut_t + 0.5
				feu2.light_energy = lerpf(feu2.light_energy, 0.6 + sim.phase * 1.0 + float(b.progres) * 1.5, minf(1.0, delta * 3.0))
				var lm2 := lampe.material_override as StandardMaterial3D
				lm2.emission_energy_multiplier = 0.4 + sim.phase * 0.8 + float(b.progres) * 2.0 + sin(t * 1.5) * 0.1
				b.progres = maxf(0.0, float(b.progres) - delta)
			"coeur":
				rotor.rotation.y += delta * 0.6
				rotor.position.y = 1.35 + sin(t * 1.3) * 0.08
				var m2 := (rotor.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D
				if float(b.progres) > 0.0:
					m2.emission_energy_multiplier = 5.0
					b.progres = 0.0
				m2.emission_energy_multiplier = lerpf(m2.emission_energy_multiplier, 2.2, minf(1.0, delta * 3.0))
		var marque := n.get_node_or_null("marque") as MeshInstance3D
		if marque:
			var e: String = b.etat
			var probleme := e in ["noye", "energie", "bloque", "plein"]
			marque.visible = probleme
			if probleme:
				marque.material_override = mat("bloque" if e == "plein" else e)
				marque.position.y = 1.25 + sin(t * 3.0) * 0.06


## Les objets en route : seulement dans les zones proches de ce qu'on regarde (les autres sont trop loin pour
## qu'on les distingue, et les dessiner tous ralentirait les très grandes usines).
func _dessiner_objets() -> void:
	var compte := {}
	for t in _objets:
		compte[t] = 0
	var fy := foyer()
	var rayon := rayon_objets()
	var z0 := Vector2i(int((fy.x - rayon) / ZONE), int((fy.y - rayon) / ZONE))
	var z1 := Vector2i(int((fy.x + rayon) / ZONE), int((fy.y + rayon) / ZONE))
	var t_pas := sim._tic - 1 + alpha
	for zy in range(z0.y, z1.y + 1):
		for zx in range(z0.x, z1.x + 1):
			for f in _fil_zone.get(Vector2i(zx, zy), []):
				if f.objets.is_empty():
					continue
				var g: Array = _forme(f)
				var positions := sim.positions(f, t_pas)
				for j in positions.size():
					var o: Dictionary = f.objets[j]
					var mmi: MultiMeshInstance3D = _objets.get(o.t)
					if mmi == null:
						continue
					var i: int = compte[o.t]
					var mm := mmi.multimesh
					if i >= mm.instance_count:
						var avant := mm.instance_count
						var garde := []
						for k in avant:
							garde.append(mm.get_instance_transform(k))
						mm.instance_count = avant * 2
						for k in avant:
							mm.set_instance_transform(k, garde[k])
					var pos := maxf(positions[j], -0.2)
					var p: Vector3 = (g[0] as Vector3).lerp(g[1], pos * 2.0) if pos < 0.5 else (g[1] as Vector3).lerp(g[2], (pos - 0.5) * 2.0)
					mm.set_instance_transform(i, Transform3D(g[4] if o.t == "fil" else g[3], p))
					compte[o.t] = i + 1
	for t in _objets:
		(_objets[t] as MultiMeshInstance3D).multimesh.visible_instance_count = compte[t]


## Jusqu'où on dessine les objets en route : plus loin en vue de dessus quand la caméra est haute.
func rayon_objets() -> float:
	var cam3d := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam3d == null:
		return 30.0
	return clampf(cam3d.global_position.y * 1.8, 30.0, 70.0)


## La forme d'un filament, gardée tant qu'il ne change pas : entrée, centre, sortie (un peu au-dessus), orientations.
func _forme(f: Dictionary) -> Array:
	var cle: int = f.dir * 4 + f.entree_dir
	var g: Array = f.get("_forme", [])
	if g.is_empty() or g[5] != cle:
		var haut := Vector3(0, 0.12, 0)
		var basis := Basis(Vector3.UP, angle(f.dir))
		g = [_bord(f.c, f.entree_dir) + haut, centre(f.c) + haut, _bord(f.c, f.dir) + haut, basis,
			basis * Basis(Vector3.RIGHT, PI / 2), cle]
		f["_forme"] = g
	return g
