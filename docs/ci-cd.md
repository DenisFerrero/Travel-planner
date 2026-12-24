# Pipeline CI/CD

Workflow GitHub Actions in `.github/workflows/`:

| Workflow | Quando | Cosa fa |
|---|---|---|
| `backend` | push e pull request che toccano `backend/` | build e test .NET (Postgres in Testcontainers), compila l'immagine Docker |
| `app` | push e pull request che toccano `app/` | `flutter analyze` e test (esclusi i golden) |
| `images` | tag `v*`, avvio manuale su un tag | lancia `backend` e `app`; se passano e il rilascio è approvato, pubblica le immagini |
| `android` | tag `v*`, avvio manuale su un tag | lancia `backend` e `app` e compila l'APK senza firma; se passano e il rilascio è approvato, lo firma e lo allega alla release del tag, per [Komi Store e Obtainium](obtainium.md) |
| `docs` | push su `main` che tocca il sito o i golden | pubblica questo sito su GitHub Pages |

## Immagini

Le immagini si pubblicano **solo ai rilasci** (tag `v*`): un push su `main` lancia i test ma non cambia nulla in
produzione. `images` costruisce per **linux/amd64** e **linux/arm64** e pubblica su GitHub Container Registry:

- `ghcr.io/denisferrero/travel-planner-api` (`backend/src/TravelPlanner.Api/Dockerfile`);
- `ghcr.io/denisferrero/travel-planner-web` (`app/Dockerfile`: build Flutter e Caddy con `infra/Caddyfile`, server
  interno dietro Traefik).

Photon, la ricerca dei luoghi propria, non è più un'immagine di Travel Planner: è un servizio comune di homelab-edge.

