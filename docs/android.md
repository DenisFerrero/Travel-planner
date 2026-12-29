# App Android

L'app Android è la stessa dell'app web, con in più l'uso offline completo e le mappe scaricate. Sfondo della
mappa e servizi li indica il server, che si sceglie nell'app: lo stesso APK va bene per qualunque installazione.

## Build di rilascio

```bash
cp app/android/key.properties.example app/android/key.properties   # e la chiave .jks indicata nel file
cd app
flutter build apk --release        # da installare a mano
flutter build appbundle --release  # per il Play Store
```

- Senza `key.properties` la build di rilascio è firmata con la chiave di debug: va bene solo per provare.
- La chiave di rilascio va conservata con cura (e fuori dal repository): senza, non si possono pubblicare
  aggiornamenti della stessa app.
- Per gli amici senza Play Store basta l'APK: si condivide il file e si autorizza l'installazione da fonti
  sconosciute. Meglio ancora con [Komi Store o Obtainium](obtainium.md): ogni versione pubblicata arriva da sola come
  aggiornamento (APK costruito e firmato dalla pipeline `android`).

## Scelta del server

Al primo avvio l'app chiede l'indirizzo del server. Basta il dominio (`viaggi.example.com`): `https://` si aggiunge
da solo, e di un link a una pagina dell'app si tiene solo il dominio. Prima di salvarlo l'app controlla che
`GET /api/version` risponda `TravelPlanner.Api`, e distingue un server che non risponde, un certificato non valido e
un altro servizio. `http://` vale solo per il telefono stesso (`localhost`) e per gli indirizzi IP di rete privata.

L'indirizzo sta in `files/server.json`, fuori dal database dei dati offline: lo legge anche il controllo in
background, che gira in un isolate separato. Senza indirizzo l'app non chiama nessuno.

Si cambia da **Server → Cambia**, nella schermata di accesso o nell'account. In ordine:

1. avviso se ci sono modifiche o foto non ancora inviate, o se il server attuale non risponde (la sessione là resta
   aperta finché non scade da sola);
2. controllo del server nuovo: se non va bene non si tocca niente;
3. uscita dal server vecchio, che toglie anche il telefono dalle notifiche push e chiude la sessione in background;
4. `server.json` con il nuovo indirizzo e `cleanupPending`, poi cancellazione di sessioni e chiavi, dati e file
   offline, mappe scaricate e preferenze (restano lingua e tema);
5. riavvio dell'app (canale `travel_planner/app`). All'avvio, con `cleanupPending`, la cancellazione si ripete prima
   di usare il server nuovo: l'archivio sicuro di Android scrive su disco in modo differito e il riavvio potrebbe
   perderne una parte. Così nessun token del vecchio server arriva al nuovo.

Il riavvio serve anche a Firebase, che in un processo già partito non può passare al progetto di un altro server.

`--dart-define=API_BASE_URL=...` resta per lo sviluppo: l'app parte con quell'indirizzo senza chiederlo.

## Accesso

**Accedi** apre la pagina di Authelia in un Auth Tab di Chrome (o in una Custom Tab sui browser che non lo hanno)
sopra l'app, con [flutter_web_auth_2](https://pub.dev/packages/flutter_web_auth_2). Dopo la password Authelia
rimanda all'API, che riporta all'app con `travelplanner://auth?login_code=...`: l'indirizzo lo intercetta
l'attività `CallbackActivity` registrata in `AndroidManifest.xml`. Il codice vale solo con il verificatore che
l'app ha tenuto in memoria dall'avvio dell'accesso: un'altra app che registrasse lo stesso schema non potrebbe
usarlo. Il browser condivide la sessione di Authelia:
se si è entrati da poco (anche in Immich) la password non viene chiesta di nuovo. Dettagli in
[Accesso con Authelia](accesso.md).

## Posizione

