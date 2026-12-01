# Accesso con Authelia

Si entra in Travel Planner con un account unico, lo stesso delle foto in [Immich](foto.md): la pagina di accesso è
quella di [Authelia](https://www.authelia.com), gli utenti e i gruppi stanno in [lldap](https://github.com/lldap/lldap).
Travel Planner non conosce le password e non manda email: nell'app c'è solo il pulsante **Accedi**.

| Servizio | Indirizzo | A cosa serve |
|---|---|---|
| Authelia | `https://auth.<dominio>` | pagina di accesso, password, "Password dimenticata?", fornitore OpenID Connect |
| lldap | `https://utenti.<dominio>` | utenti, email e gruppi (solo amministratori) |
| Travel Planner | `https://<dominio>` | client OpenID Connect di Authelia |
| Immich (facoltativo) | `https://foto.<dominio>` | altro client di Authelia, stessi utenti |

## Come si entra

1. Nell'app si tocca **Accedi**: sul web la scheda passa alla pagina di Authelia, su Android si apre una scheda del
   browser (Auth Tab o Custom Tab di Chrome) sopra l'app.
2. Si inseriscono nome utente (o email) e password. Se si è già entrati da poco, anche in Immich, Authelia non le
   chiede di nuovo.
3. Authelia rimanda all'API, che controlla la risposta e rimanda all'app con un **codice monouso** valido
   2 minuti; l'app lo scambia con le proprie credenziali. Negli indirizzi non passano mai token.

Da lì in poi tutto è come prima: sessione nell'app (cookie HttpOnly sul web, archivio sicuro su Android),
aggiornamenti in tempo reale, uso offline, notifiche in background su Android.

### Messaggi nella schermata di accesso

| Messaggio | Motivo |
|---|---|
| Il tuo account non è abilitato a Travel Planner | la persona esiste in lldap ma non è nel gruppo `travel-planner` (né in `travel-planner-admin`) |
| Il tuo account è stato bloccato dall'amministratore | account bloccato nella pagina **Utenti** di Travel Planner |
| L'accesso è scaduto | pagina di Authelia lasciata aperta più di 10 minuti, o codice monouso già usato o scaduto (sul web, se la sessione è ancora valida, un codice già usato rimasto nell'indirizzo viene ignorato) |
| Il servizio di accesso non risponde | Authelia spenta o irraggiungibile dall'API |
| Accesso non riuscito | risposta di Authelia non valida, oppure account senza email in lldap |

Chiudere la pagina di accesso senza entrare non mostra errori.

## Utenti e gruppi

