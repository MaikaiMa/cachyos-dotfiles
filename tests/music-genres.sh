#!/bin/sh
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
script=$repo_root/scripts/music-genres.sh

for tool in flac metaflac; do
	if ! command -v "$tool" >/dev/null 2>&1; then
		printf 'Missing required test tool: %s\n' "$tool" >&2
		exit 1
	fi
done

test_root=$(mktemp -d)
trap 'rm -rf "$test_root"' EXIT HUP INT TERM
library=$test_root/library
table=$test_root/table.md

fail() {
	printf 'music-genres test: %s\n' "$*" >&2
	exit 1
}

make_track() {
	mkdir -p "$(dirname -- "$1")"
	head -c 4410 /dev/zero |
		flac --silent --force-raw-format --endian=little --sign=signed \
			--channels=1 --bps=16 --sample-rate=44100 -o "$1" -
	metaflac --set-tag="GENRE=$2" -- "$1"
}

genres_of() {
	metaflac --show-tag=GENRE -- "$1" | sed 's/^[^=]*=//' | paste -sd'|' -
}

write_table() {
	{
		printf '%s\n' '# Albums' '' '<!-- album-genres:start -->'
		printf '%s\n' '| Album | Current | Proposed | Note |' '| --- | --- | --- | --- |'
		printf '%s\n' "$@"
		printf '%s\n' '<!-- album-genres:end -->'
	} >"$table"
}

make_track "$library/Band/First (2001)/01 - One.flac" 'Rock; Punkpop; Emo'
make_track "$library/Band/First (2001)/02 - Two.flac" 'Rock; Punkpop; Emo'
make_track "$library/Band/Done (2002)/01 - One.flac" 'Rock'
make_track "$library/Other/Unlisted (2003)/01 - One.flac" 'Pop'

write_table \
	"| Band/First (2001) | Rock; Punkpop; Emo | Punk; Pop Punk; Emo | |" \
	'| Band/Done (2002) | Rock | Rock | |' \
	"| Band/Missing (2004) | Pop | Pop; Synth-Pop | |"

output=$("$script" --table "$table" "$library")
printf '%s\n' "$output" | grep -Fq 'change    Band/First (2001) (2 tracks)' ||
	fail "dry run does not report the change: $output"
printf '%s\n' "$output" | grep -Fq '[Rock; Punkpop; Emo] -> [Punk|Pop Punk|Emo]' ||
	fail "dry run does not show old and new genres: $output"
printf '%s\n' "$output" | grep -Fq 'missing   Band/Missing (2004)' ||
	fail "dry run does not report a missing album: $output"
printf '%s\n' "$output" | grep -Fq 'no row    Other/Unlisted (2003)' ||
	fail "dry run does not report an album without a row: $output"
printf '%s\n' "$output" | grep -Fq 'would change 2 files, 1 already right' ||
	fail "dry run summary is wrong: $output"
[ "$(genres_of "$library/Band/First (2001)/01 - One.flac")" = 'Rock; Punkpop; Emo' ] ||
	fail 'dry run changed a file'

"$script" --apply --table "$table" "$library" >/dev/null
for track in "$library/Band/First (2001)"/*.flac; do
	[ "$(genres_of "$track")" = 'Punk|Pop Punk|Emo' ] ||
		fail "apply did not write separate GENRE fields to $track"
done
[ "$(genres_of "$library/Other/Unlisted (2003)/01 - One.flac")" = 'Pop' ] ||
	fail 'apply touched an album without a row'

output=$("$script" --table "$table" "$library")
printf '%s\n' "$output" | grep -Fq 'would change 0 files, 3 already right' ||
	fail "second run is not idempotent: $output"

output=$("$script" --table "$table" --album 'Band/Done (2002)' "$library")
printf '%s\n' "$output" | grep -Fq 'would change 0 files, 1 already right, 0 listed' ||
	fail "--album did not limit the run to one row: $output"
printf '%s\n' "$output" | grep -q 'no row' && fail "--album still lists other albums: $output"

expect_refusal() {
	reason=$1
	shift
	write_table "$@"
	if "$script" --table "$table" "$library" >/dev/null 2>"$test_root/err"; then
		fail "accepted a table with $reason"
	fi
}

expect_refusal 'an unknown genre' '| Band/Done (2002) | Rock | Rock; Punkpop | |'
expect_refusal 'four genres' '| Band/Done (2002) | Rock | Rock; Pop Rock; Hard Rock; Indie Rock | |'
expect_refusal 'a subgenre first' '| Band/Done (2002) | Rock | Pop Punk; Punk | |'
expect_refusal 'two families' '| Band/Done (2002) | Rock | Rock; Metal | |'

"$script" --table "$repo_root/docs/music-genres.md" "$test_root/empty-library" \
	>/dev/null 2>&1 && fail 'accepted a missing library'
mkdir -p "$test_root/empty-library"
"$script" "$test_root/empty-library" >"$test_root/real-table" ||
	fail 'the album table in docs/music-genres.md does not pass the rules'
grep -Fq 'would change 0 files, 0 already right, 60 listed albums missing' \
	"$test_root/real-table" || fail "docs table is not 60 albums: $(tail -1 "$test_root/real-table")"

printf '%s\n' 'music-genres tests passed.'
