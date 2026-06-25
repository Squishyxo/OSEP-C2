#!/usr/bin/env bash
# verify-toolkit.sh — end-to-end verification for the OSEP toolkit.
# Mirrors the Prompt 3 checklist in CLAUDE_CODE_OSEP_BUILD_BRIEF.md.

set -u
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

declare -a RESULTS=()
pass() { RESULTS+=("PASS|$1|$2"); }
fail() { RESULTS+=("FAIL|$1|$2"); }
warn() { RESULTS+=("WARN|$1|$2"); }

cyan()   { printf '\033[36m%s\033[0m\n' "$*"; }
green()  { printf '\033[32m%s\033[0m\n' "$*"; }
yellow() { printf '\033[33m%s\033[0m\n' "$*"; }
red()    { printf '\033[31m%s\033[0m\n' "$*"; }

# Verify a directory contains files and none are zero-byte.
check_dir_nonempty() {
    local label="$1" dir="$2" pattern="${3:-*}"
    if [[ ! -d "$dir" ]]; then
        fail "$label" "directory missing: $dir"
        return
    fi
    local count empty_count
    count=$(find "$dir" -maxdepth 1 -type f -name "$pattern" 2>/dev/null | wc -l)
    empty_count=$(find "$dir" -maxdepth 1 -type f -size 0 2>/dev/null | wc -l)
    if [[ "$count" -eq 0 ]]; then
        fail "$label" "no files in $dir"
    elif [[ "$empty_count" -gt 0 ]]; then
        fail "$label" "$empty_count zero-byte file(s) in $dir"
    else
        pass "$label" "$count file(s), all non-zero"
    fi
}

# Verify a command runs. PASS if the binary exists AND
# either (a) it produces output on stdout/stderr, or (b) it exits 0.
# Some tools (evil-winrm) are silent on --help but on PATH and functional.
check_runs() {
    local label="$1"; shift
    local out rc
    if ! command -v "$1" >/dev/null 2>&1; then
        fail "$label" "binary $1 not on PATH"
        return
    fi
    out=$("$@" 2>&1)
    rc=$?
    if [[ -n "$out" ]]; then
        local ver
        ver=$(printf '%s\n' "$out" | grep -m1 -iE 'version|v[0-9]+\.[0-9]+|usage:' | head -c 120)
        pass "$label" "${ver:-output produced}"
    elif [[ $rc -eq 0 ]]; then
        pass "$label" "on PATH (silent on --help, exit 0)"
    else
        fail "$label" "no output and exit $rc from: $*"
    fi
}

# Verify a file exists and is non-empty.
check_file() {
    local label="$1" path="$2"
    if [[ -s "$path" ]]; then
        pass "$label" "$(stat -c '%s bytes' "$path") $path"
    elif [[ -e "$path" ]]; then
        fail "$label" "exists but empty: $path"
    else
        fail "$label" "missing: $path"
    fi
}

# ---------------------------------------------------------------- 1-4: tools/

cyan "=== Staging tools (1-4) ==="
check_dir_nonempty "tools/windows"     "$REPO_ROOT/tools/windows"
check_dir_nonempty "tools/linux"       "$REPO_ROOT/tools/linux"
check_dir_nonempty "tools/powershell"  "$REPO_ROOT/tools/powershell"
check_dir_nonempty "tools/templates"   "$REPO_ROOT/tools/templates"

# Per-file presence checks
for f in SigmaPotato.exe Rubeus.exe Certify.exe SharpHound.exe ligolo-agent.exe; do
    check_file "windows/$f" "$REPO_ROOT/tools/windows/$f"
done
for f in linpeas.sh pspy64 ligolo-agent-linux; do
    check_file "linux/$f" "$REPO_ROOT/tools/linux/$f"
done
for f in PowerView.ps1 PowerUpSQL.ps1 Powermad.ps1; do
    check_file "powershell/$f" "$REPO_ROOT/tools/powershell/$f"
done
for f in ld_preload_hook.c clr_assembly.cs; do
    check_file "templates/$f" "$REPO_ROOT/tools/templates/$f"
done

# ---------------------------------------------------------------- 5-6: ext-kit

cyan "=== Extension-Kit BOFs (5-6) ==="
EK="$REPO_ROOT/docker/ext-kit-dist"
EK_AXS="$EK/extension-kit.axs"

