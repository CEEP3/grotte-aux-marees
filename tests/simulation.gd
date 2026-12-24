## Les règles de l'usine, sans écran :
##   godot --headless -s tests/simulation.gd
extends SceneTree

var echecs := 0


func dit(ok: bool, t: String) -> void:
	print("%s %s" % ["OK" if ok else "ÉCHEC", t])
	if not ok:
		echecs += 1


func _init() -> void:
	carte()
	maree()
	placement()
	chaine()
	noyade_et_coffre()
	moulin()
	sauvegarde_et_absence()
	objectifs()
	print("Résultat : %s" % ("tout est bon" if echecs == 0 else "%d échec(s)" % echecs))
	quit(1 if echecs > 0 else 0)


func carte() -> void:
	var largeur := String(Donnees.CARTE[0]).length()
	var ok := true
	for l in Donnees.CARTE:
		ok = ok and String(l).length() == largeur
	dit(ok, "toutes les lignes de la carte ont la même longueur")
	var s := Simulation.new()
	dit(s.compter("coeur") == 1, "le Cœur est posé")
	dit(s.a_gisement(Vector2i(13, 8)) and s.h(Vector2i(13, 8)) == 1, "gisement haut près du Cœur")
	dit(s.a_gisement(Vector2i(23, 10)) and s.h(Vector2i(23, 10)) == 0, "gisement bas (riche)")


func maree() -> void:
	var s := Simulation.new()
	dit(s.maree().phase == "basse", "la partie commence à marée basse")
	s.avancer(50.0)
	dit(not s.noyee(Vector2i(23, 10)), "case basse sèche à 50 s")
	dit(s.avant_noyade() > 0.0 and s.avant_noyade() < 20.0, "l'eau arrive bientôt (%.1f s)" % s.avant_noyade())
	s.avancer(30.0)
	dit(s.maree().phase == "haute" and s.noyee(Vector2i(23, 10)), "case basse noyée à marée haute")
	dit(not s.noyee(Vector2i(13, 8)), "case haute toujours sèche")
	s.avancer(75.0)
	dit(s.maree().phase == "basse" and not s.noyee(Vector2i(23, 10)), "la mer repart")


func placement() -> void:
	var s := Simulation.new()
	dit(s.peut_placer("foreuse", Vector2i(12, 8)) != "", "pas de foreuse sans gisement")
	dit(s.peut_placer("moulin", Vector2i(12, 8)) != "", "pas de moulin en hauteur")
	dit(s.peut_placer("four", Vector2i(0, 0)) != "", "pas dans la roche")
	dit(s.peut_placer("bobineuse", Vector2i(12, 9)) == "Pas encore débloqué", "bobineuse verrouillée au début")
	dit(s.placer("foreuse", Vector2i(13, 8), 0) > 0, "foreuse posée (réserve)")
	dit(s.placer("foreuse", Vector2i(23, 10), 0) > 0, "deuxième foreuse (réserve)")
	dit(s.peut_placer("foreuse", Vector2i(24, 10)).begins_with("Il manque"), "troisième foreuse : il manque des lingots")
	var id: int = s.cases[Vector2i(23, 10)]
	dit(s.retirer(id) and int(s.reserve.foreuse) == 1, "démolir rend la foreuse en réserve")
	dit(not s.retirer(s.cases[Vector2i(17, 5)]), "le Cœur ne se démolit pas")


## foreuse (13,8) → filament (14,8) → four (15,8) → filaments (16,8) (17,8) ↑ (17,7) ↑ → Cœur (17,6)
func construire_chaine(s: Simulation) -> void:
	s.placer("foreuse", Vector2i(13, 8), 0)
	s.placer("filament", Vector2i(14, 8), 0)
	s.placer("four", Vector2i(15, 8), 0)
	s.placer("filament", Vector2i(16, 8), 0)
	s.placer("filament", Vector2i(17, 8), 3)
	s.placer("filament", Vector2i(17, 7), 3)


