#!/bin/sh
# Exercise music-lrc-align with fake ffmpeg, whisper-cli and beet: the fake
# transcription hears every lyric line at a known moment.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_music-lrc-align
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fake_bin=$test_dir/bin
album="$test_dir/Music/Artist/It's \"Quoted\" (2001)"
cache=$test_dir/cache
model=$test_dir/ggml-small.en.bin
mkdir -p "$fake_bin" "$album" "$test_dir/Music/.rip-staging"
: >"$model"

fail() {
	printf '%s\n' "$1" >&2
	exit 1
}

lyrics='Sorry for the things I said
Walking on a dirty road
Never thought that I would see
All the stars above the sea
Spinning round and round again
Nothing more to say tonight'

# heard.json hears line N at 10 + 5N seconds plus the 0.3 s whisper delay;
# mumble.json hears only the first line.
hear() {
	printf '%s\n' "$lyrics" | awk -v last="$1" '
		BEGIN { printf "{\"transcription\":[" }
		NR <= last {
			for (w = 1; w <= NF; w++) {
				from = int((10.3 + 5 * (NR - 1) + 0.3 * (w - 1)) * 1000)
				if (n++) printf ","
				printf "{\"offsets\":{\"from\":%d,\"to\":%d},\"text\":\" %s\",\"tokens\":[]}", from, from + 300, $w
			}
		}
		END { print "]}" }'
}
hear 6 >"$test_dir/heard.json"
hear 1 >"$test_dir/mumble.json"