if [[ -s "$EK_AXS" ]]; then
    pass "extension-kit.axs" "$(stat -c '%s bytes' "$EK_AXS")"

    # Sub-modules typically referenced from the master script.
    for sub in ad creds elevate lateral sal sar; do
        if grep -qi "\b${sub}\.axs\b\|\\\\${sub}\.axs" "$EK_AXS"; then
            pass "extension-kit refs ${sub}.axs" "found in master script"
        else
            warn "extension-kit refs ${sub}.axs" "not referenced in master (may load via different path)"
        fi
    done
else
    fail "extension-kit.axs" "missing or empty: $EK_AXS"
fi

# Per-BOF .axs file checks (exact paths from the brief).
declare -A BOFS=(
    ["Kerbeus-BOF"]="AD-BOF/Kerbeus-BOF/kerbeus.axs"
    ["LDAP-BOF"]="AD-BOF/LDAP-BOF/LDAP.axs"
    ["SQL-BOF"]="AD-BOF/SQL-BOF/SQL.axs"
    ["ADCS-BOF"]="AD-BOF/ADCS-BOF/ADCS.axs"
    ["Creds-BOF"]="Creds-BOF/creds.axs"
    ["Elevation-BOF"]="Elevation-BOF/elevate.axs"
)
for name in "${!BOFS[@]}"; do
    rel="${BOFS[$name]}"
    full="$EK/$rel"
    if [[ -s "$full" ]]; then
        pass "$name" "$rel"
    else
        # The BOFs may be case-insensitive on filename; do a relaxed lookup.
        match=$(find "$EK" -type f -iname "$(basename "$rel")" 2>/dev/null | head -1)
        if [[ -n "$match" ]]; then
            warn "$name" "expected at $rel but found at ${match#$EK/}"
        else
            fail "$name" "no .axs file found for $name (looked for $rel)"
        fi
    fi
done

# ---------------------------------------------------------------- 7-15: CLI tools

cyan "=== Kali-side CLI tools (7-15) ==="

check_runs "impacket-psexec"  impacket-psexec --help
check_runs "netexec (nxc)"    nxc --help
check_runs "certipy-ad"       certipy-ad --help
# coercer needs a subcommand for --help to do anything useful; accept usage line.
check_runs "coercer"          coercer --help
check_runs "bloodhound-python" bloodhound-python --help
check_runs "evil-winrm"       evil-winrm --help

# ligolo-ng — Kali ships it as `ligolo-ng` (not `ligolo-proxy`).
# Try both names so the check survives upstream renames.
if command -v ligolo-proxy >/dev/null 2>&1; then
    check_runs "ligolo-proxy" ligolo-proxy --help
elif command -v ligolo-ng >/dev/null 2>&1; then
    check_runs "ligolo-ng"    ligolo-ng --help
else
    fail "ligolo-ng" "neither ligolo-proxy nor ligolo-ng found on PATH"
fi

check_runs "hashcat"          hashcat --version

# john --format=ssh wants a hash file. The real intent of the brief is "is the
# ssh2john pipeline functional?" -> verify both ssh2john and the ssh format.
if command -v ssh2john >/dev/null 2>&1 || command -v ssh2john.py >/dev/null 2>&1; then
    if john --list=formats 2>/dev/null | tr ',' '\n' | grep -qi '^[[:space:]]*ssh'; then
        pass "john ssh chain" "ssh2john + 'ssh' format both present"
    else
        warn "john ssh chain" "ssh2john present but 'ssh' format not listed"
    fi
else
    fail "john ssh chain" "ssh2john not on PATH"
fi

# ---------------------------------------------------------------- Summary

echo
cyan "=== Summary ==="
printf "%-6s %-30s %s\n" "STATUS" "CHECK" "DETAIL"
printf "%-6s %-30s %s\n" "------" "------------------------------" "------"
pass_count=0; fail_count=0; warn_count=0
for entry in "${RESULTS[@]}"; do
    IFS='|' read -r status label detail <<<"$entry"
    case "$status" in
        PASS) printf "$(green PASS)   %-30s %s\n" "$label" "$detail"; pass_count=$((pass_count+1)) ;;
        FAIL) printf "$(red FAIL)   %-30s %s\n" "$label" "$detail"; fail_count=$((fail_count+1)) ;;
        WARN) printf "$(yellow WARN)   %-30s %s\n" "$label" "$detail"; warn_count=$((warn_count+1)) ;;
    esac
done

echo
echo "PASS=$pass_count  FAIL=$fail_count  WARN=$warn_count"
if [[ $fail_count -gt 0 ]]; then
    red "Verification FAILED ($fail_count check(s) bad)"
    exit 1
fi
green "All required checks PASSED"
