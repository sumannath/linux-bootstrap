# shellcheck shell=bash disable=SC2034  # variables are used by the scripts that source this
# Work out which distro family we're on.
# Sets: DISTRO_ID, DISTRO_NAME, DISTRO_VERSION, DISTRO_FAMILY (fedora|debian|arch|suse),
#       DISTRO_IS_RHEL (1 for RHEL/Rocky/Alma/CentOS, 0 for Fedora proper)

# True when running from live install media (Fedora, Ubuntu/Debian, Arch, openSUSE ISOs).
is_live_session() {
    [[ -d /run/initramfs/live || -d /run/archiso || -d /run/live/medium ]] && return 0
    [[ $(findmnt -no FSTYPE / 2>/dev/null) == overlay && -d /cdrom ]] && return 0
    grep -qwE 'rd\.live\.image|boot=casper|boot=live|archisobasedir' /proc/cmdline 2>/dev/null
}

detect_distro() {
    local os_release=${OS_RELEASE_FILE:-/etc/os-release}
    [[ -r $os_release ]] || die "Cannot read $os_release, so the distro can't be detected."

    local ID='' ID_LIKE='' NAME='' PRETTY_NAME='' VERSION_ID=''
    # shellcheck disable=SC1090
    source "$os_release"

    DISTRO_ID=${ID,,}
    DISTRO_NAME=${PRETTY_NAME:-$NAME}
    DISTRO_VERSION=${VERSION_ID:-}
    DISTRO_FAMILY=''
    DISTRO_IS_RHEL=0

    local candidate
    for candidate in $DISTRO_ID ${ID_LIKE,,}; do
        case $candidate in
            fedora)
                DISTRO_FAMILY=fedora ;;
            rhel|centos|rocky|almalinux|ol)
                DISTRO_FAMILY=fedora; DISTRO_IS_RHEL=1 ;;
            debian|ubuntu|linuxmint|pop|elementary|zorin|kali|raspbian)
                DISTRO_FAMILY=debian ;;
            arch|archarm|endeavouros|manjaro|garuda|cachyos)
                DISTRO_FAMILY=arch ;;
            opensuse*|suse|sles|sled)
                DISTRO_FAMILY=suse ;;
        esac
        [[ -n $DISTRO_FAMILY ]] && break
    done

    # Fedora's own ID_LIKE is empty; RHEL clones list "rhel centos fedora", which the loop catches as RHEL first.
    [[ -n $DISTRO_FAMILY ]] || die "Unsupported distro '$DISTRO_ID' (ID_LIKE='${ID_LIKE}'). Supported: Fedora/RHEL, Debian/Ubuntu, Arch, openSUSE."
}
