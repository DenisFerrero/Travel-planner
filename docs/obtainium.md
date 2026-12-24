# App Android da Komi Store e Obtainium

[Komi Store](https://github.com/komi-store/komi-store) (prima GitHub Store) e
[Obtainium](https://github.com/ImranR98/Obtainium) installano e aggiornano le app direttamente dalle release di GitHub,
senza Play Store. Il primo è un negozio con ricerca e schede delle app, il secondo segue i repository che gli si danno:
ne basta uno. Per Travel Planner basta pubblicare una versione: la pipeline `android` prova l'app, costruisce l'APK
firmato e lo allega alla release; il telefono la trova al controllo successivo.

```text
git push del tag v1.2.0 ──> android.yml: test ──> APK firmato ──> release v1.2.0 con travel-planner-1.2.0.apk
                                                                        │
       telefono: Komi Store o Obtainium controllano le release ─────────┘──> notifica "aggiornamento disponibile"
```

## Preparare il repository (una volta)

### 1. Repository pubblico

Le release si leggono senza credenziali solo se il repository è **pubblico**. Con un repository privato ogni telefono
dovrebbe avere un token personale di GitHub nelle impostazioni di Obtainium: da evitare con gli amici.

Nell'APK non ci sono segreti né l'indirizzo di un server: lo scrive chi usa l'app al
[primo avvio](android.md#scelta-del-server).

### 2. Chiave di rilascio

Tutti gli APK vanno firmati con la **stessa** chiave: Android installa un aggiornamento solo se il certificato è
lo stesso della versione installata. Se si usa già una chiave (`app/android/key.properties`, vedi
[App Android](android.md#build-di-rilascio)), si riusa quella; altrimenti si crea:

```bash
keytool -genkeypair -storetype PKCS12 -keystore travel-planner-release.jks -alias travel-planner \
  -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=Travel Planner"
```

Conservare il file `.jks` e le password fuori dal repository (gestore di password, copia di riserva): **se la chiave
si perde, i telefoni non possono più aggiornare l'app** e bisogna disinstallarla e reinstallarla.

### 3. Segreti

I segreti della chiave vanno nell'**ambiente** `release` ([Rilasci protetti](ci-cd.md#rilasci-protetti)), che solo
il job di rilascio vede: GitHub → repository → **Settings → Environments → release → Environment secrets** (*Add
environment secret*):

| Segreto | Valore |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | il file `.jks` in base64: `base64 -w0 travel-planner-release.jks` (Linux), `base64 -i travel-planner-release.jks` (macOS), `[Convert]::ToBase64String([IO.File]::ReadAllBytes("travel-planner-release.jks"))` (PowerShell) |
| `ANDROID_KEYSTORE_PASSWORD` | password del keystore |
| `ANDROID_KEY_ALIAS` | alias della chiave (`travel-planner` con il comando sopra) |
| `ANDROID_KEY_PASSWORD` | password della chiave (con `keytool` di solito la stessa del keystore) |

Senza uno di questi valori la pipeline si ferma con un errore invece di pubblicare un APK che non si potrebbe
aggiornare (firmato con la chiave di debug).

### 4. Permessi delle Actions

**Settings → Actions → General**: le Actions devono essere attive. La pipeline chiede da sé il permesso di scrivere
le release (`contents: write`); non serve cambiare *Workflow permissions*.

## Pubblicare una versione

```bash
git tag v1.2.0
git push origin v1.2.0
```

Con il tag partono due pipeline: `images` (immagini del server, [Pipeline CI/CD](ci-cd.md)) e `android`; dopo i
test aspettano l'approvazione dell'ambiente `release` (**Review deployments**):

1. `flutter analyze` e test dell'app, e test dell'API (gli stessi di `app.yml` e `backend.yml`);
2. APK di rilascio, unico per tutte le architetture, con versione `1.2.0` e `versionCode` `1020099`
   (`(MAGGIORE × 10000 + MINORE × 100 + PATCH) × 100 + 99`; una pre-release `-rc.N` ha `N` al posto di `99`, così il
   codice cresce sempre, come vuole Android), compilato senza firma in un job che non vede la chiave;
3. firma, e controllo che il certificato sia proprio quello di rilascio ([Controllare la firma](#controllare-la-firma));
   chi pubblica da una sua copia del repository, con una sua chiave, ne scrive l'impronta (minuscola, senza due punti)
   nella variabile `ANDROID_CERT_SHA256` del repository;
4. release `v1.2.0` con le note generate dai commit e il file `travel-planner-1.2.0.apk`. Se la release l'hai già
   creata a mano dalla pagina **Releases**, la pipeline le aggiunge solo l'APK.

Regole perché Obtainium la veda:

- tag nella forma `vMAGGIORE.MINORE.PATCH` (es. `v1.2.0`), o con `-rc.N` per una
  [pre-release](ci-cd.md#pre-release): altri tag fermano la pipeline;
- release **pubblicata**, non bozza; una *pre-release* la vede solo chi ha attivato le [versioni di prova](#versioni-di-prova);
- ogni versione maggiore della precedente: Android non installa un `versionCode` più basso.

Per ricostruire l'APK di una versione già pubblicata (es. dopo aver corretto un segreto): **Actions → android →
Run workflow**, con il tag in *Use workflow from* (da un ramo la pipeline si ferma).

### 5. Comparire in Komi Store

Non c'è niente da inviare: lo store trova da solo i repository pubblici. Per uscire nella ricerca serve una release
**stabile** con l'APK; per stare tra le novità anche almeno una stella, un *topic* come `android` o `android-app` e una
release degli ultimi 14 giorni (criteri di dicembre 2026). La ricerca guarda nome e descrizione del repository.

## Installare l'app con Komi Store

Sul telefono:

1. installare Komi Store dalle sue [release](https://github.com/komi-store/komi-store/releases) (o da F-Droid);
2. cercare **Travel Planner**, oppure incollare nella ricerca `https://github.com/DenisFerrero/Travel-planner`;
3. aprire la scheda e installare: la prima volta Android chiede il permesso di installare app da Komi Store;
4. aprire Travel Planner, scrivere l'indirizzo del server del gruppo e accedere, come sotto.

## Installare l'app con Obtainium

Sul telefono:

1. installare Obtainium dalle sue [release](https://github.com/ImranR98/Obtainium/releases) (o da F-Droid);
2. **Aggiungi app** → URL del repository, es. `https://github.com/DenisFerrero/Travel-planner` → **Aggiungi**;
   le opzioni predefinite vanno bene (una sola release stabile con un solo APK);
3. **Installa**: Android chiede il permesso di installare app da Obtainium la prima volta;
4. aprire Travel Planner, scrivere l'indirizzo del server del gruppo (es. `viaggi.example.com`, il `DOMAIN` della
   [produzione](produzione.md)) e accedere come sempre ([Accesso con Authelia](accesso.md)).

Obtainium controlla gli aggiornamenti in background (l'intervallo si sceglie nelle sue impostazioni) e manda una
notifica; **Aggiorna** scarica e installa il nuovo APK. Dati offline e accesso restano.

## Controllare la firma

Gli APK ufficiali di questo repository sono firmati sempre con lo stesso certificato, con impronta SHA-256:

```text
D7:CC:C5:17:E3:AA:33:D3:FB:AE:0D:4A:CE:EC:6F:0D:4B:56:06:8B:24:BD:11:6C:77:FC:78:28:79:EC:70:4A
```

Si legge con `apksigner verify --print-certs travel-planner-1.2.0.apk` (senza i due punti e in minuscolo). Android
controlla da solo che gli aggiornamenti abbiano la stessa firma della versione installata.

## Versioni di prova

Le [pre-release](ci-cd.md#pre-release) (`1.2.0-rc.1`) non arrivano a nessuno che non le chieda:

- **Komi Store**: nella pagina dell'app si sceglie **Pre-release** tra le versioni e si installa; **Include betas**
  propone poi anche gli aggiornamenti di prova. Finché non c'è una release stabile con l'APK, l'app non esce cercandola
  per nome: si incolla nella ricerca l'indirizzo del repository (`https://github.com/DenisFerrero/Travel-planner`).
- **Obtainium**: nelle opzioni dell'app, **Include prereleases**.

Per tornare alle sole versioni stabili si spegne l'opzione: il telefono resta sulla versione di prova finché non esce
quella definitiva. Android non torna a una versione precedente senza disinstallare l'app.

## Problemi

| Sintomo | Causa e rimedio |
|---|---|
| Obtainium: "nessun APK trovato" | la release non ha l'APK: la pipeline `android` è fallita (guardare il suo log in **Actions**), poi rilanciarla con il tag |
| Obtainium non vede la nuova versione | release in bozza, pre-release senza le [versioni di prova](#versioni-di-prova) attive, oppure tag non `vX.Y.Z` |
| Android: "app non installata" o conflitto di firma | l'app sul telefono è firmata con un'altra chiave (es. un APK di prova fatto con la chiave di debug): disinstallarla e installare quella della release. I dati sul server restano, le mappe scaricate vanno riscaricate |
| L'app non raggiunge il server | indirizzo sbagliato o server fermo: si vede e si cambia dalla schermata di accesso (**Server → Cambia**) |
