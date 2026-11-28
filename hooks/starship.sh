# shellcheck shell=bash
# Starship prompt, a managed block in ~/.zshrc and ~/.bashrc, zsh as login shell.

STARSHIP_MARK='# >>> linux_bootstrap shell setup >>>'

_install_starship_binary() {
    local arch target tmp
    arch=$(uname -m)
    case $arch in
        x86_64)  target=x86_64-unknown-linux-musl ;;
        aarch64) target=aarch64-unknown-linux-musl ;;
        *) warn "No prebuilt starship for $arch"; return 1 ;;
    esac
    local url="https://github.com/starship/starship/releases/latest/download/starship-${target}.tar.gz"
    log "Downloading starship from its GitHub releases into ~/.local/bin"
    if [[ $DRY_RUN == 1 ]]; then
        run "curl -fsSL $url | tar -xz -C ~/.local/bin starship"
        return 0
    fi
    mkdir -p "$HOME/.local/bin"
    tmp=$(mktemp -d)
    curl -fsSL "$url" -o "$tmp/starship.tar.gz" &&
        tar -xzf "$tmp/starship.tar.gz" -C "$tmp" starship &&
        install -m 0755 "$tmp/starship" "$HOME/.local/bin/starship"
    local rc=$?
    rm -rf "$tmp"
    return $rc
}

ZSH_PLUGIN_DIR="$HOME/.local/share/zsh-plugins"

# Clone a zsh plugin from GitHub when the distro doesn't package it.
_ensure_zsh_plugin() {
    local name=$1
    local f
    for f in "/usr/share/$name/$name.zsh" "/usr/share/zsh/plugins/$name/$name.zsh"; do
        [[ -r $f ]] && return 0
    done
    [[ -d $ZSH_PLUGIN_DIR/$name ]] && return 0
    if pm_available "$name"; then
        # Packaged here (the group installs it; in a dry run it just isn't there yet).
        [[ $DRY_RUN == 1 ]] || pm_install "$name"
        return 0
    fi
    have git || pm_install git
    log "Cloning $name into $ZSH_PLUGIN_DIR"
    run mkdir -p "$ZSH_PLUGIN_DIR"
    run git clone --depth 1 "https://github.com/zsh-users/$name" "$ZSH_PLUGIN_DIR/$name"
}

_add_rc_block() {
    local rc=$1 shell=$2
    if [[ -f $rc ]] && grep -qF "$STARSHIP_MARK" "$rc"; then
        ok "$rc already set up"
        return 0
    fi
    local block
    block=$(cat <<EOF

$STARSHIP_MARK
# Added by linux_bootstrap. Delete this block to undo.
[[ ":\$PATH:" == *":\$HOME/.local/bin:"* ]] || export PATH="\$HOME/.local/bin:\$PATH"
EOF
)
    if [[ $shell == zsh ]]; then
        block+=$(cat <<'EOF'

HISTFILE=~/.zsh_history HISTSIZE=50000 SAVEHIST=50000
setopt share_history hist_ignore_dups autocd
autoload -Uz compinit && compinit
for _f in /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh \
          /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh \
          ~/.local/share/zsh-plugins/zsh-autosuggestions/zsh-autosuggestions.zsh \
          /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
          /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh \
          ~/.local/share/zsh-plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh; do
    [[ -r $_f ]] && source "$_f"
done
unset _f
EOF
)
    fi
    block+=$'\n'"command -v starship >/dev/null && eval \"\$(starship init $shell)\""
    block+=$'\n''# <<< linux_bootstrap shell setup <<<'

    if [[ $DRY_RUN == 1 ]]; then
        run "append starship/plugin setup to $rc"
        return 0
    fi
    printf '%s\n' "$block" >>"$rc"
    ok "Updated $rc"
}

hook_main() {
    if ! have starship && [[ ! -x $HOME/.local/bin/starship ]]; then
        if pm_available starship; then
            pm_install starship
        else
            _install_starship_binary || return 1
        fi
    fi

    _ensure_zsh_plugin zsh-autosuggestions || warn "Could not get zsh-autosuggestions"
    _ensure_zsh_plugin zsh-syntax-highlighting || warn "Could not get zsh-syntax-highlighting"
    _add_rc_block "$HOME/.zshrc" zsh
    _add_rc_block "$HOME/.bashrc" bash

    local zsh_path
    zsh_path=$(command -v zsh || true)
    if [[ -z $zsh_path ]]; then
        if [[ $DRY_RUN != 1 ]]; then
            warn "zsh not installed; leaving login shell alone"
            return 0
        fi
        zsh_path=/usr/bin/zsh
    fi
    local current
    current=$(getent passwd "$USER" | cut -d: -f7)
    if [[ $current != "$zsh_path" ]] && confirm "Make zsh your login shell (now $current)?" y; then
        srun usermod -s "$zsh_path" "$USER" || return 1
        note "Your login shell is now zsh; it takes effect next time you log in."
    fi
}
