# Ambiente di sviluppo

Servono Docker, .NET 10 SDK e Flutter 3.50.1.

## Avvio

```bash
cp infra/.env.example infra/.env
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d   # Postgres/PostGIS e Mailpit
dotnet run --project backend/src/TravelPlanner.Api                          # http://localhost:5147
cd app && flutter run -d chrome
```

- Il primo amministratore in sviluppo è `admin@travelplanner.local`; i codici di accesso arrivano su Mailpit,
  <http://localhost:8025>.
- Su un emulatore Android l'API è `http://10.0.2.2:5147`:
  `flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:5147`.
  Con un telefono collegato via USB vedi [App Android](android.md).
- Basemap di sviluppo: `infra/scripts/build-basemap.sh torino`, poi
  `docker compose -f infra/docker-compose.dev.yml --profile tiles up -d` e l'API avviata con
  `Map__BasemapUrl=http://localhost:8088/basemap.pmtiles`.
- Percorsi reali in sviluppo: `infra/scripts/fetch-torino.sh`, poi i profili `routing-build` e `routing` del
  compose di sviluppo (dettagli in `infra/README.md`).
- Esempi di chiamate all'API in `backend/src/TravelPlanner.Api/TravelPlanner.Api.http`.

## Test

```bash
dotnet test backend                       # integration test con Postgres/PostGIS in Testcontainers (serve Docker)
cd app && flutter analyze && flutter test
```

### Riferimenti grafici (golden)

Ogni schermata dell'app ha un riferimento grafico su desktop (1440×900) e mobile (390×844) in
`app/test/goldens/`, in italiano e, per alcune, in inglese. Dopo una modifica voluta all'interfaccia:

```bash
flutter test --update-goldens test/goldens_test.dart
```

e controllare a vista le immagini cambiate prima del commit. I golden sono generati su Windows (il rendering dei
font cambia tra sistemi operativi): in CI si lanciano solo gli altri test. Sono anche gli screenshot di questo
sito.

## Documentazione

```bash
pip install -r docs/requirements.txt
python docs/prepare.py   # copia screenshot (i golden) e font dell'app
zensical serve           # http://localhost:8000
```

Il sito è generato con [Zensical](https://zensical.org) a partire da `mkdocs.yml`. Zensical non esegue plugin e hook
di MkDocs: quello che serve prima della build sta in `docs/prepare.py`. Se un nuovo golden deve comparire nel sito,
basta rilanciarlo.

## Convenzioni

- Testi per l'utente e commenti in italiano; identificatori in inglese.
- Un ramo per milestone, unito a `main` quando è completo.
- Nuovi testi dell'app sempre nei file ARB, nuovi messaggi del server anche nel dizionario inglese
  (vedi [Lingue](lingue.md)).
