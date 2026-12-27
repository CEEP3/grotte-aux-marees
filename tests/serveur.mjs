const PB = process.env.PB || 'http://127.0.0.1:8191/api';
let ok = 0, ko = 0;
const verif = (nom, c, info) => { if (c) ok++; else { ko++; console.log('ÉCHEC', nom, JSON.stringify(info)); } };
async function req(chemin, corps, jeton) {
  const r = await fetch(PB + chemin, { method: 'POST', headers: { 'Content-Type': 'application/json', ...(jeton ? { Authorization: jeton } : {}) }, body: JSON.stringify(corps || {}) });
  let d = null; try { d = await r.json(); } catch (_) {}
  return { s: r.status, d };
}
async function compte(p) {
  await req('/collections/users/records', { pseudo: p, password: 'secret123', passwordConfirm: 'secret123' });
  const r = await req('/collections/users/auth-with-password', { identity: p, password: 'secret123' });
  return r.d.token;
}
const g = (fn, b, j) => req('/grotte/' + fn, b, j);
const A = await compte('alice_g'), B = await compte('bob_g'), C = await compte('carl_g');
verif('sans compte', (await g('charger')).s === 401);
verif('charger vide', (await g('charger', {}, A)).d === null);
const partie = { version: 1, batiments: [{ type: 'quai' }], stock: { lingot: 4 } };
let r = await g('sauver', { partie }, A); verif('sauver', r.s === 200 && r.d.quand, r);
r = await g('sauver', { partie }, A); verif('sauver trop tôt', r.s === 400, r);
r = await g('charger', {}, A); verif('charger', r.d && r.d.partie.stock.lingot === 4, r);
r = await g('sauver', { partie: { version: 3, batiments: [] } }, B); verif('mauvaise version', r.s === 400, r);
r = await g('sauver', { partie: { version: 2, batiments: [], filaments: [] } }, B); verif('format compact (2) accepté', r.s === 200, r);
r = await g('sauver', { partie: { version: 1, batiments: [], x: 'a'.repeat(1600000) } }, B); verif('trop grande', r.s === 400, r.s);
r = await g('fonction_bidon', {}, A); verif('inconnue', r.s === 404, r);
r = await g('ajouter_ami', { p: 'BOB_G' }, A); verif('ajouter ami', r.d === 'bob_g', r);
r = await g('ajouter_ami', { p: 'personne' }, A); verif('ami inconnu', r.s === 400, r);
r = await g('ajouter_ami', { p: 'alice_g' }, A); verif('soi-même', r.s === 400, r);
r = await g('amis', {}, A); verif('amis (pas réciproque)', r.d.length === 1 && r.d[0].me_suit === false, r);
r = await g('envoyer_colis', { p: 'bob_g', contenu: { lingot: 5 } }, A); verif('bob ne me suit pas', r.s === 400, r);
await g('ajouter_ami', { p: 'alice_g' }, B);
r = await g('amis', {}, A); verif('amis réciproque', r.d[0].me_suit === true, r);
r = await g('envoyer_colis', { p: 'bob_g', contenu: { lingot: 5, fil: 3 } }, A); verif('colis', r.s === 200 && r.d.nombre === 8, r);
r = await g('envoyer_colis', { p: 'bob_g', contenu: { or: 5 } }, A); verif('objet inconnu', r.s === 400, r);
r = await g('envoyer_colis', { p: 'bob_g', contenu: { lingot: 501 } }, A); verif('trop gros', r.s === 400, r);
r = await g('envoyer_colis', { p: 'bob_g', contenu: { lingot: 2.5 } }, A); verif('pas entier', r.s === 400, r);
r = await g('envoyer_colis', { p: 'bob_g', contenu: {} }, A); verif('vide', r.s === 400, r);
r = await g('envoyer_colis', { p: 'carl_g', contenu: { lingot: 1 } }, A); verif('carl pas ami', r.s === 400, r);
r = await g('recevoir', {}, A); verif('alice rien', Array.isArray(r.d) && r.d.length === 0, r);
r = await g('recevoir', {}, B); verif('bob reçoit', r.d.length === 1 && r.d[0].de === 'alice_g' && r.d[0].contenu.fil === 3, r);
r = await g('recevoir', {}, B); verif('bob plus rien', r.d.length === 0, r);
for (let i = 0; i < 60; i++) await g('envoyer_colis', { p: 'bob_g', contenu: { cuivre: 1 } }, A);
r = await g('envoyer_colis', { p: 'bob_g', contenu: { cuivre: 1 } }, A); verif('limite par heure', r.s === 400, r);
r = await g('retirer_ami', { p: 'bob_g' }, A); verif('retirer', r.s === 200, r);
r = await g('amis', {}, A); verif('plus d\'amis', r.d.length === 0, r);
// les collections restent fermées
r = await fetch(PB + '/collections/grotte_colis/records', { headers: { Authorization: B } }); verif('collection fermée', r.status !== 200 || (await r.json()).items.length === 0, r.status);
console.log(`${ok} OK, ${ko} échec(s)`);
