SHELL := /bin/bash
.PHONY: installer sauvegarde incr preuve pitr mesures dump sinistre-1 sinistre-2 sinistre-3 reset

installer:
	./scripts/00_installer.sh

sauvegarde:
	./scripts/01_sauvegarder.sh full

incr:
	./scripts/01_sauvegarder.sh incr

preuve:
	./scripts/02_preuve_immuable.sh 2>&1 | tee preuves/02_preuve_immuable.txt

pitr:
	./scripts/03_pitr.sh

mesures:
	for i in 1 2 3; do ARCHIVE_TIMEOUT=60 ./scripts/04_rpo_rto.sh 2 > preuves/04_minio_at60_essai$$i.txt 2>&1; done
	for i in 1 2 3; do ARCHIVE_TIMEOUT=0 ./scripts/04_rpo_rto.sh 2 > preuves/04_minio_at0_essai$$i.txt 2>&1; done
	for i in 1 2 3; do ARCHIVE_TIMEOUT=60 ./scripts/04_rpo_rto.sh 1 > preuves/04_local_at60_essai$$i.txt 2>&1; done
	ARCHIVE_TIMEOUT=60 docker compose up -d --no-deps pg
	cat preuves/mesures.csv

dump:
	./scripts/05_restaurer_dump.sh 2>&1 | tee preuves/06_restauration_dump.txt

sinistre-1 sinistre-2 sinistre-3:
	./scripts/06_preparer_sinistre.sh $(subst sinistre-,,$@)

reset:
	@read -p "Supprimer conteneurs et volumes ? (OUI) " r; [ "$$r" = OUI ]
	docker compose --profile restau down -v
