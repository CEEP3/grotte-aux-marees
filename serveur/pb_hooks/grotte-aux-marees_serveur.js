// La Grotte aux marées : les routes /api/grotte/<fonction>, appelées par grotte-aux-marees.pb.js.
// - La partie en ligne : une par compte, remplacée à chaque sauvegarde (le jeu la garde aussi sur l'appareil).
// - Les colis : on n'envoie qu'à un ami qui nous a ajouté aussi ; le destinataire les reçoit à son prochain passage.
// Les amis sont ceux du compte joueur du studio (collection « amis », commune à tous les jeux).

const VERSIONS = [1, 2];         // formats de sauvegarde acceptés (2 : compact, Grand chantier)
const MAX_PARTIE = 1500000;     // caractères JSON
const OBJETS = ['cuivre', 'fer', 'nacre', 'lingot', 'plaque', 'fil', 'circuit', 'lentille', 'lanterne'];
const MAX_COLIS = 500;          // objets par colis
const COLIS_PAR_HEURE = 60;     // par expéditeur
const EN_ATTENTE_MAX = 100;     // colis non reçus par destinataire
const MAX_AMIS = 200;

class ErreurJeu extends Error {}

function rows(app, sql, params, modele) {
  const out = arrayOf(new DynamicModel(modele));
  app.db().newQuery(sql).bind(params || {}).all(out);
  return out.map((m) => { const o = {}; for (const k in modele) o[k] = m[k]; return o; });
}
const nombre = (app, sql, params) => rows(app, sql, params, { n: 0 })[0].n;

function joueur(e, msg) {
  const a = e.auth;
  if (!a || a.collection().name !== 'users') throw new UnauthorizedError(msg || 'Connecte-toi d\'abord.');
  return a;
}
function userParPseudo(app, p) {
  const r = rows(app, 'SELECT id, pseudo FROM users WHERE pseudo = {:p} COLLATE NOCASE LIMIT 1',
    { p: String(p || '').trim() }, { id: '', pseudo: '' });
  return r[0] || null;
}
const suit = (app, qui, ami) => nombre(app, 'SELECT COUNT(*) AS n FROM amis WHERE user = {:u} AND ami = {:a}', { u: qui, a: ami }) > 0;
const ilYA = (secondes) => new Date(Date.now() - secondes * 1000).toISOString().replace('T', ' ');

function partieDe(app, uid) {
  try { return app.findFirstRecordByFilter('grotte_parties', 'user = {:u}', { u: uid }); } catch (_) { return null; }
}

// Le contenu d'un colis : { objet: nombre }, objets connus, nombres entiers, 1 à 500 au total.
function contenuValide(c) {
  if (!c || typeof c !== 'object' || Array.isArray(c)) throw new ErreurJeu('Colis illisible.');
  const propre = {};
  let total = 0;
  for (const k of Object.keys(c)) {
    if (!OBJETS.includes(k)) throw new ErreurJeu('Objet inconnu dans le colis.');
    const n = c[k];
    if (typeof n !== 'number' || !Number.isInteger(n) || n < 1 || n > MAX_COLIS) throw new ErreurJeu('Quantité impossible dans le colis.');
    propre[k] = n;
    total += n;
  }
  if (total < 1 || total > MAX_COLIS) throw new ErreurJeu('Un colis contient de 1 à 500 objets.');
  return { propre, total };
}