`ACCESS_FINE_LOCATION` e `ACCESS_COARSE_LOCATION` servono solo a **La mia posizione** di
[Cosa c'è qui vicino](funzionalita.md#cosa-ce-qui-vicino): l'app chiede il permesso la prima volta che la si
sceglie e legge la posizione una volta ([geolocator](https://pub.dev/packages/geolocator)), mai in background.
Negato il permesso, si cerca comunque intorno a tappe e pernottamenti. `ACCESS_MEDIA_LOCATION` serve invece a leggere il GPS delle
foto (vedi [Foto con Immich](foto.md)).

## Condivisione da altre app

L'app compare nel menu **Condividi** per testi, PDF, immagini e carte d'imbarco `.pkpass`, e tra le app con cui aprire un
`.pkpass` (vedi [Condividere da altre app](funzionalita.md#condividere-da-altre-app)). Compare anche per i file senza tipo
(`application/octet-stream`), perché molte app mandano così le carte d'imbarco: il contenuto si controlla dopo. File
fino a 20 MB. Non serve nessun permesso.

## Fotocamera e lint di rilascio

Gli scontrini si fotografano con la fotocamera ([image_picker](https://pub.dev/packages/image_picker)), senza
leggerne il testo né usare Google Play services. In `app/android/app/build.gradle.kts` è spento il controllo lint
delle build di rilascio, che si blocca su un errore interno analizzando `image_picker`.

Con `flutter build apk --release --split-per-abi` si ottiene un APK per architettura (circa 22 MB per arm64,
quello dei telefoni recenti) invece di uno unico per tutte.

## Notifiche sul telefono

Le notifiche del gruppo arrivano per push con Firebase Cloud Messaging
([firebase_messaging](https://pub.dev/packages/firebase_messaging)), cifrate per il telefono: configurazione del
server e cosa vede Google in [Notifiche push](notifiche-push.md). L'APK non contiene `google-services.json`: le
opzioni di Firebase arrivano dall'API, Firebase si avvia solo se il server lo ha configurato e solo quando l'utente
accende le notifiche del gruppo. Un messaggio con l'app chiusa lo riceve `pushBackgroundMessage` in un isolate
separato, che lo decifra e lo mostra nel canale *Notifiche del gruppo* con
[flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications).

I promemoria delle tappe sono invece notifiche locali programmate dall'app; con l'app chiusa un lavoro periodico di
Android ([workmanager](https://pub.dev/packages/workmanager), ogni 15 minuti, solo con la rete) li ricalcola dai
viaggi e aggiorna il [widget](#widget).

| Permesso | A cosa serve |
|---|---|
| `POST_NOTIFICATIONS` | mostrare le notifiche (da Android 13 lo chiede l'app quando le accendi) |
| `SCHEDULE_EXACT_ALARM` | promemoria all'ora esatta; da Android 14 lo concede l'utente in **Sveglie e promemoria**, l'app ci porta con un tocco. Senza, promemoria con qualche minuto di tolleranza |
| `RECEIVE_BOOT_COMPLETED` | riprogrammare i promemoria dopo il riavvio |

Non si usa `USE_EXACT_ALARM`, che il Play Store concede solo alle app di sveglie e calendari. I permessi di rete e di
ricezione dei messaggi di Firebase li aggiunge il plugin.

Cose da sapere:

- **Senza Google Play services** (GrapheneOS senza Play, alcune ROM con microG) le notifiche del gruppo restano
  nell'elenco dell'app; i promemoria funzionano lo stesso.
- **Ogni quanto** per i promemoria: 15 minuti è il minimo di Android per i lavori periodici. Con il telefono fermo
  (Doze), in risparmio energetico o con l'app usata di rado il controllo si allunga anche di ore; i promemoria già
  programmati suonano comunque.
- **Arresto forzato**: "Forza interruzione" nelle impostazioni di Android ferma notifiche push, controllo periodico
  e promemoria finché l'app non si riapre. Chiudere l'app scorrendo via non li tocca.
- **Sessione propria**: il controllo in background usa una sessione separata (`POST /api/auth/background`),
  conservata nell'archivio sicuro di Android e registrata sul server come `android-background`; si ritira
  spegnendo i promemoria (senza widget) o uscendo dall'account. Come quella dell'app vale al massimo 30 giorni
  dall'ultimo accesso con Authelia ([Togliere l'accesso](accesso.md#togliere-laccesso-a-qualcuno)). Le notifiche push non hanno bisogno di sessione: il
  telefono è registrato con il suo token di Firebase e la sua chiave (`push_targets`).
- L'icona delle notifiche è `res/drawable/ic_notification.xml` (bianca su trasparente); `res/raw/keep.xml`
  impedisce allo shrinker di toglierla. Il plugin chiede `compileSdk` 37 e il *desugaring* di Java
  (`build.gradle.kts`).

## Widget

Il widget della schermata principale (`TripWidgetProvider.kt`, layout in `res/layout/trip_widget_*.xml`) non ha
logica propria: l'app calcola in Dart (`lib/features/home_widget/`) le voci dei prossimi 7 giorni, già nella sua
lingua, e le scrive in `files/home_widget.json` con l'istante da cui vale ciascuna. Il widget mostra la voce del
momento e programma il ridisegno all'inizio della successiva con un allarme non esatto (`AlarmManager.RTC`, non
sveglia il telefono e non chiede permessi); `updatePeriodMillis` lo rilegge ogni 30 minuti.

- L'app riscrive il file all'avvio, uscendo (tasto Home), al ritorno, quando un viaggio cambia e ogni 15 minuti, e
  chiede il ridisegno con il canale `travel_planner/widget`.
- Con l'app chiusa lo riscrive il controllo periodico di WorkManager (vedi sopra): finché c'è almeno un widget
  il controllo e la sua sessione restano attivi anche con i promemoria spenti. Da lì non si può chiedere il
  ridisegno: il widget lo rilegge al cambio di voce o entro 30 minuti.
- Tocco: `MainActivity` riceve la rotta (azione `OPEN_ROUTE`) e la passa a Dart all'avvio o con l'app aperta.
- Colori in `res/values/widget_colors.xml` e `res/values-night/` (tema scuro del sistema); testi del selettore dei
  widget in `res/values*/strings.xml`. Il colore dell'ora, che cambia con la voce, da Android 12 si passa come
  risorsa (`RemoteViews.setColor`): con un colore già risolto, cambiando tema senza ridisegnare l'ora resterebbe
  scura su sfondo scuro.
- Formato: piccolo (senza il dettaglio) sotto i 150 dp di altezza in verticale (`OPTION_APPWIDGET_MAX_HEIGHT`; una
  riga di celle è alta circa 100-120 dp), altrimenti medio.

Per provarlo: aggiungerlo dalla schermata principale; `adb shell run-as io.github.denisferrero.travelplanner cat
files/home_widget.json` mostra le voci scritte dall'app.

Per provare sull'emulatore: `adb shell dumpsys alarm | grep travel` mostra i promemoria programmati,
`adb shell dumpsys notification` quelli mostrati, e
`adb shell cmd jobscheduler run -f io.github.denisferrero.travelplanner <id>` forza il controllo periodico (l'id è
in `adb shell dumpsys jobscheduler`); `adb shell dumpsys deviceidle force-idle` mette il telefono in Doze per
provare che notifiche push e promemoria arrivano lo stesso.

## Strumenti

Serve l'Android SDK. Senza Android Studio bastano gli strumenti da riga di comando:

1. JDK 17 e gli *command-line tools* di Android, estratti in `<sdk>/cmdline-tools/latest`.
2. I pacchetti, con la nuova CLI (dalla versione 23 dei command-line tools) e i nomi con la barra:
   ```bash
   android --sdk=<sdk> sdk install "platform-tools" "platforms/android-36" "build-tools/36.0.0" "ndk/28.2.13676358"
   ```
3. `ANDROID_HOME=<sdk>` e, nel `PATH`, `platform-tools` e `cmdline-tools/latest/bin`; poi
   `flutter config --android-sdk <sdk> --jdk-dir <jdk>` e `flutter doctor`.

## Provare su un telefono collegato via USB

1. Sul telefono: Opzioni sviluppatore → Debug USB, e accettare l'impronta del computer.
2. Con l'API in esecuzione sul computer, inoltrare le porte al telefono:
   ```bash
   adb reverse tcp:5147 tcp:5147    # API
   adb reverse tcp:8088 tcp:8088    # basemap di sviluppo, se avviato
   ```
3. Avviare l'app (la build di debug ammette HTTP verso `localhost`):
   ```bash
   cd app && flutter run --dart-define=API_BASE_URL=http://localhost:5147
   ```
