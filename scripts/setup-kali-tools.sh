#!/usr/bin/env bash
# setup-kali-tools.sh — install Kali-side tools needed for the OSEP toolkit.
# Idempotent: safe to run multiple times. Only installs what's missing.

set -u

if [[ $EUID -ne 0 ]]; then
    SUDO="sudo"
    # Determine whether sudo can run non-interactively. If not, we'll skip
    # apt/gem installs that need root and tell the user what to run manually.
    if sudo -n true 2>/dev/null; then
        SUDO_OK=1
    else
        SUDO_OK=0
    fi
else
    SUDO=""
    SUDO_OK=1
fi

# Commands the script wanted to run as root but couldn't.
declare -a DEFERRED_ROOT_CMDS=()

# Status tracking. Each entry: "tool|status"
# status ∈ already / installed / failed / missing-optional
declare -a RESULTS=()

record() {
    RESULTS+=("$1|$2")
}

cyan()   { printf '\033[36m%s\033[0m\n' "$*"; }
green()  { printf '\033[32m%s\033[0m\n' "$*"; }
yellow() { printf '\033[33m%s\033[0m\n' "$*"; }
red()    { printf '\033[31m%s\033[0m\n' "$*"; }

# --- Probes ---------------------------------------------------------------

apt_installed() {
    dpkg -s "$1" >/dev/null 2>&1
}

cmd_exists() {
    command -v "$1" >/dev/null 2>&1
}

pip3_installed() {
    pip3 show "$1" >/dev/null 2>&1
}

gem_installed() {
    gem list -i "$1" >/dev/null 2>&1
}

# --- Installers -----------------------------------------------------------

ensure_apt() {
    local pkg="$1"
    if apt_installed "$pkg"; then
        green "[already] apt: $pkg"
        record "$pkg" "already"
        return 0
    fi
    if [[ $SUDO_OK -eq 0 ]]; then
        yellow "[defer] apt: $pkg (no non-interactive sudo)"
        DEFERRED_ROOT_CMDS+=("apt-get install -y $pkg")
        record "$pkg" "needs-sudo"
        return 0
    fi
    cyan "[install] apt: $pkg"
    if $SUDO apt-get install -y "$pkg"; then
        record "$pkg" "installed"
    else
        red "[FAIL] apt: $pkg"
        record "$pkg" "failed"
    fi
}

ensure_pipx() {
    # Install a pip-distributed CLI tool in an isolated venv via pipx.
    # Using pipx (instead of `pip install --break-system-packages`) avoids
    # poisoning the user/system Python with conflicting deps — important for
    # tools like coercer that pin older impacket and would shadow the
    # apt-shipped impacket needed by certipy-ad / netexec / etc.
    local pkg="$1"
    local probe_cmd="${2:-$1}"
    if cmd_exists "$probe_cmd"; then
        green "[already] pipx: $pkg"
        record "$pkg" "already"
        return 0
    fi
    if pipx list --short 2>/dev/null | awk '{print $1}' | grep -qx "$pkg"; then
        green "[already] pipx: $pkg"
        record "$pkg" "already"
        return 0
    fi
    cyan "[install] pipx: $pkg"
    if pipx install "$pkg"; then
        record "$pkg" "installed"
    else
        red "[FAIL] pipx: $pkg"
        record "$pkg" "failed"
    fi
}

ensure_gem() {
    local pkg="$1"
    if gem_installed "$pkg"; then
        green "[already] gem: $pkg"
        record "$pkg" "already"
        return 0
    fi
    if [[ $SUDO_OK -eq 0 ]]; then
        yellow "[defer] gem: $pkg (no non-interactive sudo)"
        DEFERRED_ROOT_CMDS+=("gem install $pkg")
        record "$pkg" "needs-sudo"
        return 0
    fi
    cyan "[install] gem: $pkg"
    if $SUDO gem install "$pkg"; then
        record "$pkg" "installed"
    else
        red "[FAIL] gem: $pkg"
        record "$pkg" "failed"
    fi
}

# Probe an apt-shipped Python package by import name.
apt_python_present() {
    /usr/bin/python3 -c "import $1" 2>/dev/null
}

# --- Main -----------------------------------------------------------------

cyan "=== OSEP Toolkit: Kali-side tool setup ==="

