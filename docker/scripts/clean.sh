#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  clean.sh — teardown options
# ═══════════════════════════════════════════════════════════════════════════
#     ./scripts/clean.sh          # stop containers, keep images + data
#     ./scripts/clean.sh builds   # also delete dist/ client-dist/ ext-kit-dist/
#     ./scripts/clean.sh all      # nuke everything incl. images + data (DESTRUCTIVE)
# ═══════════════════════════════════════════════════════════════════════════
set -eu

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCKER_DIR="$(dirname "${SCRIPT_DIR}")"
cd "${DOCKER_DIR}"

MODE="${1:-containers}"

echo "[*] Stopping all osep-toolkit containers..."
docker compose --profile runtime        down --remove-orphans 2>/dev/null || true
docker compose --profile payload        down --remove-orphans 2>/dev/null || true
docker compose --profile build-all      down --remove-orphans 2>/dev/null || true

# Kill any leftovers by name just in case.
for name in osep-adaptix-server osep-payload-builder osep-build-server-ext \
            osep-build-client osep-build-ext-kit; do
    docker rm -f "${name}" 2>/dev/null || true
done

case "${MODE}" in
    containers)
        echo "[+] Containers stopped. Images + data preserved."
        ;;
    builds)
        echo "[*] Removing build output directories..."
        rm -rf dist client-dist ext-kit-dist payload-output
        echo "[+] Build output cleaned."
        ;;
    all)
        echo "[!] DESTRUCTIVE: removing images, build dirs, AND data."
        read -p "    Type YES to confirm: " confirm
        if [ "${confirm}" != "YES" ]; then
            echo "[-] Aborted."
            exit 1
        fi
        docker image rm -f osep-toolkit/adaptix-server:latest \
                           osep-toolkit/payload-builder:latest 2>/dev/null || true
        rm -rf dist client-dist ext-kit-dist data payload-output payload-input
        echo "[+] All artefacts removed."
        ;;
    *)
        echo "Usage: clean.sh [containers|builds|all]"
        exit 1
        ;;
esac
