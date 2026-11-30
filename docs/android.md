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
  sconosciute.

## Lettura degli scontrini

Scanner di documenti e riconoscimento del testo (Google ML Kit) sono quelli di Google Play services: l'app
cresce di meno di 1 MB e il modello del testo lo scarica il sistema all'installazione. La configurazione è in
`app/android/app/build.gradle.kts` (il plugin includerebbe il riconoscimento nell'app, circa 11 MB per
architettura) e in `AndroidManifest.xml`. Sempre in `build.gradle.kts` è spento il controllo lint delle build di
rilascio, che si blocca su un errore interno analizzando `image_picker`; `proguard-rules.pro` dice a R8 di non
cercare i modelli per gli altri alfabeti, che non si usano.

Con `flutter build apk --release --split-per-abi` si ottiene un APK per architettura (circa 22 MB per arm64,
quello dei telefoni recenti) invece di uno unico per tutte.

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
