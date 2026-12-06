#!/bin/sh
# Exercise music-lrc with a fake metaflac that prints the test file's content.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_music-lrc
beets_config=$repo_root/chezmoi/dot_config/beets/config.yaml
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fake_bin=$test_dir/bin
album="$test_dir/Artist/It's \"Quoted\" (2001)"
mkdir -p "$fake_bin" "$album"

fail() {
	printf '%s\n' "$1" >&2
	exit 1
}

# The test double expands its arguments when it runs, not here.
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'for track; do :; done' 'cat "$track"' >"$fake_bin/metaflac"
chmod +x "$fake_bin/metaflac"

run_helper() {
	PATH=$fake_bin:$PATH sh "$helper" "$@"
}

synced="$album/01 - Don't \"Stop\".flac"
plain="$album/02 - Plain.flac"
silent="$album/03 - Instrumental.flac"
printf '%s\n' 'LYRICS=[00:01.00] First "line"' '[00:02.50] Second' >"$synced"
printf '%s\n' 'LYRICS=Only words' 'and more words' >"$plain"
: >"$silent"

run_helper "$test_dir" >"$test_dir/out"
[ "$(cat "$album/01 - Don't \"Stop\".lrc")" = "$(printf '%s\n' '[00:01.00] First "line"' '[00:02.50] Second')" ] ||
	fail 'Synced lyrics must go to a .lrc sidecar without the tag name.'
[ "$(cat "$album/02 - Plain.txt")" = "$(printf '%s\n' 'Only words' 'and more words')" ] ||
	fail 'Plain lyrics must go to a .txt sidecar.'
[ ! -e "$album/02 - Plain.lrc" ] || fail 'Plain lyrics must never become a .lrc sidecar.'
[ ! -e "$album/03 - Instrumental.lrc" ] && [ ! -e "$album/03 - Instrumental.txt" ] ||
	fail 'A track without lyrics must get no sidecar.'

run_helper "$test_dir" >"$test_dir/out"
[ ! -s "$test_dir/out" ] || fail 'A second run must change nothing.'
set -- "$album"/.music-lrc.*
[ ! -e "$1" ] || fail 'No scratch file may be left behind.'

printf '%s\n' 'hand-made' >"$album/02 - Plain.txt"
touch -d '+1 hour' "$album/02 - Plain.txt"
run_helper "$test_dir" >/dev/null 2>"$test_dir/err"
[ "$(cat "$album/02 - Plain.txt")" = hand-made ] || fail 'A newer differing sidecar must be kept.'
grep -q 'kept .*02 - Plain.txt' "$test_dir/err" || fail 'A kept sidecar must be reported.'
run_helper --force "$test_dir" >/dev/null
[ "$(sed -n 1p "$album/02 - Plain.txt")" = 'Only words' ] || fail '--force must replace a newer sidecar.'

upgraded="$album/04 - Upgraded.flac"
printf '%s\n' 'old plain words' >"$album/04 - Upgraded.txt"
printf '%s\n' 'LYRICS=[00:03.00] Now synced' >"$upgraded"
run_helper --track "$upgraded" >"$test_dir/out"
[ -f "$album/04 - Upgraded.lrc" ] && [ ! -e "$album/04 - Upgraded.txt" ] ||
	fail 'Synced lyrics must replace a plain .txt sidecar.'
grep -q 'removed .*04 - Upgraded.txt' "$test_dir/out" || fail 'A removed .txt sidecar must be reported.'

printf '%s\n' 'outdated' >"$album/02 - Plain.txt"
touch -d '-1 hour' "$album/02 - Plain.txt"
run_helper --track "$plain" >/dev/null
[ "$(sed -n 1p "$album/02 - Plain.txt")" = 'Only words' ] || fail 'An older sidecar must follow the track.'

renamed="$album/01 - Renamed \"Again\".flac"
mv "$synced" "$renamed"
run_helper --follow move "$synced" "$renamed"
[ -f "$album/01 - Renamed \"Again\".lrc" ] && [ ! -e "$album/01 - Don't \"Stop\".lrc" ] ||
	fail '--follow move must rename the sidecar with the track.'
copy_dir="$test_dir/Copy"
mkdir -p "$copy_dir"
cp "$plain" "$copy_dir/02 - Plain.flac"
run_helper --follow copy "$plain" "$copy_dir/02 - Plain.flac"
[ -f "$copy_dir/02 - Plain.txt" ] && [ -f "$album/02 - Plain.txt" ] || fail '--follow copy must copy the sidecar.'
printf '%s\n' 'other' >"$copy_dir/02 - Plain.txt"
run_helper --follow move "$plain" "$copy_dir/02 - Plain.flac" 2>/dev/null
[ "$(cat "$copy_dir/02 - Plain.txt")" = other ] && [ -f "$album/02 - Plain.txt" ] ||
	fail '--follow must not overwrite a differing sidecar.'

run_helper "$test_dir/missing" >/dev/null 2>&1 && fail 'A missing folder must fail.'
run_helper --bogus >/dev/null 2>&1 && fail 'An unknown option must fail.'
run_helper --follow rename a b >/dev/null 2>&1 && fail '--follow must only take move or copy.'

for event in after_write item_moved item_copied; do
	grep -A1 -- "- event: $event" "$beets_config" | grep -q 'command: music-lrc ' ||
		fail "beets must run music-lrc on $event."
done

printf '%s\n' 'music-lrc tests passed.'
