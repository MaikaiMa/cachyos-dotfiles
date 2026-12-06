#!/bin/sh
# Exercise rip-cd with fake whipper, beet and curl commands.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_rip-cd
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fake_bin=$test_dir/bin
calls=$test_dir/calls
home=$test_dir/home
staging=$home/Music/.rip-staging
device=$test_dir/sr0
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
	fake whipper \
		'printf "whipper %s\n" "$*" >>"$CALLS"' \
		'[ "${WHIPPER_STATUS:-0}" -eq 0 ] || exit "$WHIPPER_STATUS"' \
		'mkdir -p "$RIP_CD_STAGING/DiscId1-"' \
		': >"$RIP_CD_STAGING/DiscId1-/01 - One.flac"' \
		'printf "%s\n" "Log creation date: 2026-12-06T14:30:00Z" >"$RIP_CD_STAGING/DiscId1-/Artist - Album.log"' \
		'[ "${WHIPPER_SKIP:-no}" = no ] || { printf "%s\n" "Tracks:" "  2:" "    Filename: $RIP_CD_STAGING/DiscId1-/02 - Two.flac" "    Status: Track not ripped (skipped)" >>"$RIP_CD_STAGING/DiscId1-/Artist - Album.log"; exit 5; }'
	fake beet \
		'printf "beet %s\n" "$*" >>"$CALLS"' \
		'[ "$1" = ls ] && { [ -z "${BEET_LS-}" ] || printf "%s\n" "$BEET_LS"; exit 0; }' \
		'[ "$1" = import ] || exit 0' \
		'[ "${BEET_KEEPS:-no}" = yes ] && exit 0' \
		'for arg; do last=$arg; done' \
		'find "$last" -name "*.flac" -delete'
	fake music-riptag \
		'printf "music-riptag %s\n" "$*" >>"$CALLS"'
	fake rip-repair \
		'printf "rip-repair %s\n" "$*" >>"$CALLS"'
	fake music-genre \
		'printf "music-genre %s\n" "$*" >>"$CALLS"'
	fake music-lrc-align \
		'printf "music-lrc-align %s\n" "$*" >>"$CALLS"' \
		'exit "${ALIGN_STATUS:-0}"'
	fake metaflac \
		'for arg; do case $arg in --export-picture-to=*) [ "${FAKE_COVER:-no}" = no ] || head -c 2048 /dev/zero >"${arg#*=}" ;; esac; done'
	fake magick \
		'printf "magick %s\n" "$*" >>"$CALLS"' \
		'[ "$1" = identify ] && { printf "1500x1500\n"; exit 0; }' \
		'for arg; do last=$arg; done' \
		': >"$last"'
	fake curl \
		'printf "curl %s\n" "$*" >>"$CALLS"' \
		'printf "%s\n" "$CURL_BODY"'
}

reset_home() {
	rm -rf "$home" "$calls"
	mkdir -p "$home/.config/whipper" "$home/.config/beets/genres"
	printf '%s\n' '[drive:x]' 'read_offset = 6' >"$home/.config/whipper/whipper.conf"
	: >"$home/.config/beets/genres/whitelist.txt"
	: >"$home/.config/beets/genres/canonical.yaml"
	: >"$device"
	: >"$calls"
}

run_helper() {
	HOME=$home XDG_CONFIG_HOME=$home/.config XDG_STATE_HOME=$home/.local/state \
		RIP_CD_STAGING=$staging PATH=$fake_bin:$PATH CALLS=$calls \
		sh "$helper" "$@"
}

one_release='{"releases":[{"id":"11111111-2222-3333-4444-555555555555","title":"Album","date":"2001","country":"NL","artist-credit":[{"name":"Artist"}],"media":[{"format":"CD","track-count":12}]}]}'
two_releases='{"releases":[{"id":"11111111-2222-3333-4444-555555555555","title":"Album"},{"id":"66666666-2222-3333-4444-555555555555","title":"Album"}]}'

reset_home
run_helper --device "$device" </dev/null >/dev/null
grep -q "^whipper --eject success cd --device $device rip --unknown --output-directory $staging --track-template %I/%t - %n --disc-template %I/%A - %d --prompt$" "$calls" ||
	fail 'rip-cd must rip into staging with the disc ID templates and let whipper prompt.'
grep -q "^beet import --move $staging/DiscId1-$" "$calls" || fail 'rip-cd must move the rip into the library.'
[ ! -e "$staging" ] || fail 'A fully imported rip must leave no staging folder.'
[ -f "$home/.local/state/rip-cd/logs/Artist - Album (2026-12-06).log" ] ||
	fail 'The whipper log must be archived under its rip date.'
