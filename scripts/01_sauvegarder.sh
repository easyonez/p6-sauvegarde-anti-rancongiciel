#!/usr/bin/env bash
. "$(dirname "$0")/commun.sh"
TYPE="${1:-full}"
H=$(date +%Y%m%d_%H%M%S)

titre "Sauvegarde physique $TYPE"
for repo in 1 2; do
  pg_sauvegarde pgbackrest --stanza=boutique --repo=$repo --type="$TYPE" backup
done

titre "Sauvegarde logique chiffree (gpg, cle publique)"
pg_sauvegarde bash -c "
  set -euo pipefail
  export GNUPGHOME=\$(mktemp -d)
  mkdir -p /var/lib/pgbackrest/dumps && cd /var/lib/pgbackrest/dumps
  pg_dump -Fc -d boutique \
    | gpg --batch --trust-model always --recipient-file /etc/p6/publique.asc --cipher-algo AES256 --encrypt -o boutique_$H.dump.gpg
  sha256sum boutique_$H.dump.gpg > boutique_$H.sha256
  mc cp -q boutique_$H.dump.gpg boutique_$H.sha256 s3/dumps/
  ls -l boutique_$H.*"

titre "Inventaire"
pg_sauvegarde pgbackrest --stanza=boutique info
