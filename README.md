# Travel-planner

Applicazione web + Android per pianificare viaggi, punti di interesse e giornate con percorsi a piedi, in bici, in auto e con i mezzi pubblici.

| Cartella | Contenuto |
|---|---|
| `app/` | Client Flutter (web + Android) |
| `backend/` | API ASP.NET Core (.NET 10), PostgreSQL/PostGIS |
| `infra/` | Docker Compose, Valhalla, OpenTripPlanner, script di provisioning |

## Avvio rapido (sviluppo)

```bash
cp infra/.env.example infra/.env
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d
dotnet run --project backend/src/TravelPlanner.Api
# http://localhost:5147/health
```

Vedi `infra/README.md` per routing (Valhalla/OTP).

## Autenticazione

Accesso senza password: `POST /api/auth/otp/request` invia un codice di 6 cifre via email (in sviluppo su Mailpit, http://localhost:8025),
`POST /api/auth/otp/verify` restituisce un access token JWT (15 min) e un refresh token a rotazione (60 giorni).
I client web passano `"useCookie": true` per ricevere il refresh token in un cookie HttpOnly.
Esempi in `backend/src/TravelPlanner.Api/TravelPlanner.Api.http`.

In produzione vanno impostati come segreti `Jwt__SigningKey`, `Security__HashPepper` (min. 32 caratteri) e la sezione `Smtp`.

## Test

```bash
dotnet test backend   # richiede Docker: gli integration test avviano Postgres/PostGIS con Testcontainers
```
