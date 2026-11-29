# Infrastruttura di sviluppo

```bash
cp infra/.env.example infra/.env
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d          # Postgres + Mailpit
```

## Percorsi: Valhalla e OpenTripPlanner (facoltativi)

L'API funziona anche senza questi due servizi: le tratte vengono **stimate** dalla distanza in linea d'aria
(× 1,3, con velocità tipiche per mezzo) e l'app le segna come stime. Si possono quindi spegnere quando la VPS
è sotto carico e riaccendere dopo, senza toccare il resto.

| Servizio | Mezzi | RAM indicativa (Torino) | Porta dev |
|---|---|---|---|
| Valhalla | a piedi, bici, auto | ~1 GB | 8002 |
| OpenTripPlanner 2 | mezzi pubblici (GTFS) | ~2 GB (build ~3 GB) | 8090 (`OTP_PORT`) |

### Dati di Torino

```bash
infra/scripts/fetch-torino.sh
```

Scarica in `infra/data/` (ignorata da git):
- l'estratto OSM di Torino da [BBBike](https://download.bbbike.org/osm/bbbike/Turin/) per Valhalla e OTP;
- il feed GTFS di GTT da [gtt.to.it/open_data](https://www.gtt.to.it/open_data/gtt_gtfs.zip).

> Licenza del feed GTT: uso **non commerciale** con citazione della fonte
> ([condizioni](https://www.gtt.to.it/gtt_gtfs_license.html)). Il credito è configurato in
> `Routing:Transit:Attribution` e l'app lo mostra accanto agli orari dei mezzi e sulla mappa.
> Il feed copre pochi mesi: per date oltre il calendario l'API usa lo stesso giorno della settimana più vicino
> e segna gli orari come indicativi. Riscaricarlo periodicamente e ricostruire il grafo.

### Avvio

```bash
# Grafo OTP (una volta, e dopo ogni aggiornamento dei dati: qualche minuto)
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile routing-build run --rm otp-build
# Valhalla costruisce le tile al primo avvio; poi si avvia in pochi secondi
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile routing up -d
```

### Spegnerli

Due modi, combinabili:

1. **Fermare i container** (`docker compose ... --profile routing stop valhalla otp`). L'API se ne accorge alla
   prima richiesta (o al controllo `/health`, che diventa `Degraded` ma non `Unhealthy`), passa alle stime e
   riprova da sola ogni minuto (`Routing:RetryAfter`): quando i servizi tornano, le tratte tornano reali.
2. **Disattivarli da configurazione**, così l'API non prova nemmeno a chiamarli:
   ```bash
   Routing__Valhalla__Enabled=false
   Routing__Transit__Enabled=false
   ```
   Le opzioni si rileggono a caldo da `appsettings.json`; con le variabili d'ambiente serve riavviare l'API.

Lo stato è visibile in `GET /api/routing/status` e in `/health`. In produzione i servizi sono disattivati per
impostazione predefinita (`appsettings.json`): vanno attivati esplicitamente.

Lo script di provisioning per regioni configurabili (`regions.yml`) arriva in M9.

## Produzione

Su una VPS con Docker: Caddy (HTTPS automatico con Let's Encrypt) serve l'app web e, sotto `/api` e `/hubs`,
l'API, tutto sullo stesso dominio. Postgres/PostGIS e gli allegati stanno in volumi Docker; un servizio fa i
backup ogni notte. Valhalla e OTP restano facoltativi.

### Prima installazione

1. Puntare il DNS del dominio (record A/AAAA) sulla VPS e aprire le porte 80 e 443.
2. Configurare:
   ```bash
   cp infra/.env.production.example infra/.env.production
   openssl rand -base64 48   # una volta per JWT_SIGNING_KEY e una per HASH_PEPPER
   ```
   Servono anche un server SMTP reale (con SPF/DKIM sul dominio) e l'email del primo amministratore.
   L'API non parte se mancano o se sono rimasti i segreti di sviluppo: il motivo è nei log.
3. Pubblicare:
   ```bash
   infra/scripts/deploy.sh             # compila l'app web e avvia tutto
   infra/scripts/deploy.sh --skip-web  # sulla VPS senza Flutter, dopo aver copiato app/build/web
   ```
   Le migrazioni del database partono da sole all'avvio dell'API. Per aggiornare: `git pull` e di nuovo `deploy.sh`.

### Controlli e log

- `https://<dominio>/health/live`: il processo risponde; `/health/ready`: anche il database;
  `/health`: tutto, compresi i servizi di percorso (`Degraded` se spenti, non un errore).
- Log in JSON, una riga per evento: `docker compose -f infra/docker-compose.yml --env-file infra/.env.production logs -f api caddy`.
- Un servizio esterno (es. Uptime Kuma, healthchecks.io) può interrogare `/health/ready` e avvisare se smette di rispondere.

### Backup e ripristino

Ogni notte alle `BACKUP_HOUR` il servizio `backup` salva in `BACKUP_DIR` il dump del database (`db-*.dump`) e
l'archivio degli allegati (`attachments-*.tar.gz`); tiene `BACKUP_KEEP_DAYS` giorni. Copiare la cartella anche
fuori dalla VPS (es. `rclone` o `restic` verso uno storage esterno): un backup sulla stessa macchina non protegge
da un guasto del disco.

```bash
docker compose -f infra/docker-compose.yml --env-file infra/.env.production run --rm backup now   # backup immediato
infra/scripts/restore.sh infra/backups/db-20270410-030000.dump infra/backups/attachments-20270410-030000.tar.gz
```

Il ripristino chiede conferma, ferma l'API, sostituisce database e allegati e la riavvia.

### Percorsi reali per una o più regioni

Ogni regione è un file in `infra/regions/` (`OSM_URL`, `GTFS_URLS`, `TRANSIT_ATTRIBUTION`); `torino.env` è
l'esempio. Per aggiungerne una: copiarlo, indicare l'estratto OSM (Geofabrik per le regioni, BBBike per le città)
e i feed GTFS, verificandone la licenza.

```bash
infra/scripts/build-region.sh torino            # scarica, costruisce il grafo OTP e riavvia Valhalla e OTP
infra/scripts/build-region.sh torino milano     # più regioni nello stesso grafo (più RAM per OTP)
```

Poi in `.env.production`: `VALHALLA_ENABLED=true`, `TRANSIT_ENABLED=true`, `TRANSIT_ATTRIBUTION=...` (lo script
stampa il testo da usare) e `infra/scripts/deploy.sh --routing`. I feed GTFS coprono pochi mesi: rilanciare lo
script periodicamente.

### Mappa e mappe offline

La mappa consigliata è un basemap vettoriale servito dalla VPS: un solo file PMTiles con la zona delle regioni,
estratto dal basemap mondiale di [Protomaps](https://docs.protomaps.com/basemaps/downloads) (dati OpenStreetMap,
aggiornato ogni giorno). L'app ne legge solo i pezzi che servono; su Android, dal menu del viaggio
("Mappa offline"), scarica la zona di tappe e alloggi per consultarla senza rete.

```bash
infra/scripts/build-basemap.sh torino           # BBOX da infra/regions/torino.env: circa 15 MB
infra/scripts/build-basemap.sh torino milano    # più regioni nello stesso file
```

Poi `MAP_BASEMAP_URL=/tiles/basemap.pmtiles` in `.env.production` e `infra/scripts/deploy.sh`: l'API comunica
l'indirizzo all'app, che non va ricompilata. Per aggiornare i dati basta rilanciare lo script (anche da cron).

- Una mappa offline scarica tutta la zona fino al livello 11 e le vie (fino al 15) entro 1,5 km da ogni luogo:
  per una città con una decina di luoghi pochi MB. Se si aggiungono tappe lontane, l'app propone di aggiornarla.
- Sul web la mappa vettoriale si legge solo online (lo spazio del browser non basta per i tile).
- Senza `MAP_BASEMAP_URL` l'app usa i tile raster di `MAP_TILE_URL` e `MAP_ATTRIBUTION` (fissati al momento della
  build). I tile di tile.openstreetmap.org sono ammessi solo per un uso leggero e con l'attribuzione: con più
  utenti serve un fornitore (MapTiler, Stadia, Thunderforest...). In quel caso niente mappe offline.

In sviluppo: `infra/scripts/build-basemap.sh torino`, poi
`docker compose -f infra/docker-compose.dev.yml --profile tiles up -d` e l'API avviata con
`Map__BasemapUrl=http://localhost:8088/basemap.pmtiles`.
