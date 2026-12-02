# Produzione e aggiornamenti

Su una VPS con Docker, dietro **homelab-edge**: l'ingresso e i servizi comuni del server, nel suo repository
accanto a quello di Travel Planner (es. `/srv/homelab-edge` e `/srv/Travel-planner`).

```mermaid
flowchart LR
  user([Browser e telefoni]) -->|HTTPS| traefik[Traefik]
  subgraph VPS
    subgraph edge[homelab-edge]
      traefik
      authelia[Authelia]
      lldap[lldap]
      db[(PostgreSQL condiviso)]
      watchtower[Watchtower]
    end
    traefik -->|dominio| web["travel-planner-web<br/>Caddy + app web"]
    web -->|/api, /hubs, /r| api[travel-planner-api]
    traefik -->|auth.dominio| authelia
    traefik -->|utenti.dominio| lldap
    authelia --> lldap
    api -->|OpenID Connect| authelia
    api --> db
    backup[backup notturno] --> db
    watchtower -.->|nuove immagini| web
    watchtower -.-> api
    api -.->|facoltativi| routing[Valhalla, OpenTripPlanner, Photon]
  end
  ghcr[(GitHub Container Registry)] -.-> watchtower
```

Travel Planner avvia solo i suoi servizi:

- **travel-planner-web**: Caddy con l'app web già compilata, solo interno (nessuna porta pubblica): serve l'app, il
  basemap delle mappe e inoltra `/api`, `/hubs`, `/health` e `/r` all'API.
- **travel-planner-api**: l'API .NET; all'avvio aggiorna lo schema del database.
- **backup**: dump del database e archivio degli allegati ogni notte ([Backup e ripristino](backup.md)).
- facoltativi: Valhalla, OpenTripPlanner e Photon ([Mappe e percorsi](mappe-e-percorsi.md)).

Entrambe le immagini sono pubblicate dalla [pipeline](ci-cd.md) su `ghcr.io/denisferrero/`, per amd64 e arm64.

## homelab-edge

Tutto il resto è di homelab-edge, condiviso con gli altri servizi dello stesso server (Immich, car-tracking):

