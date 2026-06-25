#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  encode-shellcode  —  wrapper around xor_encoder.py / aes_encoder.py
# ═══════════════════════════════════════════════════════════════════════════
#  Usage:
#     encode-shellcode xor <input.bin> [key_hex]
#     encode-shellcode aes <input.bin> [password]
#
#  Example:
#     encode-shellcode xor /input/agent.bin 0xfa
#     encode-shellcode aes /input/agent.bin MySecret!
# ═══════════════════════════════════════════════════════════════════════════
set -eu

MODE="${1:-}"
FILE="${2:-}"

if [ -z "${MODE}" ] || [ -z "${FILE}" ]; then
    cat <<EOF >&2
Usage:
   encode-shellcode xor <file.bin> [key_hex]     # default key: 0xfa
   encode-shellcode aes <file.bin> [password]    # default: OSEPPassword2024!

Drop your Adaptix-exported agent.bin into ./payload-input on the host.
From inside the container, it appears at /input/agent.bin.
EOF
    exit 1
fi

if [ ! -f "${FILE}" ]; then
    echo "[-] File not found: ${FILE}" >&2
    echo "    Did you drop it into ./payload-input on the host?" >&2
    exit 1
fi

cd /payloads/encoders

case "${MODE}" in
    xor)
        KEY="${3:-0xfa}"
        echo "[*] XOR-encoding ${FILE} with key ${KEY}"
        python3 xor_encoder.py "${FILE}" "${KEY}"
        ;;
    aes)
        PASS="${3:-OSEPPassword2024!}"
        echo "[*] AES-256-CBC encoding ${FILE} with password: ${PASS}"
        python3 aes_encoder.py "${FILE}" -p "${PASS}" -o csharp -s
        ;;
    *)
        echo "[-] Unknown mode: ${MODE}  (use xor or aes)" >&2
        exit 1
        ;;
esac
