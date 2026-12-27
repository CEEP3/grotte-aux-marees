## La caméra, en deux modes (touche Tab) :
## - « personne » (par défaut) : on marche dans la grotte, à la première personne, comme dans Satisfactory.
##   ZQSD / WASD pour marcher, Maj pour courir, Espace pour sauter (et remonter dans l'eau), souris pour regarder,
##   Alt pour montrer la souris (cliquer la barre d'outils). On vise au centre de l'écran pour construire.
## - « dessus » : la vue de dessus inclinée, pour planifier. ZQSD / WASD ou flèches, A/E pour tourner,
##   molette = zoom, clic du milieu glissé = déplacer, clic droit glissé = tourner.
class_name CameraGrotte
extends Node3D

const HAUTEUR_YEUX := 0.62        ## l'explorateur est petit : les machines sont à sa taille
const RAYON := 0.18
const MARCHE := 2.6               ## cases par seconde
const COURSE := 4.6
const NAGE := 1.6
const SAUT := 3.4
const GRAVITE := 9.0
const MARCHE_AUTO := 0.56         ## on monte une marche (un étage de la grotte) sans sauter
const PORTEE := 7.0               ## jusqu'où on peut construire en visant

var mode := "personne"
var cible := Vector3.ZERO          ## vue de dessus : le point regardé ; première personne : là où on se tient
var angle := deg_to_rad(-20.0)
var angle_cible := deg_to_rad(-20.0)
var inclinaison := deg_to_rad(56.0)
var distance := 15.0
var distance_cible := 15.0
var limites := Rect2(0, 0, 34, 22)
var camera: Camera3D
var sim: Simulation
var monde: Monde
## Rend vrai quand un panneau a besoin de la souris (menu, compte…) : on la libère alors.
var ui_bloque: Callable

var pieds := Vector3(17.5, 0.5, 9.5)
var lacet := 0.0                   ## où l'on regarde, à gauche ou à droite
var tangage := -0.25               ## en haut ou en bas
var vitesse_y := 0.0
var au_sol := false
var dans_eau := false

var _glisse_milieu := false
var _glisse_droit := false
var _droit_bouge := 0.0
var _derniere_cible := Vector3.ZERO


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 45.0
	camera.near = 0.05
	camera.far = 200.0
	add_child(camera)
	camera.make_current()
	changer_mode(mode)


## Vrai si le dernier clic droit a servi à tourner (et ne doit donc pas annuler l'outil).
func clic_droit_a_tourne() -> bool:
	return mode == "dessus" and _droit_bouge > 6.0


func changer_mode(m: String) -> void:
	mode = m
	if mode == "personne":
		camera.fov = 75.0
		if sim:
			pieds = Vector3(cible.x, sol(Vector2(cible.x, cible.z)), cible.z)
			_sortir_des_murs()
		vitesse_y = 0.0
	else:
		camera.fov = 45.0
		if sim:
			cible = Vector3(pieds.x, 0.5, pieds.z)
			angle = lacet
			angle_cible = lacet
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_placer(1.0)
	_derniere_cible = cible
	if monde:
		monde.montrer_plafond(mode == "personne")


func basculer() -> void:
	changer_mode("dessus" if mode == "personne" else "personne")


func souris_capturee() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_TAB:
		basculer()
		get_viewport().set_input_as_handled()
		return
	if mode == "personne":
		_entree_personne(event)
	else:
		_entree_dessus(event)