const F = {
  // Range (ou remplace) la partie du joueur connecté.
  sauver(e, app, b) {
    const a = joueur(e, 'Connecte-toi pour sauvegarder en ligne.');
    const p = b.partie;
    if (!p || typeof p !== 'object' || Array.isArray(p) || !VERSIONS.includes(p.version) || !Array.isArray(p.batiments)) {
      throw new ErreurJeu('Partie illisible.');
    }
    if (JSON.stringify(p).length > MAX_PARTIE) throw new ErreurJeu('Partie trop grande.');
    let r = partieDe(app, a.id);
    if (r && Date.now() - new Date(r.getString('updated').replace(' ', 'T')).getTime() < 10000) {
      throw new ErreurJeu('Ta partie vient d\'être sauvegardée : attends un peu.');
    }
    if (!r) { r = new Record(app.findCollectionByNameOrId('grotte_parties')); r.set('user', a.id); }
    r.set('partie', p);
    app.save(r);
    return { quand: r.getString('updated').replace(' ', 'T') };
  },

  charger(e, app) {
    const a = joueur(e);
    const r = partieDe(app, a.id);
    if (!r) return null;
    let p = null;
    try { p = JSON.parse(r.getString('partie')); } catch (_) { p = null; }
    return { partie: p, quand: r.getString('updated').replace(' ', 'T') };
  },

  // Mes amis, et s'ils m'ont ajouté aussi (alors je peux leur envoyer des colis).
  amis(e, app) {
    const a = joueur(e);
    return rows(app, `
      SELECT u.pseudo AS pseudo, EXISTS (SELECT 1 FROM amis b WHERE b.user = u.id AND b.ami = {:me}) AS me_suit
      FROM amis f JOIN users u ON u.id = f.ami WHERE f.user = {:me} ORDER BY u.pseudo COLLATE NOCASE`,
    { me: a.id }, { pseudo: '', me_suit: false }).map((o) => ({ pseudo: o.pseudo, me_suit: !!o.me_suit }));
  },

  ajouter_ami(e, app, b) {
    const a = joueur(e, 'Connecte-toi pour ajouter des amis.');
    const f = userParPseudo(app, b.p);
    if (!f) throw new ErreurJeu(`Aucun joueur ne s'appelle « ${String(b.p || '').trim().slice(0, 20)} ».`);
    if (f.id === a.id) throw new ErreurJeu('C\'est toi !');
    if (nombre(app, 'SELECT COUNT(*) AS n FROM amis WHERE user = {:u}', { u: a.id }) >= MAX_AMIS) throw new ErreurJeu('Tu as déjà 200 amis.');
    if (!suit(app, a.id, f.id)) {
      const r = new Record(app.findCollectionByNameOrId('amis'));
      r.load({ user: a.id, ami: f.id });
      app.save(r);
    }
    return f.pseudo;
  },

  retirer_ami(e, app, b) {
    const a = joueur(e);
    const f = userParPseudo(app, b.p);
    if (f) app.db().newQuery('DELETE FROM amis WHERE user = {:u} AND ami = {:f}').bind({ u: a.id, f: f.id }).execute();
    return null;
  },

  envoyer_colis(e, app, b) {
    const a = joueur(e, 'Connecte-toi pour envoyer des colis.');
    const f = userParPseudo(app, b.p);
    if (!f) throw new ErreurJeu(`Aucun joueur ne s'appelle « ${String(b.p || '').trim().slice(0, 20)} ».`);
    if (f.id === a.id) throw new ErreurJeu('Tu ne peux pas t\'envoyer un colis.');
    if (!suit(app, f.id, a.id)) throw new ErreurJeu(`${f.pseudo} doit d'abord t'ajouter comme ami.`);
    const { propre, total } = contenuValide(b.contenu);
    if (nombre(app, 'SELECT COUNT(*) AS n FROM grotte_colis WHERE expediteur = {:u} AND created > {:t}', { u: a.id, t: ilYA(3600) }) >= COLIS_PAR_HEURE) {
      throw new ErreurJeu('Trop de colis cette heure-ci : le quai attend un peu.');
    }
    if (nombre(app, 'SELECT COUNT(*) AS n FROM grotte_colis WHERE destinataire = {:d}', { d: f.id }) >= EN_ATTENTE_MAX) {
      throw new ErreurJeu(`Le quai de ${f.pseudo} déborde : il doit d'abord ouvrir ses colis.`);
    }
    const r = new Record(app.findCollectionByNameOrId('grotte_colis'));
    r.load({ destinataire: f.id, expediteur: a.id, contenu: propre, nombre: total });
    app.save(r);
    return { pseudo: f.pseudo, nombre: total };
  },

  // Les colis qui m'attendent ; ils sont retirés du serveur en même temps.
  recevoir(e, app) {
    const a = joueur(e);
    const liste = rows(app, `
      SELECT c.id AS id, u.pseudo AS de, c.contenu AS contenu FROM grotte_colis c JOIN users u ON u.id = c.expediteur
      WHERE c.destinataire = {:me} ORDER BY c.created LIMIT 50`, { me: a.id }, { id: '', de: '', contenu: '' });
    const res = [];
    app.runInTransaction((tx) => {
      for (const c of liste) {
        tx.db().newQuery('DELETE FROM grotte_colis WHERE id = {:id}').bind({ id: c.id }).execute();
        let contenu = {};
        try { contenu = JSON.parse(c.contenu); } catch (_) { contenu = {}; }
        res.push({ de: c.de, contenu });
      }
    });
    return res;
  },
};

function appel(e) {
  const fn = e.request.pathValue('fn');
  if (!Object.prototype.hasOwnProperty.call(F, fn)) throw new NotFoundError('Fonction inconnue.');
  let b = {};
  try { b = e.requestInfo().body || {}; } catch (_) { b = {}; }
  try {
    const r = F[fn](e, e.app, b);
    return e.json(200, r === undefined ? null : r);
  } catch (err) {
    if (err instanceof ErreurJeu) throw new BadRequestError(err.message);
    throw err;
  }
}

module.exports = { appel, contenuValide };
