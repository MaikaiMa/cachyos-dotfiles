#!/bin/sh
# Exercise music-lrc-check with fake ffmpeg and whisper-cli: the fake
# transcription hears every lyric line at a known moment.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_music-lrc-check
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fake_bin=$test_dir/bin
album=$test_dir/Music/Artist/Album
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

# The fake hears line N at 10 + 5N seconds plus the 0.3 s whisper delay.
printf '%s\n' "$lyrics" | awk '
	BEGIN { printf "{\"transcription\":[" }
	{
		for (w = 1; w <= NF; w++) {
			from = int((10.3 + 5 * (NR - 1) + 0.3 * (w - 1)) * 1000)
			if (n++) printf ","
			printf "{\"offsets\":{\"from\":%d,\"to\":%d},\"text\":\" %s\",\"tokens\":[]}", from, from + 300, $w
		}
	}
	END { print "]}" }' >"$test_dir/heard.json"
printf '%s\n' '{"transcription":[{"offsets":{"from":0,"to":1000},"text":" ","tokens":[]}]}' >"$test_dir/silent.json"

# The test doubles expand their arguments when they run, not here.
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'for last; do :; done' ': >"$last"' >"$fake_bin/ffmpeg"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$*" >>"$FAKE_LOG"' \
	'while [ $# -gt 0 ]; do [ "$1" = -of ] && out=$2; shift; done' \
	'cp "$FAKE_JSON" "$out.json"' >"$fake_bin/whisper-cli"
chmod +x "$fake_bin/ffmpeg" "$fake_bin/whisper-cli"

lrc() {
	printf '%s\n' "$lyrics" | awk -v shift="$1" '{ t = 10 + 5 * (NR - 1) + shift; printf "[%02d:%05.2f]%s\n", int(t / 60), t - 60 * int(t / 60), $0 }'
}

run_helper() {
	FAKE_JSON=${FAKE_JSON:-$test_dir/heard.json} FAKE_LOG=$test_dir/whisper.log \
		MUSIC_LRC_CHECK_MODEL=$model PATH=$fake_bin:$PATH sh "$helper" "$@"
}

good="$album/01 - It's \"Good\".flac"
late="$album/02 - Late.flac"
: >"$good"
: >"$late"
lrc 0 >"${good%.flac}.lrc"
lrc 6 >"${late%.flac}.lrc"
: >"$test_dir/Music/.rip-staging/03 - Hidden.flac"
lrc 6 >"$test_dir/Music/.rip-staging/03 - Hidden.lrc"

run_helper "$good" >"$test_dir/out" || fail 'Matching timing must exit 0.'
grep -q '^fits: 01 - It' "$test_dir/out" || fail 'Matching timing must be reported as fits.'
grep -q -- '-dtw small.en -nfa' "$test_dir/whisper.log" ||
	fail 'The small.en model must get its DTW preset with flash attention off.'
if grep -q -- '--prompt' "$test_dir/whisper.log"; then
	fail 'The check must not show whisper the lyrics.'
fi

status=0
run_helper "$late" >"$test_dir/out" || status=$?
[ "$status" -eq 1 ] || fail 'Timing that is 6 s off must exit 1.'
grep -q '^off: 02 - Late.flac: .*median offset -6.0 s' "$test_dir/out" ||
	fail 'An offset must be reported with its size.'

lrc 0 >"$test_dir/candidate.lrc"
run_helper --lrc "$test_dir/candidate.lrc" "$late" >"$test_dir/out" ||
	fail '--lrc must check the given file instead of the sidecar.'

status=0
FAKE_JSON=$test_dir/silent.json run_helper "$good" >"$test_dir/out" || status=$?
[ "$status" -eq 2 ] || fail 'A transcription without words must exit 2.'
grep -q '^unsure: ' "$test_dir/out" || fail 'Too few heard lines must be reported as unsure.'

status=0
run_helper "$test_dir/Music" >"$test_dir/out" || status=$?
[ "$status" -eq 1 ] || fail 'A folder with one bad track must exit 1.'
[ "$(grep -c '^fits: \|^off: ' "$test_dir/out")" -eq 2 ] || fail 'A folder must check every track with a .lrc.'
if grep -q Hidden "$test_dir/out"; then
	fail 'Hidden folders such as .rip-staging must be skipped.'
fi

status=0
run_helper --lrc "$test_dir/candidate.lrc" "$good" "$late" >/dev/null 2>&1 || status=$?
[ "$status" -eq 3 ] || fail '--lrc with two tracks must be a usage error.'

status=0
FAKE_JSON=$test_dir/heard.json FAKE_LOG=$test_dir/whisper.log MUSIC_LRC_CHECK_MODEL=$test_dir/missing.bin \
	PATH=$fake_bin:$PATH sh "$helper" "$good" >/dev/null 2>"$test_dir/err" || status=$?
[ "$status" -eq 3 ] || fail 'A missing model must exit 3.'
grep -q 'no whisper model' "$test_dir/err" || fail 'A missing model must be named.'

printf '%s\n' 'music-lrc-check tests passed.'
