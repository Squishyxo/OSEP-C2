#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  start-client.sh — run the Adaptix Qt client
# ═══════════════════════════════════════════════════════════════════════════
#  The Qt client runs NATIVELY on the host (not inside a container).
#  Reasons: Qt-in-Docker with X11 forwarding is fragile, GPU/Wayland support
#  is messy, and the binary produced by build-client works directly on Linux.
#
#  First run installs Qt6 runtime libs if missing (Ubuntu/Debian/Kali).
#  For other distros, install the equivalent packages manually.
# ═══════════════════════════════════════════════════════════════════════════
set -eu

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCKER_DIR="$(dirname "${SCRIPT_DIR}")"
CLIENT_BIN="${DOCKER_DIR}/client-dist/AdaptixClient"

if [ ! -x "${CLIENT_BIN}" ]; then
    echo "[-] Client binary not found: ${CLIENT_BIN}"
    echo "    Run ./scripts/build-all.sh first."
    exit 1
fi

# ── Install Qt6 runtime on Debian-family hosts if missing ──────────────────
# Runtime libs matching the build-time deps from Adaptix upstream.
if command -v apt-get >/dev/null 2>&1; then
    if ! dpkg -l libqt6widgets6    >/dev/null 2>&1 || \
       ! dpkg -l libqt6websockets6 >/dev/null 2>&1 || \
       ! dpkg -l libqt6svg6        >/dev/null 2>&1 || \
       ! dpkg -l libxkbcommon0     >/dev/null 2>&1; then
        echo "[!] Qt6 runtime libraries missing. Installing (requires sudo)..."
        sudo apt-get update
        sudo apt-get install -y --no-install-recommends \
            libqt6widgets6 \
            libqt6websockets6 \
            libqt6network6 \
            libqt6core6 \
            libqt6gui6 \
            libqt6svg6 \
            libxkbcommon0
    fi
fi

# Basic sanity: does the binary even load?
if ! "${CLIENT_BIN}" --help >/dev/null 2>&1 && ! ldd "${CLIENT_BIN}" | grep -q "not found"; then
    : # --help may not exist; that's fine
elif ldd "${CLIENT_BIN}" 2>/dev/null | grep -q "not found"; then
    echo "[-] Missing shared libraries:"
    ldd "${CLIENT_BIN}" | grep "not found" | sed 's/^/    /'
    echo "    Install the Qt6 development/runtime packages for your distro."
    exit 1
fi

echo "════════════════════════════════════════════════════════════════════"
echo "  Launching Adaptix Client"
echo "════════════════════════════════════════════════════════════════════"
echo "  Connect to your server with:"
echo "    Host:      127.0.0.1  (or your server's IP)"
echo "    Port:      4321"
echo "    Endpoint:  /endpoint"
echo "    Password:  (from profile.yaml)"
echo "    Username:  anything (profile default is only_password: true)"
echo "════════════════════════════════════════════════════════════════════"

exec "${CLIENT_BIN}" "$@"
