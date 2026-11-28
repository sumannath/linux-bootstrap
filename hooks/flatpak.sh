# shellcheck shell=bash
# Flatpak + Flathub, then install the app IDs passed as arguments.
# bootstrap.sh runs this for any group that has a `flatpaks:` list.

hook_main() {
    local apps=("$@") app todo=()
    [[ ${#apps[@]} -eq 0 ]] && return 0

    have flatpak || pm_install flatpak
    if ! have flatpak && [[ $DRY_RUN != 1 ]]; then
        warn "flatpak could not be installed"
        return 1
    fi

    srun flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || return 1
    # Fedora can ship Flathub disabled or filtered to a few apps; open it up.
    srun flatpak remote-modify --enable --no-filter flathub 2>/dev/null || true

    for app in "${apps[@]}"; do
        if flatpak info "$app" >/dev/null 2>&1; then
            SKIPPED+=("flatpak:$app")
        else
            todo+=("$app")
        fi
    done
    [[ ${#todo[@]} -eq 0 ]] && { ok "Flatpak apps already installed"; return 0; }

    log "Installing from Flathub: ${todo[*]}"
    for app in "${todo[@]}"; do
        if srun flatpak install -y --noninteractive flathub "$app"; then
            INSTALLED+=("flatpak:$app")
        else
            FAILED+=("flatpak:$app")
        fi
    done
}
