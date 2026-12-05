# shellcheck shell=dash
# [ssh]: what apply_ssh hands to the Imager helper.

# _ts_case PASSWORD_AUTH FLAG — apply an [ssh] section with two keys through a
# stand-in imager_custom that records its arguments, and check that the flag and
# each key arrive as separate arguments. Joined into one string, the helper does
# not recognise the flag, writes it into authorized_keys as if it were a key, and
# leaves password authentication as it was.
_ts_case() {
    printf '%s\n' 'config_version = "1.1"' '[ssh]' 'enabled = true' \
        "password_authentication = $1" \
        'authorized_keys = ["ssh-ed25519 AAAA one@host", "ssh-rsa BBBB two@host"]' >"$_ts_cfg"
    : >"$_ts_out"
    (
        # shellcheck source=src/apply/ssh.sh
        . "$RPI_PRESEED_SRCDIR/apply/ssh.sh"
        # shellcheck disable=SC2030  # only this subshell uses the stand-in
        IMAGER_CUSTOM="$_ts_helper"
        TS_ARGS="$_ts_out"; export TS_ARGS
        imager_available() { return 0; }
        toml_parse "$_ts_cfg" && apply_ssh
        toml_cleanup
    ) >/dev/null 2>&1
    assert_eq "$2: the flag and each key are separate arguments" "$(cat "$_ts_out")" "enable_ssh argc=3
arg=$2
arg=ssh-ed25519 AAAA one@host
arg=ssh-rsa BBBB two@host"
}

# _ts_off UNITS — apply the [ssh] enabled = false config in $_ts_cfg in a fresh
# fake root with the ssh flag files in place, where systemctl knows only UNITS.
_ts_off() {
    _ts_units=$1
    _ts_root=$(mktemp -d)
    mkdir -p "$_ts_root/boot/firmware"
    touch "$_ts_root/boot/firmware/ssh" "$_ts_root/boot/firmware/ssh.txt" "$_ts_root/boot/ssh"
    : >"$_ts_out"
    (
        # shellcheck source=src/apply/ssh.sh
        . "$RPI_PRESEED_SRCDIR/apply/ssh.sh"
        RPI_PRESEED_ROOT="$_ts_root"; export RPI_PRESEED_ROOT
        helpers_live() { return 0; }
        imager_available() { return 0; }
        systemctl() { [ "$1" != cat ] || case " $_ts_units " in *" $2 "*) ;; *) return 1 ;; esac; }
        report_run() { printf '%s:' "$1"; shift 2; printf ' %s' "$@"; echo; } >>"$_ts_out"
        report_key() { printf '%s=%s (%s)\n' "$1" "$2" "$3" >>"$_ts_out"; }
        toml_parse "$_ts_cfg" && apply_ssh
        toml_cleanup
    ) >/dev/null 2>&1
}

t_ssh() {
    _ts_dir=$(mktemp -d)
    _ts_cfg="$_ts_dir/rpi-preseed.toml"
    _ts_out="$_ts_dir/args"
    _ts_helper="$_ts_dir/imager_custom"
    # Records its subcommand and the arguments the subcommand receives.
    # shellcheck disable=SC2016  # written out as a script, expanded when it runs
    printf '%s\n' '#!/bin/sh' 'cmd=$1; shift' \
        '{ printf "%s argc=%s\n" "$cmd" "$#"; printf "arg=%s\n" "$@"; } >>"$TS_ARGS"' >"$_ts_helper"
    chmod +x "$_ts_helper"

    _ts_case false --key-only
    _ts_case true --pass-auth

    printf '%s\n' 'config_version = "1.1"' '[ssh]' 'enabled = false' >"$_ts_cfg"
    _ts_off "ssh.service"
    assert_contains "enabled = false stops and disables sshd" "$(cat "$_ts_out")" "ssh.disable: systemctl disable --now ssh.service"
    assert_contains "enabled = false still configures sshd without enabling it" "$(cat "$_ts_out")" "enable_ssh --key-only --disabled"
    assert_eq "enabled = false removes the ssh flag files" "$(find "$_ts_root/boot" -name 'ssh*')" ""
    _ts_off "ssh.socket ssh.service"
    assert_contains "enabled = false stops and disables the socket too" "$(cat "$_ts_out")" "ssh.disable: systemctl disable --now ssh.socket ssh.service"
    _ts_off ""
    assert_contains "enabled = false without ssh.service is skipped" "$(cat "$_ts_out")" "ssh.disable=skipped (no ssh.service)"
    assert_ncontains "enabled = false without ssh.service does not call systemctl disable" "$(cat "$_ts_out")" "systemctl disable"

    rm -rf "$_ts_dir" "$_ts_root"
}