Le compilazioni girano sulla piattaforma del runner e producono il risultato per quella di destinazione: .NET con
`dotnet publish -a`, mentre l'app web non dipende dall'architettura. Solo i pochi comandi degli stadi finali (Caddy
senza privilegi nell'immagine web) girano per arm64 in emulazione (QEMU).

| Evento | Tag |
|---|---|
| tag `v1.2.3` | `1.2.3`, `1.2`, `1`, `latest`, `sha-<commit>` |
| tag `v1.3.0-rc.1` (pre-release) | `1.3.0-rc.1`, `sha-<commit>` |

`latest`, `1` e `1.2` si spostano solo in avanti (`.github/scripts/image-tags.sh`): una correzione `v1.2.4` pubblicata
dopo `v1.3.0` prende `1.2.4` e `1.2`, non `1` né `latest`, e un tag vecchio rilanciato riprende solo il suo. Chi li segue
si troverebbe altrimenti un'API vecchia su un database già aggiornato. Un tag di un'altra forma (`v1.2.0-beta.1`) ferma
la pipeline.

In produzione Watchtower segue il tag indicato da `IMAGE_TAG` (vedi
[Produzione e aggiornamenti](produzione.md#aggiornamenti-automatici)).

## Pubblicare una versione

```bash
git tag v1.2.0
git push origin v1.2.0
```

Dopo i test le due pipeline si fermano in attesa: **Actions** → la pipeline → **Review deployments** → `release` →
**Approve and deploy** (una volta per pipeline). Le installazioni con `IMAGE_TAG=latest`, `1` o `1.2` ricevono la
versione la notte stessa; i telefoni ricevono il nuovo APK appena la pipeline `android` lo allega alla
release ([App Android da Komi Store e Obtainium](obtainium.md)).

Se il caricamento di un'immagine su GHCR si interrompe ("unknown blob"), la pipeline riprova da sola fino a 5 volte. Se
non basta, **Re-run failed jobs** nella pagina dell'esecuzione rilancia solo quello che manca (con una nuova
approvazione).

### Pre-release

Una versione da provare prima di darla a tutti si pubblica con lo stesso procedimento e un tag `-rc.N`:

```bash
git tag v1.2.0-rc.1
git push origin v1.2.0-rc.1
```

- **Server**: le immagini prendono solo il tag esatto `1.2.0-rc.1` (e `sha-…`), quindi Watchtower non le installa. Si
  provano con `IMAGE_TAG=1.2.0-rc.1` su un'installazione di prova: le migrazioni del database non tornano indietro.
- **App**: la release è segnata come *pre-release* e non diventa *Latest*. La riceve solo chi ha attivato le versioni
  di prova in [Komi Store o Obtainium](obtainium.md#versioni-di-prova).
- Correzioni: `v1.2.0-rc.2`, `v1.2.0-rc.3`... La versione definitiva è un tag nuovo, `v1.2.0`, che aggiorna anche i
  telefoni con la pre-release. Cambiare la spunta *pre-release* su GitHub non basta: l'APK e le immagini resterebbero
  quelli di prova.

## Rilasci protetti

Un tag `v*` arriva in produzione da solo (Watchtower) e sui telefoni (Komi Store, Obtainium): chi può crearlo o spostarlo, o
leggere la chiave di firma, controlla tutte le installazioni. Per questo i job che pubblicano (`publish` di `images`,
`apk` di `android`) usano l'**ambiente** `release`: partono solo da un tag `v*`, dopo l'approvazione, e solo
loro vedono i segreti della chiave di firma. Le impostazioni si fanno una volta su GitHub:

1. **Account**: *Settings* (del profilo) → *Password and authentication*: una **passkey** (o almeno l'autenticazione
   a due fattori con un'app TOTP) e i codici di recupero conservati fuori dal computer. Chi entra nell'account può
   cambiare tutto quello che segue.
2. **Ruleset sui tag**: nel repository *Settings → Rules → Rulesets → New ruleset → New tag ruleset*:
    - nome `rilasci`, *Enforcement status* **Active**;
    - *Target tags* → *Add target* → *Include by pattern* `v*`;
    - *Bypass list*: vuota (con solo il proprietario del repository, nessun altro può creare tag `v*`; chi ha
      altri collaboratori con permesso di scrittura aggiunge **Restrict creations** e mette sé stesso nella
      *Bypass list* come *Repository admin*);
    - regole **Restrict updates** (un tag non si sposta su un altro commit) e **Restrict deletions** (non si
      cancella), più **Block force pushes**.

    Una versione sbagliata non si corregge spostando il tag: se ne pubblica una nuova (`v1.2.1`).
3. **Ambiente `release`**: *Settings → Environments → New environment* `release`:
    - **Required reviewers**: sé stessi (con *Prevent self-review* spento, altrimenti nessuno può approvare il
      proprio rilascio);
    - **Deployment branches and tags** → *Selected branches and tags* → *Add deployment branch or tag rule* → *Tag*,
      pattern `v*`: da un ramo (anche `main`) i job non partono;
    - **Allow administrators to bypass configured protection rules**: spento.
4. **Segreti solo nell'ambiente**: in *Environment secrets* di `release` i quattro `ANDROID_KEY*` e
   `ANDROID_KEYSTORE_*` ([App Android da Komi Store e Obtainium](obtainium.md#3-segreti)), mai in *Settings →
   Secrets and variables → Actions → Repository secrets*, dove li vedrebbe qualunque workflow.
5. Facoltativo: un ruleset sul ramo `main` (*New branch ruleset*, *Restrict deletions* e *Block force pushes*).

Avvio manuale (**Run workflow**): scegliere il tag anche in *Use workflow from*, non `main`, altrimenti l'ambiente
rifiuta il job.

### Azioni fissate e permessi del token

Ogni azione esterna è fissata al **commit** della sua versione, non a un tag che chi la pubblica può spostare:

```yaml
- uses: subosito/flutter-action@65e5822761c45b7f5db6a348c78e39e77e3ff2dc # v2.24.0
```

Un tag spostato su codice malevolo girerebbe altrimenti nei job che pubblicano. Anche gli archivi scaricati dalla build
hanno l'impronta scritta nel repository: Flutter in `app/Dockerfile` (`FLUTTER_SHA256`) e Gradle in
`gradle-wrapper.properties` (`distributionSha256Sum`), da cambiare insieme alla versione; i pacchetti Dart sono quelli di
`pubspec.lock` (`--enforce-lockfile`).

La build dell'APK esegue codice di molti altri (plugin di Gradle, pacchetti), quindi gira nel job `build`, **senza
segreti** e con un token che legge soltanto. La chiave la vede solo il job `apk`, che riceve l'APK già compilato e lancia
`apksigner` e `gh`, senza scaricare né eseguire altro. Restano fuori le singole librerie di Gradle (nessun
`verification-metadata.xml`) e le immagini di base dei Dockerfile, indicate per versione e non per impronta. Dependabot aggiorna insieme commit e commento ([Dipendenze](#dipendenze)). Per fissare a mano
un'azione nuova: `gh api repos/<proprietario>/<azione>/git/ref/tags/<versione>`; se l'oggetto è di tipo `tag`
(tag annotato), il commit si legge con `gh api repos/<proprietario>/<azione>/git/tags/<sha>`.

Il `GITHUB_TOKEN` di ogni workflow può solo leggere il repository (`permissions: contents: read` in cima); di più
solo dove serve: `packages: write` nei job che pubblicano le immagini, `contents: write` nel job `apk` (release con
l'APK), `pages: write` e `id-token: write` nel job che pubblica questo sito.

## Dipendenze

Ogni lunedì alle 7 **Dependabot** (`.github/dependabot.yml`) confronta le dipendenze con le ultime versioni e apre
una pull request per gruppo: pacchetti NuGet del backend, pacchetti Dart dell'app, immagini dei Dockerfile, immagini
dei compose in `infra/`, pacchetti Python della documentazione e azioni dei workflow. Versioni minori e correzioni
arrivano insieme; una versione maggiore ha una pull request sua, da leggere con le note di rilascio. OpenTripPlanner
e Valhalla hanno sempre una pull request loro: una versione nuova vuole i dati ricostruiti (`build-region.sh`, che
il `deploy.sh` successivo controlla) e una prova dei percorsi. Le azioni dei workflow sono fissate per commit:
Dependabot cambia commit e versione nel commento ([Azioni fissate](#azioni-fissate-e-permessi-del-token)).

Sulla pull request girano `backend`, `app` e `docs` come su ogni ramo. Prima di unire:

- se cambia un pacchetto che disegna l'interfaccia, rigenerare e guardare i golden in locale (in CI non girano):
  `flutter test --update-goldens test/goldens_test.dart`;
- dopo l'unione niente si aggiorna da solo sul server: le immagini nuove arrivano con il prossimo tag `v*` (e
  Watchtower), i compose con `git pull` e `deploy.sh`.

Restano fuori, da aggiornare a mano: Flutter e .NET stessi (con SDK, immagini e workflow insieme; per questo le
versioni maggiori di ASP.NET Core, EF Core, Npgsql e delle immagini di .NET sono escluse), Gradle e Kotlin di
Android (li allinea Flutter), PostgreSQL di sviluppo in versione maggiore e il
database di Immich.

## Impostazioni del repository (una volta)

- **Pages**: Settings → Pages → Source: *GitHub Actions*.
- **Pacchetti**: al primo push le immagini sono private. Per installare senza credenziali: pagina del
  pacchetto → Package settings → Change visibility → *Public* (per entrambe). In alternativa, sul server
  `docker login ghcr.io` (vedi [Produzione](produzione.md#aggiornamenti-automatici)).
- Le immagini usano solo `GITHUB_TOKEN`. L'APK Android vuole i segreti della chiave di rilascio (nell'ambiente
  `release`): vedi [App Android da Komi Store e Obtainium](obtainium.md#preparare-il-repository-una-volta).
- **Rilasci protetti**: account, ruleset sui tag e ambiente `release` ([sopra](#rilasci-protetti)).
- **Dependabot**: gli aggiornamenti partono da soli con il file; per gli avvisi sulle vulnerabilità note,
  Settings → Advanced Security → *Dependabot alerts* e *Dependabot security updates* accesi.
