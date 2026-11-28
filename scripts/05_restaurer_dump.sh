#!/usr/bin/env bash
. "$(dirname "$0")/commun.sh"
TMP=$(mktemp -d)
T0=$(date +%s.%N)

titre "1. Recuperation du dernier dump (poste de restauration, compte admin stockage)"
DUMP=$(mc_admin ls admin/dumps/ | awk '/dump.gpg/{print $NF}' | sort | tail -1)
mc_admin cat "admin/dumps/$DUMP" > "$TMP/$DUMP"
mc_admin cat "admin/dumps/${DUMP%.dump.gpg}.sha256" > "$TMP/SHA256SUMS"
mc_admin retention info "admin/dumps/$DUMP"

titre "2. Empreinte et chiffrement"
(cd "$TMP" && sha256sum -c SHA256SUMS)

titre "3. Dechiffrement avec la cle privee du coffre et restauration dans boutique_restauree"
sql "DROP DATABASE IF EXISTS boutique_restauree" >/dev/null
docker exec -u postgres p6-pg createdb boutique_restauree
docker run --rm -v "$TMP:/d:ro" -v "$P6/coffre:/coffre:ro" postgres:18 bash -c '
  export GNUPGHOME=$(mktemp -d)
  gpg --batch -q --pinentry-mode loopback --passphrase-file /coffre/passphrase_gpg.txt --import /coffre/privee.asc 2>/dev/null
  gpg --batch -v --pinentry-mode loopback --passphrase-file /coffre/passphrase_gpg.txt --decrypt /d/'"$DUMP"' 2>/tmp/e
  grep -iE "encrypted with|AES" /tmp/e >&2' \
  | docker exec -i -u postgres p6-pg pg_restore --no-owner -d boutique_restauree
docker exec -u postgres p6-pg psql -X -d boutique_restauree -Atc \
  "SELECT 'clients|'||(SELECT count(*) FROM ventes.clients)||'  commandes|'||(SELECT count(*) FROM ventes.commandes)||'  paiements|'||(SELECT count(*) FROM ventes.paiements)"
T1=$(date +%s.%N)
printf 'RTO mesure (dump logique) : %.1f s\n' "$(echo "$T1 - $T0" | bc)"
rm -rf "$TMP"