grep -q "^music-riptag $staging/DiscId1-/Artist - Album.log $staging/DiscId1- Artist - Album (2026-12-06).log$" "$calls" ||
	fail 'rip-cd must tag the staged tracks with the rip status.'
[ "$(grep -n '^music-riptag' "$calls" | cut -d: -f1)" -lt "$(grep -n '^beet import' "$calls" | cut -d: -f1)" ] ||
	fail 'rip-cd must tag the rip status before beets moves the files.'

reset_home
BEET_LS='Artist - Album' run_helper --device "$device" </dev/null >/dev/null 2>&1
grep -q '^music-genre added:[0-9T:-]*\.\.$' "$calls" || fail 'rip-cd must set the genres of the imported album.'
grep -q "^beet -c $home/.config/beets/synced-lyrics.yaml lyrics added:[0-9T:-]*\\.\\. ^lyrics::^\\\\\[$" "$calls" ||
	fail 'rip-cd must retry tracks without synced lyrics on lrcmux.'
! grep -q '^music-lrc-align' "$calls" || fail 'An album without lyrics must not be timed.'

reset_home
album=$home/Music/Artist/Album
mkdir -p "$album"
: >"$album/01 - One.flac"
: >"$album/01 - One.txt"
BEET_LS=$album run_helper --device "$device" </dev/null >"$test_dir/out" 2>&1
grep -q "^music-lrc-align --retime --write $album$" "$calls" ||
	fail 'rip-cd must time plain lyrics and re-time badly timed ones from the audio.'
[ "$(grep -n '^music-lrc-align' "$calls" | cut -d: -f1)" -gt "$(grep -n 'synced-lyrics.yaml lyrics' "$calls" | cut -d: -f1)" ] ||
	fail 'rip-cd must time plain lyrics only after the lrcmux retry.'
grep -q 'Checking the lyrics timing of 1 track(s)' "$test_dir/out" || fail 'The timing step must say how many tracks it handles.'

reset_home
mkdir -p "$album"
: >"$album/01 - One.flac"
: >"$album/01 - One.lrc"
BEET_LS=$album run_helper --device "$device" </dev/null >/dev/null 2>&1
grep -q "^music-lrc-align --retime --write $album$" "$calls" ||
	fail 'rip-cd must also check albums that only have synced lyrics.'

reset_home
mkdir -p "$album"
: >"$album/01 - One.flac"
: >"$album/01 - One.txt"
ALIGN_STATUS=1 BEET_LS=$album run_helper --device "$device" </dev/null >"$test_dir/out" 2>&1 ||
	fail 'A rough timing result must not fail the rip.'
grep -q 'rough timing was not written' "$test_dir/out" || fail 'A rough timing result must be reported.'
reset_home
mkdir -p "$album"
: >"$album/01 - One.txt"
ALIGN_STATUS=3 BEET_LS=$album run_helper --device "$device" </dev/null >"$test_dir/out" 2>&1 ||
	fail 'A failing timing step must not fail the rip.'
grep -q "timing the lyrics failed; run: music-lrc-align --retime --write '$album'" "$test_dir/out" ||
	fail 'A failing timing step must say how to retry.'

reset_home
BEET_KEEPS=yes run_helper --device "$device" </dev/null >/dev/null 2>&1 &&
	fail 'A rip that beets did not import must fail.'
[ -f "$staging/DiscId1-/01 - One.flac" ] || fail 'A rip that beets did not import must stay in staging.'
: >"$calls"
run_helper --device "$device" </dev/null >/dev/null 2>&1 &&
	fail 'A finished rip in staging must block the next rip.'
! grep -q '^whipper' "$calls" || fail 'A blocked rip must not start whipper.'
run_helper --resume </dev/null >/dev/null
grep -q "^beet import --move $staging/DiscId1-$" "$calls" || fail '--resume must import the waiting rip.'
[ ! -e "$staging" ] || fail '--resume must clean staging after the import.'

reset_home
run_helper --device "$device" --no-import </dev/null >/dev/null
! grep -q '^beet' "$calls" || fail '--no-import must not run beets.'
mkdir -p "$staging/DiscId2-"
: >"$staging/DiscId2-/01 - Two.flac"
: >"$staging/DiscId2-/Artist - Album (disc 2).log"
run_helper --resume --multi-disc </dev/null >/dev/null
grep -q "^beet import --move --flat $staging$" "$calls" || fail '--multi-disc must import staging as one album.'
run_helper --discard >/dev/null
[ ! -e "$staging" ] || fail '--discard must remove staging.'