func chaine() -> void:
	var s := Simulation.new()
	construire_chaine(s)
	dit(s.compter("filament") == 3 + 1, "chaîne construite")
	dit(int(s.a(Vector2i(17, 8)).entree_dir) == 2, "le filament du coin reçoit par la gauche")
	s.avancer(30.0)
	var l := int(s.livres.lingot)
	dit(l >= 11 and l <= 15, "≈ 1 lingot toutes les 2 s livré au Cœur (%d en 30 s)" % l)
	dit(int(s.stock.lingot) == l, "les lingots sont dans le stock du Cœur")
	dit(s.a(Vector2i(13, 8)).etat == "marche", "la foreuse travaille")


func noyade_et_coffre() -> void:
	var s := Simulation.new()
	s.placer("foreuse", Vector2i(23, 10), 3)
	s.placer("coffre", Vector2i(23, 9), 3)
	s.avancer(50.0)
	var c := s.a(Vector2i(23, 9))
	dit(c.sortie.size() >= 40, "la foreuse riche remplit le coffre (%d)" % c.sortie.size())
	s.avancer(30.0)
	dit(s.a(Vector2i(23, 10)).etat == "noye", "la foreuse s'arrête quand elle est noyée")
	s.retirer(c.id)
	dit(int(s.stock.cuivre) >= 40, "démolir le coffre envoie son contenu au Cœur")


func moulin() -> void:
	var s := Simulation.new()
	s.placer("moulin", Vector2i(21, 8), 0)
	s.avancer(10.0)
	dit(is_equal_approx(s.production, Simulation.ENERGIE_COEUR), "moulin arrêté à marée basse")
	s.avancer(55.0)
	dit(s.production > 4.0, "moulin rapide quand la mer monte")
	s.energie = 0.0
	s.placer("foreuse", Vector2i(13, 8), 0)
	s.avancer(10.0)
	dit(s.energie > 0.0, "l'énergie remonte")


func sauvegarde_et_absence() -> void:
	var s := Simulation.new()
	construire_chaine(s)
	s.avancer(Simulation.CYCLE + 1.0)
	var texte := JSON.stringify(s.vers_dict())
	var s2 := Simulation.depuis_dict(JSON.parse_string(texte))
	dit(s2.compter("filament") == 4 and s2.compter("coeur") == 1, "sauvegarde relue")
	dit(int(s2.livres.lingot) == int(s.livres.lingot), "livraisons gardées")
	dit(is_equal_approx(s2.temps, s.temps), "heure de la marée gardée")
	s.avancer(10.0)
	s2.avancer(10.0)
	dit(int(s2.livres.lingot) == int(s.livres.lingot), "la partie relue continue pareil")
	var avant := int(s2.stock.lingot)
	var gains := s2.appliquer_absence(3600.0)
	var attendu := int(s2.debit.get("lingot", 0)) * 24
	dit(int(gains.get("lingot", 0)) == attendu and attendu > 500, "1 h d'absence : +%d lingots" % attendu)
	dit(int(s2.stock.lingot) == avant + attendu, "gains ajoutés au stock")
	dit(s2.appliquer_absence(10.0 * 24 * 3600).get("lingot", 0) == attendu * 8, "absence plafonnée à 8 h")


func objectifs() -> void:
	var s := Simulation.new()
	construire_chaine(s)
	s.placer("moulin", Vector2i(21, 8), 0)
	s.avancer(15.0)
	dit(s.objectif >= 3, "premiers objectifs atteints (%d)" % s.objectif)
	s.stock.lingot = 100
	s.livres.lingot = 40
	s.avancer(0.1)
	dit(s.debloque.has("bobineuse"), "40 lingots livrés : bobineuse débloquée")
	dit(s.peut_placer("bobineuse", Vector2i(12, 9)) == "", "la bobineuse se pose")
