# Infrastruttura di sviluppo

```bash
cp infra/.env.example infra/.env
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d          # Postgres + Mailpit
```

## Routing (opzionale, richiede RAM)

**Valhalla** (piedi/bici/auto) scarica l'estratto indicato in `VALHALLA_TILE_URLS` e costruisce le tile al primo avvio.

**OpenTripPlanner** (mezzi pubblici) ha bisogno dei dati in `infra/data/otp/`:
- un estratto OSM `.osm.pbf` dell'area (es. da [Geofabrik](https://download.geofabrik.de/));
- uno o più feed GTFS `.zip` delle aziende di trasporto (es. da [Mobility Database](https://mobilitydatabase.org/)).

```bash
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile routing-build run --rm otp-build
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile routing up -d
```

Lo script di provisioning per regioni configurabili (`regions.yml`) arriva in M9.
