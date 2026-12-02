# Pipeline CI/CD

Workflow GitHub Actions in `.github/workflows/`:

| Workflow | Quando | Cosa fa |
|---|---|---|
| `backend` | push su altri rami e pull request che toccano `backend/` | build e test .NET (Postgres in Testcontainers), compila l'immagine Docker |
| `app` | push su altri rami e pull request che toccano `app/` | `flutter analyze` e test (esclusi i golden) |
| `images` | push su `main`, tag `v*`, avvio manuale | lancia `backend` e `app`; se passano, pubblica le immagini |
| `android` | tag `v*`, avvio manuale con un tag | lancia `app`; se passa, APK firmato allegato alla release del tag, per [Obtainium](obtainium.md) |
| `docs` | push su `main` che tocca il sito o i golden | pubblica questo sito su GitHub Pages |

## Immagini

`images` costruisce per **linux/amd64** e **linux/arm64** e pubblica su GitHub Container Registry:

- `ghcr.io/denisferrero/travel-planner-api` (`backend/src/TravelPlanner.Api/Dockerfile`);
- `ghcr.io/denisferrero/travel-planner-web` (`app/Dockerfile`: build Flutter e Caddy con `infra/Caddyfile`, server
  interno dietro Traefik);
- `ghcr.io/denisferrero/travel-planner-photon` (`infra/photon/Dockerfile`), con la versione di Photon come tag
  (es. `1.3.0`): il suo database dipende da quella, quindi non segue i tag dell'app.

Le compilazioni girano sulla piattaforma del runner e producono il risultato per quella di destinazione, senza
emulazione: .NET con `dotnet publish -a`, mentre l'app web non dipende dall'architettura.

| Evento | Tag |
|---|---|
| push su `main` | `latest`, `sha-<commit>` |
| tag `v1.2.3` | `1.2.3`, `1.2`, `1`, `sha-<commit>` |

In produzione Watchtower segue il tag indicato da `IMAGE_TAG` (vedi
[Produzione e aggiornamenti](produzione.md#aggiornamenti-automatici)).

## Pubblicare una versione

```bash
git tag v1.2.0
git push origin v1.2.0
```

Le installazioni con `IMAGE_TAG=1` o `IMAGE_TAG=1.2` la ricevono la notte stessa; i telefoni con Obtainium ricevono
il nuovo APK appena la pipeline `android` lo allega alla release ([App Android con Obtainium](obtainium.md)).

## Impostazioni del repository (una volta)

- **Pages**: Settings → Pages → Source: *GitHub Actions*.
- **Pacchetti**: al primo push le immagini sono private. Per installare senza credenziali: pagina del
  pacchetto → Package settings → Change visibility → *Public* (per entrambe). In alternativa, sulla VPS
  `docker login ghcr.io` (vedi [Produzione](produzione.md#aggiornamenti-automatici)).
- Le immagini usano solo `GITHUB_TOKEN`. L'APK Android vuole i segreti della chiave di rilascio e la variabile
  `API_BASE_URL`: vedi [App Android con Obtainium](obtainium.md#preparare-il-repository-una-volta).
