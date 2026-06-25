#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  compile-cs  —  Build a C# shellcode runner to a Windows PE (x64) on Linux
# ═══════════════════════════════════════════════════════════════════════════
#  Usage:
#     compile-cs <source.cs> [output.exe]
#     compile-cs /payloads/shellcode_runners/04_process_hollowing.cs
#
#  Notes:
#    • Uses Mono's mcs, which produces .NET Framework-compatible PEs that
#      run on any Windows with .NET 4.x installed (default on Win10/11/Svr).
#    • Adds /unsafe + /platform:x64 because the OSEP runners use pointers
#      and must match the x64 shellcode Adaptix generates by default.
#    • Output drops into /output (volume-mounted from host) if no explicit
#      path given.
# ═══════════════════════════════════════════════════════════════════════════
set -eu

SRC="${1:-}"
if [ -z "${SRC}" ]; then
    echo "Usage: compile-cs <source.cs> [output.exe]" >&2
    echo "Example: compile-cs /payloads/shellcode_runners/04_process_hollowing.cs" >&2
    exit 1
fi

if [ ! -f "${SRC}" ]; then
    echo "[-] Source file not found: ${SRC}" >&2
    exit 1
fi

# Derive output path: explicit arg > /output/<basename>.exe
OUT="${2:-}"
if [ -z "${OUT}" ]; then
    mkdir -p /output
    BASE="$(basename "${SRC}" .cs)"
    OUT="/output/${BASE}.exe"
fi

echo "[*] Source: ${SRC}"
echo "[*] Output: ${OUT}"
echo "[*] Compiling with mcs (Mono C#)..."

# /unsafe — the pointer-heavy runners (process hollowing, injection) need it
# /platform:x64 — match the 64-bit shellcode Adaptix exports
# /target:exe — standalone executable (use /target:library for DLL)
# -r:System.Security — pulled in by the AES runners
mcs \
    -target:exe \
    -platform:x64 \
    -unsafe \
    -optimize+ \
    -nowarn:0168,0219,0414 \
    -r:System.Security \
    -r:System.Net.Http \
    -out:"${OUT}" \
    "${SRC}"

if [ ! -f "${OUT}" ]; then
    echo "[-] Build failed — no output produced." >&2
    exit 1
fi

echo "[+] Built: ${OUT}"
echo "[+] File info:"
file "${OUT}" | sed 's/^/    /'
SIZE=$(stat -c%s "${OUT}" 2>/dev/null || wc -c < "${OUT}")
echo "[+] Size: ${SIZE} bytes"
echo
echo "    Transfer to Windows target and run."
echo "    Beacon should call back to your Adaptix HTTP listener."
