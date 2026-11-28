#!/usr/bin/env bash
. "$(dirname "$0")/commun.sh"
case "${1:?Usage : $0 <1|2|3>}" in
  1)
    docker kill p6-pg >/dev/null
    docker run --rm -v p6_pgdata:/pg postgres:18 bash -c 'rm -rf /pg/*'
    echo "Sinistre 1 pret : serveur arrete, PGDATA efface, depot local intact." ;;
  2)
    pg_sauvegarde mc rm --recursive --force --versions s3/pgbackrest/boutique/ 2>&1 | tail -1 || true
    docker kill p6-pg >/dev/null
    docker run --rm -v p6_pgdata:/pg -v p6_repo-local:/repo postgres:18 bash -c \
      'rm -rf /pg/* /repo/*; echo "Vos fichiers sont chiffres. Payez." > /pg/LISEZMOI.txt'
    echo "Sinistre 2 pret : rancongiciel, PGDATA et depot local detruits, tentative d'effacement MinIO refusee." ;;
  3)
    sql "INSERT INTO ventes.produits (libelle, prix) VALUES ('Temoin test restauration', 1)" >/dev/null
    H=$(sql "SELECT now()")
    sleep 2
    sql "DROP TABLE ventes.paiements" >/dev/null
    echo "Sinistre 3 pret : DROP TABLE ventes.paiements."
    echo "Heure H a noter pour le scenario 3 : $H" ;;
  *) echo "Scenario inconnu"; exit 1 ;;
esac
