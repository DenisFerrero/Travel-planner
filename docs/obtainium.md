# App Android con Obtainium

[Obtainium](https://github.com/ImranR98/Obtainium) installa e aggiorna le app direttamente dalle release di
GitHub, senza Play Store. Per Travel Planner basta pubblicare una versione: la pipeline `android` prova l'app,
costruisce l'APK firmato e lo allega alla release; Obtainium la trova al controllo successivo e avvisa sul telefono.

```text
git push del tag v1.2.0 ──> android.yml: test ──> APK firmato ──> release v1.2.0 con travel-planner-1.2.0.apk
                                                                        │
                    telefono: Obtainium controlla le release ───────────┘──> notifica "aggiornamento disponibile"
```

## Preparare il repository (una volta)

### 1. Repository pubblico

Obtainium legge le release senza credenziali solo se il repository è **pubblico**. Con un repository privato ogni
telefono dovrebbe avere un token personale di GitHub nelle impostazioni di Obtainium: da evitare con gli amici.

Nell'APK non ci sono segreti né l'indirizzo di un server: lo scrive chi usa l'app al
[primo avvio](android.md#scelta-del-server).

### 2. Chiave di rilascio

Tutti gli APK vanno firmati con la **stessa** chiave: Android installa un aggiornamento solo se il certificato è
lo stesso della versione installata. Se si usa già una chiave (`app/android/key.properties`, vedi
[App Android](android.md#build-di-rilascio)), si riusa quella; altrimenti si crea:

```bash
keytool -genkey -v -keystore travel-planner-release.jks -keyalg RSA -keysize 2048 -validity 10000 \
  -alias travel-planner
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

1. `flutter analyze` e test dell'app (gli stessi di `app.yml`);
2. APK di rilascio, unico per tutte le architetture, con versione `1.2.0` e `versionCode` `1020099`
   (`(MAGGIORE × 10000 + MINORE × 100 + PATCH) × 100 + 99`; una pre-release `-rc.N` ha `N` al posto di `99`, così il
   codice cresce sempre, come vuole Android);
3. controllo che l'APK sia firmato con la chiave di rilascio;
4. release `v1.2.0` con le note generate dai commit e il file `travel-planner-1.2.0.apk`. Se la release l'hai già
   creata a mano dalla pagina **Releases**, la pipeline le aggiunge solo l'APK.

Regole perché Obtainium la veda:

- tag nella forma `vMAGGIORE.MINORE.PATCH` (es. `v1.2.0`), o con `-rc.N` per una
  [pre-release](ci-cd.md#pre-release): altri tag fermano la pipeline;
- release **pubblicata**, non bozza; una *pre-release* la vede solo chi ha attivato le [versioni di prova](#versioni-di-prova);
- ogni versione maggiore della precedente: Android non installa un `versionCode` più basso.

Per ricostruire l'APK di una versione già pubblicata (es. dopo aver corretto un segreto): **Actions → android →
Run workflow**, con il tag sia in *Use workflow from* sia nel campo del tag.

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
| Android: "app non installata" o conflitto di firma | l'app sul telefono è firmata con un'altra chiave (es. un APK di prova fatto con la chiave di debug): disinstallarla e installare quella di Obtainium. I dati sul server restano, le mappe scaricate vanno riscaricate |
| L'app non raggiunge il server | indirizzo sbagliato o server fermo: si vede e si cambia dalla schermata di accesso (**Server → Cambia**) |
