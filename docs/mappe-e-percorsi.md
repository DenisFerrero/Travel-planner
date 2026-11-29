# Mappe e percorsi

## Sfondo delle mappe

L'app chiede all'API quale sfondo usare (`GET /api/map`), quindi si cambia dalla configurazione del server.

### Basemap vettoriale (consigliato)

Un solo file PMTiles con la zona delle regioni che interessano, estratto dal basemap mondiale di
[Protomaps](https://docs.protomaps.com/basemaps/downloads) (dati OpenStreetMap, aggiornato ogni giorno) e
servito dalla VPS. L'app ne legge solo i pezzi che servono; su Android scarica la zona di un viaggio per l'uso
offline.

```bash
infra/scripts/build-basemap.sh torino           # BBOX da infra/regions/torino.env: circa 15 MB
infra/scripts/build-basemap.sh torino milano    # più regioni nello stesso file
```

Poi `MAP_BASEMAP_URL=/tiles/basemap.pmtiles` in `.env.production` e `infra/scripts/deploy.sh`. Per aggiornare i
dati basta rilanciare lo script (anche da cron): il file è servito direttamente da Caddy.

### Tile raster

Senza basemap l'app usa tile raster `{z}/{x}/{y}`: `MAP_TILE_URL` e `MAP_ATTRIBUTION`. I tile di
`tile.openstreetmap.org` sono ammessi solo per un uso leggero e con l'attribuzione
([policy](https://operations.osmfoundation.org/policies/tiles/)): con più utenti serve un fornitore
(MapTiler, Stadia, Thunderforest…). Con i tile raster non ci sono mappe offline.

## Mappe offline

Dal menu del viaggio, **Mappa offline** (solo Android):

- scarica tutta la zona fino al livello 11 e le vie, fino al livello 15, entro 1,5 km da ogni tappa e alloggio:
  per una città con una decina di luoghi pochi MB, con la dimensione mostrata prima di scaricare;
- le mappe stanno nella cartella privata dell'app, una per viaggio, e si eliminano con il viaggio;
- se si aggiungono luoghi fuori dalla zona scaricata, l'app propone di aggiornarla.

Sul web la mappa vettoriale si legge solo online: lo spazio del browser non basta per i tile.

## Percorsi reali: Valhalla e OpenTripPlanner

Facoltativi. Senza, le tratte sono stimate dalla distanza in linea d'aria (× 1,3, con velocità tipiche per
mezzo) e l'app le segna come stime.

| Servizio | Mezzi | RAM indicativa (Torino) |
|---|---|---|
| [Valhalla](https://github.com/valhalla/valhalla) | a piedi, bici, auto | ~1 GB |
| [OpenTripPlanner 2](https://www.opentripplanner.org/) | mezzi pubblici (GTFS) | ~2 GB (costruzione ~3 GB) |

### Regioni

Ogni regione è un file in `infra/regions/` con l'estratto OSM (`OSM_URL`, Geofabrik per le regioni, BBBike per
le città), i feed GTFS (`GTFS_URLS`), il credito da mostrare (`TRANSIT_ATTRIBUTION`) e il riquadro per il
basemap (`BBOX`). `torino.env` è l'esempio. Prima di usare un feed GTFS verificarne la licenza: quello di GTT,
per esempio, è solo per uso non commerciale con citazione della fonte.

```bash
infra/scripts/build-region.sh torino            # scarica, costruisce il grafo OTP e riavvia Valhalla e OTP
infra/scripts/build-region.sh torino milano     # più regioni nello stesso grafo (più RAM per OTP)
```

Poi in `.env.production`: `VALHALLA_ENABLED=true`, `TRANSIT_ENABLED=true`, `TRANSIT_ATTRIBUTION=…` (lo script
stampa il testo) e `infra/scripts/deploy.sh --routing`. I feed GTFS coprono pochi mesi: rilanciare lo script
periodicamente. Per date oltre il calendario l'API usa lo stesso giorno della settimana e segna gli orari come
indicativi.

### Spegnerli

Quando la VPS è sotto carico si possono fermare (`docker compose … stop valhalla otp`): l'API passa alle stime
alla prima richiesta e riprova da sola ogni minuto. Per non chiamarli affatto: `VALHALLA_ENABLED=false`,
`TRANSIT_ENABLED=false`. Lo stato è in `GET /api/routing/status` e in `/health`.
