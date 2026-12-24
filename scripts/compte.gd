## Le compte joueur du studio (lot 3 : sauvegarde en ligne, amis et colis) : un pseudo et un mot de passe, sans e-mail,
## rangés dans PocketBase sur le serveur CEEP3 (notice : Studio/docs/compte-joueur.md). Aucun affichage ici.
## Le jeton (30 jours, prolongé à chaque lancement) est gardé dans user://compte.cfg ; jamais le mot de passe.
## Les routes du jeu sont dans serveur/pb_hooks/grotte-aux-marees_serveur.js : sauver, charger, amis, envoyer_colis…
class_name Compte
extends Node

## Chaque demande se termine par ce signal : quoi = nom de la demande, ok, donnees = réponse lue, message = l'erreur.
signal fini(quoi: String, ok: bool, donnees: Variant, message: String)
signal change                                      # connexion ou déconnexion

const SERVEUR := "https://serveur.tail43c9a7.ts.net/pb/api"
const FICHIER := "user://compte.cfg"
const PSEUDO_RE := "^[A-Za-z0-9_-]{3,20}$"

var pseudo := ""
var jeton := ""
var api := SERVEUR
var en_cours := 0
static var _prolonge := false        # une fois par lancement, pas à chaque nouvelle partie

func _ready() -> void:
	if OS.has_feature("web"):        # la page vient du serveur : on lui parle à la même adresse (aussi en préversion)
		api = str(JavaScriptBridge.eval("location.origin")) + "/pb/api"
	var f := ConfigFile.new()
	if f.load(FICHIER) == OK:
		pseudo = str(f.get_value("compte", "pseudo", ""))
		jeton = str(f.get_value("compte", "jeton", ""))
	if jeton != "" and not _prolonge:
		_prolonge = true
		_demander("prolonger", "/collections/users/auth-refresh", {})

func connecte() -> bool: return jeton != ""

## Le pseudo est-il acceptable ? Rend « » s'il l'est, sinon la raison, en clair.
static func pseudo_refuse(p: String) -> String:
	var re := RegEx.create_from_string(PSEUDO_RE)
	if re.search(p.strip_edges()) == null:
		return "Pseudo : 3 à 20 lettres sans accent, chiffres, - ou _."
	return ""

func connecter(p: String, mdp: String) -> void:
	_demander("connexion", "/collections/users/auth-with-password", {"identity": p.strip_edges(), "password": mdp})

func creer(p: String, mdp: String) -> void:
	var refus := pseudo_refuse(p)
	if refus == "" and mdp.length() < 6:
		refus = "Le mot de passe demande au moins 6 caractères."
	if refus != "":
		fini.emit.call_deferred("creation", false, null, refus)   # au tour suivant : qui attend le signal l'entend
		return
	_demander("creation", "/collections/users/records", {"pseudo": p.strip_edges(), "password": mdp, "passwordConfirm": mdp},
		{"identity": p.strip_edges(), "password": mdp})

func deconnecter() -> void:
	pseudo = ""
	jeton = ""
	_garder()
	change.emit()

## Les routes du jeu : sauver {partie}, charger, amis, ajouter_ami {p}, retirer_ami {p}, envoyer_colis {p, contenu}, recevoir.
func appeler(fn: String, corps := {}) -> void:
	if not connecte():
		fini.emit.call_deferred(fn, false, null, "Connecte-toi d'abord.")
		return
	_demander(fn, "/grotte/" + fn, corps)

func _demander(quoi: String, chemin: String, corps: Dictionary, puis := {}) -> void:
	var h := HTTPRequest.new()
	h.timeout = 20.0
	h.body_size_limit = 4000000      # une partie en ligne peut peser plus d’un million de caractères
	add_child(h)
	h.request_completed.connect(_reponse.bind(h, quoi, puis))
	var entetes := PackedStringArray(["Content-Type: application/json"])
	if jeton != "" and quoi != "connexion" and quoi != "creation":
		entetes.append("Authorization: " + jeton)
	h.set_meta("jeton", jeton)       # à qui était cette demande : on a pu changer de compte entre-temps
	en_cours += 1
	if h.request(api + chemin, entetes, HTTPClient.METHOD_POST, JSON.stringify(corps)) != OK:
		_reponse.call_deferred(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray(), h, quoi, puis)

func _reponse(res: int, code: int, _e: PackedStringArray, brut: PackedByteArray, h: HTTPRequest, quoi: String, puis: Dictionary) -> void:
	en_cours -= 1
	h.queue_free()
	var depasse: bool = h.get_meta("jeton", jeton) != jeton and quoi not in ["connexion", "creation"]
	var j := JSON.new()
	var d: Variant = j.data if j.parse(brut.get_string_from_utf8()) == OK else null
	if res != HTTPRequest.RESULT_SUCCESS or code == 0:
		fini.emit(quoi, false, null, "Le serveur ne répond pas (il dort peut-être la nuit). Réessaie plus tard.")
		return
	if code < 200 or code >= 300:
		if code == 401 and quoi != "connexion" and not depasse:
			deconnecter()          # jeton expiré ou compte supprimé
		fini.emit(quoi, false, null, message_erreur(quoi, code, d))
		return
	if depasse:
		fini.emit(quoi, false, null, "Ce n'est plus le même compte.")
		return
	match quoi:
		"creation":                # le compte existe : on se connecte aussitôt
			_demander("connexion", "/collections/users/auth-with-password", puis)
			return
		"connexion", "prolonger":
			if d is Dictionary and d.get("token") is String and d.get("record") is Dictionary:
				jeton = d.token
				pseudo = str(d.record.get("pseudo", pseudo))
				_garder()
				change.emit()
	fini.emit(quoi, true, d, "")

## Un message d'erreur lisible, à partir de la réponse de PocketBase.
static func message_erreur(quoi: String, code: int, d: Variant) -> String:
	if quoi == "connexion" and code == 400:
		return "Pseudo ou mot de passe incorrect."
	if code == 429:
		return "Trop d'essais : attends une minute."
	if d is Dictionary:
		var champs: Variant = d.get("data")
		if quoi == "creation" and champs is Dictionary and champs.has("pseudo"):
			return "Ce pseudo est déjà pris."
		if d.get("message") is String and code == 400 and quoi != "creation":
			return str(d.message).left(160)
	return "Le serveur a refusé (erreur %d)." % code

func _garder() -> void:
	var f := ConfigFile.new()
	f.set_value("compte", "pseudo", pseudo)
	f.set_value("compte", "jeton", jeton)
	f.save(FICHIER)
