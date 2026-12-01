# Foto con Immich

Le foto dei viaggi stanno in [Immich](https://immich.app), un'alternativa self-hosted a Google Foto con app per
Android e iOS. Travel Planner non conserva le foto: per ogni viaggio crea un album in Immich e lo condivide
con i partecipanti; nell'app le foto dell'album si vedono ordinate per giornata e tappa.

Le foto sono facoltative: finché non si configurano, la scheda **Foto** non compare.

## Come funziona

- Al primo caricamento l'API crea l'album del viaggio con un **utente di servizio** di Immich e lo condivide,
  con permesso di modifica, con gli utenti Immich che hanno **la stessa email** dei partecipanti. Chi viene
  aggiunto al viaggio dopo riceve l'album entro una decina di minuti, alla prima apertura delle foto.
- Dall'app si caricano foto e video (fino a 25 MB l'uno). Chi usa l'app Immich può anche aggiungere le foto
  direttamente all'album condiviso: compaiono comunque in Travel Planner.
- Giornata e tappa si ricavano da data, ora e posizione dello scatto, che Immich legge dai metadati: una foto va
  sulla tappa più vicina della giornata se è entro 300 m, altrimenti resta nella giornata. Le foto con la
  posizione si vedono anche sulla mappa.
- Senza rete (o con Immich che non risponde) le foto scelte nell'app restano in coda sul telefono, nella cartella
  privata dell'app, e partono al ritorno della rete.
- Le miniature passano dall'API con link firmati: chi non partecipa al viaggio non le vede, e Immich non deve
  essere raggiungibile da internet (serve solo per aprire l'album nel browser o nell'app Immich).
- Partecipanti senza account Immich vedono comunque le foto nell'app di Travel Planner. Chi viene aggiunto al
  viaggio riceve l'album alla prima apertura successiva delle foto.

!!! note "Posizione delle foto caricate da Android"
    Android toglie la posizione GPS dalle foto lette da un'app che non ha il permesso *ACCESS_MEDIA_LOCATION*.
    La prima volta che si aggiungono foto l'app lo chiede (Android lo presenta come accesso a foto e video): con
    il permesso legge il file originale (`MediaStore.setRequireOriginal`) e la foto finisce sulla tappa; negato
    il permesso, la foto si carica comunque ma resta nella giornata. Le foto salvate dal backup dell'app Immich
    e aggiunte all'album mantengono sempre la posizione.

## Installazione

