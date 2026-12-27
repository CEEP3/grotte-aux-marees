## Le Grand chantier, sans écran : la grande grotte, le Grand Phare, les jalons du Socle, la sauvegarde compacte.
##   godot --headless -s tests/chantier.gd
extends SceneTree

var echecs := 0


func dit(ok: bool, t: String) -> void:
	print("%s %s" % ["OK" if ok else "ÉCHEC", t])
	if not ok:
		echecs += 1


func _init() -> void:
	carte()
	jalons()
	grand_phare()
	objectifs()
	sauvegarde()
	print("Résultat : %s" % ("tout est bon" if echecs == 0 else "%d échec(s)" % echecs))
	quit(1 if echecs > 0 else 0)


func ouvertes(s: Simulation) -> int:
	var n := 0
	for y in s.haut:
		for x in s.larg:
			if s.hauteur_vraie[y * s.larg + x] != Simulation.ROCHE:
				n += 1
	return n


func carte() -> void:
	var s := Simulation.new(true, "chantier")
	var g := Simulation.new()
	dit(ouvertes(s) >= 4 * ouvertes(g), "la grande grotte : %d cases ouvertes, plus de 4 fois la grotte (%d)" % [ouvertes(s), ouvertes(g)])
	dit(s.compter("coeur") == 1 and s.compter("grand_phare") == 1, "le Cœur et le Grand Phare sont là")
	var gp: Dictionary = s.a(s.grand_phare_case)
	dit(s.a(s.grand_phare_case + Vector2i(2, 2)).get("id", -1) == gp.id, "le Grand Phare occupe 3 × 3 cases")
	dit(not s.retirer(gp.id) and s.peut_placer("four", s.grand_phare_case + Vector2i(1, 1)) != "", "le Grand Phare ne se démolit pas et prend sa place")
	dit(s.grandes_marees, "dans le chantier, une marée sur trois est grande dès le début")
	# Aucune marche infranchissable : jamais une case basse contre une case haute de niveau 2.
	var marche := true
	for y in s.haut:
		for x in s.larg:
			var c := Vector2i(x, y)
			if s.h(c) == 0:
				for d in Simulation.DIRS:
					if s.h(c + d) == 2:
						marche = false
	dit(marche, "on peut marcher partout : pas de marche de deux étages")
	# Tout ce qui est ouvert se rejoint à pied (ou à la nage) depuis le Grand Phare.
	var vus := {s.grand_phare_case: true}
	var pile: Array[Vector2i] = [s.grand_phare_case]
	while not pile.is_empty():
		var c: Vector2i = pile.pop_back()
		for d in Simulation.DIRS:
			var k: Vector2i = c + d
			if s.dans(k) and not vus.has(k) and s.h(k) != Simulation.ROCHE:
				vus[k] = true
				pile.append(k)
	dit(vus.size() == ouvertes(s), "toute la grotte est reliée au Grand Phare")
	var compte := {}
	var proches := 0
	for y in s.haut:
		for x in s.larg:
			var k := s.sorte_gisement(Vector2i(x, y))
			compte[k] = int(compte.get(k, 0)) + 1
			if k == 1 and Vector2(Vector2i(x, y) - s.grand_phare_case).length() < 28:
				proches += 1
	dit(proches >= 15, "du cuivre près du Grand Phare (%d cases)" % proches)
	dit(int(compte.get(2, 0)) >= 20 and int(compte.get(3, 0)) >= 10 and int(compte.get(4, 0)) >= 5,
		"du fer, de la nacre et du corail à explorer (%d, %d, %d)" % [compte.get(2, 0), compte.get(3, 0), compte.get(4, 0)])
	var p := s.depart()
	dit(s.h(Vector2i(int(p.x), int(p.z))) >= 0 and not s.cases.has(Vector2i(int(p.x), int(p.z))), "l'explorateur arrive sur une case libre")


func jalons() -> void:
	var s := Simulation.new(true, "chantier")
	dit(s.verrouille("bobineuse") and s.peut_jalon("bobinage").begins_with("Il manque"), "un jalon se paie avec le stock du Cœur")
	s.stock.lingot = 100
	var avant := int(s.reserve.get("four", 0))
	dit(s.acheter_jalon("bobinage") and not s.verrouille("bobineuse") and int(s.stock.lingot) == 75, "jalon Bobinage : la bobineuse est débloquée")
	dit(s.peut_jalon("bobinage") == "Déjà débloqué" and not s.acheter_jalon("bobinage"), "un jalon ne s'achète qu'une fois")
	dit(s.acheter_jalon("fonderie") and int(s.reserve.four) == avant + 3, "jalon Fonderie : 3 fours offerts")
	s.stock.lingot = 100
	s.stock.fil = 100
	var emax := s.energie_max
	dit(s.acheter_jalon("marees") and is_equal_approx(s.energie_max, emax + 300.0), "jalon Moulins de marée : plus d'énergie de réserve")
	dit(s.evenements.size() >= 3, "chaque jalon est annoncé")
	var g := Simulation.new()
	g.stock.lingot = 100
	dit(not g.acheter_jalon("bobinage"), "pas de jalons dans la grotte aux marées")


