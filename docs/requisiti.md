# Requisiti del server

Quanto serve per far girare Travel Planner, dal minimo indispensabile all'installazione completa. I servizi di
percorso, ricerca e foto sono **facoltativi** e si aggiungono uno alla volta: senza, l'app funziona comunque,
con tratte stimate e ricerca dei luoghi sull'istanza Photon di riserva.

I numeri vengono da un'installazione con la regione **Torino** (estratto OSM della città e feed GTFS di GTT),
misurati con `docker stats`; per zone più grandi crescono soprattutto OpenTripPlanner e Photon. Conviene sempre
controllare dopo la prima installazione con `docker stats` e `df -h`.

## In breve

| Configurazione | Cosa offre | Minimo | Consigliato |
|---|---|---|---|
| **Base** | tutto tranne i percorsi reali: tratte stimate, ricerca sull'istanza di riserva | 1 core, 2 GB RAM, 20 GB disco | 2 core, 2 GB RAM, 40 GB SSD |
| **Base + percorsi** (Valhalla e OpenTripPlanner, una città) | tratte reali a piedi, in bici, in auto e con tram, metro e bus | 2 core, 4 GB RAM, 30 GB disco | 4 core, 8 GB RAM, 60 GB SSD |
| **Completa** (percorsi, Photon per un paese, Immich) | anche ricerca dei luoghi propria e foto dei viaggi | 4 core, 8 GB RAM, 80 GB disco + foto | 4–8 core, 16 GB RAM, 150 GB SSD + spazio per le foto |

Su tutte serve Linux con Docker Engine e il plugin Compose, amd64 o arm64 (le immagini sono pubblicate per
entrambe), un dominio con la porta 443 aperta e un server SMTP per le email di Authelia (vedi
[Produzione](produzione.md#requisiti)). Traefik, Authelia e lldap, sempre attivi, pesano poco: circa 150 MB di RAM in
tutto, e dietro homelab-edge sono in comune con gli altri servizi del server.

!!! tip "Lo spazio su disco"
    Oltre ai servizi servono le immagini Docker (qualche GB), i backup giornalieri di database e allegati
    ([Backup](backup.md)), i documenti e gli scontrini caricati (volume `attachments`) e, con Immich, le foto:
    calcolare circa 3–5 MB a foto e molto di più per i video.

## Servizio per servizio

| Servizio | Serve per | RAM misurata (Torino) | Disco | Note |
|---|---|---|---|---|
| Traefik | HTTPS e certificati, ingresso di tutti i servizi | ~40 MB | < 50 MB | sempre; è quello di homelab-edge, comune a tutti i servizi del server |
| Caddy (web, interno) | app web, basemap, inoltro all'API | ~30 MB | < 100 MB | sempre |
| API (.NET) | tutto | ~150–300 MB | < 200 MB | sempre; i fusi orari degli spostamenti (GeoTimeZone, dati inclusi) aggiungono ~26 MB all'immagine e ~13 MB di RAM dopo il primo uso |
| PostgreSQL + PostGIS | dati dei viaggi | ~50–200 MB | < 1 GB per un gruppo di amici | sempre; database condiviso di homelab-edge |
| Authelia + lldap | accesso, utenti e gruppi | ~100 MB in tutto | < 100 MB | sempre ([Accesso](accesso.md)), di homelab-edge con il loro backup notturno (trascurabile) |
| Backup | copie notturne degli allegati (il database lo salva homelab-edge) | trascurabile | quanto gli allegati, per copia | sempre |
| Basemap PMTiles | mappa vettoriale propria | — (file servito da Caddy) | ~15 MB per una città, centinaia di MB per un paese | facoltativo, consigliato |
| **Valhalla** | a piedi, bici, auto | **~0,4–1 GB** (~200 MB per thread sotto carico) | ~200 MB per una città | profilo `routing`; limite `VALHALLA_MEMORY` (2 GB), `VALHALLA_THREADS` (4) |
| **OpenTripPlanner** | tram, metro, bus, treni (GTFS) | **~0,8–1,9 GB** in uso (una città), ~1,6 GB durante la costruzione del grafo | ~100 MB per una città | profilo `routing`; limiti `OTP_MEMORY` (2 GB), `OTP_BUILD_MEMORY` (3 GB) |
| Photon | ricerca dei luoghi propria | ~1 GB più la cache dell'indice (Italia), 2,5 GB durante l'importazione | ~3 GB per l'Italia | servizio comune di homelab-edge (profilo `geocoding`, limite `GEOCODING_MEMORY`, 3 GB), condiviso con car-tracking; senza si usa l'istanza di riserva |
| Immich (server, database, valkey) | foto dei viaggi | **~1,2 GB** senza machine learning | database < 1 GB + foto | facoltativo, anche su un altro server ([Foto](foto.md)) |

### Con o senza i mezzi pubblici e i percorsi a piedi

- **Senza Valhalla e OpenTripPlanner** le tratte sono stimate dalla distanza in linea d'aria (× 1,3) con velocità
  tipiche per mezzo, e l'app le segna come stime. Bastano 2 GB di RAM.
- **Solo Valhalla** (piedi, bici, auto reali; mezzi pubblici stimati): aggiungere ~1 GB di RAM.
- **Valhalla e OpenTripPlanner** (anche tram, metro e bus con orari): aggiungere ~2 GB in uso. La costruzione del
  grafo (`infra/scripts/build-region.sh`) chiede per qualche minuto `OTP_BUILD_MEMORY` (3 GB di base) in più,
  mentre OTP e Valhalla continuano con i dati di prima: su una macchina da 4 GB conviene fermare temporaneamente
  OTP, o costruire il grafo su un altro computer e copiare `graph.obj`.
- **Più città o una regione intera**: la memoria di OpenTripPlanner cresce con la rete (una regione italiana
  con tutti i feed può chiedere 4–6 GB); alzare `OTP_MEMORY` e `OTP_BUILD_MEMORY` di conseguenza (sono i limiti
  dei container, Java ne usa il 75%: [Container irrobustiti](produzione.md#container-irrobustiti)).

### CPU

L'uso abituale è basso (pochi utenti). I picchi sono la costruzione del grafo OTP, l'importazione di Photon
(decine di minuti per un paese) e, con Immich, la generazione delle miniature: con 2 core tutto funziona, solo
più lentamente; 4 core rendono le ricostruzioni periodiche più rapide e l'app reattiva durante quei lavori.

## Telefoni e browser

- **Android 7.0** o successivo (API 24); per le notifiche e i promemoria (vedi [App Android](android.md))
  servono i permessi chiesti dall'app. L'APK pesa ~25 MB per architettura; le mappe offline occupano lo spazio
  scelto in app.
- **Web**: un browser recente (Chrome, Edge, Firefox, Safari).

## Sviluppo

Sul computer di sviluppo, con tutto acceso (Postgres, Mailpit, Authelia, lldap, Valhalla, OTP, Immich, API, app web ed emulatore
Android), servono almeno **16 GB di RAM**; senza percorsi e senza Immich ne bastano 8. Docker con
~50 GB liberi per immagini e volumi. Vedi [Ambiente di sviluppo](sviluppo.md).