# Refresh apt only if we'll actually need it.
NEED_APT_REFRESH=0
for pkg in ligolo-ng netexec python3-impacket impacket-scripts hashcat john proxychains4 python3-ldap3 certipy-ad bloodhound.py; do
    apt_installed "$pkg" || NEED_APT_REFRESH=1
done
if [[ $NEED_APT_REFRESH -eq 1 && $SUDO_OK -eq 1 ]]; then
    cyan "[apt] running update (some packages missing)"
    $SUDO apt-get update -qq
fi

# 1) APT packages — main install set
for pkg in ligolo-ng netexec python3-impacket impacket-scripts hashcat john; do
    ensure_apt "$pkg"
done

# 2) APT packages — Python tools where Kali ships a working version.
#    Installing these via apt (instead of pip) keeps them on the system
#    impacket 0.13.0 and avoids the dependency conflict that pip's coercer
#    triggers (coercer pins impacket<0.11.0).
ensure_apt certipy-ad
ensure_apt bloodhound.py

# 3) Gem packages
ensure_gem evil-winrm

# 4) Pipx packages — isolated venv for tools whose deps would otherwise
#    shadow the system impacket.
ensure_pipx coercer

# 4) Optional / supporting checks (don't auto-install heavyweight GUIs)
cyan "=== Supporting tools (informational) ==="

# bloodhound GUI
if apt_installed bloodhound; then
    green "[already] bloodhound GUI"
    record "bloodhound (GUI)" "already"
else
    yellow "[note] bloodhound GUI not installed. Install with: sudo apt install -y bloodhound"
    record "bloodhound (GUI)" "missing-optional"
fi

# proxychains4
if apt_installed proxychains4; then
    green "[already] proxychains4"
    record "proxychains4" "already"
else
    ensure_apt proxychains4
fi

# RDP client: accept any of xfreerdp / xfreerdp3 / rdesktop
if cmd_exists xfreerdp || cmd_exists xfreerdp3 || cmd_exists rdesktop; then
    found=""
    cmd_exists xfreerdp3 && found="xfreerdp3"
    [[ -z $found ]] && cmd_exists xfreerdp && found="xfreerdp"
    [[ -z $found ]] && cmd_exists rdesktop && found="rdesktop"
    green "[already] RDP client: $found"
    record "RDP client ($found)" "already"
else
    yellow "[note] no RDP client found. Install with: sudo apt install -y freerdp3-x11 OR rdesktop"
    record "RDP client" "missing-optional"
fi

# python3-ldap3
if apt_installed python3-ldap3; then
    green "[already] python3-ldap3"
    record "python3-ldap3" "already"
else
    ensure_apt python3-ldap3
fi

# --- Summary --------------------------------------------------------------

echo
cyan "=== Summary ==="
printf "%-30s %s\n" "TOOL" "STATUS"
printf "%-30s %s\n" "------------------------------" "------------------"
fail_count=0
for entry in "${RESULTS[@]}"; do
    tool="${entry%%|*}"
    status="${entry##*|}"
    case "$status" in
        already)          color_status="$(green already)" ;;
        installed)        color_status="$(cyan installed)" ;;
        failed)           color_status="$(red FAILED)"; fail_count=$((fail_count+1)) ;;
        needs-sudo)       color_status="$(yellow needs-sudo)" ;;
        missing-optional) color_status="$(yellow optional-missing)" ;;
        *)                color_status="$status" ;;
    esac
    printf "%-30s %b\n" "$tool" "$color_status"
done

echo
if [[ ${#DEFERRED_ROOT_CMDS[@]} -gt 0 ]]; then
    yellow "Some installs were skipped because sudo could not prompt."
    yellow "Run these manually:"
    echo "  sudo apt-get update"
    for c in "${DEFERRED_ROOT_CMDS[@]}"; do
        echo "  sudo $c"
    done
    echo
fi

if [[ $fail_count -gt 0 ]]; then
    red "$fail_count tool(s) failed to install. Review log above."
    exit 1
fi

if [[ ${#DEFERRED_ROOT_CMDS[@]} -gt 0 ]]; then
    yellow "Required-but-deferred installs remain. Re-run after running the commands above."
    exit 2
fi

green "All required tools are present."
