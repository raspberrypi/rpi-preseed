# shellcheck shell=dash
# rpi-preseed applier — [ssh]: enable sshd, password auth, keys, ssh-import-id.

apply_ssh() {
    toml_present ssh.enabled || toml_present ssh.authorized_keys || \
        toml_present ssh.ssh_import_id || return 0

    _ash_enabled=1
    toml_bool ssh.enabled true || _ash_enabled=0

    if imager_available; then
        if toml_bool ssh.password_authentication false; then set -- --pass-auth; else set -- --key-only; fi
        [ "$_ash_enabled" -eq 1 ] || set -- "$@" --disabled
        # One argument per key: enable_ssh takes every argument that is not a flag as a key.
        # Read from a file, not a pipe, so the loop runs in this shell and can extend "$@".
        _ash_keyfile=$(mktemp) || return 1
        toml_array ssh.authorized_keys >"$_ash_keyfile"
        while IFS= read -r _ash_k; do
            [ -n "$_ash_k" ] && set -- "$@" "$_ash_k"
        done <"$_ash_keyfile"
        rm -f "$_ash_keyfile"
        report_run ssh.enabled imager_custom "$IMAGER_CUSTOM" enable_ssh "$@"
        _ash_ids=$(toml_array ssh.ssh_import_id | tr '\n' ' ')
        # shellcheck disable=SC2086
        [ -n "$_ash_ids" ] && report_run ssh.ssh_import_id imager_custom "$IMAGER_CUSTOM" import_ssh_id $_ash_ids
    else
        _apply_ssh_fallback "$_ash_enabled"
    fi
    [ "$_ash_enabled" -eq 1 ] || _ssh_turn_off
}

# _ssh_turn_off — [ssh] enabled = false: leave sshd disabled and not running.
# The helper's --disabled only skips enabling, so stop and disable it here, and
# remove the flag files sshswitch would turn it back on from.
_ssh_turn_off() {
    for _sto_f in /boot/firmware/ssh /boot/firmware/ssh.txt /boot/ssh /boot/ssh.txt; do
        _sto_p=$(target_path "$_sto_f")
        [ -e "$_sto_p" ] || continue
        writable_or_skip ssh.disable "$_sto_p" || continue
        rm -f "$_sto_p" || report_key ssh.disable failed "could not remove $_sto_f"
    done
    if helpers_live && have systemctl; then
        if ! systemctl cat ssh.service >/dev/null 2>&1; then
            report_key ssh.disable skipped "no ssh.service"
            return 0
        fi
        set -- ssh.service
        systemctl cat ssh.socket >/dev/null 2>&1 && set -- ssh.socket "$@"
        report_run ssh.disable systemctl systemctl disable --now "$@"
        _ssh_end_lost_listener
    fi
}

# _ssh_end_lost_listener — systemd 257 can show ssh.service dead while its sshd
# still listens, and then stop misses it (fixed upstream in a77c7a8224). End the
# listener only: with UsePAM no, the sessions are in the unit's cgroup as well.
_ssh_end_lost_listener() {
    _sel_cg=$(systemctl show -p ControlGroup --value ssh.service 2>/dev/null)
    [ -n "$_sel_cg" ] && [ -r "/sys/fs/cgroup$_sel_cg/cgroup.procs" ] || return 0
    while read -r _sel_pid; do
        grep -qa '\[listener\]' "/proc/$_sel_pid/cmdline" 2>/dev/null && kill "$_sel_pid"
    done <"/sys/fs/cgroup$_sel_cg/cgroup.procs"
}

# ssh_add_keys USER — append the keys on stdin to USER's authorized_keys.
ssh_add_keys() {
    _sak_user=$1
    _sak_home=$(user_home "$_sak_user")
    [ -n "$_sak_home" ] || _sak_home="/home/$_sak_user"
    _sak_home=$(target_path "$_sak_home")
    _sak_ak="$_sak_home/.ssh/authorized_keys"
    ensure_dir "$_sak_home/.ssh" 700
    # Appended key by key, skipping any already present: every other applier
    # is idempotent under re-apply, and this one used to grow a duplicate
    # set of keys each time it ran.
    while IFS= read -r _sak_k; do
        [ -n "$_sak_k" ] || continue
        grep -qxF -- "$_sak_k" "$_sak_ak" 2>/dev/null && continue
        printf '%s\n' "$_sak_k" >>"$_sak_ak"
    done
    chmod 600 "$_sak_ak" 2>/dev/null || true
    # sshd tolerates a root-owned authorized_keys, so this is not what keeps
    # a key out; it is so the account can manage its own keys afterwards.
    own_user_path "$_sak_user" "$_sak_home/.ssh" "$_sak_ak"
}

# _apply_ssh_fallback ENABLED — file-based sandbox fallback.
_apply_ssh_fallback() {
    _asf_flag=$(target_path /boot/firmware/ssh)
    [ -d "$(dirname "$_asf_flag")" ] || _asf_flag=$(target_path /boot/ssh)
    if [ "$1" -eq 1 ] && writable_or_skip ssh.enabled "$_asf_flag"; then
        if : | atomic_write "$_asf_flag" 2>/dev/null; then
            report_key ssh.enabled applied "fallback"
        else
            report_key ssh.enabled failed "could not write the ssh flag file"
        fi
    fi
    _asf_sshd=$(target_path /etc/ssh/sshd_config.d/rpi-preseed.conf)
    if writable_or_skip ssh.password_authentication "$_asf_sshd"; then
        if toml_bool ssh.password_authentication false; then
            printf 'PasswordAuthentication yes\n' | atomic_write "$_asf_sshd" 644
        else
            printf 'PasswordAuthentication no\n' | atomic_write "$_asf_sshd" 644
        fi
        report_key ssh.password_authentication applied "fallback"
    fi

    _asf_keys=$(toml_array ssh.authorized_keys)
    if [ -n "$_asf_keys" ]; then
        # [user] made in userdb on an immutable image owns these keys, not the
        # image's own UID 1000 account.
        _asf_user=${PRIMARY_USER:-$(first_user)}
        [ -n "$_asf_user" ] || _asf_user=$(toml_get_default user.name pi)
        printf '%s\n' "$_asf_keys" | ssh_add_keys "$_asf_user"
        report_key ssh.authorized_keys applied "fallback"
    fi
    if [ -n "$(toml_array ssh.ssh_import_id)" ]; then
        report_key ssh.ssh_import_id skipped "no network in fallback"
    fi
}
