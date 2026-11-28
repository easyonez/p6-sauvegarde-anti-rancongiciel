#!/usr/bin/env bash
. "$(dirname "$0")/commun.sh"
RETENTION="${RETENTION:-7d}"

titre "1. Secrets (.env)"
if [ ! -f .env ]; then
  r() { openssl rand -base64 24 | tr -d '/+='; }
  cat > .env <<EOF
POSTGRES_PASSWORD=$(r)
MINIO_ROOT_USER=admin-stockage
MINIO_ROOT_PASSWORD=$(r)
S3_SAUVEGARDE_USER=pgbackrest
S3_SAUVEGARDE_PASSWORD=$(r)
REPO1_CIPHER_PASS=$(r)
REPO2_CIPHER_PASS=$(r)
EOF
  chmod 600 .env
  set -a; . ./.env; set +a
fi
echo ".env pret"

titre "2. PKI TLS pour MinIO"
if [ ! -f pki/ca.crt ]; then
  mkdir -p pki/minio
  openssl req -x509 -newkey rsa:3072 -nodes -days 825 -subj "/CN=P6 CA" \
    -keyout pki/ca.key -out pki/ca.crt 2>/dev/null
  openssl req -newkey rsa:3072 -nodes -subj "/CN=minio" \
    -keyout pki/minio/private.key -out pki/minio.csr 2>/dev/null
  printf 'subjectAltName=DNS:minio,DNS:localhost,IP:127.0.0.1\n' > pki/san.ext
  openssl x509 -req -in pki/minio.csr -CA pki/ca.crt -CAkey pki/ca.key -CAcreateserial \
    -days 825 -extfile pki/san.ext -out pki/minio/public.crt 2>/dev/null
  chmod 644 pki/minio/private.key pki/ca.crt
fi
echo "certificat MinIO signe par pki/ca.crt"

titre "3. Cle gpg asymetrique (publique sur le serveur, privee au coffre)"
if [ ! -f gpg/publique.asc ]; then
  mkdir -p gpg coffre && chmod 700 coffre
  openssl rand -base64 32 > coffre/passphrase_gpg.txt
  docker run --rm -u "$(id -u):$(id -g)" -v "$P6:/p6" -e HOME=/tmp postgres:18 bash -c '
    set -e; export GNUPGHOME=$(mktemp -d)
    gpg --batch --pinentry-mode loopback --passphrase-file /p6/coffre/passphrase_gpg.txt \
        --quick-gen-key "Sauvegardes P6 <sauvegarde@p6.local>" rsa3072 encr never
    gpg --armor --export > /p6/gpg/publique.asc
    gpg --batch --pinentry-mode loopback --passphrase-file /p6/coffre/passphrase_gpg.txt \
        --armor --export-secret-keys > /p6/coffre/privee.asc'
  chmod 600 coffre/*
fi
echo "gpg/publique.asc -> serveur ; coffre/privee.asc + passphrase -> hors ligne"

titre "4. Demarrage"
docker compose up -d --build
until docker exec p6-pg pg_isready -q 2>/dev/null; do sleep 1; done
until docker exec -u postgres p6-pg psql -d boutique -Atc "select 1" >/dev/null 2>&1; do sleep 1; done

titre "5. MinIO : buckets verrouilles en mode COMPLIANCE ($RETENTION)"
until mc_admin ready admin >/dev/null 2>&1; do sleep 1; done
for b in pgbackrest dumps; do
  mc_admin mb --ignore-existing --with-lock "admin/$b"
  mc_admin retention set --default COMPLIANCE "$RETENTION" "admin/$b"
done
mc_admin ilm rule add --noncurrent-expire-days 8 --expire-delete-marker admin/pgbackrest >/dev/null 2>&1 || true
mc_admin admin policy create admin p6-sauvegarde /scripts/politique_sauvegarde.json
mc_admin admin user add admin "$S3_SAUVEGARDE_USER" "$S3_SAUVEGARDE_PASSWORD"
mc_admin admin policy attach admin p6-sauvegarde --user "$S3_SAUVEGARDE_USER" 2>/dev/null || true
mc_admin retention info --default admin/pgbackrest

titre "6. pgBackRest : stanza + controle de l'archivage"
pg_sauvegarde pgbackrest --stanza=boutique stanza-create
pg_sauvegarde pgbackrest --stanza=boutique check

echo; echo "Installation terminee. Etape suivante : ./scripts/01_sauvegarder.sh full"
