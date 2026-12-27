## Le lot 2 du Grand chantier, sans écran : pureté, filaments Mk2 et Mk3, fusionneur, passerelle, phases 2 et 3.
##   godot --headless -s tests/chantier2.gd
extends SceneTree

var echecs := 0


func dit(ok: bool, t: String) -> void:
	print("%s %s" % ["OK" if ok else "ÉCHEC", t])
	if not ok:
		echecs += 1


func _init() -> void:
	purete()
	filaments()
	amelioration()
	fusionneur()
	passerelle()
	constructeur()
	phases()
	sauvegarde()
	print("Résultat : %s" % ("tout est bon" if echecs == 0 else "%d échec(s)" % echecs))
	quit(1 if echecs > 0 else 0)


## Une ligne droite vers l'est : un coffre plein, n filaments, un coffre d'arrivée.
func ligne(s: Simulation, y: int, n: int, objets: Array) -> Array:
	var c0 := Vector2i(8, y)
	var depart := s._ajouter("coffre", c0, 0)
	var fils := []
	for i in n:
		fils.append(s._ajouter("filament", c0 + Vector2i(1 + i, 0), 0))
	var arrivee := s._ajouter("coffre", c0 + Vector2i(n + 1, 0), 0)
	s.batiments[depart].sortie = objets.duplicate()
	return [depart, fils, arrivee]


func purete() -> void:
	var s := Simulation.new(true, "chantier")
	var loin := {1: [], 2: [], 3: []}
	var pur := Vector2i(-1, -1)
	var normal := Vector2i(-1, -1)
	for y in s.haut:
		for x in s.larg:
			var c := Vector2i(x, y)
			var k := s.sorte_gisement(c)
			if k == 0:
				continue
			var p := s.purete_de(c)
			loin[p].append((Vector2(c) - Vector2(s.grand_phare_case)).length())
			if k <= 2 and not s.cases.has(c) and p == 3 and pur.x < 0:
				pur = c
	for y in s.haut:
		for x in s.larg:
			var c := Vector2i(x, y)
			if pur.x >= 0 and s.sorte_gisement(c) == s.sorte_gisement(pur) and s.h(c) == s.h(pur) and s.purete_de(c) == 2 and not s.cases.has(c):
				normal = c
	var moy := func(a: Array) -> float: return a.reduce(func(x, v): return x + v, 0.0) / maxf(a.size(), 1)
	dit(loin[1].size() > 0 and loin[3].size() > 0, "il y a des gisements pauvres (%d) et purs (%d)" % [loin[1].size(), loin[3].size()])
	dit(moy.call(loin[3]) > moy.call(loin[1]) + 10.0, "les purs sont loin du phare (%.0f cases), les pauvres tout près (%.0f)" % [moy.call(loin[3]), moy.call(loin[1])])
	var g := Simulation.new()
	var tout_normal := true
	for i in g.purete.size():
		tout_normal = tout_normal and g.purete[i] == 2
	dit(tout_normal, "dans la grotte aux marées, tous les gisements restent normaux")
	var f_pur: Dictionary = s.batiments[s._ajouter("foreuse", pur, 0)]
	var f_normal: Dictionary = s.batiments[s._ajouter("foreuse", normal, 0)]
	dit(pur.x >= 0 and is_equal_approx(s.duree(f_normal), 2.0 * s.duree(f_pur)), "une foreuse va 2 fois plus vite sur un gisement pur (%.1f s contre %.1f s)" % [s.duree(f_pur), s.duree(f_normal)])
	s.objectif = Donnees.OBJECTIFS_CHANTIER.find_custom(func(o): return o.has("pur"))
	var avant := s.objectif
	s.pas()
	dit(s.objectif == avant + 1, "objectif « gisement pur » atteint")


func filaments() -> void:
	var arrives := []
	for niv in [1, 2, 3]:
		var s := Simulation.new()
		var l := ligne(s, 10, 6, ["cuivre"].map(func(_t): return "cuivre") + Array(range(39)).map(func(_i): return "cuivre"))
		for id in l[1]:
			s.batiments[id].niv = niv
		s.avancer(6.0)
		arrives.append(s.batiments[l[2]].sortie.size())
	dit(arrives[1] > arrives[0] * 1.6 and arrives[2] > arrives[0] * 2.3, "Mk1, Mk2 et Mk3 : %s objets arrivés en 6 s" % str(arrives))
	var s := Simulation.new()
	dit(s.niveau_filament() == 1, "au début, on pose des filaments Mk1")
	s.debloque.append("filament2")
	var id := s.placer("filament", Vector2i(10, 10), 0)
	dit(s.niveau_filament() == 2 and int(s.batiments[id].niv) == 2, "avec le jalon Filaments Mk2, le filament posé est Mk2")
	s.debloque.append("filament3")
	dit(s.niveau_filament() == 3, "puis Mk3")


func amelioration() -> void:
	var s := Simulation.new()
	var l := ligne(s, 10, 8, Array(range(30)).map(func(_i): return "cuivre"))
	s.avancer(2.0)
	var en_route := 0
	for id in l[1]:
		en_route += s.batiments[id].objets.size()
	var pos_avant := s.positions(s.batiments[l[1][3]], s._tic)
	for id in l[1]:
		s.ameliorer(id, 3)
	var pos_apres := s.positions(s.batiments[l[1][3]], s._tic)
	var en_route2 := 0
	for id in l[1]:
		en_route2 += s.batiments[id].objets.size()
	dit(en_route > 0 and en_route == en_route2 and pos_avant == pos_apres, "améliorer une ligne garde les objets à leur place (%d en route)" % en_route)
	dit(not s.ameliorer(l[1][0], 3), "améliorer deux fois au même niveau ne fait rien")
	s.avancer(30.0)
	var total: int = s.batiments[l[2]].sortie.size()
	for id in l[1]:
		total += s.batiments[id].objets.size()
	dit(total == 30, "aucun objet perdu ni en double (%d sur 30)" % total)