reset_home
CURL_BODY=$one_release run_helper --device "$device" --barcode '8 712345 678901' </dev/null >/dev/null 2>&1
grep -q 'curl .*query=barcode:8712345678901&fmt=json' "$calls" || fail '--barcode must query MusicBrainz without spaces.'
grep -q 'rip --unknown .* --release-id 11111111-2222-3333-4444-555555555555$' "$calls" ||
	fail '--barcode must pass the release to whipper.'
grep -q '^beet import --move --search-id 11111111-2222-3333-4444-555555555555 ' "$calls" ||
	fail '--barcode must pass the release to beets.'

reset_home
CURL_BODY=$two_releases run_helper --device "$device" --barcode 8712345678901 </dev/null >/dev/null 2>&1 &&
	fail 'Several releases for one barcode must need a choice.'
! grep -q '^whipper' "$calls" || fail 'An unresolved barcode must not start whipper.'

reset_home
CURL_BODY='{"releases":[]}' run_helper --device "$device" --barcode 8711211700826 </dev/null >/dev/null 2>"$test_dir/err" ||
	fail 'An unknown barcode must not stop the rip.'
grep -q 'knows no release with barcode 8711211700826; continuing without it' "$test_dir/err" ||
	fail 'An unknown barcode must be reported.'
grep -q '^whipper .*rip ' "$calls" || fail 'An unknown barcode must still rip.'
! grep -q -- '--release-id\|--search-id' "$calls" || fail 'An unknown barcode must not pass a release.'

reset_home
WHIPPER_SKIP=yes run_helper --device "$device" --keep-going --max-retries 0 </dev/null >/dev/null 2>"$test_dir/err" &&
	fail 'A rip with skipped tracks must stop before the import.'
grep -q -- 'rip --unknown .* --max-retries 0 --keep-going$' "$calls" ||
	fail '--max-retries and --keep-going must reach whipper.'
grep -q '^  02 - Two.flac$' "$test_dir/err" || fail 'The skipped tracks must be listed.'
grep -q "^  $staging/DiscId1-$" "$test_dir/err" || fail 'The folder for a replacement must be named.'
grep -q '^  rip-cd --repair$' "$test_dir/err" || fail 'Skipped tracks must point to rip-cd --repair.'
run_helper --repair --device "$device" </dev/null >/dev/null
grep -q "^rip-repair --device $device$" "$calls" || fail '--repair must hand the drive to rip-repair.'
! grep -q '^beet import' "$calls" || fail 'A rip with skipped tracks must not be imported.'
[ -f "$staging/DiscId1-/01 - One.flac" ] || fail 'A rip with skipped tracks must stay in staging.'
run_helper --resume </dev/null >/dev/null
grep -q "^beet import --move $staging/DiscId1-$" "$calls" || fail '--resume must import a rip with skipped tracks.'

reset_home
WHIPPER_STATUS=5 run_helper --device "$device" </dev/null >/dev/null 2>&1 &&
	fail 'Without --keep-going, whipper exit 5 must fail.'
run_helper --device "$device" --max-retries x </dev/null >/dev/null 2>&1 && fail '--max-retries must need a number.'
run_helper --resume --keep-going </dev/null >/dev/null 2>&1 && fail '--keep-going must only work when ripping.'

reset_home
run_helper --device "$device" --release https://musicbrainz.org/release/11111111-2222-3333-4444-555555555555 </dev/null >/dev/null
grep -q -- '--release-id 11111111-2222-3333-4444-555555555555$' "$calls" || fail '--release must accept a MusicBrainz URL.'

reset_home
run_helper --release not-an-id </dev/null >/dev/null 2>&1 && fail 'An invalid release ID must fail.'
run_helper --barcode 12ab </dev/null >/dev/null 2>&1 && fail 'A barcode with letters must fail.'

reset_home
WHIPPER_STATUS=1 run_helper --device "$device" </dev/null >/dev/null 2>&1 && fail 'A failed rip must fail.'
! grep -q '^beet' "$calls" || fail 'A failed rip must not be imported.'

reset_home
run_helper --device "$test_dir/missing" </dev/null 2>"$test_dir/err" >/dev/null && fail 'A missing drive must fail.'
grep -q 'is the CD drive connected' "$test_dir/err" || fail 'A missing drive must say so.'

reset_home
: >"$home/.config/whipper/whipper.conf"
run_helper --device "$device" </dev/null 2>"$test_dir/err" >/dev/null && fail 'A missing offset must fail.'
grep -q 'whipper offset find' "$test_dir/err" || fail 'A missing offset must point to whipper offset find.'

