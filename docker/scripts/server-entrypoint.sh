#!/bin/sh
# ═══════════════════════════════════════════════════════════════════════════
#  adaptixserver container entrypoint
# ═══════════════════════════════════════════════════════════════════════════
#  Responsibilities:
#    1. If /app/profile.yaml is missing (no host mount), fall back to default.
#    2. Generate SSL cert+key non-interactively on first run if absent.
#    3. Exec the server binary with whatever args compose/CLI passed.
# ═══════════════════════════════════════════════════════════════════════════
set -eu

cd /app

# ── 1. Profile fallback ────────────────────────────────────────────────────
if [ ! -f /app/profile.yaml ]; then
    echo "[entrypoint] No profile.yaml mounted — using baked-in default."
    cp /app/profile.yaml.default /app/profile.yaml
fi

# ── 2. SSL cert bootstrap (non-interactive) ────────────────────────────────
# Adaptix ships ssl_gen.sh but it prompts; we replace with a non-interactive
# openssl invocation that always produces server.rsa.{crt,key}.
if [ ! -f /app/data/server.rsa.crt ] || [ ! -f /app/data/server.rsa.key ]; then
    echo "[entrypoint] Generating self-signed SSL certificate..."
    mkdir -p /app/data
    openssl req -x509 -newkey rsa:4096 -sha256 -days 365 -nodes \
        -keyout /app/data/server.rsa.key \
        -out   /app/data/server.rsa.crt \
        -subj  "/C=US/ST=State/L=City/O=OSEP-Lab/CN=adaptix.local" \
        -addext "subjectAltName=DNS:localhost,DNS:adaptix.local,IP:127.0.0.1" \
        2>/dev/null
    chmod 600 /app/data/server.rsa.key
    chmod 644 /app/data/server.rsa.crt
    echo "[entrypoint] Cert fingerprint: $(openssl x509 -in /app/data/server.rsa.crt -noout -fingerprint -sha256 | cut -d= -f2)"
fi

# Symlink certs into /app where the profile expects them by default.
ln -sf /app/data/server.rsa.crt /app/server.rsa.crt
ln -sf /app/data/server.rsa.key /app/server.rsa.key

# ── 3. Launch server ───────────────────────────────────────────────────────
echo "[entrypoint] Launching adaptixserver with args: $*"
echo "════════════════════════════════════════════════════════════════════"
exec /app/adaptixserver "$@"
