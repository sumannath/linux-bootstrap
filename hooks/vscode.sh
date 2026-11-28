# shellcheck shell=bash
# Visual Studio Code from Microsoft's repo (Code - OSS from the official repo on Arch).

MS_KEY_URL=https://packages.microsoft.com/keys/microsoft.asc

hook_main() {
    if have code; then
        ok "VS Code already installed"
        return 0
    fi

    case $DISTRO_FAMILY in
        fedora)
            if [[ ! -f /etc/yum.repos.d/vscode.repo ]]; then
                srun rpm --import "$MS_KEY_URL" || return 1
                printf '%s\n' '[code]' 'name=Visual Studio Code' \
                    'baseurl=https://packages.microsoft.com/yumrepos/vscode' \
                    'enabled=1' 'autorefresh=1' 'type=rpm-md' 'gpgcheck=1' \
                    "gpgkey=$MS_KEY_URL" | write_root_file /etc/yum.repos.d/vscode.repo || return 1
            fi
            pm_install code
            ;;
        debian)
            if [[ ! -f /etc/apt/sources.list.d/vscode.sources ]]; then
                pm_install ca-certificates gpg curl || return 1
                srun install -d -m 0755 /etc/apt/keyrings
                if [[ $DRY_RUN == 1 ]]; then
                    run "curl -fsSL $MS_KEY_URL | gpg --dearmor > /etc/apt/keyrings/microsoft.gpg"
                else
                    curl -fsSL "$MS_KEY_URL" | gpg --dearmor | sudo tee /etc/apt/keyrings/microsoft.gpg >/dev/null || return 1
                fi
                printf '%s\n' 'Types: deb' 'URIs: https://packages.microsoft.com/repos/code' \
                    'Suites: stable' 'Components: main' "Architectures: $(dpkg --print-architecture)" \
                    'Signed-By: /etc/apt/keyrings/microsoft.gpg' |
                    write_root_file /etc/apt/sources.list.d/vscode.sources || return 1
                srun apt-get update || return 1
            fi
            pm_install code
            ;;
        arch)
            # Microsoft's build is only in the AUR (visual-studio-code-bin); this is the open-source build.
            pm_install code
            note "Arch got Code - OSS from the official repo. For Microsoft's build, install visual-studio-code-bin from the AUR."
            ;;
        suse)
            if ! zypper repos 2>/dev/null | grep -q vscode; then
                srun rpm --import "$MS_KEY_URL" || return 1
                srun zypper --non-interactive addrepo --refresh \
                    https://packages.microsoft.com/yumrepos/vscode vscode || return 1
                srun zypper --non-interactive --gpg-auto-import-keys refresh vscode || return 1
            fi
            pm_install code
            ;;
    esac
}
