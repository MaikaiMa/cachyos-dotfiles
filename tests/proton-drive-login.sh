#!/bin/sh
# Exercise proton-drive-login with fake systemd, journal, notification,
# network, terminal and rclone commands.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_proton-drive-login
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fake_bin=$test_dir/bin
calls=$test_dir/calls
mkdir -p "$fake_bin"

fail() {
	printf '%s\n' "$1" >&2
	exit 1
}

fake() {
	name=$1
	shift
	printf '%s\n' '#!/bin/sh' "$@" >"$fake_bin/$name"
	chmod +x "$fake_bin/$name"
}

# The test doubles expand their arguments when they run, not here.
# shellcheck disable=SC2016
{
	fake systemctl \
		'printf "systemctl %s\n" "$*" >>"$CALLS"' \
		'case "$*" in *InvocationID*) printf "inv-1\n" ;; esac' \
		'case "$*" in *" start "*proton-drive-mount.service) exit "${START_STATUS:-0}" ;; esac'
	fake journalctl \
		'case "$*" in *_SYSTEMD_INVOCATION_ID=inv-1*) printf "%s\n" "$FAILURE_LOG" ;; esac'
	fake notify-send \
		'printf "notify-send %s\n" "$*" >>"$CALLS"' \
		'printf "%s\n" "${NOTIFY_CHOICE-}"'
	fake nm-online 'exit "${NM_ONLINE_STATUS:-0}"'
	fake gdbus 'exit 0'
	fake ghostty 'printf "ghostty %s\n" "$*" >>"$CALLS"'
	fake rclone \
		'printf "rclone %s 2fa=%s\n" "$*" "${RCLONE_CONFIG_PROTON_2FA-}" >>"$CALLS"' \
		'exit "${RCLONE_STATUS:-0}"'
	fake sleep 'exit 0'
}

run_helper() {
	: >"$calls"
	PATH=$fake_bin:$PATH CALLS=$calls sh "$helper" "$@"
}

twofa_log='ERROR : proton drive root link ID '"''"': 422 POST https://drive-api.proton.me/auth/v4/2fa: Incorrect login credentials. Please try again. (Code=8002, Status=422)'
password_log='ERROR : 422 POST https://drive-api.proton.me/auth/v4: Incorrect login credentials. Please try again. (Code=8002, Status=422)'
other_log='ERROR : something broke at Proton'

FAILURE_LOG=$twofa_log NOTIFY_CHOICE=login run_helper --on-failure
grep -q 'notify-send .*--action=login=Enter code.*Proton Drive needs a 2FA code' "$calls" ||
	fail 'A 2FA failure must offer the code prompt.'
grep -q "ghostty --class=dev.dotfiles.ProtonDriveLogin --title=Proton Drive login -e $helper" "$calls" ||
	fail 'Clicking the 2FA notification must open the prompt in its own Ghostty class.'

FAILURE_LOG=$twofa_log NOTIFY_CHOICE='' run_helper --on-failure
! grep -q '^ghostty' "$calls" || fail 'A dismissed notification must not open the prompt.'

FAILURE_LOG=$password_log run_helper --on-failure
grep -q 'notify-send .*rejected the password' "$calls" ||
	fail 'A rejected password must say so.'
! grep -q -e '^ghostty' -e '--action' "$calls" ||
	fail 'A rejected password has no 2FA prompt or retry to offer.'

FAILURE_LOG=$other_log NM_ONLINE_STATUS=1 NOTIFY_CHOICE=retry run_helper --on-failure
grep -q 'notify-send .*no network connection' "$calls" ||
	fail 'An offline failure must say there was no network.'
grep -q 'systemctl --user reset-failed proton-drive-mount.service' "$calls" ||
	fail 'Retry must reset the failed mount.'
grep -q 'systemctl --user start --no-block proton-drive-mount.service' "$calls" ||
	fail 'Retry must start the mount without blocking.'

FAILURE_LOG=$other_log NOTIFY_CHOICE='' run_helper --on-failure
grep -q 'notify-send .*something broke at Proton' "$calls" ||
	fail 'Another failure must show the last error line.'
! grep -q 'start --no-block' "$calls" || fail 'A dismissed notification must not retry.'

printf 'abc\n123456\n' | run_helper >/dev/null
grep -q 'rclone lsd proton: 2fa=123456' "$calls" ||
	fail 'The prompt must pass a six-digit code to rclone through the environment.'
[ "$(grep -c '^rclone' "$calls")" -eq 1 ] || fail 'An invalid code must not reach rclone.'
grep -q 'systemctl --user start proton-drive-mount.service' "$calls" ||
	fail 'A successful login must start the mount.'

if printf '111111\n222222\n333333\n\n' | RCLONE_STATUS=1 run_helper >/dev/null; then
	fail 'Three rejected codes must end the prompt with a failure.'
fi
[ "$(grep -c '^rclone' "$calls")" -eq 3 ] || fail 'The prompt must allow three codes.'
! grep -q 'start proton-drive-mount' "$calls" || fail 'Rejected codes must not start the mount.'

if printf '123456\n\n' | START_STATUS=1 run_helper >/dev/null; then
	fail 'A mount that does not start must end the prompt with a failure.'
fi

if run_helper --bogus 2>/dev/null; then
	fail 'An unknown option must fail.'
fi

printf '%s\n' 'proton-drive-login tests passed.'
