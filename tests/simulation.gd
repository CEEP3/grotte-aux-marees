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
	galeries()
	fer_et_plaques()
	nasse()
	assembleur()
	repartiteur()
	ancienne_partie()
	quai()
	phare()
	guide()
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
	s.avancer(Simulation.FENETRE + 1.0)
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
	var attendu := int(s2.debit.get("lingot", 0)) * 8      # 3600 s = 8 fenêtres de trois marées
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


# --- Lot 2 ----------------------------------------------------------------------------------------

func galeries() -> void:
	var s := Simulation.new()
	dit(s.h(Vector2i(9, 29)) == Simulation.ROCHE, "Galerie du Fer fermée au début")
	dit(s.peut_placer("foreuse", Vector2i(10, 29)) == "De la roche", "pas de foreuse dans une galerie fermée")
	s.livres.fil = 60
	s.objectif = 5
	var v := s.version_carte
	s.avancer(0.1)
	dit(s.galerie_ouverte(2) and s.version_carte > v, "60 fils livrés : Galerie du Fer ouverte")
	dit(s.h(Vector2i(9, 29)) == 2 and s.sorte_gisement(Vector2i(10, 29)) == 2, "fer dans la galerie")
	dit(s.h(Vector2i(24, 31)) == Simulation.ROCHE, "Lagune toujours fermée")
	dit(not s.verrouille("repartiteur") and s.verrouille("assembleur"), "répartiteur débloqué, pas l'assembleur")


func ouvrir_tout(s: Simulation) -> void:
	for cle in ["bobineuse", "repartiteur", "assembleur", "nasse", "quai"]:
		s.debloque.append(cle)
	s.debloque.append("galerie2")
	s.ouvrir_galerie(2)
	s.debloque.append("galerie3")
	s.ouvrir_galerie(3)
	for t in s.stock:
		s.stock[t] = 500


func fer_et_plaques() -> void:
	var s := Simulation.new()
	ouvrir_tout(s)
	# foreuse sur le fer (10,29), four en (11,29), coffre en (12,29)
	s.placer("foreuse", Vector2i(10, 29), 0)
	s.placer("four", Vector2i(11, 29), 0)
	s.placer("coffre", Vector2i(12, 29), 0)
	s.avancer(30.0)
	var c := s.a(Vector2i(12, 29))
	var plaques: int = c.sortie.count("plaque")
	dit(plaques >= 8 and plaques <= 12, "fer → four → plaques (%d en 30 s)" % plaques)
	dit(s.peut_placer("foreuse", Vector2i(19, 26)) == "La nacre se récolte avec une nasse", "foreuse refusée sur la nacre")


func nasse() -> void:
	var s := Simulation.new()
	ouvrir_tout(s)
	s.placer("nasse", Vector2i(19, 26), 0)
	s.placer("coffre", Vector2i(20, 26), 0)
	s.avancer(50.0)
	dit(s.a(Vector2i(19, 26)).etat == "a_sec" and s.a(Vector2i(20, 26)).sortie.is_empty(), "la nasse attend à marée basse")
	s.avancer(40.0)
	var n: int = s.a(Vector2i(20, 26)).sortie.count("nacre")
	dit(n >= 5, "la nasse pêche la nacre à marée haute (%d)" % n)


func assembleur() -> void:
	var s := Simulation.new()
	ouvrir_tout(s)
	var id := s.placer("assembleur", Vector2i(10, 10), 0)
	var b: Dictionary = s.batiments[id]
	s.placer("coffre", Vector2i(11, 10), 0)
	for i in 2:
		s._livrer(b, "plaque", Vector2i(9, 10))
	for i in 6:
		s._livrer(b, "fil", Vector2i(9, 10))
	dit(not s.accepte(b, "cuivre", Vector2i(9, 10)), "l'assembleur refuse le cuivre")
	dit(not s.accepte(b, "plaque", Vector2i(11, 10)), "rien n'entre par la sortie")
	s.avancer(11.0)
	dit(s.a(Vector2i(11, 10)).sortie.count("circuit") == 2, "2 plaques + 6 fils → 2 circuits")
	for i in 2:
		s._livrer(b, "circuit", Vector2i(9, 10))
		s._livrer(b, "nacre", Vector2i(9, 10))
	s._livrer(b, "lentille", Vector2i(9, 10))
	s._livrer(b, "lingot", Vector2i(9, 10))
	s.avancer(8.5)
	var sortie: Array = s.a(Vector2i(11, 10)).sortie
	dit(sortie.count("lanterne") == 1 and sortie.count("lentille") == 0, "la lanterne passe en premier")
	s.avancer(4.5)
	dit(sortie.count("lentille") == 1, "puis la lentille (2 nacres + 1 lingot)")


