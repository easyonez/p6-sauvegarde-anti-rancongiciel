# P6 - Sauvegarde anti-rançongiciel

Projet du module Sécurité des bases de données (Master MSI, AFORP).

L'idée : avoir des sauvegardes de la base `boutique` que l'attaquant ne peut ni lire ni effacer, même s'il est root sur le serveur PostgreSQL.

## Ce qu'il y a dedans

- PostgreSQL 18 + pgBackRest 2.60, avec deux dépôts chiffrés : un local (`repo1`) et un dans MinIO (`repo2`)
- MinIO avec verrouillage d'objet en mode COMPLIANCE (7 jours) sur les buckets `pgbackrest` et `dumps`
- un compte S3 dédié à la sauvegarde, qui ne peut pas supprimer de version ni toucher à la rétention
- un dump logique `pg_dump -Fc` chiffré avec gpg (clé publique sur le serveur, clé privée à part)
- archivage des WAL en continu (`archive_timeout = 60`) pour le PITR
- MinIO sur un réseau Docker séparé de la production

Schéma : `schemas/architecture.png`

## Lancer

Il faut Docker et Docker Compose.

```bash
make installer
make sauvegarde
```

`make installer` génère les mots de passe dans `.env`, les certificats TLS dans `pki/` et la clé gpg dans `gpg/` (publique) et `coffre/` (privée). Aucun de ces fichiers n'est dans le dépôt.

## Les tests

```bash
make preuve      # tentatives de suppression dans MinIO (refusées)
make pitr        # DROP TABLE puis restauration à l'heure d'avant
make dump        # restauration du dump chiffré
make mesures     # RPO / RTO, 9 essais (~25 min)
```

Pour rejouer un sinistre à la main : `make sinistre-1` (base détruite), `make sinistre-2` (rançongiciel : base + dépôt local détruits), `make sinistre-3` (DROP TABLE).

Les sorties de nos tests sont dans `preuves/` et les captures d'écran dans `captures/`.

## Résultats

| Scénario | RPO max | RTO max |
|---|---|---|
| restauration depuis le dépôt local | 41,7 s | 14,2 s |
| rançongiciel, restauration depuis MinIO | 46,9 s | 24,2 s |
| idem sans `archive_timeout` | 513,9 s | 30,2 s |
| PITR | - | 21,0 s |

Objectifs : RPO ≤ 2 min, RTO ≤ 15 min.

## Remarques

- L'image MinIO officielle n'est plus distribuée, on utilise `pgsty/minio` en version fixe.
- Le compte de sauvegarde garde `s3:DeleteObject` : sans ce droit pgBackRest plante à chaque backup (il supprime le fichier `latest`). Dans un bucket versionné ça ne pose qu'un marqueur, les versions restent. `s3:DeleteObjectVersion` est interdit.
- Avec le verrou COMPLIANCE, rien ne peut être supprimé avant 7 jours, même par root. Pour tout remettre à zéro dans le labo : `make reset` (supprime les volumes).
