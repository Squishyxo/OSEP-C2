#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  start-server.sh — launch the Adaptix team server container
# ═══════════════════════════════════════════════════════════════════════════
#  Uses host networking so listeners on arbitrary ports (80/443/8443/etc.)
#  are reachable by beacons without per-port Docker mappings.
#
#  Logs stream to the terminal.  Ctrl-C to stop.  Container auto-restarts
#  on crash (unless-stopped) as long as the daemon is up.
# ═══════════════════════════════════════════════════════════════════════════
set -eu

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCKER_DIR="$(dirname "${SCRIPT_DIR}")"
cd "${DOCKER_DIR}"

# ── Preflight ──────────────────────────────────────────────────────────────
if [ ! -f profile.yaml ]; then
    echo "[-] profile.yaml missing in ${DOCKER_DIR}"
    echo "    Run ./scripts/build-all.sh first, or copy profile.yaml.example."
    exit 1
fi

if ! docker image inspect osep-toolkit/adaptix-server:latest >/dev/null 2>&1; then
    echo "[!] Runtime image not built. Running build-all.sh first..."
    "${SCRIPT_DIR}/build-all.sh"
fi

mkdir -p data

# Free the port if an old container is hanging around.
docker rm -f osep-adaptix-server 2>/dev/null || true

echo "════════════════════════════════════════════════════════════════════"
echo "  Starting Adaptix team server"
echo "════════════════════════════════════════════════════════════════════"
echo "  Image:      osep-toolkit/adaptix-server:latest"
echo "  Profile:    ${DOCKER_DIR}/profile.yaml"
echo "  Data dir:   ${DOCKER_DIR}/data"
echo "  Networking: host (listeners reachable on any port you configure)"
echo ""
echo "  Client connection defaults (change in profile.yaml):"
echo "    Host:      <your-host-ip>  (or 127.0.0.1 for local client)"
echo "    Port:      4321"
echo "    Endpoint:  /endpoint"
echo "    Password:  see profile.yaml"
echo "════════════════════════════════════════════════════════════════════"
echo ""

exec docker compose --profile runtime up --remove-orphans
