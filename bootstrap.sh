#!/usr/bin/env bash
# Set up a fresh Linux install: detect the distro, pick software groups, install them.
# Run as your normal user: ./bootstrap.sh   (see --help)
set -Eeuo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CONFIG=$ROOT/packages.yaml
GROUPS_ARG=''
SKIP_HOOKS=''
DO_UPGRADE=ask
CHECK_ONLY=0

usage() {
    cat <<EOF
Usage: ./bootstrap.sh [options]

Detects your distro and installs the software groups in packages.yaml.
With no options it shows a menu to pick groups.

  -n, --dry-run          print what would run, change nothing
  -y, --yes              no menu or questions: install every group, accept defaults
  -g, --groups a,b       install just these groups (no menu)
  -c, --config FILE      use another package list (default: packages.yaml)
      --upgrade          do a full system upgrade first, without asking
      --no-upgrade       skip the system upgrade
      --skip-hooks a,b   don't run these hooks (e.g. flatpak,fonts)
      --check-packages   only check that every package in the list exists on this distro
  -h, --help            show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case $1 in
        -n|--dry-run)  DRY_RUN=1 ;;
        -y|--yes)      ASSUME_YES=1 ;;
        -g|--groups)   GROUPS_ARG=${2:?--groups needs a value}; shift ;;
        -c|--config)   CONFIG=${2:?--config needs a file}; shift ;;
        --upgrade)     DO_UPGRADE=yes ;;
        --no-upgrade)  DO_UPGRADE=no ;;
        --skip-hooks)  SKIP_HOOKS=${2:?--skip-hooks needs a value}; shift ;;
        --check-packages) CHECK_ONLY=1; ASSUME_YES=1 ;;
        -h|--help)    usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done
export DRY_RUN=${DRY_RUN:-0} ASSUME_YES=${ASSUME_YES:-0}

# shellcheck source=lib/common.sh
source "$ROOT/lib/common.sh"
# shellcheck source=lib/detect.sh
source "$ROOT/lib/detect.sh"
# shellcheck source=lib/pkg.sh
source "$ROOT/lib/pkg.sh"
# shellcheck source=lib/menu.sh
source "$ROOT/lib/menu.sh"

trap sudo_cleanup EXIT
trap 'err "Stopped at line $LINENO: $BASH_COMMAND"' ERR

[[ -r $CONFIG ]] || die "Package list not found: $CONFIG"

resolve() { python3 "$ROOT/lib/resolve.py" "$CONFIG" "$@"; }

# The family name used in packages.yaml: RHEL-likes can override Fedora names with `rhel:`.
yaml_family() { if [[ $DISTRO_IS_RHEL == 1 ]]; then echo rhel; else echo "$DISTRO_FAMILY"; fi; }

run_hook() {
    local name=$1; shift
    local file="$ROOT/hooks/$name.sh"
    if [[ ",$SKIP_HOOKS," == *",$name,"* ]]; then
        log "Skipping hook: $name"
        return 0
    fi
    if [[ ! -f $file ]]; then
        err "No hook file hooks/$name.sh"
        FAILED+=("hook:$name")
        return 0
    fi
    section "Hook: $name"
    unset -f hook_main
    # shellcheck source=/dev/null
    source "$file"
    if hook_main "$@"; then
        ok "Hook $name done"
    else
        err "Hook $name failed"
        FAILED+=("hook:$name")
    fi
}

