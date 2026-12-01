#!/usr/bin/env python3
"""Genera la configurazione di Authelia e i segreti di Authelia e lldap (usato da authelia-setup.sh).

I segreti si generano una volta sola in <cartella>/secrets e si riusano: rilanciare lo script rigenera solo
configuration.yml (es. dopo aver cambiato dominio o SMTP). Chiavi e hash li produce l'immagine di Authelia.

Uso: authelia_config.py [--dev] --data-dir <cartella>
In produzione legge DOMAIN, AUTH_DOMAIN, PHOTOS_PUBLIC_URL, LDAP_BASE_DN e SMTP_* dall'ambiente (.env.production).
"""
import argparse
import hashlib
import os
import secrets
import subprocess
import sys
from pathlib import Path

AUTHELIA_IMAGE = os.environ.get("AUTHELIA_IMAGE", "authelia/authelia:4.39.28")
ROOT = Path(__file__).resolve().parents[2]
TEMPLATE = ROOT / "infra" / "authelia" / "configuration.template.yml"


def docker(*args: str, keys: Path | None = None) -> str:
    cmd = ["docker", "run", "--rm"]
    if keys is not None:
        cmd += ["-v", f"{keys.resolve()}:/keys"]
    cmd += [AUTHELIA_IMAGE, *args]
    # Git Bash su Windows altrimenti trasforma "/keys" in un percorso Windows.
    env = dict(os.environ, MSYS2_ARG_CONV_EXCL="*")
    return subprocess.run(cmd, check=True, capture_output=True, text=True, env=env).stdout


def secret_file(folder: Path, name: str, length: int = 48) -> str:
    path = folder / name
    if not path.exists():
        path.write_text(secrets.token_urlsafe(length), encoding="utf-8")
        path.chmod(0o600)
    return path.read_text(encoding="utf-8").strip()


def client_hash(folder: Path, name: str, plain: str) -> str:
    """Hash pbkdf2 del segreto del client, ricalcolato solo se il segreto cambia."""
    path = folder / f"{name}.hash"
    marker = folder / f"{name}.hash.src"
    fingerprint = hashlib.sha256(plain.encode()).hexdigest()
    if path.exists() and marker.exists() and marker.read_text(encoding="utf-8") == fingerprint:
        return path.read_text(encoding="utf-8").strip()
    out = docker("authelia", "crypto", "hash", "generate", "pbkdf2", "--variant", "sha512", "--password", plain, "--no-confirm")
    digest = next(line.split("Digest:", 1)[1].strip() for line in out.splitlines() if "Digest:" in line)
    path.write_text(digest, encoding="utf-8")
    marker.write_text(fingerprint, encoding="utf-8")
    return digest


def indent(text: str, spaces: int) -> str:
    pad = " " * spaces
    return "\n".join(pad + line for line in text.strip().splitlines())


