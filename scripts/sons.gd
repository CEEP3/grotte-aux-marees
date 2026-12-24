## Les sons du jeu, tous fabriqués par le code au démarrage (aucun fichier audio) :
## le ressac qui suit la marée, des gouttes, les bruits de construction et une musique de cloches douces.
class_name Sons
extends Node

const FREQ := 22050
const GAMME := [-12, -9, -7, -5, -2, 0, 3, 5, 7, 10, 12]   ## pentatonique, autour du la

var sim: Simulation
var volume := 1.0          ## 0 à 1
var musique := true

var _effets := {}
var _joueurs: Array[AudioStreamPlayer] = []
var _ressac: AudioStreamPlayer
var _cloche: AudioStreamWAV
var _goutte_dans := 2.0
var _note_dans := 4.0
var _ressac_db := -30.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 2412
	_effets["pose"] = _wav(_pose())
	_effets["retrait"] = _wav(_balayage(0.22, 380.0, 120.0, 14.0, 0.5))
	_effets["refus"] = _wav(_refus())
	_effets["clic"] = _wav(_balayage(0.05, 900.0, 900.0, 90.0, 0.35))
	_effets["goutte"] = _wav(_balayage(0.45, 1500.0, 700.0, 22.0, 0.45, 0.12))
	_effets["objectif"] = _wav(_arpege())
	_cloche = _wav(_note_cloche())
	for i in 10:
		var j := AudioStreamPlayer.new()
		add_child(j)
		_joueurs.append(j)
	_ressac = AudioStreamPlayer.new()
	_ressac.stream = _wav(_bruit_de_mer(), true)
	_ressac.volume_db = _ressac_db
	add_child(_ressac)
	_ressac.play()


func jouer(nom: String, hauteur := 1.0, gain_db := 0.0) -> void:
	if volume <= 0.0 or not _effets.has(nom):
		return
	var j := _libre()
	j.stream = _effets[nom]
	j.pitch_scale = hauteur
	j.volume_db = gain_db + linear_to_db(volume)
	j.play()


func _libre() -> AudioStreamPlayer:
	for j in _joueurs:
		if not j.playing:
			return j
	return _joueurs[0]


func _process(delta: float) -> void:
	if sim == null:
		return
	var cible := -40.0
	if volume > 0.0:
		var ph: String = sim.maree().phase
		var base := {"basse": -19.0, "montee": -9.0, "haute": -14.0, "descente": -10.0}
		cible = float(base.get(ph, -16.0)) + linear_to_db(volume)
	_ressac_db = lerpf(_ressac_db, cible, minf(1.0, delta * 0.8))
	_ressac.volume_db = _ressac_db
	if get_tree().paused:
		return
	_goutte_dans -= delta
	if _goutte_dans <= 0.0:
		_goutte_dans = _rng.randf_range(1.5, 6.0)
		jouer("goutte", _rng.randf_range(0.75, 1.35), _rng.randf_range(-16.0, -8.0))
	_note_dans -= delta
	if _note_dans <= 0.0:
		_note_dans = _rng.randf_range(2.5, 6.5)
		if musique and volume > 0.0:
			_note(GAMME[_rng.randi() % GAMME.size()], -15.0)
			if _rng.randf() < 0.3:
				_note(GAMME[_rng.randi() % GAMME.size()] - 12, -18.0)


func _note(demi_tons: int, gain_db: float) -> void:
	var j := _libre()
	j.stream = _cloche
	j.pitch_scale = pow(2.0, demi_tons / 12.0)
	j.volume_db = gain_db + linear_to_db(volume)
	j.play()


# --- Fabrication des sons -------------------------------------------------------------------------

