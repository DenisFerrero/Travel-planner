# Ambiente di sviluppo

Servono Docker, .NET 10 SDK e Flutter 3.50.1, e homelab-edge clonato accanto a questo repository per l'accesso
(`Projects/homelab-edge` e `Projects/Travel-planner`).

## Avvio

```bash
cp infra/.env.example infra/.env
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d   # Postgres/PostGIS
infra/scripts/auth-dev.sh                                                   # homelab-edge: Authelia, lldap, Mailpit, utenti
dotnet run --project backend/src/TravelPlanner.Api                          # http://localhost:5147
cd app && flutter run -d chrome
```

- Accesso: Authelia su <https://127.0.0.1:9091> (certificato autofirmato, da accettare una volta nel browser).
  Utenti di prova `amministratore` e `bea` (e `ospite`, senza gruppo), password `travelplanner-dev`; lldap su
  <http://localhost:17170>, email di Authelia su Mailpit, <http://localhost:8026>. Lo script lancia
  `kit/dev.sh` di homelab-edge (dati in `homelab-edge/kit/data/dev`), comune agli altri progetti. Dettagli in
  [Accesso con Authelia](accesso.md#in-sviluppo).
- Nei test di integrazione Authelia è finto (`FakeOidcProvider`: discovery, chiavi, token firmati, PKCE); gli
  helper di `ApiFactory` creano utenti e sessioni direttamente.
- **Emulatore Android** (senza telefono): `infra/scripts/android-emulator.sh` installa al primo avvio
  emulatore e immagine Android 15 con Google Play (serve a ML Kit per gli scontrini), crea il dispositivo
  `Travel_Pixel`, lo accende e aspetta che sia pronto. Poi
  `cd app && flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:5147`: dall'emulatore il
  PC è `10.0.2.2`. Su Windows serve la *Piattaforma hypervisor Windows* (già attiva se c'è Docker Desktop).
  Con un telefono collegato via USB vedi [App Android](android.md).
- Basemap di sviluppo: `infra/scripts/build-basemap.sh torino`, poi
  `docker compose -f infra/docker-compose.dev.yml --profile tiles up -d` e l'API avviata con
  `Map__BasemapUrl=http://localhost:8088/basemap.pmtiles`.
- Percorsi reali in sviluppo: `infra/scripts/fetch-torino.sh`, poi i profili `routing-build` e `routing` del
  compose di sviluppo (dettagli in `infra/README.md`).
- Foto con Immich in sviluppo: profilo `photos` del compose di sviluppo, poi `infra/scripts/immich-dev.sh`, che
  crea utenti e chiave API e attiva le foto nei segreti utente dell'API (dettagli in [Foto con Immich](foto.md)).
- Esempi di chiamate all'API in `backend/src/TravelPlanner.Api/TravelPlanner.Api.http`.

## Test

```bash
dotnet test backend                       # integration test con Postgres/PostGIS in Testcontainers (serve Docker)
cd app && flutter analyze && flutter test
```

### Riferimenti grafici (golden)

Ogni schermata dell'app ha un riferimento grafico su desktop (1440×900) e mobile (390×844) in
`app/test/goldens/`, in italiano e, per alcune, in inglese e spagnolo. Dopo una modifica voluta all'interfaccia:

```bash
flutter test --update-goldens test/goldens_test.dart
```

e controllare a vista le immagini cambiate prima del commit. I golden sono generati su Windows (il rendering dei
font cambia tra sistemi operativi): in CI si lanciano solo gli altri test. Sono anche gli screenshot di questo
sito.

### Scontrini

L'interpretazione degli scontrini (`app/lib/features/trips/receipts/receipt_parser.dart`) è Dart puro e si prova
senza telefono: `test/receipt_parser_test.dart` legge tutte le letture in `app/test/fixtures/receipts/*.json`
e confronta i campi con quelli attesi. Ogni file ha la forma:

```json
{
 "expected": {"merchant": "Bar Centrale", "merchantConfidence": "medium", "totalCents": 740,
              "totalConfidence": "high", "currency": "EUR", "date": "2027-04-11", "category": "food"},
 "lines": [{"text": "BAR CENTRALE", "box": [142, 38, 310, 82]}]
}
```

`lines` è quello che copia l'icona *Copia il testo letto* nella spesa da scontrino: per aggiungere uno scontrino
vero si incolla in un file nuovo, si scrive `expected` con i valori giusti e si sistemano le regole finché tutti
i casi passano. Le foto non servono e non vanno nel repository.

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
- Nuovi testi dell'app sempre in tutti i file ARB, nuovi messaggi del server anche nei dizionari inglese e
  spagnolo (vedi [Lingue](lingue.md)).
