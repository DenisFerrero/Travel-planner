# Mappe e percorsi

## Zone coperte

Ogni regione è un file in `infra/regions/` (`torino.env` è l'esempio) con il nome, il riquadro (`BBOX`) e le
fonti dei dati: estratto OSM e feed GTFS per i percorsi, dump di Photon per la ricerca. Le regioni attive si
indicano in `.env.production`:

```bash
REGIONS=torino milano
```

Gli script di questa pagina usano queste regioni quando non ne ricevono altre, e l'API le comunica all'app
(`GET /api/regions`) con quello che c'è in ciascuna: percorsi reali, orari dei mezzi, mappa dettagliata. Se un
viaggio ha tappe o alloggi fuori da tutte le zone, l'app lo segnala sopra il programma. Senza `REGIONS` l'avviso
non compare.

## Sfondo delle mappe

L'app chiede all'API quale sfondo usare (`GET /api/map`), quindi si cambia dalla configurazione del server.

### Basemap vettoriale (consigliato)

Un solo file PMTiles con la zona delle regioni che interessano, estratto dal basemap mondiale di
[Protomaps](https://docs.protomaps.com/basemaps/downloads) (dati OpenStreetMap, aggiornato ogni giorno) e
servito dal server. L'app ne legge solo i pezzi che servono; su Android scarica la zona di un viaggio per l'uso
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
mezzo: in auto 25 km/h nei primi 10 km e 80 km/h oltre) e l'app le segna come stime.

| Servizio | Mezzi | RAM indicativa (Torino) |
|---|---|---|
| [Valhalla](https://github.com/valhalla/valhalla) | a piedi, bici, auto | ~1 GB |
| [OpenTripPlanner 2](https://www.opentripplanner.org/) | mezzi pubblici (GTFS) | ~2 GB (costruzione ~3 GB) |

Il totale per ogni configurazione, con e senza questi servizi, è in [Requisiti del server](requisiti.md).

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

Lo script scarica e costruisce tutto in cartelle a parte (`infra/data/valhalla.new` e `otp.new`) mentre Valhalla e
OTP continuano a rispondere con i dati in uso; solo quando il grafo OTP e le tile di Valhalla sono pronti le mette al
posto di quelle vecchie e riavvia i due servizi. Se un download (Geofabrik, BBBike, un feed GTFS) o una costruzione
non riesce, i dati di prima restano. Servono spazio su disco per due copie e, durante la costruzione, la memoria di
`otp-build` (`OTP_BUILD_MEMORY`) oltre a quella dei servizi in uso.

### Versioni di Valhalla e OpenTripPlanner

Le immagini di Valhalla e OpenTripPlanner sono fissate a una versione in `infra/docker-compose.yml` (le propone
Dependabot, ognuna in una pull request sua). Con una versione nuova i dati vanno ricostruiti: OTP non carica un
grafo di un'altra versione, e `deploy.sh --routing` se ne accorge e si ferma prima di avviare, con il comando da
lanciare (`infra/scripts/build-region.sh <regioni>`). Le tile di Valhalla di solito restano valide, ma dopo un
aggiornamento conviene ricostruirle con lo stesso script.

Memoria: `VALHALLA_MEMORY` (2 GB), `OTP_MEMORY` (2 GB) e `OTP_BUILD_MEMORY` (3 GB) sono i limiti dei container; Java
usa per OTP il 75% del limite ([Container irrobustiti](produzione.md#container-irrobustiti)). Valhalla tiene ~200 MB
per thread qualunque sia la zona: `VALHALLA_THREADS` (4) li fissa, perché uno per core supererebbe il limite su un
server con molti core. Con Torino, 16 richieste in parallelo: Valhalla ~1 GB con 4 thread, OTP fino a ~1,9 GB (Java
riempie l'heap prima di liberarlo), la costruzione del grafo ~1,6 GB.

### Spegnerli

Quando il server è sotto carico si possono fermare (`docker compose … stop valhalla otp`): l'API passa alle stime
alla prima richiesta e ogni minuto li ricontrolla con una richiesta di prova in background, così nessuna pagina
aspetta il servizio spento; appena rispondono si torna ai percorsi veri. Per non chiamarli affatto: `VALHALLA_ENABLED=false`,
`TRANSIT_ENABLED=false`. Lo stato è in `GET /api/routing/status` e in `/health`.

## Ricerca dei luoghi

La ricerca usa [Photon](https://github.com/komoot/photon) su dati OpenStreetMap. Di base l'API interroga
l'istanza pubblica `photon.komoot.io`, che va bene per un uso leggero ma senza garanzie. Con un'istanza propria
la ricerca non dipende da terzi e porta anche **orari di apertura, sito e telefono** dei luoghi, che l'app
salva insieme al luogo.

I dati sono i dump per paese di [GraphHopper](https://download1.graphhopper.com/public/), aggiornati ogni
settimana: l'Italia pesa circa 600 MB compressi. Nel file della regione:

```bash
PHOTON_DUMP_URL=https://download1.graphhopper.com/public/europe/italy/photon-dump-italy-1.0-latest.jsonl.zst
PHOTON_COUNTRIES=it,sm,va
```

Poi:

```bash
infra/scripts/build-geocoding.sh            # regioni di REGIONS; oppure: build-geocoding.sh torino
```

e in `.env.production` `GEOCODING_URL=http://photon:2322`, quindi `infra/scripts/deploy.sh --geocoding`.
Lo script scarica il dump (solo se è cambiato), lo importa con le lingue italiana, inglese e spagnola e sostituisce il
database: durante l'importazione, che per l'Italia richiede qualche decina di minuti, Photon continua a
rispondere con i dati precedenti. Per tenerli aggiornati basta rilanciarlo, anche da cron una volta a settimana.

- **Risorse**: per l'Italia ~3 GB di disco e `PHOTON_MEMORY=3g` (limite del container; Java ne usa il 65%, il resto
  serve all'indice). Misurato: importazione in ~10 minuti con un picco di 2,5 GB; in servizio ~1 GB più la cache
  dell'indice, che il sistema libera quando serve. Per un paese più grande conviene controllare la prima importazione
  con `docker stats` e alzarlo se il container viene chiuso per la memoria.
- **Più paesi**: Photon importa un dump alla volta. Regioni dello stesso paese lo condividono; per paesi diversi
  serve un dump che li contenga tutti (es. quello di un continente), indicato nella prima regione.
- **Riserva**: se l'istanza propria è ferma o non trova nulla, l'API prova `GEOCODING_FALLBACK_URL` (di base
  quella pubblica); vuota, nessuna riserva. Attenzione: per luoghi fuori dai paesi importati la ricerca locale
  può comunque trovare risultati simili per nome e la riserva non scatta.
- **Versione**: l'immagine `travel-planner-photon` porta la versione di Photon come tag (`PHOTON_VERSION`).
  Watchtower non la aggiorna: cambiando versione va rilanciato lo script per reimportare i dati.

In sviluppo: `infra/scripts/build-geocoding.sh --compose infra/docker-compose.dev.yml torino` e l'API avviata con
`Geocoding__PhotonBaseUrl=http://localhost:2322`.

### Cosa c'è qui vicino

La ricerca per categoria intorno a un punto ([Cosa c'è qui vicino](funzionalita.md#cosa-ce-qui-vicino)) usa lo
stesso Photon (`reverse` con filtro sui tag OpenStreetMap, entro 800 m), chiamato dall'API; i risultati di una
zona restano in memoria 15 minuti. Photon conosce però solo gli oggetti **con un nome**: va bene per ristoranti,
bar, negozi, fermate e musei, ma trova pochi bagni pubblici, bancomat e parcheggi, che spesso non ne hanno. E
l'istanza pubblica non ha gli orari di apertura (quella self-hosted sì).

Per questo si può aggiungere l'[Overpass API](https://wiki.openstreetmap.org/wiki/Overpass_API), che interroga
direttamente OpenStreetMap: con `NEARBY_OVERPASS_URL` impostata l'API la usa per bagni, bancomat e parcheggi
(insieme a Photon) e al posto di Photon quando questo non risponde. Nel file `.env.production`:

```bash
NEARBY_OVERPASS_URL=https://overpass-api.de/api/interpreter   # vuota (predefinito) = solo Photon
```

L'istanza pubblica di Overpass è gratuita ma spesso satura (risposte 502/504 nelle ore di punta): l'API attende al
massimo 12 secondi e, se non risponde, mostra comunque i risultati di Photon. Per un uso intenso conviene
un'istanza propria ([immagine Docker](https://github.com/wiktorn/Overpass-API), importando lo stesso estratto
della regione). A Overpass arrivano solo coordinate e tag cercati, mai nomi, utenti o viaggi.

In sviluppo le impostazioni sono `Nearby__OverpassUrl`, `Nearby__Timeout` e `Nearby__CacheDuration`.

## Meteo

Le previsioni delle giornate arrivano da [Open-Meteo](https://open-meteo.com), chiamato dall'API e non
dall'app. Per ogni zona del viaggio (posizioni arrotondate a circa 10 km) parte una richiesta con coordinate,
fuso orario e date; la risposta resta in memoria 3 ore. A Open-Meteo arrivano quindi le coordinate delle prime
tappe, ma non nomi, utenti o viaggi. Se il servizio non risponde le giornate restano semplicemente senza meteo.

Per l'[avviso pioggia](funzionalita.md#avviso-pioggia) l'API chiede anche la previsione oraria (probabilità e
millimetri di pioggia) nelle zone delle tappe all'aperto, e ogni 30 minuti controlla le giornate di oggi e domani
dei viaggi in corso. Senza meteo non parte nessun controllo. Le impostazioni, tutte facoltative:

| Impostazione | Predefinito | Significato |
|---|---|---|
| `Weather__RainAlerts` (`WEATHER_RAIN_ALERTS` in `.env.production`) | `true` | `false` = niente notifiche di pioggia (i segni sulle tappe restano) |
| `Weather__RainProbability` | `60` | probabilità oraria (%) da cui un'ora conta come piovosa |
| `Weather__RainCheckInterval` | `00:30:00` | ogni quanto il server controlla |

L'istanza pubblica è gratuita per uso non commerciale, entro circa 10.000 richieste al giorno. Nel file
`.env.production`:

```bash
WEATHER_ENABLED=false                     # spegne il meteo: nessuna posizione esce dal server
WEATHER_URL=http://open-meteo:8080        # istanza self-hosted (https://github.com/open-meteo/open-meteo)
```

In sviluppo le stesse impostazioni sono `Weather__Enabled` e `Weather__BaseUrl`.
