# shellcheck shell=bash
# Docker Engine + Compose, service enabled, user added to the docker group.

hook_main() {
    confirm "Install Docker Engine (in addition to Podman)?" y || { log "Skipping Docker"; return 0; }

    case $DISTRO_FAMILY in
        fedora)
            if [[ $DISTRO_IS_RHEL == 1 ]]; then
                # RHEL-likes don't ship Docker; use Docker's own repo.
                if [[ ! -f /etc/yum.repos.d/docker-ce.repo ]]; then
                    srun dnf install -y dnf-plugins-core || return 1
                    srun dnf config-manager --add-repo https://download.docker.com/linux/rhel/docker-ce.repo || return 1
                fi
                pm_install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin || return 1
            else
                pm_install moby-engine docker-compose || return 1
            fi
            ;;
        debian)
            pm_install docker.io || return 1
            pm_install_first docker-compose-v2 docker-compose || true
            ;;
        arch) pm_install docker docker-compose || return 1 ;;
        suse) pm_install docker docker-compose || return 1 ;;
    esac

    if [[ -d /run/systemd/system ]]; then
        srun systemctl enable --now docker.service || warn "Could not start docker.service"
    else
        warn "systemd isn't running here; start Docker yourself (systemctl enable --now docker)."
    fi

    if ! id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
        srun groupadd -f docker
        srun usermod -aG docker "$USER" || return 1
        note "Log out and back in to use docker without sudo (you were added to the docker group)."
    fi
}
