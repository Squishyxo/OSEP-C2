#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  verify_setup.sh — post-build smoke test
# ═══════════════════════════════════════════════════════════════════════════
#  Runs seven checks. Each prints PASS / FAIL / SKIP with a short reason.
#  Exits non-zero on the first FAIL so CI can gate on it.
#
#  Checks (in order — fail early):
#    1. Docker daemon reachable
#    2. Compose v2 available
#    3. Build artefacts present on host
#    4. Runtime + payload-builder images exist locally
#    5. Python encoders produce valid output on a 256-byte dummy
#    6. Server container starts, listens on 4321, responds
#    7. (Optional, with --full) compile a C# runner against dummy shellcode
# ═══════════════════════════════════════════════════════════════════════════
set -uo pipefail   # NB: no -e; we handle pass/fail explicitly per check.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "${SCRIPT_DIR}")"
DOCKER_DIR="${ROOT_DIR}/docker"
FULL_MODE=0

for arg in "$@"; do
    case "$arg" in
        --full) FULL_MODE=1 ;;
        -h|--help)
            echo "Usage: $0 [--full]"
            echo "  --full  Also compile a test runner (adds ~1 min, needs payload-builder image)"
            exit 0
            ;;
    esac
done

# ── Pretty output helpers ──────────────────────────────────────────────────
C_GREEN=$'\033[32m'; C_RED=$'\033[31m'; C_YEL=$'\033[33m'; C_RST=$'\033[0m'
PASS(){ printf "  [ ${C_GREEN}PASS${C_RST} ]  %s\n" "$1"; }
FAIL(){ printf "  [ ${C_RED}FAIL${C_RST} ]  %s\n     %s\n" "$1" "$2"; EXIT_CODE=1; }
SKIP(){ printf "  [ ${C_YEL}SKIP${C_RST} ]  %s\n     %s\n" "$1" "$2"; }
SECTION(){ printf "\n%s\n" "── $1 ─────────────────────────────────────────"; }

EXIT_CODE=0

# ═════════════════════════════════════════════════════════════════════════════
SECTION "1. Docker daemon"
if ! command -v docker >/dev/null 2>&1; then
    FAIL "docker CLI present" "command not found — install Docker"
elif ! docker info >/dev/null 2>&1; then
    FAIL "docker daemon reachable" "daemon not running or user not in docker group"
else
    PASS "docker CLI + daemon"
fi

# ═════════════════════════════════════════════════════════════════════════════
SECTION "2. Compose v2"
if docker compose version >/dev/null 2>&1; then
    PASS "docker compose v2 ($(docker compose version --short))"
else
    FAIL "docker compose v2" "install the compose plugin (apt: docker-compose-plugin)"
fi

# ═════════════════════════════════════════════════════════════════════════════
SECTION "3. Build artefacts"
check_file(){
    local p="$1" label="$2"
    if [ -f "$p" ]; then PASS "$label  →  ${p#$ROOT_DIR/}"
    else FAIL "$label" "missing: ${p#$ROOT_DIR/} — run ./scripts/build-all.sh"; fi
}
check_file "${DOCKER_DIR}/dist/adaptixserver"               "server binary"
check_file "${DOCKER_DIR}/client-dist/AdaptixClient"        "client binary"

BOF_COUNT=$(find "${DOCKER_DIR}/ext-kit-dist" -name '*.x64.o' 2>/dev/null | wc -l)
if [ "$BOF_COUNT" -ge 1 ]; then
    PASS "Extension-Kit BOFs  →  ${BOF_COUNT} object files"
else
    FAIL "Extension-Kit BOFs" "no *.x64.o found — check build-ext-kit profile"
fi

# ═════════════════════════════════════════════════════════════════════════════
SECTION "4. Docker images"
check_image(){
    local img="$1"
    if docker image inspect "$img" >/dev/null 2>&1; then
        local sz=$(docker image inspect "$img" --format '{{.Size}}' 2>/dev/null)
        local szm=$(( sz / 1024 / 1024 ))
        PASS "$img  →  ${szm} MB"
    else
        FAIL "$img" "not built — run ./scripts/build-all.sh"
    fi
}
check_image "osep-toolkit/adaptix-server:latest"
check_image "osep-toolkit/payload-builder:latest"

# ═════════════════════════════════════════════════════════════════════════════
SECTION "5. Python encoders"
DUMMY=$(mktemp --suffix=.bin)
trap 'rm -f "$DUMMY"' EXIT
head -c 256 /dev/urandom > "$DUMMY"

