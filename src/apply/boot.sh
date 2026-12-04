# shellcheck shell=dash
# rpi-preseed applier — [boot]: append lines to config.txt / cmdline.txt.

apply_boot() {
    _ab_cfg=$(target_path /boot/firmware/config.txt)
    [ -f "$_ab_cfg" ] || [ -d "$(dirname "$_ab_cfg")" ] || _ab_cfg=$(target_path /boot/config.txt)

    if toml_present boot.config_txt && writable_or_skip boot.config_txt "$_ab_cfg"; then
        ensure_dir "$(dirname "$_ab_cfg")" 755
        toml_array boot.config_txt | while IFS= read -r _ab_line; do
            [ -n "$_ab_line" ] || continue
            [ -f "$_ab_cfg" ] && grep -qxF "$_ab_line" "$_ab_cfg" 2>/dev/null && continue
            printf '%s\n' "$_ab_line" >>"$_ab_cfg"
        done
        report_key boot.config_txt applied
    fi

    if toml_present boot.cmdline_txt; then
        _ab_add=$(toml_get boot.cmdline_txt)
        if [ -n "$_ab_add" ]; then
            _ab_cmd=$(target_path /boot/firmware/cmdline.txt)
            [ -f "$_ab_cmd" ] || _ab_cmd=$(target_path /boot/cmdline.txt)
            writable_or_skip boot.cmdline_txt "$_ab_cmd" || return 0
            # cmdline.txt is a single line; append the words it lacks.
            _ab_old=$(cat "$_ab_cmd" 2>/dev/null)
            _ab_cur=$_ab_old
            set -f
            for _ab_w in $_ab_add; do
                case " $_ab_cur " in
                    *" $_ab_w "*) ;;
                    *) _ab_cur="${_ab_cur:+$_ab_cur }$_ab_w" ;;
                esac
            done
            set +f
            [ "$_ab_cur" = "$_ab_old" ] || printf '%s\n' "$_ab_cur" | atomic_write "$_ab_cmd"
            report_key boot.cmdline_txt applied
        fi
    fi
    return 0
}
