# Backup e ripristino

I dati di Travel Planner hanno tre backup notturni, ognuno con il suo ripristino:

| Cosa | Chi fa il backup | Dove | Ripristino |
|---|---|---|---|
| database (viaggi, luoghi, spese, account...) | homelab-edge | `database/backups/travelplanner` di homelab-edge | `python3 database/database.py restore` ([Database](#database)) |
| allegati (scontrini e documenti) | servizio `backup` di Travel Planner | `BACKUP_DIR` (`infra/backups`) | `infra/scripts/restore.sh` ([Allegati](#allegati)) |
| accesso (Authelia e lldap) | kit di homelab-edge | `kit/backups` di homelab-edge | `kit/restore.sh` ([Accesso](#accesso)) |

Le [foto](foto.md) non sono in questi archivi: stanno in Immich, che ha il suo backup (vedi
[Foto con Immich](foto.md#backup)).

La pagina [Stato del sistema](produzione.md#stato-del-sistema) mostra tutti e tre: età e dimensione dell'ultimo
backup e, se non è riuscito, il messaggio di errore. I backup avvengono prima del controllo degli aggiornamenti di
Watchtower (alle 4:00): il database alle 03:30, gli allegati subito dopo, alle 03:45 (vedi [Ripristino
coerente](#ripristino-coerente)). Se il dump del database non è riuscito, l'aggiornamento dell'API è rimandato alla
notte dopo ([Aggiornamenti](produzione.md#aggiornamenti-automatici)).

Dopo l'[eliminazione di un account](accesso.md#eliminare-un-account) i suoi dati restano nei backup più vecchi
finché non scadono: ripristinando uno di quei backup l'account torna com'era, e va eliminato di nuovo.

!!! tip "Copia fuori dal server"
    Un backup sulla stessa macchina non protegge da un guasto del disco, da un furto o da un incendio in casa. La copia fuori dal server di
    homelab-edge (restic, cifrata) copia i suoi backup (database e accesso) e anche `infra/backups` e i
    [segreti](produzione.md#segreti) di `infra/secrets`: è il campo `backup` di `infra/edge/service.toml`. Se
    `BACKUP_DIR` o `SECRETS_DIR` sono altre cartelle, cambiarlo anche lì e rilanciare `python3 offsite/offsite.py
    setup` in homelab-edge. Su un server nuovo i segreti vanno rimessi in `infra/secrets` **prima** del primo
    `deploy.sh`, che altrimenti ne genera di nuovi: con una chiave dei token nuova tutti devono rientrare, con un pepe
    nuovo i link del calendario già dati non funzionano più.

## Database

Il database sta nel PostgreSQL condiviso di homelab-edge, che ne fa il backup ogni notte (sua guida, "Backup del
database"): dump in `database/backups/travelplanner/` (`daily/`, `weekly/`, `monthly/`) ed esito in
`last-backup.json`. Una volta alla settimana controlla anche l'integrità del database in uso (`pg_amcheck`) e scrive
l'esito in `last-check.json`. Se un backup o un controllo non riesce, il monitoraggio di homelab-edge scrive agli
amministratori.

La cartella è montata in sola lettura nell'API: la voce **Backup del database** della pagina Stato del sistema
(gruppo Server) è gialla se l'ultimo backup ha più di 26 ore o il controllo di integrità più di 8 giorni, rossa se il
backup ha più di 52 ore o se backup o controllo non sono riusciti (con il messaggio).

### Ripristinare il database

Nella cartella di homelab-edge:

```bash
python3 database/database.py restore travelplanner database/backups/travelplanner/daily/<file>.dump --yes
```

Sostituisce il database in uso, senza altre domande: `--yes` è la conferma, e senza il comando si ferma prima di
toccare qualcosa. Con `--into <nome>` il dump finisce in un database nuovo, per guardarlo senza toccare quello in uso.
Durante il ripristino l'API va fermata:

```bash
C="docker compose -f infra/docker-compose.yml --env-file infra/.env.production"
$C stop api      # nella cartella di Travel Planner
# ... ripristino in homelab-edge ...
$C up -d --no-build --no-deps api
```

Per riavviarla serve `up -d`, non `start`: `start` riaccende il container di prima, con la versione di prima, anche se
`IMAGE_TAG` è cambiato.

Se si ripristina un backup fatto con una versione precedente dell'app, fissare prima `IMAGE_TAG` a quella
versione e scaricarla (`$C pull api caddy`): all'avvio l'API più recente aggiornerebbe di nuovo lo schema.

Gli allegati:

- **si torna indietro dopo un aggiornamento andato male**: quelli sul server **non vanno toccati**, ci sono già tutti i
  file che il dump conosce. Ripristinare anche l'archivio della notte cancellerebbe quelli caricati dopo;
- **si sono persi anche gli allegati** (disco, server nuovo): vanno ripristinati **della stessa notte**, vedi
  [Ripristino coerente](#ripristino-coerente).

!!! warning "I telefoni dopo un ripristino"
    Il server torna al momento del dump: quello che il gruppo ha fatto dopo non c'è più. Chi ha usato l'app dopo il dump
    deve rientrare, e quel giorno di viaggi sparisce anche dalla copia per l'uso offline. Le modifiche fatte senza rete e
    non ancora inviate restano sul telefono e partono quando rientra la stessa persona. Prima di ripristinare conviene
    avvisare il gruppo: chi ha un viaggio aperto può annotare o fotografare quello che non vuole perdere, e nessuno deve
    premere **Esci**.

## Allegati

Ogni notte alle `BACKUP_TIME` (predefinita 03:45, fuso `TZ`), dopo il dump del database delle 03:30, il servizio
`backup` salva in `BACKUP_DIR` l'archivio degli allegati, `attachments-AAAAMMGG-hhmmss.tar.gz`. Come per il
database, tiene:

| Cartella | Cosa | Quanti (predefinito) |
|---|---|---|
| `BACKUP_DIR` | un archivio per notte | `BACKUP_KEEP_DAYS` giorni (14) |
| `BACKUP_DIR/weekly` | quello del lunedì | `BACKUP_KEEP_WEEKLY` (4) |
| `BACKUP_DIR/monthly` | quello del giorno 1 | `BACKUP_KEEP_MONTHLY` (6) |

Le copie settimanali e mensili sono collegamenti fisici allo stesso file: finché c'è anche l'archivio della notte non
occupano altro spazio. Il servizio legge solo il volume degli allegati: non ha rete né accesso al database.

Gli archivi contengono scontrini e documenti (anche d'identità): come i dump di homelab-edge sono **600** e le
cartelle `weekly/` e `monthly/` **700**, dell'utente che possiede `BACKUP_DIR` (quello che lancia `deploy.sh`, che
la crea). Il servizio gira come root con le sole capability per leggere tutti i file (`DAC_OVERRIDE`) e per dare gli
archivi a quell'utente (`CHOWN`). `BACKUP_DIR` resta 755 e `last-backup.json` 644: l'API, che gira con un utente
senza privilegi, legge da lì nomi, date e dimensioni degli archivi e l'esito per la pagina Stato del sistema, ma non
il contenuto degli archivi.

L'archivio ha i file in ordine di nome ed è compresso con `gzip --rsyncable`: da una notte all'altra cambia solo dove
cambiano gli allegati, e la copia fuori dal server (restic di homelab-edge, che salva solo le parti nuove) non
ricarica ogni notte l'archivio intero.

Nell'archivio ogni viaggio ha una cartella `<numero> - <nome del viaggio>` (lo stesso nome dell'album delle
[foto](foto.md)), con `Receipt/` per gli scontrini (i file collegati a una spesa) e `Documents/` per tutti gli altri;
ogni file tiene il suo nome con un pezzo del suo id, per esempio
`12 - Roma in primavera/Receipt/scontrino bar (0193ab12c4d57e8f90a1b2c3d4e5f607).jpg`. Quando il viaggio cambia nome, o un file passa da
documento a scontrino, l'API sposta i file entro pochi secondi (e ricontrolla tutto ogni 30 minuti). Il database dice dove sta ogni
file; se un file non è lì (un backup preso durante uno spostamento, o database e allegati di momenti diversi con il
viaggio rinominato in mezzo), l'API lo cerca nelle altre cartelle dello stesso viaggio dall'id nel nome e lo
rimette a posto, all'avvio e ogni 30 minuti. Backup e ripristino copiano la cartella degli allegati intera, quindi non
dipendono da questa struttura.

Alla fine di ogni backup, riuscito o no, `backup.sh` scrive l'esito in `BACKUP_DIR/last-backup.json`: la voce
**Backup degli allegati** della pagina Stato del sistema mostra l'età dell'ultimo archivio e, se l'ultimo backup non
è riuscito, il messaggio di errore (es. `tar: ... No space left on device`). Un archivio con un file cambiato durante
la copia (`tar` esce con 1) vale comunque come backup riuscito.

### Backup immediato

```bash
docker compose -f infra/docker-compose.yml --env-file infra/.env.production run --rm backup now
```

### Ripristinare gli allegati

```bash
infra/scripts/restore.sh --dump travelplanner-20270410-033000.dump   # propone l'archivio della stessa notte
infra/scripts/restore.sh infra/backups/attachments-20270410-034500.tar.gz
infra/scripts/restore.sh                                              # elenca gli archivi
```

Lo script mostra la data dell'archivio e quella del dump del database (indicato con `--dump`, o il più vicino se la
cartella dei dump di homelab-edge si legge, di solito solo con `sudo`) e avvisa se sono di momenti diversi,
proponendo l'archivio giusto. Poi chiede conferma, ferma l'API, **salva gli allegati attuali** con un backup (se non
riesce si ferma; `--no-copy` per farne a meno, ad esempio senza spazio su disco), li sostituisce (prima estrae
l'archivio a parte, nello stesso volume; se l'estrazione non riesce i file attuali restano) e riavvia l'API, anche
quando qualcosa è andato storto. Va lanciato
dall'utente che possiede `BACKUP_DIR` (gli archivi sono suoi e 600) o con `sudo`.

## Ripristino coerente

Database e allegati hanno backup separati: il database da homelab-edge alle 03:30, gli allegati da Travel Planner
alle 03:45. Quando si sono persi entrambi vanno ripristinati **dalla stessa notte**, prima il database e poi gli
allegati (se gli allegati sul server ci sono ancora, basta il [database](#ripristinare-il-database)):

1. scegliere il dump, ad esempio `database/backups/travelplanner/daily/travelplanner-20270410-033000.dump` in
   homelab-edge (o in `weekly/`, `monthly/`);
2. fermare l'API e ripristinare il database ([Ripristinare il database](#ripristinare-il-database));
3. nella cartella di Travel Planner, `infra/scripts/restore.sh --dump travelplanner-20270410-033000.dump`: propone
   l'archivio degli allegati della stessa notte (il primo fatto dopo il dump, anche tra le copie settimanali e
   mensili), mostra le due date e, dopo la conferma, riavvia l'API.

Con l'archivio della stessa notte ogni file che il database conosce c'è (gli allegati sono salvati dopo il dump).
Con backup di momenti diversi lo script avvisa:

- **allegati più vecchi del database**: i file caricati in mezzo mancano; le spese e i documenti restano, ma
  aprendoli il file non si trova;
- **allegati più nuovi del database**: i file caricati in mezzo restano sul disco senza nessuno che li usi.

In entrambi i casi i viaggi rinominati in mezzo non sono un problema: l'API ritrova i file nella cartella dell'altro
nome. Gli archivi più vecchi di quelli conservati sul server (`BACKUP_KEEP_*`) sono nella copia fuori dal server di
homelab-edge, che tiene anche le notti dei dump settimanali e mensili: da lì si recupera l'archivio della stessa notte
del dump, poi `restore.sh --dump <dump> <archivio>`.

## Accesso

Utenti, gruppi, password e passkey stanno in lldap e Authelia, che sono di homelab-edge: il suo backup notturno
salva in `kit/backups` un archivio `edge-AAAAMMGG-hhmmss.tar.gz` (database di lldap e di Authelia, segreti) e
l'esito in `last-backup.json` (guida di homelab-edge, "Backup e ripristino"). La pagina
[Stato del sistema](produzione.md#stato-del-sistema) lo mostra nella voce **Backup dell'accesso** (gruppo Accesso),
con la cartella montata in sola lettura nell'API. Si ripristina con il `kit/restore.sh` di homelab-edge.