# The test doubles expand their arguments when they run, not here.
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'for last; do :; done' \
	'python3 -I -c "import sys, wave; w = wave.open(sys.argv[1], \"wb\"); w.setnchannels(1); w.setsampwidth(1); w.setframerate(1000); w.writeframes(bytes(60000)); w.close()" "$last"' \
	>"$fake_bin/ffmpeg"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$*" >>"$FAKE_LOG"' 'json=$FAKE_FREE' \
	'while [ $# -gt 0 ]; do case $1 in -of) out=$2 ;; --prompt) json=$FAKE_PROMPTED ;; esac; shift; done' \
	'cp "$json" "$out.json"' >"$fake_bin/whisper-cli"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$*" >>"$FAKE_BEET_LOG"' \
	'for arg; do case $arg in path:*) track=${arg#path:} ;; lyrics=*) lyrics=${arg#lyrics=} ;; esac; done' \
	'printf "%s\n" "$lyrics" >"${track%.flac}.lrc"' 'rm -f "${track%.flac}.txt"' >"$fake_bin/beet"
chmod +x "$fake_bin/ffmpeg" "$fake_bin/whisper-cli" "$fake_bin/beet"

run_helper() {
	FAKE_FREE=${FAKE_FREE:-$test_dir/heard.json} FAKE_PROMPTED=${FAKE_PROMPTED:-$test_dir/heard.json} \
		FAKE_LOG=$test_dir/whisper.log FAKE_BEET_LOG=$test_dir/beet.log MUSIC_LRC_ALIGN_CACHE=$cache \
		MUSIC_LRC_CHECK_MODEL=$model PATH=$fake_bin:$PATH sh "$helper" "$@"
}

good="$album/01 - It's \"Good\".flac"
: >"$good"
printf '%s\n' "$lyrics" | sed '3i\
' >"${good%.flac}.txt"
: >"$test_dir/Music/.rip-staging/02 - Hidden.flac"
printf '%s\n' "$lyrics" >"$test_dir/Music/.rip-staging/02 - Hidden.txt"
: >"$test_dir/beet.log"
cached="$cache/Artist/It's \"Quoted\" (2001)/01 - It's \"Good\""

run_helper "$test_dir/Music" >"$test_dir/out" 2>"$test_dir/err" || fail 'A well heard track must exit 0.'
grep -q '^good: 01 - It' "$test_dir/err" || fail 'A well heard track must be reported as good.'
expected=$(printf '%s\n' "$lyrics" | awk '{ printf "[00:%05.2f]%s\n", 10 + 5 * (NR - 1), $0 }')
[ "$(cat "$cached.lrc")" = "$expected" ] || fail 'Each line must get the time it is first heard, without blank lines.'
cmp -s "$cached.txt" "${good%.flac}.txt" || fail 'The plain lyrics must be kept in the cache.'
[ -f "${good%.flac}.txt" ] && [ ! -e "${good%.flac}.lrc" ] || fail 'Without --write the library must not change.'
[ ! -s "$test_dir/beet.log" ] || fail 'Without --write beets must not be called.'
grep -q -- '--prompt Sorry for the things I said .* --carry-initial-prompt' "$test_dir/whisper.log" ||
	fail 'One run must carry the lyrics as a prompt.'
[ "$(grep -c -- '-dtw small.en -nfa' "$test_dir/whisper.log")" -eq 2 ] || fail 'Both runs must use DTW timestamps.'
if [ -e "$cache/Music/.rip-staging" ] || grep -q Hidden "$test_dir/err"; then
	fail 'Hidden folders such as .rip-staging must be skipped.'
fi

status=0
FAKE_FREE=$test_dir/mumble.json FAKE_PROMPTED=$test_dir/mumble.json run_helper --write "$good" \
	>"$test_dir/out" 2>"$test_dir/err" || status=$?
[ "$status" -eq 1 ] || fail 'A barely heard track must exit 1.'
grep -q '^rough: 01 - It.* 1/6 lines heard' "$test_dir/err" || fail 'A barely heard track must be reported as rough.'
grep -q 'kept plain lyrics' "$test_dir/out" || fail 'A rough result must not be written without --force.'
[ ! -s "$test_dir/beet.log" ] || fail 'A rough result must not reach beets.'

run_helper --write "$good" >"$test_dir/out" 2>"$test_dir/err" || fail '--write on a good track must exit 0.'
grep -q 'lyrics_backend=music-lrc-align' "$test_dir/beet.log" || fail 'Written lyrics must name their source.'
[ "$(cat "${good%.flac}.lrc")" = "$expected" ] || fail '--write must store the synced lyrics through beets.'
grep -q 'wrote synced lyrics' "$test_dir/out" || fail 'A written track must be reported.'

printf '%s\n' "$lyrics" >"${good%.flac}.txt"
: >"$test_dir/beet.log"
FAKE_FREE=$test_dir/mumble.json FAKE_PROMPTED=$test_dir/mumble.json run_helper --write --force "$good" \
	>/dev/null 2>&1 || true
[ -s "$test_dir/beet.log" ] || fail '--force must write a rough result too.'

status=0
run_helper --force "$good" >/dev/null 2>&1 || status=$?
[ "$status" -eq 3 ] || fail '--force without --write must be a usage error.'

borrowed=$test_dir/Music/Artist/Borrowed
mkdir -p "$borrowed"
fits=$borrowed/03-fits.flac
late=$borrowed/04-late.flac
: >"$fits"
: >"$late"
lrc() {
	printf '%s\n' "$lyrics" | awk -v shift="$1" '{ t = 10 + 5 * (NR - 1) + shift; printf "[%02d:%05.2f]%s\n", int(t / 60), t - 60 * int(t / 60), $0 }'
}
lrc 0 >"${fits%.flac}.lrc"
{
	printf '%s\n' '[ar: Artist]'
	lrc 6
} >"${late%.flac}.lrc"
cached_borrowed=$cache/Artist/Borrowed

run_helper "$borrowed" >"$test_dir/out" 2>&1 || fail 'A folder with only synced lyrics must exit 0.'
[ ! -e "$cached_borrowed" ] || fail 'Without --retime, synced lyrics must be left alone.'

: >"$test_dir/whisper.log"
run_helper --retime "$borrowed" >"$test_dir/out" 2>&1 || fail '--retime on well heard tracks must exit 0.'
grep -q '^fits: 03-fits.flac' "$test_dir/out" || fail '--retime must check the synced lyrics first.'
grep -q '^off: 04-late.flac' "$test_dir/out" || fail '--retime must report synced lyrics that are off.'
[ "$(grep -c -- '--prompt' "$test_dir/whisper.log")" -eq 1 ] ||
	fail 'Only the track that is off may get the second, prompted run.'
[ ! -e "$cached_borrowed/03-fits.lrc" ] || fail 'Fitting synced lyrics must not be re-timed.'
[ "$(cat "$cached_borrowed/04-late.lrc")" = "$expected" ] ||
	fail 'Re-timed lyrics must keep the words, without tags, at the heard times.'
cmp -s "$cached_borrowed/04-late.old.lrc" "${late%.flac}.lrc" || fail 'The old synced lyrics must be kept in the cache.'
grep -q '^\[00:16.00\]' "${late%.flac}.lrc" || fail 'Without --write the library must not change.'

run_helper --retime --write "$late" >"$test_dir/out" 2>&1 || fail '--retime --write on one track must exit 0.'
[ "$(cat "${late%.flac}.lrc")" = "$expected" ] || fail '--retime --write must store the new timing through beets.'
grep -q 'wrote synced lyrics for 04-late' "$test_dir/out" || fail 'A re-timed track must be reported.'

status=0
run_helper "$fits" >/dev/null 2>&1 || status=$?
[ "$status" -eq 3 ] || fail 'A track with only synced lyrics needs --retime.'

printf '%s\n' 'music-lrc-align tests passed.'
