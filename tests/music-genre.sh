#!/bin/sh
# Exercise music-genre with fake beet and curl and the real genre vocabulary.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_music-genre
genres=$repo_root/chezmoi/dot_config/beets/genres
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fake_bin=$test_dir/bin
calls=$test_dir/calls
mkdir -p "$fake_bin"

fail() {
	printf '%s\n' "$1" >&2
	exit 1
}

# The test doubles expand their arguments when they run, not here.
# shellcheck disable=SC2016
{
	printf '%s\n' '#!/bin/sh' \
		'printf "beet %s\n" "$*" >>"$CALLS"' \
		'[ "$1" = ls ] && [ -n "$ALBUMS" ] && printf "%s\n" "$ALBUMS"' \
		'exit 0' >"$fake_bin/beet"
	printf '%s\n' '#!/bin/sh' \
		'printf "curl %s\n" "$*" >>"$CALLS"' \
		'printf "%s\n" "$MB_BODY"' >"$fake_bin/curl"
	printf '%s\n' '#!/bin/sh' 'exit 0' >"$fake_bin/sleep"
}
chmod +x "$fake_bin/beet" "$fake_bin/curl" "$fake_bin/sleep"

tab=$(printf '\t')
blood_red_shoes="7${tab}fed0f505-69b0-4513-9cf6-4e4e889f1502${tab}Blood Red Shoes - Fire Like This${tab}"
mb_body='{"genres":[{"count":1,"name":"alternative rock"},{"count":1,"name":"garage rock"},{"count":1,"name":"grunge"},{"count":1,"name":"indie rock"},{"count":1,"name":"post-punk"},{"count":1,"name":"punk"},{"count":1,"name":"punk rock"},{"count":1,"name":"rock"}]}'

run_helper() {
	: >"$calls"
	MUSIC_GENRE_DIR=$genres PATH=$fake_bin:$PATH CALLS=$calls \
		ALBUMS=${ALBUMS-$blood_red_shoes} MB_BODY=${MB_BODY-$mb_body} \
		sh "$helper" "$@"
}

run_helper --auto 'albumartist:Blood Red Shoes' >"$test_dir/out"
grep -q 'MusicBrainz: alternative rock, garage rock' "$test_dir/out" || fail 'music-genre must show the MusicBrainz genres.'
grep -q '^beet modify -y -a id:7 genres=Rock; Alternative Rock; Indie Rock$' "$calls" ||
	fail 'The suggestion must be the family first, then the two strongest subgenres.'
grep -q 'curl .*/ws/2/release-group/fed0f505-69b0-4513-9cf6-4e4e889f1502?inc=genres&fmt=json' "$calls" ||
	fail 'music-genre must read the release group genres.'

MB_BODY='{"genres":[{"count":3,"name":"nu metal"},{"count":2,"name":"rap metal"},{"count":1,"name":"alternative rock"}]}' \
	run_helper --auto 'albumartist:Linkin Park' >/dev/null
grep -q '^beet modify -y -a id:7 genres=Metal; Nu Metal; Rap Metal$' "$calls" ||
	fail 'Votes must decide the family and the subgenres.'

ALBUMS="${blood_red_shoes}Rock; Indie Rock" MB_BODY='{"genres":[]}' run_helper --auto x >/dev/null
grep -q '^beet modify -y -a id:7 genres=Rock; Indie Rock$' "$calls" ||
	fail 'Without MusicBrainz genres the current genres must be the default.'

MB_BODY='{"genres":[]}' run_helper --auto x >"$test_dir/out"
! grep -q '^beet modify' "$calls" || fail 'Without a suggestion --auto must leave the album alone.'
grep -q 'music-genre id:7' "$test_dir/out" || fail 'Without a suggestion music-genre must say how to set it later.'

# The prompt needs a terminal; script(1) provides one.
if command -v script >/dev/null 2>&1; then
	printf '%s\n' 'Indie Rock' 'rock; britpop' '[rock; indie rock]' |
		MUSIC_GENRE_DIR=$genres PATH=$fake_bin:$PATH CALLS=$calls ALBUMS=$blood_red_shoes MB_BODY=$mb_body \
			script -qec "sh '$helper' x" /dev/null >"$test_dir/out" 2>&1 || true
	grep -q 'Start with a family' "$test_dir/out" || fail 'A subgenre first must be refused.'
	grep -q '"britpop" is not in the vocabulary' "$test_dir/out" || fail 'An unknown genre must be refused.'
	grep -q '^beet modify -y -a id:7 genres=Rock; Indie Rock$' "$calls" ||
		fail 'Typed genres must be stored in vocabulary spelling.'
fi

ALBUMS='' run_helper --auto x >/dev/null 2>&1 && fail 'A query without albums must fail.'
run_helper >/dev/null 2>&1 && fail 'No query must fail.'

printf '%s\n' 'music-genre tests passed.'
