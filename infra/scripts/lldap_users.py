#!/usr/bin/env python3
"""Prepara gruppi e utenti in lldap con la sua API GraphQL (solo libreria standard di Python).

Crea i gruppi se mancano e gli utenti indicati, aggiungendoli ai gruppi. Le password non passano da qui: in
produzione ognuno la imposta con "Password dimenticata?" di Authelia; in sviluppo --password la imposta con
lldap_set_password dentro il container (--container).

Uso:
  lldap_users.py --url http://localhost:17170 --admin-password-file <file> \
      --group travel-planner --group travel-planner-admin \
      --user "anna:anna@example.com:Anna Verdi:travel-planner,travel-planner-admin" \
      [--password <password> --container <nome del container lldap>]
"""
import argparse
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request


def request(url: str, payload: dict, token: str | None = None) -> dict:
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url, data=json.dumps(payload).encode(), headers=headers, method="POST")
    with urllib.request.urlopen(req, timeout=15) as response:
        return json.loads(response.read().decode())


def login(base: str, password: str) -> str:
    # lldap appena avviato può non rispondere ancora: si riprova per un minuto.
    for attempt in range(30):
        try:
            return request(f"{base}/auth/simple/login", {"username": "admin", "password": password})["token"]
        except (urllib.error.URLError, ConnectionError) as e:
            if attempt == 29:
                sys.exit(f"lldap non risponde su {base}: {e}")
            time.sleep(2)
    raise AssertionError


def graphql(base: str, token: str, query: str, variables: dict | None = None) -> dict:
    result = request(f"{base}/api/graphql", {"query": query, "variables": variables or {}}, token)
    if result.get("errors"):
        raise RuntimeError(result["errors"][0].get("message", str(result["errors"])))
    return result["data"]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--url", default="http://localhost:17170")
    parser.add_argument("--admin-password-file", required=True)
    parser.add_argument("--group", action="append", default=[])
    parser.add_argument("--user", action="append", default=[], help="id:email:Nome visualizzato:gruppo1,gruppo2")
    parser.add_argument("--password", help="password per gli utenti indicati (solo sviluppo)")
    parser.add_argument("--container", help="container lldap in cui usare lldap_set_password")
    args = parser.parse_args()

    base = args.url.rstrip("/")
    with open(args.admin_password_file, encoding="utf-8") as f:
        admin_password = f.read().strip()
    token = login(base, admin_password)

    groups = {g["displayName"]: g["id"] for g in graphql(base, token, "{ groups { id displayName } }")["groups"]}
    for name in args.group:
        if name not in groups:
            groups[name] = graphql(base, token, "mutation($n: String!) { createGroup(name: $n) { id } }", {"n": name})["createGroup"]["id"]
            print(f"Gruppo creato: {name}")

    existing = {u["id"]: u for u in graphql(base, token, "{ users { id email } }")["users"]}
    for spec in args.user:
        parts = spec.split(":")
        if len(parts) != 4:
            sys.exit(f"Utente non valido (serve id:email:Nome:gruppi): {spec}")
        uid, email, display, user_groups = parts
        if uid not in existing:
            first, _, last = display.partition(" ")
            graphql(base, token, "mutation($u: CreateUserInput!) { createUser(user: $u) { id } }",
                    {"u": {"id": uid, "email": email, "displayName": display, "firstName": first, "lastName": last}})
            print(f"Utente creato: {uid} <{email}>")
        for group in filter(None, user_groups.split(",")):
            if group not in groups:
                groups[group] = graphql(base, token, "mutation($n: String!) { createGroup(name: $n) { id } }", {"n": group})["createGroup"]["id"]
            try:
                graphql(base, token, "mutation($u: String!, $g: Int!) { addUserToGroup(userId: $u, groupId: $g) { ok } }",
                        {"u": uid, "g": groups[group]})
            except RuntimeError as e:
                # Già nel gruppo: lldap risponde con un errore di vincolo, non è un problema.
                if "UNIQUE" not in str(e).upper() and "already" not in str(e).lower():
                    raise
        if args.password and args.container:
            env = dict(os.environ, MSYS2_ARG_CONV_EXCL="*")
            subprocess.run(["docker", "exec", args.container, "/app/lldap_set_password", "--base-url", "http://localhost:17170",
                            "--admin-username", "admin", "--admin-password", admin_password,
                            "--username", uid, "--password", args.password], check=True, capture_output=True, env=env)
            print(f"Password impostata per {uid}")


if __name__ == "__main__":
    main()
