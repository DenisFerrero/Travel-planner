# Lingue

L'app è in italiano e inglese. Si usa la lingua del dispositivo se è una delle due, altrimenti l'inglese; dalla
schermata di accesso o dall'account si sceglie una lingua fissa, salvata sul dispositivo e nel profilo.

## App

I testi stanno in `app/lib/l10n/app_it.arb` (modello) e `app_en.arb`; `flutter gen-l10n` genera
`AppLocalizations` (anche da solo, con `flutter pub get` o `flutter run`).

```json
"tripsStops": "{count, plural, =1{1 tappa} other{{count} tappe}}",
"@tripsStops": { "placeholders": { "count": { "type": "int" } } },
```

- Nei widget e fuori (modelli, formattazione, errori) si usa il getter globale `l10n`
  (`lib/core/l10n.dart`), es. `l10n.tripsStops(3)`. Cambiando lingua l'app ricostruisce tutta l'interfaccia.
- L'ordine dei parametri del metodo generato è quello dei segnaposto nella sezione `@chiave`: tenerlo uguale
  all'ordine in cui compaiono nel testo italiano.
- Date, numeri e importi passano da `Fmt` (`lib/core/formatting.dart`): "1.234,50 €" in italiano,
  "€1,234.50" in inglese.
- Ogni richiesta all'API porta `Accept-Language` con la lingua dell'app.

## Server

I messaggi per l'utente (errori di validazione, conflitti, servizi non disponibili) sono scritti in italiano nel
codice. Se la richiesta chiede l'inglese, l'API li traduce prima di rispondere con il dizionario
`backend/src/TravelPlanner.Api/Localization/messages.en.json`, dove il testo italiano è la chiave:

```json
"Indirizzo email non valido.": "Invalid email address.",
"Una giornata può avere al massimo {0} tappe.": "A day can have at most {0} stops.",
```

- `{0}`, `{1}`… stanno per i valori inseriti nel messaggio; se un valore è a sua volta un messaggio noto viene
  tradotto anche lui.
- Un messaggio senza traduzione arriva in italiano: aggiungendo un messaggio nel codice va aggiunto anche al
  dizionario.
- L'email con il codice di accesso è nella lingua della richiesta.
