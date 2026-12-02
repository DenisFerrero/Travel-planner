# App Android

L'app Android è la stessa dell'app web, con in più l'uso offline completo e le mappe scaricate. Sfondo della
mappa e servizi li indica il server: l'unica cosa da fissare al momento della build è l'indirizzo dell'API.

## Build di rilascio

```bash
cp app/android/key.properties.example app/android/key.properties   # e la chiave .jks indicata nel file
cd app
flutter build apk --release --dart-define=API_BASE_URL=https://viaggi.example.com        # da installare a mano
flutter build appbundle --release --dart-define=API_BASE_URL=https://viaggi.example.com  # per il Play Store
```

- Senza `key.properties` la build di rilascio è firmata con la chiave di debug: va bene solo per provare.
- La chiave di rilascio va conservata con cura (e fuori dal repository): senza, non si possono pubblicare
  aggiornamenti della stessa app.
- Per gli amici senza Play Store basta l'APK: si condivide il file e si autorizza l'installazione da fonti
  sconosciute. Meglio ancora con [Obtainium](obtainium.md): ogni versione pubblicata arriva da sola come
  aggiornamento (APK costruito e firmato dalla pipeline `android`).

## Accesso

**Accedi** apre la pagina di Authelia in un Auth Tab di Chrome (o in una Custom Tab sui browser che non lo hanno)
sopra l'app, con [flutter_web_auth_2](https://pub.dev/packages/flutter_web_auth_2). Dopo la password Authelia
rimanda all'API, che riporta all'app con `travelplanner://auth?login_code=...`: l'indirizzo lo intercetta
l'attività `CallbackActivity` registrata in `AndroidManifest.xml`. Il browser condivide la sessione di Authelia:
se si è entrati da poco (anche in Immich) la password non viene chiesta di nuovo. Dettagli in
[Accesso con Authelia](accesso.md).

## Posizione