func fusionneur() -> void:
	var s := Simulation.new()
	var c := Vector2i(12, 10)
	var nord := s._ajouter("coffre", c + Vector2i(0, -1), 1)
	var sud := s._ajouter("coffre", c + Vector2i(0, 1), 3)
	s._ajouter("fusionneur", c, 0)
	var fin := s._ajouter("coffre", c + Vector2i(1, 0), 0)
	s.batiments[nord].sortie = Array(range(20)).map(func(_i): return "cuivre")
	s.batiments[sud].sortie = Array(range(20)).map(func(_i): return "fer")
	s.avancer(1.5)
	var sortie: Array = s.batiments[fin].sortie
	var a := sortie.count("cuivre")
	var b := sortie.count("fer")
	dit(a >= 3 and absi(a - b) <= 1, "le fusionneur prend chacun son tour (%d cuivres, %d fers)" % [a, b])
	dit(not s.accepte(s.a(c), "cuivre", c + Vector2i(1, 0)), "rien n'entre par sa sortie")
	s.avancer(10.0)
	dit(s.batiments[fin].sortie.size() == 40, "tout finit par passer (%d sur 40)" % s.batiments[fin].sortie.size())


func passerelle() -> void:
	var s := Simulation.new()
	var c := Vector2i(12, 10)
	var ouest := s._ajouter("coffre", c + Vector2i(-1, 0), 0)
	var nord := s._ajouter("coffre", c + Vector2i(0, -1), 1)
	s._ajouter("passerelle", c, 0)
	var est := s._ajouter("coffre", c + Vector2i(1, 0), 0)
	var sud := s._ajouter("coffre", c + Vector2i(0, 1), 1)
	s.batiments[ouest].sortie = Array(range(8)).map(func(_i): return "cuivre")
	s.batiments[nord].sortie = Array(range(8)).map(func(_i): return "fer")
	s.avancer(5.0)
	var e: Array = s.batiments[est].sortie
	var d: Array = s.batiments[sud].sortie
	dit(e.size() == 8 and e.count("cuivre") == 8, "la passerelle : le cuivre traverse d'ouest en est (%s)" % str(e.size()))
	dit(d.size() == 8 and d.count("fer") == 8, "et le fer du nord au sud, sans se mélanger (%s)" % str(d.size()))
	var l := Simulation.depuis_dict(JSON.parse_string(JSON.stringify(s.vers_dict())))
	dit(l.a(c).type == "passerelle" and l.a(c).voies.size() == 4, "la passerelle se relit")


func constructeur() -> void:
	var s := Simulation.new(true, "chantier")
	dit(s.verrouille("constructeur") and s.peut_jalon("construction").begins_with("Palier 2"), "le palier 2 reste fermé avant la phase 1")
	s.phase = 1
	s.stock.plaque = 200
	s.stock.circuit = 50
	dit(s.acheter_jalon("construction") and not s.verrouille("constructeur") and int(s.reserve.get("constructeur", 0)) == 2, "jalon Construction : 2 constructeurs offerts")
	var t := Simulation.new()
	var id := t._ajouter("constructeur", Vector2i(12, 10), 0)
	t._ajouter("coffre", Vector2i(13, 10), 0)
	for i in 6:
		t._livrer(t.batiments[id], "plaque", Vector2i(11, 10))
	t.avancer(12.5)
	dit(t.a(Vector2i(13, 10)).sortie.count("poutre") == 3, "constructeur : 2 plaques → 1 poutre, toutes les 4 s")


func phases() -> void:
	var s := Simulation.new(true, "chantier")
	var gp: Dictionary = s.a(s.grand_phare_case)
	for n in [1, 2, 3]:
		var dem: Dictionary = s.phase_demande()
		for t in dem:
			for i in int(dem[t]):
				s._livrer(gp, t, gp.c)
		s.pas()
		dit(s.phase == n and s.palier() == n + 1, "phase %d terminée : palier %d" % [n, n + 1])
	dit(s.phase_demande().is_empty() and not s.accepte(gp, "poutre", gp.c), "après la phase 3, la suite arrive avec une prochaine mise à jour")
	s.stock.poutre = 500
	s.stock.circuit = 500
	dit(s.peut_jalon("filaments3") == "", "les jalons du palier 3 s'achètent")


func sauvegarde() -> void:
	var s := Simulation.new()
	var l := ligne(s, 10, 5, Array(range(10)).map(func(_i): return "cuivre"))
	s.ameliorer(l[1][1], 2)
	s.ameliorer(l[1][2], 3)
	s.avancer(1.0)
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.vers_dict()))
	var r := Simulation.depuis_dict(d)
	dit(int(r.batiments[l[1][1]].niv) == 2 and int(r.batiments[l[1][2]].niv) == 3 and int(r.batiments[l[1][0]].niv) == 1, "les niveaux des filaments sont gardés")
	d.erase("niveaux")
	var vieille := Simulation.depuis_dict(d)
	dit(vieille.batiments.size() == s.batiments.size() and l[1].all(func(id): return int(vieille.batiments[id].niv) == 1),
		"une partie du lot 1 (sans niveaux) se relit en Mk1")
