/// <reference path="../pb_data/types.d.ts" />
// La Grotte aux marées (lot 3) : la partie en ligne de chaque joueur, et les colis entre amis.
// Les collections sont fermées (règles nulles) : le jeu passe par les routes /api/grotte/… de grotte-aux-marees.pb.js.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  const parties = new Collection({
    type: "base", name: "grotte_parties",
    listRule: null, viewRule: null, createRule: null, updateRule: null, deleteRule: null,
    fields: [
      { name: "user", type: "relation", required: true, collectionId: users.id, cascadeDelete: true, maxSelect: 1 },
      { name: "partie", type: "json", required: true, maxSize: 2000000 },
      { name: "created", type: "autodate", onCreate: true, onUpdate: false },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
    indexes: ["CREATE UNIQUE INDEX idx_grotte_parties_user ON grotte_parties (user)"],
  });
  app.save(parties);
  const colis = new Collection({
    type: "base", name: "grotte_colis",
    listRule: null, viewRule: null, createRule: null, updateRule: null, deleteRule: null,
    fields: [
      { name: "destinataire", type: "relation", required: true, collectionId: users.id, cascadeDelete: true, maxSelect: 1 },
      { name: "expediteur", type: "relation", required: true, collectionId: users.id, cascadeDelete: true, maxSelect: 1 },
      { name: "contenu", type: "json", required: true, maxSize: 2000 },
      { name: "nombre", type: "number", min: 1, max: 500 },
      { name: "created", type: "autodate", onCreate: true, onUpdate: false },
    ],
    indexes: [
      "CREATE INDEX idx_grotte_colis_dest ON grotte_colis (destinataire)",
      "CREATE INDEX idx_grotte_colis_exp ON grotte_colis (expediteur, created)",
    ],
  });
  app.save(colis);
}, (app) => {
  app.delete(app.findCollectionByNameOrId("grotte_colis"));
  app.delete(app.findCollectionByNameOrId("grotte_parties"));
});