reset_home
rm "$home/.config/beets/genres/canonical.yaml"
run_helper --device "$device" </dev/null 2>"$test_dir/err" >/dev/null && fail 'A missing genre tree must fail.'
grep -q 'canonical.yaml is missing' "$test_dir/err" || fail 'A missing genre tree must name the file.'

reset_home
rm "$fake_bin/whipper"
# Only the fakes on PATH, so an installed whipper cannot satisfy the check.
HOME=$home XDG_CONFIG_HOME=$home/.config XDG_STATE_HOME=$home/.local/state \
	RIP_CD_STAGING=$staging PATH=$fake_bin CALLS=$calls \
	/bin/sh "$helper" --device "$device" </dev/null 2>"$test_dir/err" >/dev/null && fail 'A missing whipper must fail.'
grep -q 'whipper is not installed' "$test_dir/err" || fail 'A missing whipper must say so.'

BEET_LS='' run_helper --report >/dev/null 2>&1 && fail '--report on an empty library must fail.'
reset_home
mkdir -p "$home/Album"
BEET_LS="Artist - Album (2001)	$home/Album	NL	Label	CAT1	123	Rock; Indie Rock" run_helper --report 'albumartist:Artist' >"$test_dir/out"
grep -q '^  Release  NL · Label · CAT1 · barcode 123$' "$test_dir/out" || fail '--report must show the release.'
grep -q '^  Genres   Rock; Indie Rock$' "$test_dir/out" || fail '--report must show the genres.'
BEET_LS="Artist - Album (0000)	$home/Album		Label	CAT1	123	Pop; Traditional Pop" run_helper --report 'albumartist:Artist' >"$test_dir/out"
grep -q '^  Release  Label · CAT1 · barcode 123$' "$test_dir/out" ||
	fail '--report must keep the fields in place when the country is empty.'
grep -q '^  Genres   Pop; Traditional Pop$' "$test_dir/out" ||
	fail '--report must keep the genres in place when the country is empty.'
BEET_LS="Artist - Album (2001)	$home/Album	NL	Label	CAT1	123	Rock" run_helper --report >/dev/null
grep -q "^beet ls -a -f \\\$id added-\$" "$calls" || fail '--report without a query must find the last album.'

grep -q '^  Cover    missing; set one with: rip-cd --cover FILE|URL|auto$' "$test_dir/out" ||
	fail '--report must say when an album has no cover.'
: >"$home/Album/01 - One.flac"
FAKE_COVER=yes BEET_LS="Artist - Album (2001)	$home/Album	NL	Label	CAT1	123	Rock	itunes" \
	run_helper --report 'albumartist:Artist' >"$test_dir/out"
grep -q '^  Cover    1500×1500 · 2 KB · Apple Music$' "$test_dir/out" ||
	fail '--report must show the embedded cover with its size and source.'

reset_home
run_helper --cover >/dev/null 2>&1 && fail '--cover without a source must fail.'
mkdir -p "$home/Album"
BEET_LS="$home/Album" run_helper --cover "$test_dir/missing.jpg" album:X >/dev/null 2>&1 &&
	fail '--cover with a missing file must fail.'
: >"$test_dir/new.webp"
BEET_LS="$home/Album" run_helper --cover "$test_dir/new.webp" album:X >/dev/null 2>&1
grep -q "^magick $test_dir/new.webp\[0\] -auto-orient -strip -resize 1500x1500> -quality 90 .*/cover.jpg$" "$calls" ||
	fail '--cover must scale the image to a 1500 px JPEG.'
[ -f "$home/Album/cover.jpg" ] || fail '--cover must put the cover where beets embeds it from.'
grep -q "^beet modify -y -a album:X artpath=$home/Album/cover.jpg art_source=manual$" "$calls" ||
	fail '--cover must point beets at the new cover.'
grep -q '^beet embedart -y album:X$' "$calls" || fail '--cover must embed the new cover.'
BEET_LS="$home/Album" run_helper --cover auto album:X >/dev/null 2>&1 &&
	fail '--cover auto must fail when nothing is found online.'
grep -q '^beet fetchart -f album:X$' "$calls" || fail '--cover auto must fetch the cover again.'
BEET_LS="one
two" run_helper --cover auto album:X >/dev/null 2>&1 && fail '--cover must refuse more than one album.'

run_helper --bogus >/dev/null 2>&1 && fail 'An unknown option must fail.'

printf '%s\n' 'rip-cd tests passed.'