func repartiteur() -> void:
	var s := Simulation.new()
	ouvrir_tout(s)
	# foreuse (13,8) → répartiteur (14,8) → coffres au nord, à l'est et au sud
	s.placer("foreuse", Vector2i(13, 8), 0)
	s.placer("repartiteur", Vector2i(14, 8), 0)
	s.placer("coffre", Vector2i(14, 7), 3)
	s.placer("coffre", Vector2i(15, 8), 0)
	s.placer("coffre", Vector2i(14, 9), 1)
	s.avancer(25.0)
	var n := [s.a(Vector2i(14, 7)).sortie.size(), s.a(Vector2i(15, 8)).sortie.size(), s.a(Vector2i(14, 9)).sortie.size()]
	dit(n.min() >= 3 and n.max() - n.min() <= 1, "le répartiteur partage en trois (%s)" % str(n))
	dit(s.a(Vector2i(13, 8)).sortie.size() <= 1, "rien ne repart vers la foreuse")


func ancienne_partie() -> void:
	# Une partie du lot 1 terminée : 6 objectifs, four en train de fondre, sans recette enregistrée.
	var d := {"version": 1, "temps": 500.0, "objectif": 6, "debloque": ["bobineuse"], "stock": {"lingot": 10, "fil": 70},
		"livres": {"lingot": 80, "fil": 70}, "reserve": {}, "prochain_id": 5,
		"batiments": [{"id": 3, "type": "four", "x": 15, "y": 8, "dir": 0, "entree": {"cuivre": 2}, "sortie": [],
			"progres": 0.5, "en_cours": true, "objets": []}]}
	var s := Simulation.depuis_dict(d)
	dit(s.galerie_ouverte(2) and s.h(Vector2i(9, 29)) == 2, "ancienne partie : la Galerie du Fer s'ouvre")
	dit(s.objectif == 6 and not s.verrouille("repartiteur"), "ancienne partie : objectif 7 et répartiteur")
	s.avancer(2.0)
	dit(s.a(Vector2i(15, 8)).sortie.has("lingot"), "ancienne partie : le four finit son lingot")


func quai() -> void:
	var s := Simulation.new()
	dit(s.verrouille("quai"), "quai : verrouillé au début")
	var d := {"version": 1, "objectif": 6, "debloque": [], "stock": {}, "livres": {}, "reserve": {}, "batiments": []}
	dit(not Simulation.depuis_dict(d).verrouille("quai"), "quai : débloqué pour une partie qui a passé l'objectif 6")
	ouvrir_tout(s)
	# foreuse (13,8) → four (14,8) → quai (15,8)
	s.placer("foreuse", Vector2i(13, 8), 0)
	s.placer("four", Vector2i(14, 8), 0)
	var id := s.placer("quai", Vector2i(15, 8), 0)
	dit(id > 0, "quai : posé")
	s.avancer(20.0)
	var q: Dictionary = s.batiments[id]
	var n := s.contenu_quai(q)
	dit(n >= 5 and int(q.entree.get("lingot", 0)) == n, "quai : il reçoit les lingots (%d)" % n)
	dit(s.quais_prets().is_empty(), "quai : sans destinataire, rien n'est prêt")
	q.dest = "ami"
	dit(s.quais_prets() == [id], "quai : avec destinataire, il est prêt")
	var colis := s.prendre_colis(id)
	dit(int(colis.get("lingot", 0)) == n and s.contenu_quai(q) == 0, "quai : le colis vide le quai")
	s.rendre_colis(id, colis)
	dit(s.contenu_quai(q) == n, "quai : un colis refusé revient sur le quai")
	q.entree = {"lingot": 90}
	dit(s.accepte(q, "lingot", Vector2i(14, 8)), "quai : accepte sous 100")
	q.entree = {"lingot": 100}
	dit(not s.accepte(q, "lingot", Vector2i(14, 8)), "quai : plein à 100")
	q.entree = {"lingot": 400, "fil": 300}
	var gros := s.prendre_colis(id)
	dit(int(gros.lingot) + int(gros.get("fil", 0)) == 500 and s.contenu_quai(q) == 200, "quai : 500 objets au plus par colis")
	var avant := int(s.stock.get("lingot", 0))
	var avant_livres := int(s.livres.get("lingot", 0))
	var recu := s.recevoir_colis({"lingot": 7, "or": 3, "fil": -2})
	dit(int(s.stock.lingot) == avant + 7 and recu.size() == 1, "quai : un colis reçu arrive au Cœur (objets inconnus ignorés)")
	dit(int(s.livres.get("lingot", 0)) == avant_livres, "quai : un colis reçu ne compte pas pour les objectifs")
	var sauve := Simulation.depuis_dict(s.vers_dict())
	dit(String(sauve.batiments[id].dest) == "ami" and sauve.contenu_quai(sauve.batiments[id]) == 200, "quai : destinataire et contenu sauvegardés")
	var st := int(s.stock.get("fil", 0))
	s.retirer(id)
	dit(int(s.stock.get("fil", 0)) == st + 200 and int(s.reserve.get("quai", 0)) == 1, "quai : démoli, son contenu va au Cœur")
	s.rendre_colis(id, {"fil": 5})
	dit(int(s.stock.get("fil", 0)) == st + 205, "quai : un colis refusé d'un quai démoli va au Cœur")


