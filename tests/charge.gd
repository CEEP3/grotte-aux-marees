## L'essai de charge : une usine de 3 000 machines (1 000 chaînes foreuse → four → coffre) et 10 000 filaments.
## Il mesure le temps d'un pas de simulation.   godot --headless -s tests/charge.gd
extends SceneTree

const LIGNES := 25
const COLONNES := 40


static func usine() -> Simulation:
	var lignes := []
	var w := COLONNES * 14 + 2
	for y in LIGNES * 2 + 2:
		var l := ""
		for x in w:
			l += "1"
		lignes.append(l)
	for r in LIGNES:
		for k in COLONNES:
			var y := 1 + r * 2
			var x0 := 1 + k * 14
			var l: String = lignes[y]
			lignes[y] = l.substr(0, x0) + "C" + l.substr(x0 + 1)
	var s := Simulation.new(false)
	s.charger_carte(lignes, [], false)
	s.energie_max = 1e12
	s.energie = 1e12
	for r in LIGNES:
		for k in COLONNES:
			var y := 1 + r * 2
			var x := 1 + k * 14
			s._ajouter("foreuse", Vector2i(x, y), 0)
			for i in 5:
				s._ajouter("filament", Vector2i(x + 1 + i, y), 0)
			s._ajouter("four", Vector2i(x + 6, y), 0)
			for i in 5:
				s._ajouter("filament", Vector2i(x + 7 + i, y), 0)
			s._ajouter("coffre", Vector2i(x + 12, y), 0)
	return s


func _init() -> void:
	var t0 := Time.get_ticks_usec()
	var s := usine()
	print("usine construite en %d ms : %d bâtiments" % [(Time.get_ticks_usec() - t0) / 1000, s.batiments.size()])
	s.avancer(30.0)   # l'usine se remplit
	var n := 200
	t0 = Time.get_ticks_usec()
	for i in n:
		s.pas()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
	var lingots := 0
	for b in s.batiments.values():
		if b.type == "coffre":
			lingots += b.sortie.size()
	print("un pas : %.2f ms, soit %.0f ms de calcul par seconde de jeu (%.0f %% d'un processeur à vitesse ×1), %d lingots dans les coffres" % [ms, ms / Simulation.PAS, ms / Simulation.PAS / 10.0, lingots])
	t0 = Time.get_ticks_usec()
	var d := s.vers_dict()
	var texte := JSON.stringify(d)
	print("sauvegarde : %d Ko en %d ms" % [texte.length() / 1024, (Time.get_ticks_usec() - t0) / 1000])
	quit(0)
