#!/usr/bin/env bash
# Run bootstrap.sh inside a throwaway container per distro (podman or docker).
#
#   tests/containers.sh                       # check package names on every distro
#   tests/containers.sh fedora debian         # just these
#   MODE=install tests/containers.sh arch     # do a real install (skips GUI-only hooks)
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
ENGINE=$(command -v podman || command -v docker) || { echo "Needs podman or docker" >&2; exit 1; }
MODE=${MODE:-check}

declare -A IMAGES=(
    [fedora]=registry.fedoraproject.org/fedora:latest
    [rocky]=docker.io/rockylinux/rockylinux:9
    [ubuntu]=docker.io/library/ubuntu:24.04
    [debian]=docker.io/library/debian:stable
    [arch]=docker.io/library/archlinux:latest
    [tumbleweed]=registry.opensuse.org/opensuse/tumbleweed:latest
)
ORDER=(fedora rocky ubuntu debian arch tumbleweed)

case $MODE in
    check)   ARGS='--check-packages' ;;
    install) ARGS='--yes --no-upgrade --skip-hooks flatpak,fonts' ;;
    *) echo "MODE must be check or install" >&2; exit 2 ;;
esac

# Minimal setup inside the container: sudo + an ordinary user, then run as that user.
# shellcheck disable=SC2016  # expanded inside the container, not here
SETUP='
set -e
if command -v dnf >/dev/null; then dnf install -y -q sudo
elif command -v apt-get >/dev/null; then apt-get update -qq && apt-get install -y -qq sudo
elif command -v pacman >/dev/null; then pacman -Sy --noconfirm --needed sudo >/dev/null
elif command -v zypper >/dev/null; then zypper -q --non-interactive install sudo shadow
fi
useradd -m tester
echo "tester ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/tester
cp -r /src /home/tester/linux-bootstrap && chown -R tester: /home/tester/linux-bootstrap
exec sudo -u tester -H env USER=tester bash -c "cd ~/linux-bootstrap && ./bootstrap.sh $ARGS"
'

targets=("$@")
[[ ${#targets[@]} -eq 0 ]] && targets=("${ORDER[@]}")

declare -A RESULT
for t in "${targets[@]}"; do
    img=${IMAGES[$t]:-}
    [[ -n $img ]] || { echo "Unknown target $t (have: ${ORDER[*]})" >&2; exit 2; }
    echo "################ $t ($img) ################"
    if "$ENGINE" run --rm -v "$ROOT":/src:ro,Z -e ARGS="$ARGS" "$img" bash -c "$SETUP"; then
        RESULT[$t]=pass
    else
        RESULT[$t]=FAIL
    fi
done

echo
for t in "${targets[@]}"; do printf '%-12s %s\n' "$t" "${RESULT[$t]}"; done
for t in "${targets[@]}"; do [[ ${RESULT[$t]} == pass ]] || exit 1; done