func phare() -> void:
	var s := Simulation.new()
	dit(s.haut == 57 and s.h(Vector2i(20, 47)) == Simulation.ROCHE, "phare : galerie fermée au début")
	dit(not s.grandes_marees and s.avant_grande() < 0.0, "phare : pas de grande marée avant la galerie")
	var eaux := []
	for n in 3:
		eaux.append(s.niveau_eau(n * Simulation.CYCLE + 10.0))
	dit(eaux.min() == Simulation.EAU_BASSE, "phare : toutes les marées basses pareilles au début")
	# Les lanternes livrées : la galerie s'ouvre, le phare apparaît.
	ouvrir_tout(s)
	s.objectif = 10
	s.livres.lanterne = 10
	s.avancer(0.1)
	dit(s.galerie_ouverte(4) and s.compter("phare") == 1, "phare : 10 lanternes ouvrent la galerie et le phare")
	dit(s.a(Vector2i(21, 48)).get("type", "") == "phare", "phare : il occupe 2 × 2 cases")
	dit(not s.retirer(s.a(Vector2i(20, 47)).id), "phare : il ne se démolit pas")
	# Une marée sur trois est grande.
	var n0 := Simulation.numero_maree(s.temps)
	var grandes := 0
	for k in 3:
		if s.grande(n0 + k):
			grandes += 1
	dit(grandes == 1, "phare : une marée sur trois est grande")
	var ng := n0
	while not s.grande(ng):
		ng += 1
	dit(is_equal_approx(s.niveau_eau(ng * Simulation.CYCLE + 20.0), Simulation.EAU_GRANDE), "phare : la grande marée descend plus bas")
	dit(is_equal_approx(s.niveau_eau((ng + 1) * Simulation.CYCLE + 20.0), Simulation.EAU_BASSE), "phare : la suivante est normale")
	var avant_fin := s.niveau_eau(ng * Simulation.CYCLE - 0.01)
	dit(absf(avant_fin - Simulation.EAU_GRANDE) < 0.02, "phare : la mer descend sans saut vers la grande marée")
	# Corail : la foreuse ne travaille qu'à la grande marée basse.
	var k := Vector2i(27, 43)
	dit(s.sorte_gisement(k) == 4 and s.est_profond(k), "phare : corail sur un fond du phare")
	dit(s.peut_placer("foreuse", k) == "", "phare : la foreuse se pose sur le corail")
	s.placer("foreuse", k, 2)
	s.placer("coffre", Vector2i(26, 43), 2)
	var t_normale := n0 * Simulation.CYCLE + 10.0
	if s.grande(n0):
		t_normale += Simulation.CYCLE
	s.temps = t_normale
	s.avancer(30.0)
	dit(s.a(Vector2i(26, 43)).sortie.is_empty() and s.a(k).etat == "noye", "phare : marée basse normale, le corail reste sous l'eau")
	s.temps = ng * Simulation.CYCLE + 1.0
	s.energie = 200.0
	s.avancer(30.0)
	var recolte: int = s.a(Vector2i(26, 43)).sortie.size()
	dit(recolte >= 10 and s.a(Vector2i(26, 43)).sortie[0] == "corail", "phare : grande marée basse, le corail se récolte (%d)" % recolte)
	dit(s.avant_grande() == 0.0, "phare : on est dans la grande marée")
	# Verre au four, miroir à l'assembleur, livré au phare (pas au Cœur).
	var f := Simulation.new()
	ouvrir_tout(f)
	var four := f._ajouter("four", Vector2i(15, 12), 0)
	f.batiments[four].entree = {"corail": 2}
	f.avancer(4.0)
	dit(f.batiments[four].sortie.has("verre"), "phare : le four fond le corail en verre")
	var asm := f._ajouter("assembleur", Vector2i(15, 14), 0)
	f.batiments[asm].entree = {"verre": 2, "lanterne": 1, "circuit": 4, "lentille": 2}
	f.avancer(1.0)
	dit(f.batiments[asm].recette == "miroir", "phare : l'assembleur préfère les miroirs")
	var coeur := f.a(Vector2i(17, 5))
	dit(not f.accepte(coeur, "miroir", Vector2i(17, 4)) and f.accepte(coeur, "verre", Vector2i(17, 4)), "phare : le Cœur refuse les miroirs")
	var ph := s.a(Vector2i(20, 47))
	dit(s.accepte(ph, "miroir", Vector2i(19, 47)) and not s.accepte(ph, "lingot", Vector2i(19, 47)), "phare : le phare ne prend que les miroirs")
	var stock_miroirs := int(s.stock.get("miroir", 0))
	for i in 8:
		s._livrer(ph, "miroir", Vector2i(19, 47))
	dit(s.etape_phare() == 2 and int(s.stock.get("miroir", 0)) == stock_miroirs, "phare : 8 miroirs = étape 2, rien au stock")
	# Sauvegarde : le phare et les grandes marées reviennent, sans doublon.
	var s2 := Simulation.depuis_dict(JSON.parse_string(JSON.stringify(s.vers_dict())))
	dit(s2.compter("phare") == 1 and s2.grandes_marees and s2.etape_phare() == 2, "phare : sauvegarde relue")
	# Partie du lot 3 terminée (11 objectifs) : la galerie s'ouvre au chargement, et on l'annonce.
	var d := {"version": 1, "objectif": 11, "debloque": ["bobineuse", "galerie2", "repartiteur", "quai", "assembleur", "galerie3", "nasse"],
		"stock": {}, "livres": {"lanterne": 10}, "reserve": {}, "batiments": [], "debit": {"lingot": 30}}
	var s3 := Simulation.depuis_dict(d)
	dit(s3.galerie_ouverte(4) and s3.compter("phare") == 1 and s3.objectif == 11, "phare : une partie finie du lot 3 ouvre le phare")
	dit(s3.evenements.size() == 1 and String(s3.evenements[0]).contains("Phare"), "phare : et l'annonce")
	dit(int(s3.debit.lingot) == 90, "phare : ancien débit (une marée) compté pour trois")


