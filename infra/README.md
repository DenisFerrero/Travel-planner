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
