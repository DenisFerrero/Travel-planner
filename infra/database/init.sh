#!/bin/sh
# Account dedicato dell'API sul database di docker-compose.yml in modalità standalone. Lo esegue l'immagine una sola
# volta, al primo avvio con il volume vuoto (/docker-entrypoint-initdb.d), come superutente "postgres", che nient'altro
# usa; si può rilanciare a mano (aggiunge solo quello che manca):
#   docker compose -f infra/docker-compose.yml --env-file infra/.env.production exec postgres \
#     sh /docker-entrypoint-initdb.d/100_app_account.sh
# L'account APP_USER (password APP_PASSWORD) è proprietario del database APP_DB e di nient'altro:
#   - non è superutente, non crea ruoli né database;
#   - CONNECT su APP_DB tolto a PUBLIC: nessun altro account del server lo apre;
#   - PostGIS lo crea qui il superutente (l'account non potrebbe): le migrazioni lo trovano già pronto.
# Stessi passi sul database condiviso di homelab-edge (database/database.py).
# Eseguito con "source" dall'entrypoint se non è eseguibile: niente "exit", il "set -e" è il suo.

psql -v ON_ERROR_STOP=1 --username "${POSTGRES_USER:-postgres}" --dbname postgres -q \
	-v app_user="$APP_USER" -v app_password="$APP_PASSWORD" -v app_db="$APP_DB" <<'SQL'
SELECT format('CREATE ROLE %I', :'app_user') WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = :'app_user') \gexec
ALTER ROLE :"app_user" WITH LOGIN NOSUPERUSER NOCREATEROLE NOREPLICATION NOBYPASSRLS NOCREATEDB
	PASSWORD :'app_password';

SELECT format('CREATE DATABASE %I OWNER %I TEMPLATE template0', :'app_db', :'app_user')
	WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = :'app_db') \gexec
ALTER DATABASE :"app_db" OWNER TO :"app_user";
REVOKE ALL ON DATABASE :"app_db" FROM PUBLIC;
GRANT ALL ON DATABASE :"app_db" TO :"app_user";

\c :"app_db"
CREATE EXTENSION IF NOT EXISTS postgis;
SQL
echo "Database $APP_DB con l'account dedicato $APP_USER"