func _wav(echantillons: PackedFloat32Array, boucle := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(echantillons.size() * 2)
	for i in echantillons.size():
		data.encode_s16(i * 2, int(clampf(echantillons[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = FREQ
	w.stereo = false
	w.data = data
	if boucle:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = echantillons.size()
	return w


## Une note qui glisse de f0 à f1 et s'éteint (decroit : vitesse d'extinction ; echo : retard d'un écho, 0 = aucun).
func _balayage(duree: float, f0: float, f1: float, decroit: float, force: float, echo := 0.0) -> PackedFloat32Array:
	var n := int(duree * FREQ)
	var res := PackedFloat32Array()
	res.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / FREQ
		var f := lerpf(f0, f1, minf(1.0, t / (duree * 0.4)))
		phase += TAU * f / FREQ
		res[i] = sin(phase) * exp(-t * decroit) * force * minf(1.0, t * 400.0)
	if echo > 0.0:
		var d := int(echo * FREQ)
		for i in range(n - 1, d - 1, -1):
			res[i] += res[i - d] * 0.35
	return res


func _pose() -> PackedFloat32Array:
	var n := int(0.18 * FREQ)
	var res := PackedFloat32Array()
	res.resize(n)
	for i in n:
		var t := float(i) / FREQ
		res[i] = sin(TAU * 170.0 * t) * exp(-t * 25.0) * 0.6 + sin(TAU * 510.0 * t) * exp(-t * 40.0) * 0.15 \
			+ _rng.randf_range(-1.0, 1.0) * exp(-t * 70.0) * 0.18
	return res


func _refus() -> PackedFloat32Array:
	var n := int(0.24 * FREQ)
	var res := PackedFloat32Array()
	res.resize(n)
	for i in n:
		var t := float(i) / FREQ
		var actif := 1.0 if t < 0.09 or (t > 0.13 and t < 0.22) else 0.0
		res[i] = signf(sin(TAU * 150.0 * t)) * 0.16 * actif * exp(-fmod(t, 0.13) * 10.0)
	return res


func _cloche_a(res: PackedFloat32Array, debut: float, f: float, force: float, decroit: float) -> void:
	var partiels := [[1.0, 1.0], [2.0, 0.35], [3.0, 0.12], [4.2, 0.06]]
	var i0 := int(debut * FREQ)
	for i in range(i0, res.size()):
		var t := float(i - i0) / FREQ
		var v := 0.0
		for p in partiels:
			v += sin(TAU * f * p[0] * t) * p[1] * exp(-t * decroit * p[0])
		res[i] += v * force * minf(1.0, t * 200.0)


func _arpege() -> PackedFloat32Array:
	var res := PackedFloat32Array()
	res.resize(int(1.3 * FREQ))
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for k in notes.size():
		_cloche_a(res, k * 0.11, notes[k], 0.22, 3.5)
	return res


func _note_cloche() -> PackedFloat32Array:
	var res := PackedFloat32Array()
	res.resize(int(3.5 * FREQ))
	_cloche_a(res, 0.0, 440.0, 0.3, 1.2)
	return res


## Le ressac : un bruit grave qui respire en vagues, qui boucle sans coupure (fondu entre la fin et le début).
func _bruit_de_mer() -> PackedFloat32Array:
	var duree := 6.0
	var fondu := 0.6
	var n := int((duree + fondu) * FREQ)
	var brut := PackedFloat32Array()
	brut.resize(n)
	var b := 0.0
	var c := 0.0
	for i in n:
		b = (b + 0.02 * _rng.randf_range(-1.0, 1.0)) / 1.02
		c += (b - c) * 0.08
		var t := float(i) / FREQ
		var vague := 0.55 + 0.3 * sin(TAU * t / 6.0) + 0.15 * sin(TAU * t / 2.0 + 1.0)
		brut[i] = c * 9.0 * vague
	var m := int(duree * FREQ)
	var f := int(fondu * FREQ)
	var res := PackedFloat32Array()
	res.resize(m)
	for i in m:
		res[i] = brut[i]
	for i in f:
		var k := float(i) / f
		res[i] = brut[m + i] * (1.0 - k) + brut[i] * k
	return res
