#!/bin/sh
# Exercise music-sync with a fake rclone.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_music-sync
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fake_bin=$test_dir/bin
calls=$test_dir/calls
library=$test_dir/CD
logs=$test_dir/logs
mkdir -p "$fake_bin" "$library" "$logs"

fail() {
	printf '%s\n' "$1" >&2
	exit 1
}

# The test double expands its arguments when it runs, not here.
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' \
	'printf "rclone %s\n" "$*" >>"$CALLS"' \
	'case $1 in listremotes) printf "%s\n" "${REMOTES-proton:}" ;; esac' >"$fake_bin/rclone"
chmod +x "$fake_bin/rclone"

run_helper() {
	: >"$calls"
	MUSIC_SYNC_SOURCE=$library MUSIC_SYNC_LOGS=$logs PATH=$fake_bin:$PATH CALLS=$calls sh "$helper" "$@"
}

run_helper </dev/null >/dev/null
grep -q "^rclone copy --checksum --exclude .\* --exclude .\*/\*\* --progress $library proton:Music/CD$" "$calls" ||
	fail 'music-sync must copy with checksums to proton:Music/CD.'
! grep -q '^rclone sync' "$calls" || fail 'A plain music-sync must never run rclone sync.'
grep -q "^rclone copy --checksum --progress $logs proton:Music/.riplogs$" "$calls" ||
	fail 'music-sync must copy the rip logs to proton:Music/.riplogs.'

run_helper --dry-run </dev/null >/dev/null
grep -q '^rclone copy .* --dry-run ' "$calls" || fail '--dry-run must pass --dry-run to rclone copy.'
grep -q "^rclone copy --checksum --dry-run $logs proton:Music/.riplogs$" "$calls" ||
	fail '--dry-run must also preview the rip logs.'

run_helper --mirror </dev/null >/dev/null 2>&1 && fail '--mirror without a terminal must refuse.'
! grep -q '^rclone sync' "$calls" || fail 'A refused --mirror must not run rclone sync.'

REMOTES='other:' run_helper </dev/null >/dev/null 2>&1 && fail 'A missing remote must fail.'
! grep -q '^rclone copy' "$calls" || fail 'A missing remote must not copy.'

MUSIC_SYNC_SOURCE=$test_dir/missing PATH=$fake_bin:$PATH CALLS=$calls sh "$helper" </dev/null >/dev/null 2>&1 &&
	fail 'A missing library folder must fail.'

run_helper --delete >/dev/null 2>&1 && fail 'An unknown option must fail.'

printf '%s\n' 'music-sync tests passed.'
