-- =====================================================================
-- Base « boutique » du labo — schéma ventes + données fictives
-- Données générées de façon déterministe : 200 clients, 20 produits,
-- 600 commandes, 600 paiements, 6 comptes applicatifs.
-- ATTENTION : contient volontairement des pratiques interdites
-- (PAN et CVV en clair, mots de passe en MD5 non salé) à repérer au Jour 1.
-- =====================================================================
CREATE DATABASE boutique;
\connect boutique

CREATE SCHEMA ventes;

CREATE TABLE ventes.clients (
  id               serial PRIMARY KEY,
  nom              text NOT NULL,
  prenom           text NOT NULL,
  email            text UNIQUE NOT NULL,
  telephone        text,
  ville            text,
  region           text CHECK (region IN ('Nord','Sud','Est','Ouest','IDF')),
  iban             text,
  date_naissance   date,
  date_inscription date DEFAULT current_date
);

CREATE TABLE ventes.produits (
  id      serial PRIMARY KEY,
  libelle text NOT NULL,
  prix    numeric(10,2) NOT NULL
);

CREATE TABLE ventes.commandes (
  id            serial PRIMARY KEY,
  client_id     int REFERENCES ventes.clients(id),
  produit_id    int REFERENCES ventes.produits(id),
  region        text,
  date_commande date,
  quantite      int,
  montant       numeric(10,2),
  statut        text
);

CREATE TABLE ventes.paiements (
  id            serial PRIMARY KEY,
  commande_id   int REFERENCES ventes.commandes(id),
  titulaire     text,
  pan           text,        -- numéro de carte EN CLAIR : interdit par PCI DSS
  cvv           text,        -- cryptogramme STOCKÉ : interdit par PCI DSS
  expiration    text,
  date_paiement timestamp
);

CREATE TABLE ventes.utilisateurs (
  id    serial PRIMARY KEY,
  login text UNIQUE NOT NULL,
  mdp   text NOT NULL,         -- MD5 non salé : interdit
  role  text NOT NULL
);

-- ---------- données ----------
WITH n AS (SELECT ARRAY['Martin','Bernard','Dubois','Thomas','Robert','Richard','Petit','Durand','Leroy','Moreau',
                        'Simon','Laurent','Lefebvre','Michel','Garcia','David','Bertrand','Roux','Vincent','Fournier'] AS noms,
                  ARRAY['Camille','Lucas','Léa','Hugo','Chloé','Louis','Emma','Nathan','Inès','Yanis',
                        'Sarah','Adam','Manon','Rayan','Jade','Mohamed','Lina','Gabriel','Zoé','Karim'] AS prenoms,
                  ARRAY['Lille','Marseille','Strasbourg','Nantes','Paris','Rouen','Nice','Metz','Rennes','Créteil'] AS villes,
                  ARRAY['Nord','Sud','Est','Ouest','IDF','Nord','Sud','Est','Ouest','IDF'] AS regions)
INSERT INTO ventes.clients (nom, prenom, email, telephone, ville, region, iban, date_naissance, date_inscription)
SELECT n.noms[1 + (i % 20)], n.prenoms[1 + ((i * 7) % 20)],
       lower(n.prenoms[1 + ((i * 7) % 20)]) || '.' || lower(n.noms[1 + (i % 20)]) || i || '@exemple.fr',
       '06' || lpad(((i * 7919) % 100000000)::text, 8, '0'),
       n.villes[1 + (i % 10)], n.regions[1 + (i % 10)],
       'FR76' || lpad(((i * 104729) % 10000000000)::text, 10, '0') || lpad((i * 31)::text, 13, '0'),
       date '1960-01-01' + (i * 97 % 15000),
       date '2023-01-01' + (i * 5 % 1000)
FROM n, generate_series(1, 200) AS i;

INSERT INTO ventes.produits (libelle, prix)
SELECT 'Produit ' || lpad(i::text, 2, '0'), round((9.9 + i * 13.5)::numeric, 2)
FROM generate_series(1, 20) AS i;

INSERT INTO ventes.commandes (client_id, produit_id, region, date_commande, quantite, montant, statut)
SELECT c.id, p.id, c.region, date '2025-01-01' + (i * 3 % 600), 1 + i % 4,
       p.prix * (1 + i % 4),
       (ARRAY['payée','expédiée','livrée','annulée'])[1 + i % 4]
FROM generate_series(1, 600) AS i
JOIN ventes.clients  c ON c.id = 1 + (i * 37 % 200)
JOIN ventes.produits p ON p.id = 1 + (i % 20);

INSERT INTO ventes.paiements (commande_id, titulaire, pan, cvv, expiration, date_paiement)
SELECT co.id, cl.prenom || ' ' || cl.nom,
       '4970' || lpad(((co.id::bigint * 7919 * 104729) % 1000000000000)::text, 12, '0'),
       lpad((co.id * 37 % 1000)::text, 3, '0'),
       lpad((1 + co.id % 12)::text, 2, '0') || '/' || (27 + co.id % 4),
       co.date_commande + time '14:00'
FROM ventes.commandes co JOIN ventes.clients cl ON cl.id = co.client_id;

INSERT INTO ventes.utilisateurs (login, mdp, role) VALUES
  ('admin',      md5('admin'),       'administrateur'),
  ('j.dupont',   md5('Soleil2024'),  'commercial'),
  ('m.bernard',  md5('azerty'),      'support'),
  ('s.leroy',    md5('Password1'),   'comptable'),
  ('k.amrani',   md5('123456'),      'commercial'),
  ('l.moreau',   md5('Boutique!75'), 'analyste');