Gli account si creano nella pagina di lldap (`https://utenti.<dominio>`, aperta da **Gestisci utenti** nella pagina
**Utenti** dell'app): prima chiede l'accesso di Authelia ed è riservata al gruppo degli amministratori, poi chiede
l'accesso proprio di lldap (utente `admin`, password in `infra/data/authelia/secrets/lldap_admin_password`).

- **Nuovo utente**: in lldap con email (obbligatoria: lega l'account a Travel Planner e a Immich) e nome, poi
  aggiunto al gruppo `travel-planner`. La password la sceglie la persona con **Password dimenticata?** sulla pagina
  di Authelia, che le manda un'email.
- **Amministratori**: gruppo `travel-planner-admin` (dà anche l'accesso). Vedono la pagina **Utenti** dell'app.
- L'account di Travel Planner nasce al **primo accesso**: solo dopo la persona compare nella pagina **Utenti** e può
  essere aggiunta ai viaggi.
- Il **ruolo** segue i gruppi a ogni accesso: aggiungere o togliere `travel-planner-admin` vale dal successivo.
  Cosa vedono amministratori e partecipanti dei viaggi: [Ruoli e visibilità](ruoli.md).
- Nomi dei gruppi diversi: `OIDC_ACCESS_GROUP` e `OIDC_ADMIN_GROUP` in `.env.production`, poi
  `infra/scripts/authelia-setup.sh` e `deploy.sh`.

### Togliere l'accesso a qualcuno

L'API emette le proprie sessioni, quindi togliere una persona dal gruppo in lldap non chiude quelle già aperte:

- **Subito**: nella pagina **Utenti** dell'app si spegne l'interruttore dell'account. Tutte le sessioni si chiudono
  e l'accesso resta bloccato anche se la persona è ancora nel gruppo.
- **Entro 30 giorni**: le sessioni valgono al massimo 30 giorni dall'ultimo passaggio da Authelia
  (`Auth:ReauthenticateAfter`); dopo, l'app chiede di entrare di nuovo e Authelia ricontrolla i gruppi. Chi non è
  più nel gruppo resta fuori.

Il [calendario in abbonamento](funzionalita.md#calendario-in-abbonamento) si apre senza accesso: smette di
funzionare subito con il blocco, altrimenti quando l'ultimo passaggio da Authelia è più vecchio di 90 giorni
(`Auth:CalendarFeedMaxIdle`).

Per un'uscita definitiva conviene fare entrambe le cose: blocco nell'app e rimozione (o disattivazione) in lldap,
che vale anche per Immich.

### Eliminare un account

Ognuno può eliminare il proprio account dalla pagina **Account** dell'app, l'amministratore anche quello di un altro
dalla pagina **Utenti** ([cosa si elimina e cosa resta](funzionalita.md#esportare-i-dati-ed-eliminare-laccount)).
L'eliminazione riguarda **solo Travel Planner**:

- **L'utente in lldap resta**, con il suo accesso a Immich. Se è ancora nel gruppo `travel-planner`, al prossimo
  accesso trova un account nuovo e vuoto (la riga dell'account eliminato resta anonima nel database, per le spese e
  i documenti dei viaggi condivisi, e non si ricollega). Per un'uscita definitiva va tolto dal gruppo o eliminato
  in lldap, ed eventualmente in Immich.
- **Account bloccato**: se l'account era bloccato dalla pagina **Utenti**, resta bloccato anche dopo l'eliminazione:
  con lo stesso utente di Authelia non si entra più, nemmeno con un account nuovo. Per riammettere la persona serve
  un nuovo utente in lldap. L'anteprima dell'eliminazione lo ricorda.
- **Unico amministratore**: può eliminare il proprio account, perché il ruolo viene dal gruppo
  `travel-planner-admin` e non dall'account. Rientrando trova un account vuoto, di nuovo amministratore; la pagina di
  lldap resta raggiungibile con l'utente `admin` di lldap.
- Sessioni, sessioni in background del telefono e link del calendario smettono di valere subito; anche le richieste
  già in corso con un token ancora valido vengono rifiutate.
- I dati eliminati restano nei backup per `BACKUP_KEEP_DAYS` giorni (vedi [Backup](backup.md)).

### Account delle versioni precedenti

Fino alla versione con l'accesso via email gli account li creava l'amministratore nell'app. Al primo accesso con
Authelia l'account esistente con **la stessa email** viene collegato all'utente di Authelia: viaggi, spese e foto
restano. Basta creare in lldap gli utenti con le stesse email. Le sessioni aperte con il vecchio accesso non valgono
più: alla prima apertura l'app chiede di entrare.

Dopo il primo accesso il legame è con l'identificativo di Authelia: se in lldap cambia l'email, si aggiorna anche in
Travel Planner. Se l'email nuova è già di un altro account, l'accesso viene rifiutato (lo si vede nei log dell'API).

## Installazione

La parte da fare una volta, oltre a [Produzione](produzione.md):

1. DNS: `auth.<dominio>` e `utenti.<dominio>` verso la VPS, come il dominio principale (Caddy ottiene da solo i
   certificati). Altri nomi: `AUTH_DOMAIN` e `USERS_DOMAIN`.
2. In `.env.production`: server SMTP (`SMTP_*`, per le email di Authelia) e primo amministratore
   (`FIRST_ADMIN_USER`, `FIRST_ADMIN_EMAIL`, `FIRST_ADMIN_NAME`; l'identificativo non può essere `admin`, che è
   l'utente interno di lldap).
3. `infra/scripts/authelia-setup.sh`: genera in `infra/data/authelia` i segreti (chiave per firmare i token, segreti
   dei client, chiave che cifra il database di Authelia, segreti di lldap) e la configurazione, avvia lldap, crea i
   gruppi e il primo amministratore e chiede la sua password (vuota = la sceglierà con "Password dimenticata?").
4. `infra/scripts/deploy.sh`.

Lo script si può rilanciare dopo aver cambiato dominio, SMTP o gruppi: i segreti e gli utenti restano.

Cosa c'è in `infra/data/authelia` (tutto nel [backup](backup.md)):

| Cartella | Contenuto |
|---|---|
| `config/` | `configuration.yml` generato (non modificarlo: si rigenera), database SQLite di Authelia (sessioni, dispositivi ricordati, consensi) |
| `secrets/` | segreti e chiavi; `oidc_client_immich` va incollato nelle impostazioni OAuth di Immich |
| `lldap/` | database di lldap: utenti, gruppi, password cifrate |

### Dettagli tecnici

- Flusso **Authorization Code con PKCE** (S256), Travel Planner client confidenziale (`client_secret_basic`).
  State, nonce e verificatore PKCE stanno nel database dell'API (dello state solo l'hash) e valgono una volta.
- L'API verifica l'`id_token` (firma con le chiavi pubblicate da Authelia, issuer, audience, scadenza, nonce) e legge
  `sub`, `email`, `name` e `groups`; se gruppi o email mancano li chiede a `userinfo`.
- L'API raggiunge Authelia con l'indirizzo pubblico (deve coincidere con l'issuer dei token): nel compose quel nome
  porta direttamente a Caddy (alias di rete), senza passare dal router.
- Authelia non ha un'uscita centralizzata: **Esci** nell'app chiude la sessione di Travel Planner, non quella di
  Authelia (che scade da sola: 12 ore di inattività, al massimo un giorno, un mese con "Ricordami").
- Endpoint: `GET /api/auth/oidc/start?target=web|android&returnUrl=…`, `GET /api/auth/oidc/callback`,
  `POST /api/auth/oidc/exchange`. Sul web `returnUrl` deve essere dell'app (`Oidc:WebAppUrl` o
  `Cors:AllowedOrigins`); su Android il ritorno è `travelplanner://auth`.

## In sviluppo

```bash
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d
infra/scripts/auth-dev.sh
```

Lo script genera configurazione e segreti in `infra/data/authelia-dev`, avvia Mailpit, lldap e Authelia e crea gli
utenti di prova, tutti con password `travelplanner-dev`:

| Utente | Email | Gruppi |
|---|---|---|
| `amministratore` | `admin@travelplanner.local` | `travel-planner`, `travel-planner-admin` |
| `bea` | `bea-42499@example.com` | `travel-planner` |
| `ospite` | `ospite@travelplanner.local` | nessuno: Authelia lo fa entrare, Travel Planner no |

- **HTTPS**: Authelia vuole HTTPS anche in sviluppo. Lo serve da sé con un certificato autofirmato su
  <https://127.0.0.1:9091>: va accettato una volta nel browser. L'API di sviluppo si fida solo di quel certificato
  (`Oidc:BackchannelCertificatePath`) e legge il segreto del client da `infra/data/authelia-dev/secrets`.
- Si usa `127.0.0.1` e non `localhost` perché Authelia non accetta `localhost` come dominio del cookie.
- lldap: <http://localhost:17170> (utente `admin`, password stampata dallo script); email di Authelia (password
  dimenticata) in Mailpit, <http://localhost:8025>.
- App Android sull'emulatore: `127.0.0.1` e `localhost` dell'emulatore sono l'emulatore stesso. Con
  `adb reverse tcp:9091 tcp:9091` e `adb reverse tcp:5147 tcp:5147` puntano al PC: si avvia l'app con
  `--dart-define=API_BASE_URL=http://localhost:5147` e si accetta il certificato autofirmato nel browser
  dell'emulatore. In alternativa un'installazione di prova raggiungibile dal telefono.
- Spegnere: `docker compose -f infra/docker-compose.dev.yml --env-file infra/.env stop authelia lldap`.