def uri_list(uris: list[str]) -> str:
    return "\n".join(f"          - '{u}'" for u in uris)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dev", action="store_true", help="configurazione di sviluppo (HTTPS proprio su localhost:9091, Mailpit)")
    parser.add_argument("--data-dir", required=True, type=Path)
    args = parser.parse_args()

    data: Path = args.data_dir
    sec = data / "secrets"
    conf = data / "config"
    sec.mkdir(parents=True, exist_ok=True)
    conf.mkdir(parents=True, exist_ok=True)

    # Segreti propri di Authelia e di lldap (lldap li legge dai file *_FILE).
    values = {
        "SESSION_SECRET": secret_file(sec, "session_secret"),
        "STORAGE_ENCRYPTION_KEY": secret_file(sec, "storage_encryption_key"),
        "RESET_PASSWORD_SECRET": secret_file(sec, "reset_password_secret"),
        "OIDC_HMAC_SECRET": secret_file(sec, "oidc_hmac_secret"),
        "LDAP_ADMIN_PASSWORD": secret_file(sec, "lldap_admin_password", 24),
    }
    secret_file(sec, "lldap_jwt_secret")
    secret_file(sec, "lldap_key_seed")

    tp_secret = secret_file(sec, "oidc_client_travel_planner")
    immich_secret = secret_file(sec, "oidc_client_immich")
    values["TP_CLIENT_SECRET_HASH"] = client_hash(sec, "oidc_client_travel_planner", tp_secret)
    values["IMMICH_CLIENT_SECRET_HASH"] = client_hash(sec, "oidc_client_immich", immich_secret)

    if not (sec / "oidc_jwks.pem").exists():
        docker("authelia", "crypto", "pair", "rsa", "generate", "--bits", "2048", "--directory", "/keys",
               "--file.private-key", "oidc_jwks.pem", "--file.public-key", "oidc_jwks.pub.pem", keys=sec)
    values["OIDC_JWKS_KEY"] = indent((sec / "oidc_jwks.pem").read_text(encoding="utf-8"), 10)

    if args.dev:
        # In sviluppo Authelia serve da sé l'HTTPS (certificato autofirmato per localhost): niente Caddy davanti.
        if not (sec / "tls.crt").exists():
            docker("authelia", "crypto", "certificate", "rsa", "generate", "--common-name", "localhost",
                   "--sans", "localhost,127.0.0.1", "--directory", "/keys",
                   "--file.private-key", "tls.key", "--file.certificate", "tls.crt", keys=sec)
        values["TLS_BLOCK"] = "  tls:\n    key: '/secrets/tls.key'\n    certificate: '/secrets/tls.crt'"
        # Authelia non accetta "localhost" come dominio del cookie (vuole un punto o un IP): si usa 127.0.0.1.
        values["AUTH_URL"] = "https://127.0.0.1:9091"
        values["COOKIE_DOMAIN"] = "127.0.0.1"
        values["LDAP_BASE_DN"] = "dc=travelplanner,dc=local"
        values["NOTIFIER_BLOCK"] = (
            "  smtp:\n    address: 'smtp://mailpit:1025'\n    sender: 'Travel Planner <accesso@travelplanner.local>'\n"
            "    disable_require_tls: true\n    disable_starttls: true")
        tp_redirects = ["http://localhost:5147/api/auth/oidc/callback"]
        immich_redirects = ["http://localhost:2283/auth/login", "http://localhost:2283/user-settings", "app.immich:///oauth-callback"]
    else:
        domain = os.environ.get("DOMAIN", "").strip()
        if not domain:
            sys.exit("Manca DOMAIN (es. viaggi.example.com) in .env.production.")
        auth_domain = os.environ.get("AUTH_DOMAIN", "").strip() or f"auth.{domain}"
        photos = os.environ.get("PHOTOS_PUBLIC_URL", "").strip().rstrip("/")
        smtp_host = os.environ.get("SMTP_HOST", "").strip()
        if not smtp_host:
            sys.exit("Manca SMTP_HOST: serve per le email di Authelia (impostare o reimpostare la password).")
        port = os.environ.get("SMTP_PORT", "587").strip() or "587"
        scheme = "submissions" if port == "465" else "submission" if port == "587" else "smtp"
        user = os.environ.get("SMTP_USERNAME", "").strip()
        password = os.environ.get("SMTP_PASSWORD", "").strip()
        sender = os.environ.get("SMTP_FROM", "").strip() or f"noreply@{domain}"
        notifier = [f"  smtp:", f"    address: '{scheme}://{smtp_host}:{port}'", f"    sender: 'Travel Planner <{sender}>'"]
        if user:
            notifier += [f"    username: '{user}'", f"    password: '{password}'"]
        values["TLS_BLOCK"] = ""
        values["AUTH_URL"] = f"https://{auth_domain}"
        # Il cookie vale per il dominio principale e i sottodomini (auth., foto., ...): un solo accesso per tutti.
        values["COOKIE_DOMAIN"] = os.environ.get("AUTH_COOKIE_DOMAIN", "").strip() or domain
        values["LDAP_BASE_DN"] = os.environ.get("LDAP_BASE_DN", "").strip() or "dc=travelplanner,dc=local"
        values["NOTIFIER_BLOCK"] = "\n".join(notifier)
        tp_redirects = [f"https://{domain}/api/auth/oidc/callback"]
        immich_redirects = ([f"{photos}/auth/login", f"{photos}/user-settings", "app.immich:///oauth-callback"]
                            if photos else [f"https://foto.{domain}/auth/login", f"https://foto.{domain}/user-settings", "app.immich:///oauth-callback"])

    values["TP_REDIRECT_URIS"] = uri_list(tp_redirects)
    values["IMMICH_REDIRECT_URIS"] = uri_list(immich_redirects)

    text = TEMPLATE.read_text(encoding="utf-8")
    for key, value in values.items():
        text = text.replace("{{" + key + "}}", value)
    if "{{" in text:
        sys.exit("Segnaposto non sostituiti nel modello: " + ", ".join(sorted({p.split('}}')[0] for p in text.split('{{')[1:]})))
    out = conf / "configuration.yml"
    out.write_text(text, encoding="utf-8")
    out.chmod(0o600)
    print(f"Configurazione di Authelia scritta in {out}")
    print(f"Segreto del client Immich (da incollare nelle impostazioni OAuth di Immich): {sec / 'oidc_client_immich'}")


if __name__ == "__main__":
    main()
