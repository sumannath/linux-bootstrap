# shellcheck shell=bash
# Package-manager wrappers. Each function switches on DISTRO_FAMILY.

export DEBIAN_FRONTEND=noninteractive

# One-time repo setup that the package lists depend on.
pm_prepare() {
    case $DISTRO_FAMILY in
        fedora)
            if [[ $DISTRO_IS_RHEL == 1 ]]; then
                local major=${DISTRO_VERSION%%.*}
                if ! rpm -q epel-release >/dev/null 2>&1; then
                    log "Turning on EPEL (extra packages for RHEL-likes)"
                    srun dnf install -y epel-release ||
                        srun dnf install -y "https://dl.fedoraproject.org/pub/epel/epel-release-latest-${major}.noarch.rpm" ||
                        warn "Could not install EPEL; some CLI tools will be missing."
                fi
                srun dnf install -y dnf-plugins-core >/dev/null 2>&1 || true
                srun dnf config-manager --set-enabled crb 2>/dev/null ||
                    srun dnf config-manager --set-enabled powertools 2>/dev/null ||
                    warn "Could not turn on the CRB repo (on real RHEL: subscription-manager repos --enable codeready-builder-for-rhel-${major}-$(uname -m)-rpms)."
            else
                if ! rpm -q rpmfusion-free-release >/dev/null 2>&1 &&
                    confirm "Add RPM Fusion (free + nonfree) for codecs and extra apps?" y; then
                    local v
                    v=$(rpm -E %fedora)
                    srun dnf install -y \
                        "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${v}.noarch.rpm" \
                        "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${v}.noarch.rpm" ||
                        warn "Could not add RPM Fusion; carrying on without it."
                fi
            fi
            ;;
        debian)
            if [[ $DISTRO_ID == ubuntu ]] && ! grep -rqsE '^(deb .*|Components:.*) universe' /etc/apt/sources.list /etc/apt/sources.list.d/; then
                log "Turning on Ubuntu's universe component"
                srun apt-get update
                srun apt-get install -y software-properties-common
                srun add-apt-repository -y universe
            fi
            ;;
        arch|suse) ;;
    esac
}

# Refresh package metadata.
pm_update() {
    case $DISTRO_FAMILY in
        fedora) srun dnf makecache ;;
        debian) srun apt-get update ;;
        arch)   srun pacman -Sy --noconfirm ;;
        suse)   srun zypper --non-interactive refresh ;;
    esac
}

# Full system upgrade.
pm_upgrade() {
    case $DISTRO_FAMILY in
        fedora) srun dnf upgrade -y ;;
        debian) srun apt-get full-upgrade -y ;;
        arch)   srun pacman -Syu --noconfirm ;;
        suse)
            if [[ $DISTRO_ID == *tumbleweed* || $DISTRO_ID == *slowroll* ]]; then
                srun zypper --non-interactive dist-upgrade
            else
                srun zypper --non-interactive update
            fi
            ;;
    esac
}

pm_is_installed() {
    local pkg=$1
    case $DISTRO_FAMILY in
        fedora|suse) rpm -q --whatprovides "$pkg" >/dev/null 2>&1 ;;
        debian) [[ $(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null) == "install ok installed" ]] ;;
        arch)   pacman -Qq "$pkg" >/dev/null 2>&1 || pacman -Qqg "$pkg" >/dev/null 2>&1 ;;
    esac
}

# Does the repo offer this package? (Read-only check.)
pm_available() {
    local pkg=$1
    case $DISTRO_FAMILY in
        fedora) pm_is_installed "$pkg" || [[ -n $(dnf -q repoquery --whatprovides "$pkg" 2>/dev/null) ]] ;;
        debian) [[ -n $(apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ && $2 != "(none)"') ]] ;;
        arch)   pacman -Si "$pkg" >/dev/null 2>&1 || pacman -Sg "$pkg" >/dev/null 2>&1 ;;
        suse)   pm_is_installed "$pkg" || zypper --non-interactive -q search -x --provides "$pkg" >/dev/null 2>&1 ;;
    esac
}

# Install the first of the given packages that the repo offers.
pm_install_first() {
    local pkg
    for pkg in "$@"; do
        if pm_available "$pkg"; then
            pm_install "$pkg"
            return
        fi
    done
    warn "None of these are available: $*"
    return 1
}

# Install packages with no questions asked. Returns non-zero if the batch fails.
_pm_install_raw() {
    case $DISTRO_FAMILY in
        fedora) srun dnf install -y "$@" ;;
        debian) srun apt-get install -y --no-install-recommends "$@" ;;
        arch)   srun pacman -S --needed --noconfirm "$@" ;;
        suse)   srun zypper --non-interactive install --no-recommends "$@" ;;
    esac
}

# Install packages. Tries them all at once; if that fails, tries one at a time
# so one bad name doesn't block the rest.
# Appends to the global arrays INSTALLED, SKIPPED and FAILED.
INSTALLED=() SKIPPED=() FAILED=()
pm_install() {
    local pkg todo=()
    for pkg in "$@"; do
        if pm_is_installed "$pkg"; then
            SKIPPED+=("$pkg")
        else
            todo+=("$pkg")
        fi
    done
    [[ ${#todo[@]} -eq 0 ]] && { ok "Everything already installed"; return 0; }

    log "Installing: ${todo[*]}"
    if _pm_install_raw "${todo[@]}"; then
        INSTALLED+=("${todo[@]}")
        return 0
    fi

    warn "Batch install failed; trying each package on its own"
    for pkg in "${todo[@]}"; do
        if _pm_install_raw "$pkg"; then
            INSTALLED+=("$pkg")
        else
            FAILED+=("$pkg")
            err "Failed: $pkg"
        fi
    done
}

# Python 3 + PyYAML, needed to read packages.yaml.
pm_ensure_yaml_reader() {
    if have python3 && python3 -c 'import yaml' 2>/dev/null; then
        return 0
    fi
    log "Installing Python + PyYAML to read the package list"
    case $DISTRO_FAMILY in
        fedora) _pm_install_raw python3 python3-pyyaml ;;
        debian) srun apt-get update && _pm_install_raw python3 python3-yaml ;;
        arch)   srun pacman -Sy --noconfirm && _pm_install_raw python python-yaml ;;
        suse)   _pm_install_raw python3 python3-PyYAML ;;
    esac || die "Could not install Python + PyYAML."
    [[ $DRY_RUN == 1 ]] && ! python3 -c 'import yaml' 2>/dev/null &&
        die "Dry run needs python3 + PyYAML already installed to read the package list."
    return 0
}
