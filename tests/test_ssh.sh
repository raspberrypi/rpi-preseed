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

    rm -rf "$_ts_dir"
}
