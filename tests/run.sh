#!/bin/sh
# rpi-preseed test harness (POSIX sh). Runs unit + integration tests.

REPO=$(cd -- "$(dirname -- "$0")/.." && pwd)
# Overridable, so the suite can be pointed at an installed tree as well as
# the source tree.
: "${RPI_PRESEED_SRCDIR:=$REPO/src}"
: "${RPI_PRESEED_SCHEMA:=$REPO/schema/rpi-preseed.schema}"
: "${RPI_PRESEED_PATHS:=$REPO/schema/paths}"
export RPI_PRESEED_SRCDIR RPI_PRESEED_SCHEMA RPI_PRESEED_PATHS
export RPI_PRESEED_BASEDIR="$RPI_PRESEED_SRCDIR"

SCRATCH=$(mktemp -d)
export RPI_PRESEED_STATE_DIR="$SCRATCH/state"
export RPI_PRESEED_BOOT_DIR="$SCRATCH/boot"
trap 'rm -rf "$SCRATCH"' EXIT

# Source libraries for unit tests.
# shellcheck source=src/lib/common.sh
. "$RPI_PRESEED_SRCDIR/lib/common.sh"
# shellcheck source=src/lib/toml.sh
. "$RPI_PRESEED_SRCDIR/lib/toml.sh"
# shellcheck source=src/lib/validate.sh
. "$RPI_PRESEED_SRCDIR/lib/validate.sh"
# shellcheck source=src/lib/redact.sh
. "$RPI_PRESEED_SRCDIR/lib/redact.sh"
# shellcheck source=src/lib/log.sh
. "$RPI_PRESEED_SRCDIR/lib/log.sh"

TESTS=0
FAILS=0
ok() { TESTS=$((TESTS + 1)); printf 'ok   - %s\n' "$1"; }
no() { TESTS=$((TESTS + 1)); FAILS=$((FAILS + 1)); printf 'FAIL - %s\n' "$1"; }
assert_eq()        { if [ "$2" = "$3" ]; then ok "$1"; else no "$1 (want [$3] got [$2])"; fi; }
assert_contains()  { if printf '%s' "$2" | grep -qF -- "$3"; then ok "$1"; else no "$1 (missing [$3])"; fi; }
assert_ncontains() { if printf '%s' "$2" | grep -qF -- "$3"; then no "$1 (unexpectedly found [$3])"; else ok "$1"; fi; }
assert_ok()        { if ( eval "$2" ) >/dev/null 2>&1; then ok "$1"; else no "$1 (cmd failed: $2)"; fi; }
assert_fail()      { if ( eval "$2" ) >/dev/null 2>&1; then no "$1 (cmd unexpectedly ok: $2)"; else ok "$1"; fi; }
assert_file()      { if [ -f "$2" ]; then ok "$1"; else no "$1 (no file: $2)"; fi; }

# shellcheck source=tests/test_toml.sh
. "$REPO/tests/test_toml.sh"
# shellcheck source=tests/test_validate.sh
. "$REPO/tests/test_validate.sh"
# shellcheck source=tests/test_redact.sh
. "$REPO/tests/test_redact.sh"
# shellcheck source=tests/test_hash.sh
. "$REPO/tests/test_hash.sh"
# shellcheck source=tests/test_ownership.sh
. "$REPO/tests/test_ownership.sh"
# shellcheck source=tests/test_modes.sh
. "$REPO/tests/test_modes.sh"
# shellcheck source=tests/test_ssh.sh
. "$REPO/tests/test_ssh.sh"
# shellcheck source=tests/test_integration.sh
. "$REPO/tests/test_integration.sh"
# shellcheck source=tests/test_paths.sh
. "$REPO/tests/test_paths.sh"

echo "== toml =="        ; t_toml
echo "== validate =="    ; t_validate
echo "== redact =="      ; t_redact
echo "== hash =="        ; t_hash
echo "== ownership =="   ; t_ownership
echo "== home files ==" ; t_home_artefacts
echo "== modes =="        ; t_modes
echo "== written files ==" ; t_written_modes
echo "== connect device token ==" ; t_connect_device_token
echo "== ssh ==" ; t_ssh
echo "== integration ==" ; t_integration
echo "== slot state ==" ; t_slot_state
echo "== rota etc ==" ; t_rota_etc
echo "== retry cap ==" ; t_retry_cap
echo "== available ==" ; t_available
echo "== paths ==" ; t_paths

echo "-------------------------------------"
printf '%d tests, %d failures\n' "$TESTS" "$FAILS"
[ "$FAILS" -eq 0 ]