1. Installare Immich seguendo la [guida ufficiale](https://immich.app/docs/install/docker-compose), sullo stesso
   server o su un altro. Conviene un suo dominio, per esempio `foto.example.com`, se si vuole usare l'app Immich
   fuori casa.
2. In Immich creare l'utente di servizio (per esempio `viaggi@example.com`) e, accedendo come lui, una **chiave
   API** in *Impostazioni account → Chiavi API* con i permessi su album, foto e utenti (o tutti i permessi).
3. Attivare l'accesso con Authelia (sezione seguente): ogni partecipante entra in Immich con lo stesso account di
   Travel Planner e il suo utente Immich nasce al primo accesso, con la stessa email. In alternativa si creano a
   mano in Immich gli account, con la stessa email usata in Travel Planner.
4. In `.env.production`:

    ```bash
    PHOTOS_ENABLED=true
    PHOTOS_URL=http://immich_server:2283      # come l'API raggiunge Immich
    PHOTOS_PUBLIC_URL=https://foto.example.com  # link "Apri in Immich"; vuoto = PHOTOS_URL
    PHOTOS_API_KEY=...
    ```

    Se Immich gira sullo stesso Docker, collegare il suo container alla rete di Travel Planner
    (`docker network connect travelplanner_default immich_server`) oppure usare l'indirizzo pubblico.

5. `infra/scripts/deploy.sh` per riavviare l'API.

In sviluppo le stesse impostazioni sono `Photos__Enabled`, `Photos__BaseUrl`, `Photos__PublicUrl` e
`Photos__ApiKey`; Immich di sviluppo si prepara in un passo solo (vedi sotto).

## Accesso a Immich con Authelia

Authelia ([Accesso con Authelia](accesso.md)) ha già un client OpenID Connect per Immich, con gli indirizzi di
ritorno di `PHOTOS_PUBLIC_URL` (vuoto = `https://foto.<dominio>`) e dell'app mobile. In Immich, come amministratore,
*Amministrazione → Impostazioni → Autenticazione OAuth*:

| Campo | Valore |
|---|---|
| Abilita | sì |
| Issuer URL | `https://auth.<dominio>` (`AUTH_DOMAIN`) |
| Client ID | `immich` |
| Client Secret | il contenuto di `infra/data/authelia/secrets/oidc_client_immich` |
| Scope | `openid email profile` |
| Metodo di autenticazione del token (se presente) | `client_secret_post` |
| Testo del pulsante | per esempio `Accedi con Authelia` |
| Registrazione automatica | sì: l'utente Immich nasce al primo accesso |
| Override URI mobile | no (l'app Immich usa `app.immich:///oauth-callback`, già registrato) |

- Un utente Immich che esiste già con **la stessa email** viene collegato al primo accesso: album e foto restano.
- L'utente di servizio di Travel Planner non serve che entri da Authelia: lavora con la chiave API.
- Se Immich è raggiungibile solo dalla rete di casa, il server di Immich deve comunque raggiungere `https://auth.<dominio>`.
- *Accesso con password* nella stessa pagina si può spegnere quando tutti entrano con Authelia (l'amministratore
  di Immich resta raggiungibile da riga di comando: `immich-admin`).
- Chi viene tolto dal gruppo o disattivato in lldap non entra più neanche in Immich; Immich non legge i gruppi di
  Travel Planner, quindi chiunque abbia un account in lldap può entrare in Immich (vede solo le proprie foto e gli
  album condivisi con lui).

## Immich in sviluppo

Il compose di sviluppo ha Immich (v3.4.2, senza machine learning) nel profilo `photos`, su
<http://localhost:2283>:

```bash
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile photos up -d
infra/scripts/immich-dev.sh        # poi riavviare l'API
```

Lo script crea l'amministratore di Immich, che fa da utente di servizio (`viaggi@travelplanner.local`), un utente
Immich per ogni email del database di sviluppo (o per quelle passate come argomenti), una chiave API, e salva
`Photos:Enabled`, `Photos:BaseUrl` e `Photos:ApiKey` nei **segreti utente** dell'API (`dotnet user-secrets list
--project backend/src/TravelPlanner.Api`), fuori dal repository. Si può rilanciare: la chiave viene sostituita.
La password di tutti gli utenti Immich di sviluppo è `travelplanner-dev`. Le foto stanno in
`infra/data/immich/library`, il database di Immich in un volume Docker (`immich-db`).

Se c'è l'Authelia di sviluppo (`infra/scripts/auth-dev.sh`) lo script attiva anche l'accesso OAuth in Immich
(passo 4), con issuer `https://host.docker.internal:9091`: è l'indirizzo con cui sia il container di Immich sia il
browser raggiungono Authelia (Docker Desktop lo aggiunge al file hosts di Windows; il certificato autofirmato è
fidato dal container con `NODE_EXTRA_CA_CERTS`). Si entra con gli utenti di prova di Authelia, che Immich collega
per email a quelli creati dallo script.

Per tornare senza foto: `dotnet user-secrets remove Photos:Enabled --project backend/src/TravelPlanner.Api`.

## Backup

Le foto sono nel backup di Immich (vedi la [sua guida](https://immich.app/docs/administration/backup-and-restore)),
non in quello di Travel Planner, che conserva solo l'id dell'album di ogni viaggio. Ripristinando Immich da un
backup gli album restano collegati. Con un'installazione di Immich nuova, invece, gli album indicati non esistono
più: per ripartire da album vuoti va svuotata la colonna `photo_album_id` della tabella `trips`.
