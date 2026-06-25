#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  payload-shell.sh — interactive shell inside the payload-builder container
# ═══════════════════════════════════════════════════════════════════════════
#  Mounts:
#    ../payloads   → /payloads    (your runners, encoders, bypasses)
#    ./payload-input  → /input    (drop raw shellcode here)
#    ./payload-output → /output   (compiled EXEs land here)
#
#  Inside the container, use:
#    compile-cs /payloads/shellcode_runners/04_process_hollowing.cs
#    compile-win loader.c
#    encode-shellcode xor /input/agent.bin 0xfa
#    encode-shellcode aes /input/agent.bin MyPassword
# ═══════════════════════════════════════════════════════════════════════════
set -eu

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCKER_DIR="$(dirname "${SCRIPT_DIR}")"
cd "${DOCKER_DIR}"

mkdir -p payload-input payload-output

if ! docker image inspect osep-toolkit/payload-builder:latest >/dev/null 2>&1; then
    echo "[!] payload-builder image missing — building it now."
    docker compose --profile payload build
fi

echo "════════════════════════════════════════════════════════════════════"
echo "  Payload Builder Shell"
echo "════════════════════════════════════════════════════════════════════"
echo "  Drop raw shellcode into:   ./payload-input"
echo "  Compiled EXEs appear in:   ./payload-output"
echo ""
echo "  Commands available inside the container:"
echo "    compile-cs       /payloads/shellcode_runners/<file>.cs"
echo "    compile-win      <file>.c"
echo "    encode-shellcode xor /input/agent.bin [key_hex]"
echo "    encode-shellcode aes /input/agent.bin [password]"
echo "    build-aes        /payloads/<runner>.cs [password] [shellcode_path]"
echo "                     (one-shot: encode + patch + compile)"
echo "    build-all        interactive payload builder (builds everything)"
echo "                     drop agent.bin in payload-input/, then run this"
echo "════════════════════════════════════════════════════════════════════"

# Collect every host IPv4 (skip loopback, docker bridges) as iface=ip,iface=ip,...
# The container has no host networking, so it can't see tun0 itself — we pass
# the list in via HOST_IPS so build-all can offer a real pick list.
HOST_IPS=$(ip -o -4 addr show 2>/dev/null \
    | awk '$2 !~ /^(lo|docker|br-|veth)/ {split($4,a,"/"); print $2"="a[1]}' \
    | paste -sd, -)
export HOST_IPS

# Keep KALI_IP as a fallback default (first tun*, else first non-docker iface).
KALI_IP=$(ip -4 addr show tun0 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' \
    || ip -4 addr show eth0 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' \
    || echo "")
export KALI_IP

exec docker compose --profile payload run --rm \
    -e KALI_IP="${KALI_IP}" \
    -e HOST_IPS="${HOST_IPS}" \
    payload-builder
