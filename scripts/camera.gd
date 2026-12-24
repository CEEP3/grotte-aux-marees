## La caméra vue de dessus inclinée.
## Clavier : ZQSD / WASD ou flèches pour se déplacer, A/E (Q/E en QWERTY) pour tourner.
## Souris : molette = zoom, clic du milieu glissé = déplacer, clic droit glissé = tourner.
class_name CameraGrotte
extends Node3D

var cible := Vector3.ZERO
var angle := deg_to_rad(-20.0)
var angle_cible := deg_to_rad(-20.0)
var inclinaison := deg_to_rad(56.0)
var distance := 15.0
var distance_cible := 15.0
var limites := Rect2(0, 0, 34, 22)
var camera: Camera3D

var _glisse_milieu := false
var _glisse_droit := false
var _droit_bouge := 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 45.0
	camera.near = 0.1
	camera.far = 200.0
	add_child(camera)
	camera.make_current()
	_placer(1.0)


## Vrai si le dernier clic droit a servi à tourner (et ne doit donc pas annuler l'outil).
func clic_droit_a_tourne() -> bool:
	return _droit_bouge > 6.0


func _unhandled_input(event: InputEvent) -> void:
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


func _avant() -> Vector3:
	return Vector3(-sin(angle), 0, -cos(angle))


func _droite() -> Vector3:
	return Vector3(cos(angle), 0, -sin(angle))


func _process(delta: float) -> void:
	var dep := Vector2.ZERO
	var focus := get_viewport().gui_get_focus_owner()
	if not (focus is LineEdit):
		if Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dep.y += 1
		if Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dep.y -= 1
		if Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dep.x -= 1
		if Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dep.x += 1
		if not Input.is_key_pressed(KEY_CTRL):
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


## La case visée par la souris (en tenant compte des étages de la grotte), ou (-1, -1).
func case_sous(souris: Vector2, sim: Simulation, monde: Monde) -> Vector2i:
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
		if sim.dans(c) and sim.h(c) == niveau:
			return c
	# Rien trouvé : on vise le plan du bas (mer comprise), pour l'aperçu.
	var t2 := (0.0 - o.y) / d.y
	var p2 := o + d * t2
	var c2 := Vector2i(floori(p2.x), floori(p2.z))
	return c2 if sim.dans(c2) else Vector2i(-1, -1)
