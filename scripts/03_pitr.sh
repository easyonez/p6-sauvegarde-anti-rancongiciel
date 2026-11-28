#!/usr/bin/env bash
. "$(dirname "$0")/commun.sh"
DC="docker compose --profile restau"

titre "1. Activite puis erreur humaine"
sql "INSERT INTO ventes.produits (libelle, prix) VALUES ('Produit ajoute apres la sauvegarde', 42) RETURNING id, libelle"
CIBLE=$(sql "SELECT now()")
echo "heure cible : $CIBLE"
sleep 2
sql "DROP TABLE ventes.paiements"
echo "DROP TABLE ventes.paiements a $(sql "SELECT now()")"
pg_sauvegarde pgbackrest --stanza=boutique check >/dev/null
echo "WAL archives jusqu'au DROP inclus"

titre "2. Restauration dans une instance separee (repo2 = MinIO immuable)"
T0=$(date +%s.%N)
$DC rm -sf pg-restau >/dev/null 2>&1
docker volume rm -f p6_pgrestau >/dev/null
$DC run --rm --no-deps -u postgres -e CIBLE="$CIBLE" pg-restau bash -c \
  'mkdir -p -m 700 "$PGDATA" && pgbackrest --stanza=boutique --repo=2 --type=time --target="$CIBLE" --target-action=promote restore' \
  2>&1 | grep -E "restore command (begin|end)|repo2: restore backup set"
$DC up -d --no-deps pg-restau 2>/dev/null
until [ "$(CONTENEUR=p6-pg-restau sql "SELECT pg_is_in_recovery()" 2>/dev/null)" = "f" ]; do sleep 0.5; done
T1=$(date +%s.%N)
docker logs p6-pg-restau 2>&1 | grep -E "starting point-in-time|recovery stopping|archive recovery complete|ready to accept"

titre "3. Verification"
echo "production   : paiements = $(sql "SELECT to_regclass('ventes.paiements')")(vide = table absente)"
CONTENEUR=p6-pg-restau sql "SELECT 'restauree    : paiements = '||count(*) FROM ventes.paiements"
CONTENEUR=p6-pg-restau sql "SELECT 'restauree    : produit '||id||' = '||libelle FROM ventes.produits WHERE libelle LIKE 'Produit ajoute%'"
printf 'duree de restauration PITR : %.1f s\n' "$(echo "$T1 - $T0" | bc)"

titre "4. Reinjection de la table dans la production"
docker exec -u postgres p6-pg-restau pg_dump -d boutique -t ventes.paiements \
  | docker exec -i -u postgres p6-pg psql -q -X -d boutique >/dev/null
sql "SELECT 'production   : paiements = '||count(*) FROM ventes.paiements"
$DC stop pg-restau 2>/dev/null
