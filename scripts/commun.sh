set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
P6="$PWD"
[ -f .env ] && set -a && . ./.env && set +a
MC_IMAGE=pgsty/mc:RELEASE.2026-11-12T00-00-00Z

mc_admin() {
  docker run --rm -i --network p6_stockage \
    -v "$P6/pki/ca.crt:/ca.crt:ro" -v "$P6/scripts:/scripts:ro" -e SSL_CERT_FILE=/ca.crt \
    -e "MC_HOST_admin=https://$MINIO_ROOT_USER:$MINIO_ROOT_PASSWORD@minio:9000" \
    "$MC_IMAGE" "$@"
}

pg_sauvegarde() { docker exec -u postgres p6-pg "$@"; }

sql() { docker exec -u postgres "${CONTENEUR:-p6-pg}" psql -X -v ON_ERROR_STOP=1 -d boutique -Atc "$1"; }

titre() { printf '\n===== %s =====\n' "$*"; }
