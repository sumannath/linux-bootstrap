# shellcheck shell=bash
# Interactive group picker.
# Input:  GROUP_NAMES and GROUP_DESCS arrays (same order).
# Output: SELECTED_GROUPS array.

choose_groups() {
    SELECTED_GROUPS=()
    if have whiptail && [[ -t 0 && -t 1 ]]; then
        _choose_whiptail
    else
        _choose_plain
    fi
}

_choose_whiptail() {
    local args=() i out
    for i in "${!GROUP_NAMES[@]}"; do
        args+=("${GROUP_NAMES[$i]}" "${GROUP_DESCS[$i]}" ON)
    done
    out=$(whiptail --title "Linux bootstrap ($DISTRO_NAME)" --separate-output \
        --checklist "Space toggles a group, Enter installs the selected groups." \
        20 70 "${#GROUP_NAMES[@]}" "${args[@]}" 3>&1 1>&2 2>&3) || die "Cancelled."
    mapfile -t SELECTED_GROUPS <<<"$out"
    [[ -n ${SELECTED_GROUPS[0]:-} ]] || SELECTED_GROUPS=()
}

_choose_plain() {
    [[ -t 0 ]] || die "No terminal for the menu. Use --yes to install every group, or --groups a,b."
    local -a picked
    local i reply n
    for i in "${!GROUP_NAMES[@]}"; do picked[i]=1; done

    while true; do
        printf '\n%sWhich groups should be installed on %s?%s\n' "$C_BOLD" "$DISTRO_NAME" "$C_RESET"
        for i in "${!GROUP_NAMES[@]}"; do
            local mark=' '
            [[ ${picked[i]} == 1 ]] && mark='x'
            printf '  %d) [%s] %-10s %s\n' "$((i + 1))" "$mark" "${GROUP_NAMES[$i]}" "${GROUP_DESCS[$i]}"
        done
        printf '\nType numbers to toggle (e.g. "1 3"), a = all, n = none, Enter = install, q = quit\n'
        read -r -p '> ' reply || die "Cancelled."
        case $reply in
            '') break ;;
            q|Q) die "Cancelled." ;;
            a|A) for i in "${!GROUP_NAMES[@]}"; do picked[i]=1; done ;;
            n|N) for i in "${!GROUP_NAMES[@]}"; do picked[i]=0; done ;;
            *)
                for n in ${reply//,/ }; do
                    if [[ $n =~ ^[0-9]+$ ]] && ((n >= 1 && n <= ${#GROUP_NAMES[@]})); then
                        picked[n - 1]=$((1 - picked[n - 1]))
                    else
                        warn "Ignoring '$n'"
                    fi
                done
                ;;
        esac
    done

    for i in "${!GROUP_NAMES[@]}"; do
        [[ ${picked[i]} == 1 ]] && SELECTED_GROUPS+=("${GROUP_NAMES[$i]}")
    done
    return 0
}