func grand_phare() -> void:
	var s := Simulation.new(true, "chantier")
	var gp: Dictionary = s.a(s.grand_phare_case)
	dit(s.accepte(gp, "plaque", gp.c) and not s.accepte(gp, "lingot", gp.c), "le Grand Phare ne prend que les pièces de sa phase")
	for i in 150:
		s._livrer(gp, "plaque", gp.c)
	dit(not s.accepte(gp, "plaque", gp.c) and s.accepte(gp, "fil", gp.c), "une pièce complète n'est plus acceptée")
	for i in 300:
		s._livrer(gp, "fil", gp.c)
	for i in 40:
		s._livrer(gp, "circuit", gp.c)
	s.pas()
	dit(s.phase == 1 and s.palier() == 2 and s.phase_livre.is_empty(), "phase 1 terminée : le palier 2 s'ouvre")
	dit(s.evenements.any(func(e): return String(e).contains("phase 1 sur 8")), "la phase terminée est annoncée")
	dit(not s.accepte(gp, "plaque", gp.c), "la phase 2 arrive avec une prochaine mise à jour : rien n'est accepté pour l'instant")
	# Une vraie chaîne : un coffre plein de plaques, un filament, le Grand Phare.
	var t := Simulation.new(true, "chantier")
	var g2 := t.grand_phare_case
	var c := g2 + Vector2i(1, 3)
	var ok := t.h(c) >= 0 and t.h(c + Vector2i(0, -1)) >= 0
	var id := t._ajouter("coffre", c + Vector2i(0, 1), 3)
	t._ajouter("filament", c, 3)
	t.batiments[id].sortie = ["plaque", "plaque", "plaque", "lingot"]
	t.avancer(10.0)
	dit(ok and int(t.phase_livre.get("plaque", 0)) == 3, "des plaques arrivent au Grand Phare par un filament (%d)" % int(t.phase_livre.get("plaque", 0)))


func objectifs() -> void:
	var s := Simulation.new(true, "chantier")
	dit(s.objectifs() == Donnees.OBJECTIFS_CHANTIER and s.objectif == 0, "le chantier a ses propres objectifs")
	s.objectif = 4
	s.stock.lingot = 30
	s.acheter_jalon("bobinage")
	dit(s.objectif == 5, "objectif « premier jalon » atteint")
	s.objectif = 8
	var gp: Dictionary = s.a(s.grand_phare_case)
	for i in 50:
		s._livrer(gp, "plaque", gp.c)
	var av := s.avancement_objectif()
	dit(av.x == 50 and av.y == 490, "l'objectif de la phase 1 compte les pièces apportées (%d / %d)" % [av.x, av.y])
	dit(s.cible_guide() == s.grand_phare_case + Vector2i(1, 1), "la flèche-guide montre le Grand Phare")


func sauvegarde() -> void:
	var s := Simulation.new(true, "chantier")
	s.stock.lingot = 200
	s.stock.fil = 100
	s.acheter_jalon("bobinage")
	s.acheter_jalon("marees")
	var gp: Dictionary = s.a(s.grand_phare_case)
	for i in 12:
		s._livrer(gp, "plaque", gp.c)
	var c := s.grand_phare_case + Vector2i(1, 3)
	var id := s._ajouter("coffre", c + Vector2i(0, 1), 3)
	s._ajouter("filament", c, 3)
	s.batiments[id].sortie = ["plaque", "plaque", "plaque", "plaque", "plaque"]
	s.avancer(0.8)
	var texte := JSON.stringify(s.vers_dict())
	var d = JSON.parse_string(texte)
	var l := Simulation.depuis_dict(d)
	dit(l.monde == "chantier" and l.larg == s.larg and l.jalons == s.jalons and int(l.phase_livre.plaque) == int(s.phase_livre.plaque),
		"le chantier, ses jalons et le Grand Phare sont gardés")
	dit(is_equal_approx(l.energie_max, s.energie_max) and int(l.reserve.get("moulin", 0)) == int(s.reserve.get("moulin", 0)),
		"au chargement, les jalons ne redonnent pas leurs cadeaux")
	dit(l.batiments.size() == s.batiments.size() and l.compter("grand_phare") == 1, "tous les bâtiments sont relus")
	var en_route := 0
	for f in l._filaments:
		en_route += f.objets.size()
	dit(en_route >= 1, "les objets en route sur les filaments sont gardés")
	s.avancer(10.0)
	l.avancer(10.0)
	dit(int(l.phase_livre.plaque) == int(s.phase_livre.plaque), "la partie relue continue comme l'originale (%d / %d)" % [l.phase_livre.plaque, s.phase_livre.plaque])
	# Une grande usine tient dans la limite du serveur (1,5 million de caractères).
	var u: Simulation = load("res://tests/charge.gd").usine()
	u.avancer(20.0)
	var gros := JSON.stringify(u.vers_dict())
	dit(gros.length() < 1500000, "une usine de 13 000 bâtiments : %d Ko (limite du serveur 1 465 Ko)" % (gros.length() / 1024))
	var relue := Simulation.depuis_dict(JSON.parse_string(gros))
	dit(relue.compter("filament") == u.compter("filament") and relue.compter("four") == u.compter("four"), "et elle se relit entière")