func guide() -> void:
	var s := Simulation.new()
	var c := s.cible_guide()
	dit(s.sorte_gisement(c) == 1 and not s.cases.has(c), "guide : vers un gisement de cuivre libre (%s)" % c)
	s.placer("foreuse", c, 0)
	s.objectif = 1
	dit(s.cible_guide() == Vector2i(-1, -1), "guide : rien quand l'objectif n'a pas d'endroit précis (four)")
	ouvrir_tout(s)
	s.objectif = 6
	var f := s.cible_guide()
	dit(s.sorte_gisement(f) == 2, "guide : objectif des plaques, vers le fer")
	s.placer("foreuse", f, 0)
	dit(s.cible_guide() == Vector2i(-1, -1), "guide : plus de flèche quand une foreuse exploite le fer")
	s.objectif = 8
	dit(s.sorte_gisement(s.cible_guide()) == 3, "guide : objectif de la nasse, vers la nacre")
	s.debloque.append("galerie4")
	s.ouvrir_galerie(4)
	s._assurer_phare()
	s.objectif = 13
	dit(s.cible_guide() == s.phare_case, "guide : objectif des miroirs, vers le phare")
	s.objectif = Donnees.OBJECTIFS.size()
	dit(s.cible_guide() == Vector2i(-1, -1), "guide : rien quand tout est fini")
