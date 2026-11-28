#!/usr/bin/env bash
. "$(dirname "$0")/commun.sh"
set +e
OBJ=boutique/backup/boutique/backup.info
attaque() { echo; echo "\$ $*"; "$@" 2>&1 | tail -3; echo "-> code retour $?"; }

titre "Etat : verrouillage et versions"
mc_admin retention info --default admin/pgbackrest
mc_admin retention info admin/pgbackrest/$OBJ
VID=$(mc_admin ls --versions --json admin/pgbackrest/$OBJ | grep '"key":"backup.info"' | grep -v isDeleteMarker | head -1 | sed 's/.*"versionId":"\([^"]*\)".*/\1/')
echo "version visee : $VID"

titre "A. Attaquant root sur le serveur PostgreSQL (identifiants pgBackRest)"
attaque pg_sauvegarde mc rm --version-id "$VID" s3/pgbackrest/$OBJ
attaque pg_sauvegarde mc rm --recursive --force --versions s3/pgbackrest/boutique/
attaque pg_sauvegarde mc retention clear --version-id "$VID" s3/pgbackrest/$OBJ
attaque pg_sauvegarde mc rb --force s3/pgbackrest
DUMP=$(mc_admin ls admin/dumps/ | awk '/dump.gpg/{print $NF}' | tail -1)
attaque pg_sauvegarde mc cat s3/dumps/$DUMP

titre "B. Administrateur MinIO root (compte vole) : le mode COMPLIANCE refuse aussi"
attaque mc_admin rm --version-id "$VID" admin/pgbackrest/$OBJ
attaque mc_admin rm --recursive --force --versions --bypass admin/pgbackrest/boutique/
attaque mc_admin retention set --version-id "$VID" COMPLIANCE 1d admin/pgbackrest/$OBJ
attaque mc_admin retention clear --version-id "$VID" admin/pgbackrest/$OBJ
attaque mc_admin rb --force admin/pgbackrest

titre "C. Contenu lisible ? (chiffrement cote client)"
echo "pgBackRest (aes-256-cbc) :"; mc_admin cat admin/pgbackrest/$OBJ | head -c 16 | od -c | head -1
echo "dump logique (gpg RSA 3072) :"; mc_admin cat admin/dumps/$DUMP | head -c 64 | file -

titre "D. Effacement simple et ecrasement : seule la vue change, les versions restent"
attaque pg_sauvegarde bash -c "echo CHIFFRE_PAR_RANCON | mc pipe s3/pgbackrest/$OBJ"
attaque pg_sauvegarde mc rm s3/pgbackrest/$OBJ
mc_admin ls --versions admin/pgbackrest/$OBJ | grep -v copy
echo "Retour a la version d'origine :"
mc_admin cp --version-id "$VID" admin/pgbackrest/$OBJ admin/pgbackrest/$OBJ
mc_admin ls --versions admin/pgbackrest/$OBJ | grep -v copy
CONTENEUR=p6-pg; pg_sauvegarde pgbackrest --stanza=boutique --repo=2 info | head -2

titre "E. Le verrouillage ne s'active qu'a la creation du bucket"
mc_admin mb --ignore-existing admin/test-sans-verrou >/dev/null
attaque mc_admin retention set --default COMPLIANCE 7d admin/test-sans-verrou
mc_admin rb --force admin/test-sans-verrou >/dev/null
