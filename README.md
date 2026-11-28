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
