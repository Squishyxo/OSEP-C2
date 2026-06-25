#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  build-all.sh — build every Docker artefact the toolkit needs
# ═══════════════════════════════════════════════════════════════════════════
#  What this does:
#    1. Builds Adaptix server + extenders  →  ./dist/
#    2. Builds Adaptix Qt client           →  ./client-dist/
#    3. Builds Extension-Kit BOFs          →  ./ext-kit-dist/
#    4. Builds payload-builder image       (not extracted — run via compose)
#
#  Time: ~15-25 min cold, much faster on rebuild (Docker layer cache).
#
#  Requirements on host:
#    - docker ≥ 24.0
#    - docker compose v2 (not docker-compose)
#    - ~8 GB free disk space
#    - Internet access (first run clones upstream repos inside images)
# ═══════════════════════════════════════════════════════════════════════════
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCKER_DIR="$(dirname "${SCRIPT_DIR}")"
cd "${DOCKER_DIR}"

# ── Preflight ──────────────────────────────────────────────────────────────
command -v docker >/dev/null 2>&1 || { echo "[-] docker not found in PATH"; exit 1; }
docker compose version >/dev/null 2>&1 || { echo "[-] docker compose v2 required (try: docker-compose)"; exit 1; }

if ! docker info >/dev/null 2>&1; then
    echo "[-] Docker daemon not running or current user lacks permissions."
    echo "    Fix: sudo usermod -aG docker \$USER && newgrp docker"
    exit 1
fi

echo "════════════════════════════════════════════════════════════════════"
echo "  OSEP Toolkit — Docker build"
echo "════════════════════════════════════════════════════════════════════"
echo "  Docker:         $(docker --version)"
echo "  Compose:        $(docker compose version --short)"
echo "  Host arch:      $(uname -m)"
echo "  Workspace:      ${DOCKER_DIR}"
echo "════════════════════════════════════════════════════════════════════"

# Ensure host-side output dirs exist (bind-mount targets).
mkdir -p dist client-dist ext-kit-dist data payload-input payload-output

# ── 1. Server + extenders ──────────────────────────────────────────────────
echo
echo "[1/4] Building Adaptix server + extenders..."
docker compose --profile build-server-ext up --build --abort-on-container-exit
docker compose --profile build-server-ext down --remove-orphans

if [ ! -f dist/adaptixserver ]; then
    echo "[-] dist/adaptixserver missing — server build failed." >&2
    exit 1
fi
echo "[+] Server built: $(stat -c%s dist/adaptixserver) bytes"

# ── 2. Qt client ───────────────────────────────────────────────────────────
echo
echo "[2/4] Building Adaptix Qt client..."
docker compose --profile build-client up --build --abort-on-container-exit
docker compose --profile build-client down --remove-orphans

if [ ! -f client-dist/AdaptixClient ]; then
    echo "[-] client-dist/AdaptixClient missing — client build failed." >&2
    exit 1
fi
chmod +x client-dist/AdaptixClient
echo "[+] Client built: $(stat -c%s client-dist/AdaptixClient) bytes"

# ── 3. Extension-Kit BOFs ──────────────────────────────────────────────────
echo
echo "[3/4] Building Extension-Kit (BOFs)..."
docker compose --profile build-ext-kit up --build --abort-on-container-exit
docker compose --profile build-ext-kit down --remove-orphans

BOF_COUNT="$(find ext-kit-dist -name '*.x64.o' 2>/dev/null | wc -l)"
if [ "${BOF_COUNT}" -lt 1 ]; then
    echo "[-] No BOF .x64.o files found in ext-kit-dist/ — build failed." >&2
    exit 1
fi
echo "[+] Extension-Kit built: ${BOF_COUNT} BOF object files"

# ── 4. Payload builder image ───────────────────────────────────────────────
echo
echo "[4/4] Building payload-builder image..."
docker compose --profile payload build
echo "[+] Payload builder image built: osep-toolkit/payload-builder:latest"

# ── 5. Build runtime server image ──────────────────────────────────────────
echo
echo "[5/5] Building runtime server image..."
docker compose --profile runtime build
echo "[+] Runtime image built: osep-toolkit/adaptix-server:latest"

echo
echo "════════════════════════════════════════════════════════════════════"
echo "  Build complete."
echo "════════════════════════════════════════════════════════════════════"
echo "  Artefacts:"
echo "    Server:       dist/adaptixserver"
echo "    Extenders:    dist/extenders/"
echo "    Client:       client-dist/AdaptixClient"
echo "    BOFs:         ext-kit-dist/*/_bin/*.x64.o   (${BOF_COUNT} files)"
echo "    Images:       osep-toolkit/adaptix-server:latest"
echo "                  osep-toolkit/payload-builder:latest"
echo
echo "  Next:"
echo "    ./scripts/start-server.sh       # boot Adaptix team server"
echo "    ./scripts/start-client.sh       # launch Qt client natively"
echo "    ./scripts/payload-shell.sh      # drop into payload-builder"
echo "════════════════════════════════════════════════════════════════════"
