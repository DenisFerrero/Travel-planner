# Lingue

L'app è in italiano, inglese e spagnolo. Si usa la lingua del dispositivo se è una di queste, altrimenti
l'inglese; dalla schermata di accesso o dall'account si sceglie una lingua fissa, salvata sul dispositivo e nel
profilo.

## App

I testi stanno in `app/lib/l10n/app_it.arb` (modello), `app_en.arb` e `app_es.arb`; `flutter gen-l10n` genera
`AppLocalizations` (anche da solo, con `flutter pub get` o `flutter run`).

```json
"tripsStops": "{count, plural, =1{1 tappa} other{{count} tappe}}",
"@tripsStops": { "placeholders": { "count": { "type": "int" } } },
```

- Nei widget e fuori (modelli, formattazione, errori) si usa il getter globale `l10n`
  (`lib/core/l10n.dart`), es. `l10n.tripsStops(3)`. Cambiando lingua l'app ricostruisce tutta l'interfaccia.
- L'ordine dei parametri del metodo generato è quello dei segnaposto nella sezione `@chiave`: tenerlo uguale
  all'ordine in cui compaiono nel testo italiano.
- Date, numeri e importi passano da `Fmt` (`lib/core/formatting.dart`): "1.234,50 €" in italiano e spagnolo,
  "€1,234.50" in inglese.
- Ogni richiesta all'API porta `Accept-Language` con la lingua dell'app.

## Server

I messaggi per l'utente (errori di validazione, conflitti, servizi non disponibili) sono scritti in italiano nel
codice. Se la richiesta chiede l'inglese o lo spagnolo, l'API li traduce prima di rispondere con i dizionari
`backend/src/TravelPlanner.Api/Localization/messages.en.json` e `messages.es.json`, dove il testo italiano è la
chiave:

```json
"Scegli una giornata del viaggio.": "Choose a day of the trip.",
"Una giornata può avere al massimo {0} tappe.": "A day can have at most {0} stops.",
```

- `{0}`, `{1}`… stanno per i valori inseriti nel messaggio; se un valore è a sua volta un messaggio noto viene
  tradotto anche lui.
- Un messaggio senza traduzione arriva in italiano: aggiungendo un messaggio nel codice va aggiunto a entrambi i
  dizionari (un test controlla che abbiano le stesse chiavi).
- I file esportati (PDF, calendario) sono nella lingua della richiesta. La pagina di accesso di Authelia segue la
  lingua del browser.
- La ricerca dei luoghi chiede a Photon i nomi nella stessa lingua; l'istanza di homelab-edge (`geocoding/`) importa
  italiano, inglese e spagnolo (`PHOTON_LANGUAGES` del suo Dockerfile), e se una lingua non c'è si riprova senza.

## Aggiungere una lingua

1. `app/lib/l10n/app_xx.arb` con tutte le chiavi di `app_it.arb`, poi `flutter gen-l10n`.
2. In `lib/core/l10n.dart`: `supportedLocales` e `AppLanguage` (con `nativeName`); in `lib/core/formatting.dart`
   i nomi di giorni e mesi.
3. Sul server: `Localization/messages.xx.json`, `MessageTranslator.Languages`, `LocalizationSetup.Languages`,
   `UserProfileService.SupportedLocales` ed `ExportTexts`.
4. Golden della lingua in `goldens_test.dart` e `PHOTON_LANGUAGES` di homelab-edge.