`ACCESS_FINE_LOCATION` e `ACCESS_COARSE_LOCATION` servono solo a **La mia posizione** di
[Cosa c'è qui vicino](funzionalita.md#cosa-ce-qui-vicino): l'app chiede il permesso la prima volta che la si
sceglie e legge la posizione una volta ([geolocator](https://pub.dev/packages/geolocator)), mai in background.
Negato il permesso, si cerca comunque intorno a tappe e pernottamenti. `ACCESS_MEDIA_LOCATION` serve invece a leggere il GPS delle
foto (vedi [Foto con Immich](foto.md)).

## Build di rilascio

Gli scontrini si fotografano con la fotocamera ([image_picker](https://pub.dev/packages/image_picker)), senza
leggerne il testo né usare Google Play services. In `app/android/app/build.gradle.kts` è spento il controllo lint
delle build di rilascio, che si blocca su un errore interno analizzando `image_picker`.

Con `flutter build apk --release --split-per-abi` si ottiene un APK per architettura (circa 22 MB per arm64,
quello dei telefoni recenti) invece di uno unico per tutte.

## Notifiche sul telefono

Le notifiche del gruppo e i promemoria delle tappe sono notifiche locali
([flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications)): nessun Firebase né altro
servizio push. Con l'app chiusa un lavoro periodico di Android
([workmanager](https://pub.dev/packages/workmanager), ogni 15 minuti, solo con la rete) chiede al server le
notifiche non lette. Con **Subito durante il viaggio**, dal giorno prima della partenza all'ultimo giorno, un
servizio in primo piano ([flutter_foreground_task](https://pub.dev/packages/flutter_foreground_task)) resta
collegato all'hub SignalR del server e mostra le notifiche appena il server le segnala.

| Permesso | A cosa serve |
|---|---|
| `POST_NOTIFICATIONS` | mostrare le notifiche (da Android 13 lo chiede l'app quando le accendi) |
| `SCHEDULE_EXACT_ALARM` | promemoria all'ora esatta; da Android 14 lo concede l'utente in **Sveglie e promemoria**, l'app ci porta con un tocco. Senza, promemoria con qualche minuto di tolleranza |
| `RECEIVE_BOOT_COMPLETED` | riprogrammare i promemoria dopo il riavvio e riaccendere il servizio durante il viaggio |
| `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SPECIAL_USE` | il servizio delle notifiche immediate durante il viaggio, di tipo `specialUse`: `dataSync` da Android 15 si ferma dopo 6 ore al giorno e non parte al riavvio |
| `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` | chiedere la batteria senza limitazioni: da Android 12 è l'unico modo per avviare il servizio con l'app chiusa (dal controllo periodico, all'inizio del viaggio) |

Non si usa `USE_EXACT_ALARM`, che il Play Store concede solo alle app di sveglie e calendari.

Cose da sapere:

- **Ogni quanto**: 15 minuti è il minimo di Android per i lavori periodici. Con il telefono fermo (Doze), in
  risparmio energetico o con l'app usata di rado il controllo si allunga anche di ore. Alcuni produttori
  (Xiaomi, Huawei, Samsung…) fermano le app in background: se le notifiche non arrivano con l'app chiusa,
  togliere l'ottimizzazione della batteria per Travel Planner.
- **Arresto forzato**: "Forza interruzione" nelle impostazioni di Android cancella il controllo periodico e i
  promemoria finché l'app non si riapre. Chiudere l'app scorrendo via non li tocca.
- **Sessione propria**: il controllo in background usa una sessione separata (`POST /api/auth/background`),
  conservata nell'archivio sicuro di Android e registrata sul server come `android-background`; si ritira
  spegnendo le notifiche o uscendo dall'account. Il servizio durante il viaggio ne ha un'altra (`android-live`),
  perché i due possono rinnovarla nello stesso momento e il server ruota il refresh token a ogni uso.
- **Servizio durante il viaggio**: niente blocchi su CPU e Wi-Fi; con lo schermo spento sono i messaggi di
  keep-alive del server (ogni 15 secondi) a svegliare il telefono, e il client aspetta 90 secondi prima di dare la
  connessione per persa. Ogni 5 minuti scrive il segno di vita `liveAt` in `device_notifications.json`: finché è
  recente il controllo periodico non mostra le notifiche del gruppo. A fine viaggio (`liveUntil`) ricontrolla i
  viaggi e, se non ne comincia un altro, si spegne.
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
  il controllo e la sua sessione restano attivi anche con le notifiche spente. Da lì non si può chiedere il
  ridisegno: il widget lo rilegge al cambio di voce o entro 30 minuti.
- Tocco: `MainActivity` riceve la rotta (azione `OPEN_ROUTE`) e la passa a Dart all'avvio o con l'app aperta.
- Colori in `res/values/widget_colors.xml` e `res/values-night/` (tema scuro del sistema); testi del selettore dei
  widget in `res/values*/strings.xml`. Il colore dell'ora, che cambia con la voce, da Android 12 si passa come
  risorsa (`RemoteViews.setColor`): con un colore già risolto, cambiando tema senza ridisegnare l'ora resterebbe
  scura su sfondo scuro.
- Formato: piccolo (senza il dettaglio) sotto i 150 dp di altezza in verticale (`OPTION_APPWIDGET_MAX_HEIGHT`; una
  riga di celle è alta circa 100-120 dp), altrimenti medio.

Per provarlo: aggiungerlo dalla schermata principale; `adb shell run-as it.travelplanner.travel_planner cat
files/home_widget.json` mostra le voci scritte dall'app.

Per provare sull'emulatore: `adb shell dumpsys alarm | grep travel` mostra i promemoria programmati,
`adb shell dumpsys notification` quelli mostrati, e
`adb shell cmd jobscheduler run -f it.travelplanner.travel_planner <id>` forza il controllo periodico (l'id è
in `adb shell dumpsys jobscheduler`). `adb shell dumpsys activity services flutter_foreground_task` mostra se il
servizio durante il viaggio è acceso; `adb shell dumpsys deviceidle force-idle` mette il telefono in Doze per
provare che le notifiche arrivano lo stesso.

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
   cd app && flutter run
   ```