func _entree_personne(event: InputEvent) -> void:
	if event is InputEventMouseMotion and souris_capturee():
		var m := event as InputEventMouseMotion
		lacet -= m.relative.x * 0.0028
		tangage = clampf(tangage - m.relative.y * 0.0028, -1.45, 1.35)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and not souris_capturee() \
			and not Input.is_key_pressed(KEY_ALT) and not _bloque() and DisplayServer.get_name() != "headless":
		# Un clic dans la grotte reprend la souris (le navigateur ne la donne qu'après un clic).
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _entree_dessus(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if e.pressed: distance_cible = maxf(6.0, distance_cible * 0.88)
			MOUSE_BUTTON_WHEEL_DOWN:
				if e.pressed: distance_cible = minf(34.0, distance_cible / 0.88)
			MOUSE_BUTTON_MIDDLE:
				_glisse_milieu = e.pressed
			MOUSE_BUTTON_RIGHT:
				_glisse_droit = e.pressed
				if e.pressed:
					_droit_bouge = 0.0
	elif event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if _glisse_milieu:
			var k := distance * 0.0016
			cible -= (_droite() * m.relative.x + _avant() * -m.relative.y) * k
		if _glisse_droit:
			_droit_bouge += m.relative.length()
			angle_cible -= m.relative.x * 0.006
			angle = angle_cible
	elif event is InputEventMagnifyGesture:
		distance_cible = clampf(distance_cible / (event as InputEventMagnifyGesture).factor, 6.0, 34.0)
	elif event is InputEventPanGesture:
		cible += (_droite() * (event as InputEventPanGesture).delta.x + _avant() * -(event as InputEventPanGesture).delta.y) * distance * 0.02


func _bloque() -> bool:
	return get_tree().paused or (ui_bloque.is_valid() and bool(ui_bloque.call()))


func _avant() -> Vector3:
	return Vector3(-sin(angle), 0, -cos(angle))


func _droite() -> Vector3:
	return Vector3(cos(angle), 0, -sin(angle))


func _touches() -> Vector2:
	var dep := Vector2.ZERO
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return dep
	if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dep.y += 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dep.y -= 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dep.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dep.x += 1
	return dep


func _process(delta: float) -> void:
	if mode == "personne":
		_process_personne(minf(delta, 0.1))
		return
	var dep := _touches()
	if not Input.is_key_pressed(KEY_CTRL) and not (get_viewport().gui_get_focus_owner() is LineEdit):
		if Input.is_physical_key_pressed(KEY_Q): angle_cible += delta * 1.8
		if Input.is_physical_key_pressed(KEY_E): angle_cible -= delta * 1.8
	if dep != Vector2.ZERO:
		var v := distance * 0.9 * delta * (2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		cible += (_droite() * dep.x + _avant() * dep.y).normalized() * v
	_placer(minf(1.0, delta * 10.0))


func _placer(lissage: float) -> void:
	cible.x = clampf(cible.x, limites.position.x, limites.end.x)
	cible.z = clampf(cible.z, limites.position.y, limites.end.y)
	angle = lerp_angle(angle, angle_cible, lissage)
	distance = lerpf(distance, distance_cible, lissage)
	position = cible
	var dos := Vector3(sin(angle) * cos(inclinaison), sin(inclinaison), cos(angle) * cos(inclinaison))
	camera.position = dos * distance
	camera.look_at_from_position(position + dos * distance, position, Vector3.UP)
	_derniere_cible = cible


# --- La première personne -------------------------------------------------------------------------

## La hauteur du sol sous ce point (la roche compte comme un mur infranchissable).
func sol(p: Vector2) -> float:
	var c := Vector2i(floori(p.x), floori(p.y))
	if sim == null or not sim.dans(c):
		return 99.0
	if sim.h(c) == Simulation.ROCHE:
		return 99.0
	var y := monde.y_case(c) if monde else sim.h(c) * Simulation.NIVEAU
	var b := sim.a(c)
	if not b.is_empty() and b.type != "filament":
		y += 0.9                      # le haut d'une machine : on peut sauter dessus
	return y


## Peut-on se tenir au point p (cercle de rayon RAYON), avec les pieds à la hauteur y ?
func _libre(p: Vector2, y: float) -> bool:
	for d in [Vector2(RAYON, 0), Vector2(-RAYON, 0), Vector2(0, RAYON), Vector2(0, -RAYON), Vector2.ZERO]:
		if sol(p + d) > y + MARCHE_AUTO:
			return false
	return true


func _hauteur_sous(p: Vector2) -> float:
	var y := -INF
	for d in [Vector2(RAYON * 0.7, 0), Vector2(-RAYON * 0.7, 0), Vector2(0, RAYON * 0.7), Vector2(0, -RAYON * 0.7), Vector2.ZERO]:
		y = maxf(y, sol(p + d))
	return y


func _sortir_des_murs() -> void:
	if sim == null:
		return
	var p := Vector2(pieds.x, pieds.z)
	if _libre(p, pieds.y):
		return
	for r in range(1, 12):
		for k in 16:
			var q := p + Vector2.from_angle(k * TAU / 16.0) * r * 0.5
			var y := _hauteur_sous(q)
			if y < 50.0 and _libre(q, y):
				pieds = Vector3(q.x, y, q.y)
				return


func _process_personne(delta: float) -> void:
	if sim == null:
		return
	# Quelqu'un a déplacé la caméra (mini-carte, bouton « Voir ») : on y va.
	if cible.distance_to(_derniere_cible) > 0.01:
		pieds = Vector3(cible.x, _hauteur_sous(Vector2(cible.x, cible.z)), cible.z)
		_sortir_des_murs()
	# La souris : libre quand un panneau est ouvert ou quand on tient Alt.
	if souris_capturee() and (_bloque() or Input.is_key_pressed(KEY_ALT)):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var dep := _touches()
	var avant := Vector2(-sin(lacet), -cos(lacet))
	var droite := Vector2(cos(lacet), -sin(lacet))
	dans_eau = sim.eau > pieds.y + 0.35
	var v := NAGE if dans_eau else (COURSE if Input.is_key_pressed(KEY_SHIFT) else MARCHE)
	var mouvement := Vector2.ZERO
	if dep != Vector2.ZERO:
		mouvement = (droite * dep.x + avant * dep.y).normalized() * v * delta
	var p := Vector2(pieds.x, pieds.z)
	# On glisse le long des murs : d'abord en x, puis en z.
	for axe in [Vector2(mouvement.x, 0), Vector2(0, mouvement.y)]:
		if axe != Vector2.ZERO and _libre(p + axe, pieds.y):
			p += axe
	var sous := _hauteur_sous(p)
	var saute := Input.is_key_pressed(KEY_SPACE) and not (get_viewport().gui_get_focus_owner() is LineEdit)
	if dans_eau:
		vitesse_y = lerpf(vitesse_y, 1.6 if saute else -0.6, minf(1.0, delta * 3.0))
	else:
		if au_sol and saute:
			vitesse_y = SAUT
		vitesse_y -= GRAVITE * delta
	var y := pieds.y + vitesse_y * delta
	au_sol = false
	if y <= sous:
		y = sous                       # on se pose (ou on monte la marche)
		if vitesse_y < 0.0:
			vitesse_y = 0.0
		au_sol = true
	y = minf(y, 3.6)
	pieds = Vector3(p.x, y, p.y)
	position = pieds + Vector3(0, HAUTEUR_YEUX, 0)
	camera.position = Vector3.ZERO
	camera.rotation = Vector3(tangage, lacet, 0)
	cible = Vector3(pieds.x, 0.5, pieds.z)
	_derniere_cible = cible


## La case visée : en vue de dessus, sous la souris ; à la première personne, au centre de l'écran.
func case_sous(souris: Vector2, s: Simulation, m: Monde) -> Vector2i:
	if mode == "personne":
		return _case_visee(s, m)
	var o := camera.project_ray_origin(souris)
	var d := camera.project_ray_normal(souris)
	if absf(d.y) < 0.0001:
		return Vector2i(-1, -1)
	for niveau in [2, 1, 0]:
		var y: float = niveau * Simulation.NIVEAU
		var t := (y - o.y) / d.y
		if t < 0:
			continue
		var p := o + d * t
		var c := Vector2i(floori(p.x), floori(p.z))
		if s.dans(c) and s.h(c) == niveau:
			return c
	# Rien trouvé : on vise le plan du bas (mer comprise), pour l'aperçu.
	var t2 := (0.0 - o.y) / d.y
	var p2 := o + d * t2
	var c2 := Vector2i(floori(p2.x), floori(p2.z))
	return c2 if s.dans(c2) else Vector2i(-1, -1)


## On avance le long du regard jusqu'à toucher le sol, une machine ou la roche.
func _case_visee(s: Simulation, m: Monde) -> Vector2i:
	var o := camera.global_position
	var d := -camera.global_transform.basis.z
	var t := 0.0
	while t < PORTEE:
		t += 0.04
		var p := o + d * t
		var c := Vector2i(floori(p.x), floori(p.z))
		if not s.dans(c):
			return Vector2i(-1, -1)
		if s.h(c) == Simulation.ROCHE:
			if p.y < m.y_case(c):
				return Vector2i(-1, -1)
			continue
		var b := s.a(c)
		if not b.is_empty() and b.type != "filament" and p.y < m.y_case(b.c) + 0.9:
			return c
		if p.y <= m.y_case(c):
			return c
	return Vector2i(-1, -1)
