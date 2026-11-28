# shellcheck shell=bash
# JetBrainsMono Nerd Font (icons for starship, eza, etc.) into ~/.local/share/fonts.

NERD_FONT=${NERD_FONT:-JetBrainsMono}

hook_main() {
    local dest="$HOME/.local/share/fonts/${NERD_FONT}NerdFont"
    if compgen -G "$dest/*.ttf" >/dev/null; then
        ok "$NERD_FONT Nerd Font already installed"
        return 0
    fi

    local url="https://github.com/ryanoasis/nerd-fonts/releases/latest/download/${NERD_FONT}.tar.xz"
    log "Downloading $NERD_FONT Nerd Font"
    if [[ $DRY_RUN == 1 ]]; then
        run "curl -fsSL $url | tar -xJ -C $dest && fc-cache -f"
        return 0
    fi

    if ! have xz; then
        if [[ $DISTRO_FAMILY == debian ]]; then pm_install xz-utils; else pm_install xz; fi
    fi
    mkdir -p "$dest"
    curl -fsSL "$url" | tar -xJ -C "$dest" || { rm -rf "$dest"; return 1; }
    have fc-cache && fc-cache -f "$dest" >/dev/null
    ok "Installed fonts to $dest"
    note "Pick \"$NERD_FONT Nerd Font\" in your terminal's settings to see prompt icons."
}
