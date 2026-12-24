/// <reference path="../pb_data/types.d.ts" />
// La Grotte aux marées dans PocketBase (lot 3) : partie en ligne, amis et colis. Le calcul est dans grotte-aux-marees_serveur.js.
// Chaque fonction d'une route s'exécute à part : elle recharge donc son module avec require().

// POST /api/grotte/<fonction> : sauver, charger, amis, ajouter_ami, retirer_ami, envoyer_colis, recevoir
routerAdd("POST", "/api/grotte/{fn}", (e) => require(`${__hooks}/grotte-aux-marees_serveur.js`).appel(e));