install_group() {
    local group=$1 pkgs flatpaks hooks
    section "Group: $group"
    mapfile -t pkgs < <(resolve "$(yaml_family)" "$group" packages)
    mapfile -t flatpaks < <(resolve "$(yaml_family)" "$group" flatpaks)
    mapfile -t hooks < <(resolve "$(yaml_family)" "$group" hooks)

    # mapfile turns empty output into one empty element; drop it.
    [[ -z ${pkgs[0]:-} ]] && pkgs=()
    [[ -z ${flatpaks[0]:-} ]] && flatpaks=()
    [[ -z ${hooks[0]:-} ]] && hooks=()

    [[ ${#pkgs[@]} -gt 0 ]] && pm_install "${pkgs[@]}"
    [[ ${#flatpaks[@]} -gt 0 ]] && run_hook flatpak "${flatpaks[@]}"
    local h
    for h in "${hooks[@]}"; do run_hook "$h"; done
    return 0
}

# Report packages from the list that this distro's repos don't offer.
check_packages() {
    local group pkg pkgs missing=()
    for group in "${SELECTED_GROUPS[@]}"; do
        mapfile -t pkgs < <(resolve "$(yaml_family)" "$group" packages)
        for pkg in "${pkgs[@]}"; do
            [[ -z $pkg ]] && continue
            if pm_available "$pkg"; then
                ok "$group: $pkg"
            else
                err "$group: $pkg not found"
                missing+=("$group:$pkg")
            fi
        done
    done
    section "Check result for $DISTRO_NAME"
    if [[ ${#missing[@]} -gt 0 ]]; then
        err "Missing (${#missing[@]}): ${missing[*]}"
        return 1
    fi
    ok "All packages available"
}

print_summary() {
    section "Summary"
    printf '%sInstalled (%d):%s %s\n' "$C_GREEN" "${#INSTALLED[@]}" "$C_RESET" "${INSTALLED[*]:-none}"
    printf '%sAlready there (%d):%s %s\n' "$C_BLUE" "${#SKIPPED[@]}" "$C_RESET" "${SKIPPED[*]:-none}"
    if [[ ${#FAILED[@]} -gt 0 ]]; then
        printf '%sFailed (%d):%s %s\n' "$C_RED" "${#FAILED[@]}" "$C_RESET" "${FAILED[*]}"
    fi
    local n
    for n in "${NOTES[@]}"; do printf '%s•%s %s\n' "$C_YELLOW" "$C_RESET" "$n"; done
    [[ -n ${LOG_FILE:-} ]] && printf '\nLog: %s\n' "$LOG_FILE"
    return 0
}

main() {
    detect_distro
    log "Detected $DISTRO_NAME (family: $DISTRO_FAMILY)"
    [[ $DRY_RUN == 1 ]] && warn "Dry run: nothing will be changed"

    if is_live_session; then
        warn "This looks like a live session (booted from the install media), not an installed system."
        warn "Everything installed here is lost on reboot, and space is limited to a small RAM overlay."
        confirm "Carry on anyway?" n || die "Install the distro to disk first, reboot into it, then run this again."
    fi

    sudo_init
    pm_ensure_yaml_reader
    resolve --check >/dev/null || die "Fix $CONFIG and try again."

    GROUP_NAMES=() GROUP_DESCS=()
    local name desc
    while IFS=$'\t' read -r name desc; do
        GROUP_NAMES+=("$name"); GROUP_DESCS+=("$desc")
    done < <(resolve --list-groups)

    if [[ -n $GROUPS_ARG ]]; then
        IFS=',' read -r -a SELECTED_GROUPS <<<"$GROUPS_ARG"
        local g
        for g in "${SELECTED_GROUPS[@]}"; do
            [[ " ${GROUP_NAMES[*]} " == *" $g "* ]] || die "No group named '$g'. Groups: ${GROUP_NAMES[*]}"
        done
    elif [[ $ASSUME_YES == 1 ]]; then
        SELECTED_GROUPS=("${GROUP_NAMES[@]}")
    else
        choose_groups
    fi
    [[ ${#SELECTED_GROUPS[@]} -gt 0 ]] || die "No groups picked; nothing to do."
    log "Groups: ${SELECTED_GROUPS[*]}"

    # Log from here on (after the menu, which needs a real terminal).
    if [[ $DRY_RUN != 1 ]]; then
        local log_dir=${XDG_STATE_HOME:-$HOME/.local/state}/linux_bootstrap
        mkdir -p "$log_dir"
        LOG_FILE=$log_dir/bootstrap-$(date +%Y%m%d-%H%M%S).log
        exec > >(tee -a "$LOG_FILE") 2>&1
    fi

    section "Preparing $DISTRO_FAMILY repos"
    pm_prepare
    pm_update

    if [[ $CHECK_ONLY == 1 ]]; then
        check_packages || exit 1
        return
    fi

    # Arch doesn't support installing on top of an out-of-date system, so upgrade by default there.
    local up_default=n
    [[ $DISTRO_FAMILY == arch ]] && up_default=y
    if [[ $DO_UPGRADE == yes ]] || { [[ $DO_UPGRADE == ask ]] && confirm "Upgrade the whole system first?" "$up_default"; }; then
        section "System upgrade"
        if ! pm_upgrade; then
            err "System upgrade failed; carrying on with the installs (check disk space and the mirror)."
            FAILED+=("system-upgrade")
        fi
    fi

    local group
    for group in "${SELECTED_GROUPS[@]}"; do
        install_group "$group"
    done

    print_summary
    [[ ${#FAILED[@]} -eq 0 ]] || exit 1
}

main
