# Backup e ripristino

Ogni notte alle `BACKUP_HOUR` (fuso `TZ`) il servizio `backup` salva in `BACKUP_DIR`:

- il dump del database, `db-AAAAMMGG-hhmmss.dump`;
- l'archivio degli allegati, `attachments-AAAAMMGG-hhmmss.tar.gz`;
- l'archivio di Authelia e lldap, `authelia-AAAAMMGG-hhmmss.tar.gz`: utenti, gruppi e password cifrate (lldap),
  sessioni di Authelia e i segreti, compresa la chiave che cifra il database di Authelia e quella che firma i token.
  Contiene segreti: la copia fuori dalla VPS va cifrata (es. `restic`).

Le [foto](foto.md) non sono in questi archivi: stanno in Immich, che ha il suo backup (vedi
[Foto con Immich](foto.md#backup)).

Nell'archivio degli allegati ogni viaggio ha una cartella `<numero> - <nome del viaggio>` (lo stesso nome
dell'album delle [foto](foto.md)), con `Receipt/` per gli scontrini (i file collegati a una spesa) e `Documents/`
per tutti gli altri; ogni file tiene il suo nome con un pezzo del suo id, per esempio
`12 - Roma in primavera/Receipt/scontrino bar (0193ab12).jpg`. Quando il viaggio cambia nome, o un file passa da
documento a scontrino, l'API sposta i file entro pochi secondi (e ricontrolla tutto ogni 30 minuti); i file salvati
prima di questa versione in `trips/<id del viaggio>/` si spostano al primo avvio. Il database dice dove sta ogni
file, quindi un backup preso durante uno spostamento si ripristina comunque: al primo avvio l'API rimette a posto
quello che non è nella cartella giusta. Backup e ripristino copiano la cartella degli allegati intera, quindi non
dipendono da questa struttura.

Alla fine di ogni backup, riuscito o no, `backup.sh` scrive l'esito in `BACKUP_DIR/last-backup.json`: la pagina
[Stato del sistema](produzione.md#stato-del-sistema) mostra l'età dell'ultimo backup e, se l'ultimo non è riuscito,
il messaggio di errore (es. `pg_dump: ... password authentication failed`). Un archivio degli allegati con un file
cambiato durante la copia (`tar` esce con 1) vale comunque come backup riuscito.

Tiene `BACKUP_KEEP_DAYS` giorni (predefinito 14). Il backup avviene un'ora prima del controllo degli
aggiornamenti di Watchtower, così prima di ogni migrazione del database c'è una copia recente.

Dopo l'[eliminazione di un account](accesso.md#eliminare-un-account) i suoi dati restano nei backup più vecchi
finché non scadono: ripristinando uno di quei backup l'account torna com'era, e va eliminato di nuovo.

!!! tip "Copia fuori dalla VPS"
    Un backup sulla stessa macchina non protegge da un guasto del disco o della VPS: copiare la cartella anche
    su uno storage esterno, ad esempio con `rclone` o `restic` da cron.

## Backup immediato

```bash
docker compose -f infra/docker-compose.yml --env-file infra/.env.production run --rm backup now
```

## Ripristino

```bash
infra/scripts/restore.sh infra/backups/db-20270410-030000.dump infra/backups/attachments-20270410-030000.tar.gz \
  infra/backups/authelia-20270410-030000.tar.gz
```

Lo script chiede conferma, ferma l'API, sostituisce database, allegati e Authelia/lldap e la riavvia. Gli archivi
sono facoltativi (si riconoscono dal nome): senza, si ripristina solo il database. Su una VPS con un altro dominio,
dopo il ripristino rilanciare `infra/scripts/authelia-setup.sh` e `deploy.sh`.

Se si ripristina un backup fatto con una versione precedente dell'app, fissare prima `IMAGE_TAG` a quella
versione: all'avvio l'API più recente aggiornerebbe di nuovo lo schema.
