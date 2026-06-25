#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════
#  compile-win  —  Cross-compile native C/C++ to Windows PE (x64) on Linux
# ═══════════════════════════════════════════════════════════════════════════
#  Usage:
#     compile-win <source.c|source.cpp> [output.exe]
#     compile-win loader.c
#     compile-win loader.cpp loader_x64.exe
#
#  Notes:
#    • Uses x86_64-w64-mingw32-{gcc,g++} — the same toolchain Adaptix uses
#      internally to build extenders.
#    • -static links libgcc/libstdc++ into the binary so it doesn't need
#      the mingw runtime DLLs on target.
# ═══════════════════════════════════════════════════════════════════════════
set -eu

SRC="${1:-}"
if [ -z "${SRC}" ]; then
    echo "Usage: compile-win <source.c|.cpp> [output.exe]" >&2
    exit 1
fi

if [ ! -f "${SRC}" ]; then
    echo "[-] Source not found: ${SRC}" >&2
    exit 1
fi

OUT="${2:-}"
if [ -z "${OUT}" ]; then
    mkdir -p /output
    BASE="$(basename "${SRC}" | sed 's/\.[^.]*$//')"
    OUT="/output/${BASE}.exe"
fi

# Pick compiler based on extension.
case "${SRC}" in
    *.cpp|*.cc|*.cxx) CC=x86_64-w64-mingw32-g++ ;;
    *)                CC=x86_64-w64-mingw32-gcc ;;
esac

echo "[*] Compiler: ${CC}"
echo "[*] Source:   ${SRC}"
echo "[*] Output:   ${OUT}"

"${CC}" \
    -O2 \
    -s \
    -static \
    -static-libgcc \
    -static-libstdc++ \
    -Wl,--subsystem,windows \
    -o "${OUT}" \
    "${SRC}"

echo "[+] Built: ${OUT}"
file "${OUT}" | sed 's/^/    /'
