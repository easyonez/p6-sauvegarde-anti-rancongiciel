#!/usr/bin/env bash
# usage : ARCHIVE_TIMEOUT=60 ./scripts/04_rpo_rto.sh <1|2> [duree]
. "$(dirname "$0")/commun.sh"
REPO="${1:?Usage : $0 <1|2> [duree]}"
DUREE="${2:-$(( 70 + RANDOM % 60 ))}"
export ARCHIVE_TIMEOUT="${ARCHIVE_TIMEOUT:-60}"
LOG=$(mktemp)

titre "0. Configuration : archive_timeout=$ARCHIVE_TIMEOUT, restauration depuis repo$REPO"
docker compose up -d --no-deps pg 2>/dev/null
until [ "$(sql "SHOW archive_timeout" 2>/dev/null)" != "" ]; do sleep 0.5; done
echo "archive_timeout = $(sql "SHOW archive_timeout")"
AVANT=$(sql "SELECT (SELECT count(*) FROM ventes.clients)||'/'||(SELECT count(*) FROM ventes.commandes)||'/'||(SELECT count(*) FROM ventes.paiements)")
echo "comptages avant sinistre clients/commandes/paiements : $AVANT"

titre "1. Activite : un battement par seconde pendant $DUREE s"
( while :; do
    docker exec -u postgres p6-pg psql -q -X -d boutique -Atc \
      "INSERT INTO supervision.battement DEFAULT VALUES RETURNING id||' '||t" >> "$LOG" 2>/dev/null || true
    sleep 1
  done ) &
ECRIVAIN=$!
sleep "$DUREE"

titre "2. Sinistre"
echo "archiveur juste avant le sinistre (dernier WAL archive | heure | echecs) : $(sql "SELECT last_archived_wal||' | '||last_archived_time||' | '||failed_count FROM pg_stat_archiver")"
docker kill p6-pg >/dev/null
kill $ECRIVAIN; wait $ECRIVAIN 2>/dev/null || true
DERNIER=$(grep -E '^[0-9]+ ' "$LOG" | tail -1)
echo "heure de l'incident (dernier battement valide) : $DERNIER"
if [ "$REPO" = 2 ]; then
  docker run --rm -v p6_pgdata:/pg -v p6_repo-local:/repo postgres:18 bash -c \
    'rm -rf /pg/* /repo/*; echo "Vos fichiers sont chiffres. Payez." > /pg/LISEZMOI.txt'
  echo "rancongiciel : PGDATA et depot local detruits"
else
  docker run --rm -v p6_pgdata:/pg postgres:18 bash -c 'rm -rf /pg/*'
  echo "PGDATA detruit, depot local intact"
fi

titre "3. Decision de restaurer : chronometre demarre"
T0=$(date +%s.%N)
docker compose rm -sf pg >/dev/null 2>&1
docker volume rm p6_pgdata >/dev/null
[ "$REPO" = 2 ] && docker volume rm p6_repo-local >/dev/null
docker compose run --rm --no-deps -u postgres pg bash -c \
  "mkdir -p -m 700 \"\$PGDATA\" && pgbackrest --stanza=boutique --repo=$REPO restore" \
  2>&1 | grep -E "restore backup set|restore command end"
docker compose up -d --no-deps pg 2>/dev/null
until [ "$(sql "SELECT pg_is_in_recovery()" 2>/dev/null)" = "f" ]; do sleep 0.2; done
APRES=$(sql "SELECT (SELECT count(*) FROM ventes.clients)||'/'||(SELECT count(*) FROM ventes.commandes)||'/'||(SELECT count(*) FROM ventes.paiements)")
T1=$(date +%s.%N)
RESTAURE=$(sql "SELECT id||' '||t FROM supervision.battement ORDER BY id DESC LIMIT 1")
echo "premiere requete reussie, comptages apres : $APRES"
echo "dernier battement restaure : $RESTAURE"

titre "4. Mesures"
RPO=$(sql "SELECT round(extract(epoch FROM '${DERNIER#* }'::timestamptz - '${RESTAURE#* }'::timestamptz)::numeric, 1)")
PERDUS=$(grep -E '^[0-9]+ ' "$LOG" | awk -v r="${RESTAURE#* }" '($2" "$3) > r' | wc -l)
RTO=$(printf '%.1f' "$(echo "$T1 - $T0" | bc)")
echo "RPO mesure : $RPO s ($PERDUS battements perdus)"
echo "RTO mesure : $RTO s"
[ -f preuves/mesures.csv ] || echo "date;repo;archive_timeout;duree_activite_s;rpo_s;battements_perdus;rto_s;avant;apres" > preuves/mesures.csv
echo "$(date '+%F %T');repo$REPO;$ARCHIVE_TIMEOUT;$DUREE;$RPO;$PERDUS;$RTO;$AVANT;$APRES" >> preuves/mesures.csv

titre "5. Retour a la normale : stanza verifiee, nouvelle sauvegarde complete"
pg_sauvegarde pgbackrest --stanza=boutique stanza-create 2>&1 | grep -E "command end"
for repo in 1 2; do
  pg_sauvegarde pgbackrest --stanza=boutique --repo=$repo --type=full backup 2>&1 | grep "new backup label"
done
rm -f "$LOG"