| Cosa | In homelab-edge |
|---|---|
| Ingresso HTTPS | **Traefik** (porte 80 e 443): certificati di Let's Encrypt, intestazioni di sicurezza, rete Docker `edge` a cui si collega Caddy |
| Accesso | **Authelia** (`auth.<dominio>`) e **lldap** (`utenti.<dominio>`), [Accesso con Authelia](accesso.md); segreto del client in `kit/data/prod/secrets/oidc_client_travel_planner` |
| Database | database `travelplanner` del **PostgreSQL condiviso** (rete `homelab-db`), con un account dedicato ([Database](#database)) |
| Aggiornamenti | **Watchtower**, per i container con l'etichetta `com.centurylinklabs.watchtower.enable` ([Aggiornamenti automatici](#aggiornamenti-automatici)) |
| Backup dell'accesso | backup notturno di Authelia e lldap in `kit/backups` ([Backup](backup.md#accesso)) |
| Copia dei backup fuori dal server | restic, cifrata: copia anche `infra/backups` (campo `backup` di `infra/edge/service.toml`) |
| Avvisi | monitoraggio: controlla `/health` (campo `health` di `infra/edge/service.toml`) e i container del progetto (backup non riuscito o più vecchio di 26 ore: healthcheck del servizio `backup`) e scrive ai membri di `travel-planner-admin` |

Travel Planner si dichiara a homelab-edge con `infra/edge/service.toml`: client di Authelia, gruppi, monitoraggio e
backup. homelab-edge lo legge dal repository accanto (`optional_include` nel suo `services.toml`). Le etichette di
Traefik su Caddy sono in `infra/docker-compose.yml`: router `travel-planner`, entrypoint `websecure`, certificato
`letsencrypt`, middleware `security-headers@file`.

Fino alla M44 Travel Planner poteva anche avviare da sé Traefik, Authelia, lldap, database e Watchtower (modalità
standalone): per passare a homelab-edge vedi [Passare a homelab-edge](#passare-a-homelab-edge).

## Database

API e backup entrano con un **account dedicato** (`POSTGRES_USER`, predefinito `travelplanner`): è proprietario del
solo database di Travel Planner, non è superutente, non crea ruoli né database e nessun altro account del server può
aprire quel database. Il superutente non lo usa nessun servizio di Travel Planner.

Database e account li crea homelab-edge nel suo PostgreSQL condiviso (immagine `timescaledb-ha`, PostgreSQL 17 con
PostGIS), lo stesso di car-tracking, che ha il proprio database e il proprio account. Il suo `databases.toml` dichiara
già `travelplanner` (estensione `postgis`, che l'account da solo non potrebbe creare): `python3 database/database.py
setup` lì e la password è in `database/data/secrets/db_travelplanner`. API e backup si collegano alla rete interna
`homelab-db` (`POSTGRES_HOST` e `DATABASE_NETWORK`, predefiniti `homelab-db`).

## Requisiti

- VPS Linux con Docker Engine e il plugin Compose; 2 GB di RAM bastano senza servizi di percorso. CPU, RAM e
  disco minimi e consigliati, con e senza Valhalla, OpenTripPlanner, Photon e Immich, sono in
  [Requisiti del server](requisiti.md).
- homelab-edge installato e avviato, con i suoi requisiti: DNS di `auth.<dominio>` e `utenti.<dominio>` verso la VPS,
  porta 443 aperta, server SMTP per le email di Authelia (codice per registrare le passkey, reimpostare la password).
- Il record A/AAAA del dominio di Travel Planner verso la VPS.

## Prima installazione

1. homelab-edge e Travel Planner uno accanto all'altro:
   ```bash
   cd /srv
   git clone <repository di homelab-edge> homelab-edge
   git clone https://github.com/DenisFerrero/Travel-planner.git
   ```
2. homelab-edge, come nella sua guida (Installazione): nel suo `.env` c'è `TRAVEL_PLANNER_HOST` (il dominio di
   Travel Planner), poi `kit/setup.sh` (crea il client `travel-planner` e i gruppi `travel-planner` e
   `travel-planner-admin` in lldap) e `python3 database/database.py setup` (database e account `travelplanner`).
3. Configurare Travel Planner:
   ```bash
   cd /srv/Travel-planner
   cp infra/.env.production.example infra/.env.production
   openssl rand -base64 48   # una volta per JWT_SIGNING_KEY e una per HASH_PEPPER
   ```
   Nel file: dominio, `AUTH_HOST` e `USERS_HOST` uguali a quelli di homelab-edge, `POSTGRES_PASSWORD` (il contenuto di
   `database/data/secrets/db_travelplanner` di homelab-edge) e i due segreti. Se homelab-edge non è accanto al
   repository: `HOMELAB_EDGE_DIR`. L'API non parte se manca qualcosa o se sono rimasti i segreti di sviluppo: il
   motivo è nei log.
4. Avviare:
   ```bash
   infra/scripts/deploy.sh                         # scarica le immagini e avvia tutto
   infra/scripts/deploy.sh --routing --geocoding   # anche Valhalla, OpenTripPlanner e Photon
   ```
   Lo script controlla che ci siano le reti `edge` e `homelab-db` e il segreto del client, poi aspetta che
   `https://<dominio>/health/ready` risponda.
5. Entrare con il primo amministratore di homelab-edge (è in tutti i gruppi) e creare gli altri utenti in lldap
   (**Utenti** → **Gestisci utenti**), nel gruppo `travel-planner`.

## Passare a homelab-edge

Per le installazioni fatte fino alla M44. Utenti, password, passkey, viaggi e allegati restano.

**Dietro homelab-edge con il suo database** (`EDGE_EXTERNAL=true`, `DATABASE_EXTERNAL=true`): basta aggiornare il
repository e togliere da `.env.production` le variabili che non ci sono più nell'esempio (`EDGE_*`,
`DATABASE_EXTERNAL`, `COMPOSE_PROFILES=standalone`, ...), poi `infra/scripts/deploy.sh`. Se `OIDC_CLIENT_SECRET_FILE`
e `ACCESS_BACKUP_DIR` puntano ai file di homelab-edge si possono lasciare o togliere (li trova da sé con
`HOMELAB_EDGE_DIR`). Se il database era ancora quello di Travel Planner (`DATABASE_EXTERNAL=false`), seguire anche i
passi del database qui sotto.

**Standalone** (Traefik, Authelia, lldap e database avviati da Travel Planner):

1. **Prima di aggiornare il repository**, backup di tutto e spegnimento:
   ```bash
   C="docker compose -f infra/docker-compose.yml --env-file infra/.env.production"
   $C run --rm backup now        # db-<data>.dump e attachments-<data>.tar.gz in BACKUP_DIR
   $C run --rm edge-backup now   # edge-<data>.tar.gz in infra/edge/backups (accesso)
   $C --profile standalone down  # i dati restano: volumi e cartelle
   ```
2. homelab-edge accanto al repository, come in [Prima installazione](#prima-installazione), con gli stessi
   `BASE_DOMAIN`, `AUTH_HOST`, `USERS_HOST` e `LDAP_BASE_DN` di `.env.production` (le passkey sono legate al dominio
   di accesso). Prima di `kit/setup.sh` si ripristina l'accesso: `kit/restore.sh
   /srv/Travel-planner/infra/edge/backups/edge-<data>.tar.gz` (guida di homelab-edge "Migrazione dei progetti").
   Poi `kit/setup.sh` e `python3 database/database.py setup`.
3. Travel Planner: `git pull` e `.env.production` adeguato al nuovo `infra/.env.production.example` (togliere le
   variabili del kit, dell'SMTP, del primo amministratore, `POSTGRES_ADMIN_PASSWORD`, `WATCHTOWER_SCHEDULE`;
   `COMPOSE_PROFILES` solo con `routing` o `geocoding`; `POSTGRES_PASSWORD` quella di homelab-edge).
4. Database nel PostgreSQL condiviso, con l'account dedicato: `infra/scripts/restore.sh
   infra/backups/db-<data>.dump` (gli allegati restano nel loro volume: l'archivio non serve). Alla fine lo script
   non trova l'API da riavviare: la avvia il passo successivo.
5. `infra/scripts/deploy.sh`, poi entrare e controllare viaggi e foto.

Quando tutto funziona si cancellano il vecchio volume del database (`docker volume rm travelplanner_postgres-data`) e
le cartelle `infra/edge/data` e `infra/edge/backups`. Il dump si carica anche se la versione di PostGIS è diversa
(3.5 nel vecchio database, quella di `timescaledb-ha` in homelab-edge).

**Fino alla M42** (Authelia e lldap nel compose di Travel Planner, dati in `infra/data/authelia`): l'accesso passa a
homelab-edge copiando quei dati (guida di homelab-edge "Migrazione dei progetti", "Da Travel Planner fino alla
M42"); per il database, i passi 1 (solo `backup now`), 3, 4 e 5 qui sopra. Al primo accesso ognuno registra la sua
passkey con il codice via email.

## Aggiornamenti automatici

Il Watchtower di homelab-edge controlla il registro ogni notte (`UPDATES_SCHEDULE` nel suo `.env`, alle 4:00 dopo i
backup delle 3:00). Se trova una nuova immagine per app web o API la scarica, riavvia il servizio ed elimina quella
vecchia. Il resto (backup, Photon, servizi di percorso) non ha l'etichetta e non viene toccato. Travel Planner non
ha un Watchtower suo: due aggiornerebbero gli stessi container due volte.

Quale versione seguire si sceglie con `IMAGE_TAG` in `.env.production`:

| `IMAGE_TAG` | Cosa arriva |
|---|---|
| `latest` | ogni modifica del ramo `main` che passa i test |
| `1` | i rilasci 1.x.y (nessun cambio di versione principale) |
| `1.2` | solo le correzioni 1.2.x |
| `1.2.3` o `sha-…` | versione fissa: Watchtower non aggiorna nulla |

Immagini private su GHCR e avvisi degli aggiornamenti: nella guida di homelab-edge (Aggiornamenti).

Aggiornamento immediato, senza aspettare la notte:

```bash
infra/scripts/deploy.sh
```

!!! warning "Tornare a una versione precedente"
    Le migrazioni del database vanno solo avanti. Per tornare indietro: fissare `IMAGE_TAG` alla versione
    precedente e, se lo schema era cambiato, ripristinare il backup della notte prima
    (vedi [Backup e ripristino](backup.md)).

## Compilare in locale

Con modifiche non ancora pubblicate, le immagini si possono costruire sulla VPS dai sorgenti:

```bash
infra/scripts/deploy.sh --build
```

Finché `IMAGE_TAG` punta a un tag pubblicato, la notte dopo Watchtower rimetterà l'immagine del registro:
per tenere quella locale usare un tag che non esiste su GHCR (es. `IMAGE_TAG=locale`).

## Controlli e log

- `https://<dominio>/health/live`: il processo risponde; `/health/ready`: anche il database;
  `/health`: tutto, compresi i servizi di percorso (`Degraded` se spenti, non un errore).
- Log in JSON, una riga per evento:
  ```bash
  docker compose -f infra/docker-compose.yml --env-file infra/.env.production logs -f api caddy
  docker compose logs -f traefik authelia     # nella cartella di homelab-edge
  ```
- Il monitoraggio di homelab-edge controlla `/health` e scrive ai membri di `travel-planner-admin` se smette di
  rispondere.

## Stato del sistema

Gli amministratori hanno nell'app la pagina [Stato del sistema](funzionalita.md#stato-del-sistema) (dalla pagina
**Utenti**), servita da `GET /api/admin/status`. Il compose di produzione la configura già:

- `Status__LldapUrl: http://lldap:17170`: lldap si controlla dentro la rete `edge` (`/health`), perché da fuori
  la sua pagina è dietro Authelia. Senza, la voce mostra solo il link alla pagina degli utenti.
- `Status__BackupDirectory: /backups`, con `BACKUP_DIR` montata in sola lettura nell'API: l'età dell'ultimo
  `db-*.dump` (giallo oltre 26 ore, rosso oltre 52, `Status__BackupMaxAge`) e l'esito che `backup.sh` scrive in
  `last-backup.json` (rosso se l'ultimo backup non è riuscito, con il messaggio di errore).
- `Status__AccessBackupDirectory: /access-backups`, con la cartella dei backup di homelab-edge (`kit/backups`, altra
  con `ACCESS_BACKUP_DIR`) montata in sola lettura: voce **Backup dell'accesso** nel gruppo Accesso, con l'età
  dell'ultimo `edge-*.tar.gz` (Authelia e lldap) e il suo `last-backup.json`, con le stesse soglie.
- Spazio su disco della cartella degli allegati: giallo sotto il 10% libero o 2 GB, rosso sotto il 3% se restano
  anche meno di 10 GB, o comunque sotto 1 GB (`Status__DiskWarningPercent`, `Status__DiskErrorPercent`).
- Versione e commit dell'API arrivano dalla pipeline (`APP_VERSION`, `SOURCE_REVISION` nel Dockerfile); compilata
  in locale con `deploy.sh --build` la versione è `0.0.0-locale`.

Ogni controllo aspetta al più `Status__ProbeTimeout` (5 secondi), oltre `Status__SlowAfter` (2 secondi) un servizio
è "lento"; il risultato si riusa per `Status__CacheDuration` (30 secondi). L'ultimo giro dei lavori periodici è
tenuto in memoria: dopo un riavvio dell'API la pagina dice "non ancora eseguito" finché non ripartono. Negli
indirizzi mostrati non ci sono mai credenziali, query o chiavi.

## Configurazione

| Variabile | A cosa serve |
|---|---|
| `DOMAIN` | dominio pubblico (lo stesso in `TRAVEL_PLANNER_HOST` nel `.env` di homelab-edge) |
| `HOMELAB_EDGE_DIR` | cartella di homelab-edge, relativa a `infra/` (predefinita `../../homelab-edge`) |
| `AUTH_HOST`, `USERS_HOST` | pagina di accesso e gestione utenti, gli stessi di homelab-edge ([Accesso](accesso.md)) |
| `OIDC_ACCESS_GROUP`, `OIDC_ADMIN_GROUP` | gruppi di chi entra e degli amministratori (gli stessi di `infra/edge/service.toml`) |
| `OIDC_CLIENT_SECRET_FILE`, `ACCESS_BACKUP_DIR` | segreto del client e backup dell'accesso, se non sono in `HOMELAB_EDGE_DIR` |
| `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | database e account dedicato di API e backup ([Database](#database)) |
| `POSTGRES_HOST`, `DATABASE_NETWORK` | host e rete del PostgreSQL condiviso (predefiniti `homelab-db`) |
| `JWT_SIGNING_KEY`, `HASH_PEPPER` | segreti dell'API (almeno 32 caratteri, diversi) |
| `IMAGE_REGISTRY`, `IMAGE_TAG` | immagini e versione da seguire |
| `COMPOSE_PROFILES` | profili facoltativi sempre attivi: `routing`, `geocoding` |
| `REGIONS` | zone coperte, file di `infra/regions` ([Mappe e percorsi](mappe-e-percorsi.md#zone-coperte)) |
| `MAP_BASEMAP_URL`, `MAP_TILE_URL`, `MAP_ATTRIBUTION` | sfondo delle mappe ([Mappe e percorsi](mappe-e-percorsi.md)) |
| `GEOCODING_URL`, `GEOCODING_FALLBACK_URL`, `PHOTON_HEAP`, `PHOTON_VERSION` | ricerca dei luoghi ([Mappe e percorsi](mappe-e-percorsi.md#ricerca-dei-luoghi)) |
| `NEARBY_OVERPASS_URL` | Overpass API facoltativa per "Cosa c'è qui vicino" (bagni, bancomat, parcheggi senza nome); vuota = solo Photon ([Mappe e percorsi](mappe-e-percorsi.md#cosa-ce-qui-vicino)) |
| `VALHALLA_ENABLED`, `TRANSIT_ENABLED`, `TRANSIT_ATTRIBUTION`, `OTP_*` | percorsi reali |
| `WEATHER_ENABLED`, `WEATHER_URL`, `WEATHER_RAIN_ALERTS` | meteo delle giornate e avvisi di pioggia ([Mappe e percorsi](mappe-e-percorsi.md#meteo)) |
| `EXCHANGE_RATES_ENABLED`, `EXCHANGE_RATES_URL` | cambio proposto nelle spese in altra valuta, dai cambi di riferimento BCE ([Funzionalità](funzionalita.md#spese-e-documenti)); `false` = cambio sempre a mano |
| `PHOTOS_ENABLED`, `PHOTOS_URL`, `PHOTOS_PUBLIC_URL`, `PHOTOS_API_KEY` | foto ([Foto con Immich](foto.md)) |
| `BACKUP_HOUR`, `BACKUP_KEEP_DAYS`, `BACKUP_DIR`, `TZ` | backup ([Backup e ripristino](backup.md)) |

Dominio del cookie, SMTP, primo amministratore, base di lldap e gruppo che gestisce gli utenti sono nel `.env` di
homelab-edge.

Le impostazioni della mappa arrivano all'app dall'API: si cambiano senza ricompilare l'app, né web né Android.

La [pagina ricordo](funzionalita.md#pagina-ricordo) è servita dall'API su `/r/...`: il Caddyfile incluso la
inoltra già, chi usa un altro proxy deve inoltrare anche `/r/*` oltre a `/api`, `/hubs` e `/health`. L'API legge
l'indirizzo vero del client da `X-Forwarded-For` risalendo i proxy della rete interna (Traefik e Caddy): i limiti
sulle richieste di accesso valgono per chi le fa, non per Traefik.
Il [calendario in abbonamento](funzionalita.md#calendario-in-abbonamento) sta sotto `/api/calendar/` e si apre
senza accesso: va lasciato raggiungibile da Internet (Google e Outlook lo scaricano dai loro server). La sua mappa
usa i tile raster di `MAP_TILE_URL` o, se c'è solo il basemap PMTiles, quelli di OpenStreetMap.