if python3 "${ROOT_DIR}/payloads/encoders/xor_encoder.py" "$DUMMY" 0xfa >/dev/null 2>&1; then
    PASS "xor_encoder.py runs clean"
else
    FAIL "xor_encoder.py" "script threw an error on 256-byte input"
fi

if python3 "${ROOT_DIR}/payloads/encoders/aes_encoder.py" "$DUMMY" -p "Test" -o csharp >/dev/null 2>&1; then
    PASS "aes_encoder.py runs clean"
else
    FAIL "aes_encoder.py" "script threw an error on 256-byte input"
fi

# ═════════════════════════════════════════════════════════════════════════════
SECTION "6. Server responds on :4321"
# Is the container already running?
SERVER_WAS_UP=0
if docker ps --filter name=osep-adaptix-server --format '{{.Names}}' | grep -q osep-adaptix-server; then
    SERVER_WAS_UP=1
    PASS "server container already running — testing live"
else
    # We don't want to leave a container running if it wasn't before. Start
    # detached, test, then tear down.
    if [ "$EXIT_CODE" -eq 0 ]; then
        echo "     (starting server briefly to test…)"
        (cd "$DOCKER_DIR" && docker compose --profile runtime up -d >/dev/null 2>&1)
        sleep 4
    else
        SKIP "server reachability" "earlier checks failed — not starting server"
    fi
fi

if docker ps --filter name=osep-adaptix-server --format '{{.Names}}' | grep -q osep-adaptix-server; then
    # Give it a moment to bind the port.
    for i in 1 2 3 4 5; do
        if ss -ltn 'sport = :4321' 2>/dev/null | grep -q ':4321'; then
            break
        fi
        sleep 1
    done

    if ss -ltn 'sport = :4321' 2>/dev/null | grep -q ':4321'; then
        PASS "port 4321 listening on host"
    else
        FAIL "port 4321 not listening" "server may have crashed — check: docker logs osep-adaptix-server"
    fi

    # Endpoint response check (400/426 = good, anything else = suspicious).
    HTTP_CODE=$(curl -sk -o /dev/null -w '%{http_code}' \
        --max-time 5 https://127.0.0.1:4321/endpoint 2>/dev/null || echo "000")
    case "$HTTP_CODE" in
        400|426|101)   PASS "endpoint responded (HTTP $HTTP_CODE — websocket upgrade wanted, expected)" ;;
        000)           FAIL "endpoint unreachable" "TLS handshake or connection failed" ;;
        *)             PASS "endpoint responded (HTTP $HTTP_CODE — uncommon but non-fatal)" ;;
    esac

    # Clean up if we started it ourselves.
    if [ "$SERVER_WAS_UP" -eq 0 ]; then
        (cd "$DOCKER_DIR" && docker compose --profile runtime down --remove-orphans >/dev/null 2>&1) || true
    fi
fi

# ═════════════════════════════════════════════════════════════════════════════
SECTION "7. Full compile test (C# runner)"
if [ "$FULL_MODE" -ne 1 ]; then
    SKIP "runner compilation" "pass --full to enable (adds ~1 minute)"
else
    mkdir -p "${DOCKER_DIR}/payload-input" "${DOCKER_DIR}/payload-output"
    cp "$DUMMY" "${DOCKER_DIR}/payload-input/agent.bin"

    if (cd "$DOCKER_DIR" && \
         docker compose --profile payload run --rm payload-builder \
           compile-cs /payloads/shellcode_runners/01_basic_runner.cs \
                      /output/verify_test.exe >/dev/null 2>&1); then
        if [ -f "${DOCKER_DIR}/payload-output/verify_test.exe" ]; then
            PASS "C# runner compiled → verify_test.exe"
            file "${DOCKER_DIR}/payload-output/verify_test.exe" | sed 's/^/       /'
        else
            FAIL "compile-cs" "exit 0 but no EXE produced"
        fi
    else
        FAIL "compile-cs" "Mono compilation failed — check payload-builder image"
    fi
fi

# ═════════════════════════════════════════════════════════════════════════════
echo
echo "════════════════════════════════════════════════════════════════════"
if [ "$EXIT_CODE" -eq 0 ]; then
    printf "  ${C_GREEN}All checks passed.${C_RST}  Stack is ready for docs/ADAPTIX_WORKFLOW.md\n"
else
    printf "  ${C_RED}Some checks failed.${C_RST}  See docs/TROUBLESHOOTING.md for each error above.\n"
fi
echo "════════════════════════════════════════════════════════════════════"
exit "$EXIT_CODE"
