# shellcheck shell=bash
# Shared helpers: logging, dry-run wrapper, sudo, prompts.

DRY_RUN=${DRY_RUN:-0}
ASSUME_YES=${ASSUME_YES:-0}

if [[ -t 1 ]]; then
    C_RESET=$'\e[0m' C_BOLD=$'\e[1m' C_RED=$'\e[31m' C_GREEN=$'\e[32m'
    C_YELLOW=$'\e[33m' C_BLUE=$'\e[34m'
else
    C_RESET='' C_BOLD='' C_RED='' C_GREEN='' C_YELLOW='' C_BLUE=''
fi

log()     { printf '%s==>%s %s\n' "$C_BLUE$C_BOLD" "$C_RESET" "$*"; }
ok()      { printf '%s ✔%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn()    { printf '%s !%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2; }
err()     { printf '%s ✘%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }
die()     { err "$*"; exit 1; }
section() { printf '\n%s── %s ──%s\n' "$C_BOLD" "$*" "$C_RESET"; }

# Run a command that changes the system. In dry-run mode, only print it.
run() {
    if [[ $DRY_RUN == 1 ]]; then
        printf '%s[dry-run]%s %s\n' "$C_YELLOW" "$C_RESET" "$*"
        return 0
    fi
    "$@"
}

# Same as run, with sudo.
srun() { run sudo "$@"; }

# Write stdin to a root-owned file. Usage: printf ... | write_root_file /etc/foo
write_root_file() {
    local path=$1
    if [[ $DRY_RUN == 1 ]]; then
        printf '%s[dry-run]%s write %s:\n' "$C_YELLOW" "$C_RESET" "$path"
        sed 's/^/    /'
        return 0
    fi
    sudo tee "$path" >/dev/null
}

# Ask a yes/no question. $1 = prompt, $2 = default (y|n). --yes accepts the default.
confirm() {
    local prompt=$1 default=${2:-n} reply hint
    [[ $default == y ]] && hint='[Y/n]' || hint='[y/N]'
    if [[ $ASSUME_YES == 1 || ! -t 0 ]]; then
        [[ $default == y ]]
        return
    fi
    read -r -p "$prompt $hint " reply
    reply=${reply:-$default}
    [[ $reply =~ ^[Yy] ]]
}

have() { command -v "$1" >/dev/null 2>&1; }

# Get sudo once and keep the timestamp fresh until the script exits.
SUDO_KEEPALIVE_PID=
sudo_init() {
    [[ $EUID -eq 0 ]] && die "Run this as your normal user, not root. It will use sudo when needed."
    have sudo || die "sudo is not installed. Install it and add your user to the sudoers first."
    if [[ $DRY_RUN == 1 ]]; then
        return 0
    fi
    log "Asking for sudo once up front"
    # `sudo -n true` first: NOPASSWD users can still be asked for a password by `sudo -v` (openSUSE).
    sudo -n true 2>/dev/null || sudo -v || die "Could not get sudo."
    ( while true; do sudo -n true 2>/dev/null; sleep 50; kill -0 "$$" 2>/dev/null || exit; done ) &
    SUDO_KEEPALIVE_PID=$!
}

sudo_cleanup() {
    [[ -n $SUDO_KEEPALIVE_PID ]] && kill "$SUDO_KEEPALIVE_PID" 2>/dev/null
    return 0
}

# Notes printed in the final summary (e.g. "log out to use docker").
NOTES=()
note() { NOTES+=("$*"); }
