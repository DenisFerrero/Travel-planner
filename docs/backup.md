# Backup e ripristino

Ogni notte alle `BACKUP_HOUR` (fuso `TZ`) il servizio `backup` salva in `BACKUP_DIR`:

- il dump del database, `db-AAAAMMGG-hhmmss.dump`;
- l'archivio degli allegati, `attachments-AAAAMMGG-hhmmss.tar.gz`.

Tiene `BACKUP_KEEP_DAYS` giorni (predefinito 14). Il backup avviene un'ora prima del controllo degli
aggiornamenti di Watchtower, così prima di ogni migrazione del database c'è una copia recente.

!!! tip "Copia fuori dalla VPS"
    Un backup sulla stessa macchina non protegge da un guasto del disco o della VPS: copiare la cartella anche
    su uno storage esterno, ad esempio con `rclone` o `restic` da cron.

## Backup immediato

```bash
docker compose -f infra/docker-compose.yml --env-file infra/.env.production run --rm backup now
```

## Ripristino

```bash
infra/scripts/restore.sh infra/backups/db-20270410-030000.dump infra/backups/attachments-20270410-030000.tar.gz
```

Lo script chiede conferma, ferma l'API, sostituisce database e allegati e la riavvia. L'archivio degli allegati è
facoltativo: senza, si ripristina solo il database.

Se si ripristina un backup fatto con una versione precedente dell'app, fissare prima `IMAGE_TAG` a quella
versione: all'avvio l'API più recente aggiornerebbe di nuovo lo schema.
