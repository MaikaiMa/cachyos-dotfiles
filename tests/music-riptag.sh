#!/bin/sh
# Exercise music-riptag on real FLAC files and a log in whipper 0.10's format.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_music-riptag
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fail() {
	printf '%s\n' "$1" >&2
	exit 1
}

command -v flac >/dev/null 2>&1 || fail 'flac is needed for the music-riptag tests.'

album="$test_dir/Music/Artist/Album (2008)"
mkdir -p "$album"

make_flac() {
	head -c 4400 /dev/zero |
		flac --silent --force-raw-format --endian=little --sign=signed \
			--channels=2 --bps=16 --sample-rate=44100 -o "$1" -
	[ -z "$2" ] || metaflac --set-tag="TRACKNUMBER=$2" "$1"
}

tag() {
	metaflac --show-tag="$2" "$1" | sed -n '1s/^[^=]*=//p'
}

make_flac "$album/01 - It's One.flac" 01
make_flac "$album/02 - Two.flac" 2
make_flac "$album/03 - Three.flac" 3
make_flac "$album/04 - Four.flac" ''
make_flac "$album/05 - Five.flac" 5
make_flac "$album/06 - Six.flac" 6
make_flac "$album/07 - Seven.flac" 7
metaflac --set-tag='RIP_REPAIR=majority of 3 reads, confirmed by CTDB' "$album/07 - Seven.flac"

log="$test_dir/Artist - Album.log"
cat >"$log" <<'EOF'
Log created by: whipper 0.10.0 (internal logger)
Log creation date: 2026-12-06T14:30:00Z

Ripping phase information:
  Drive: TSSTcorp CDDVDW SE-208GB (revision TS00)
  Read offset correction: 6

Tracks:
  1:
    Filename: /home/x/Music/.rip-staging/DiscId-/01 - It's One.flac
    Peak level: 0.988
    Test CRC: 6F3A1B2C
    Copy CRC: 6F3A1B2C
    AccurateRip v1:
      Result: Found, exact match
      Confidence: 4
      Local CRC: 11111111
      Remote CRC: 11111111
    AccurateRip v2:
      Result: Found, exact match
      Confidence: 12
      Local CRC: 22222222
      Remote CRC: 22222222
    Status: Copy OK

  2:
    Filename: /home/x/Music/.rip-staging/DiscId-/02 - Two.flac
    AccurateRip v1:
      Result: Found, NO exact match
      Confidence: 9
      Local CRC: 33333333
      Remote CRC: 44444444
    AccurateRip v2: {}
    Status: Copy OK

  3:
    Filename: /home/x/Music/.rip-staging/DiscId-/03 - Three.flac
    AccurateRip v1:
      Result: Track not present in AccurateRip database
    AccurateRip v2:
      Result: Track not present in AccurateRip database
    Status: Copy OK

  4:
    Filename: /home/x/Music/.rip-staging/DiscId-/04 - Four.flac
    AccurateRip v1:
      Result: Found, exact match
      Confidence: 7
      Local CRC: 55555555
      Remote CRC: 55555555
    AccurateRip v2: {}
    Status: Error, CRC mismatch

  6:
    Filename: /home/x/Music/.rip-staging/DiscId-/06 - Six.flac
    Status: Track not ripped (skipped)

  7:
    Filename: /home/x/Music/.rip-staging/DiscId-/07 - Seven.flac
    Status: Track not ripped (skipped)

Conclusive status report:
  AccurateRip summary: Some tracks could not be verified as accurate (3/4 got no match)
  Health status: There were errors
  EOF: End of status report

SHA-256 hash: ABC
EOF

sh "$helper" "$log" "$album" 'Artist - Album (2026-12-06).log' >"$test_dir/out" 2>"$test_dir/err"

one="$album/01 - It's One.flac"
[ "$(tag "$one" RIP_STATUS)" = accurate ] || fail 'An exact match must be accurate.'
[ "$(tag "$one" RIP_CONFIDENCE)" = 12 ] || fail 'The confidence must be the best exact match.'
[ "$(tag "$one" RIP_DATE)" = 2026-12-06 ] || fail 'RIP_DATE must be the rip date.'
[ "$(tag "$one" RIP_LOG)" = 'Artist - Album (2026-12-06).log' ] || fail 'RIP_LOG must name the archived log.'
[ "$(tag "$album/02 - Two.flac" RIP_STATUS)" = 'not verified' ] || fail 'A mismatch must be not verified.'
[ -z "$(tag "$album/02 - Two.flac" RIP_CONFIDENCE)" ] || fail 'An unverified track has no confidence.'
[ "$(tag "$album/03 - Three.flac" RIP_STATUS)" = 'not in accuraterip' ] || fail 'An unknown track must say so.'
[ "$(tag "$album/04 - Four.flac" RIP_STATUS)" = 'copy error' ] ||
	fail 'A CRC mismatch must be a copy error, found by file name without TRACKNUMBER.'
[ -z "$(tag "$album/05 - Five.flac" RIP_STATUS)" ] || fail 'A track missing from the log gets no status.'
[ "$(tag "$album/06 - Six.flac" RIP_STATUS)" = replaced ] ||
	fail 'A file for a track whipper skipped must be marked replaced.'
[ "$(tag "$album/07 - Seven.flac" RIP_STATUS)" = repaired ] ||
	fail 'A skipped track rebuilt by rip-repair must be marked repaired.'
grep -q '05 - Five.flac is not in' "$test_dir/err" || fail 'A track missing from the log must be reported.'
grep -q '^Track 2 (02 - Two.flac): not verified$' "$test_dir/out" || fail 'Unverified tracks must be listed.'
! grep -q '^Track 1 ' "$test_dir/out" || fail 'Accurate tracks must not be listed.'

sh "$helper" "$log" "$album" 'Artist - Album (2026-12-06).log' >/dev/null 2>&1
[ "$(metaflac --show-tag=RIP_STATUS "$one" | grep -c .)" -eq 1 ] || fail 'A second run must not duplicate tags.'

mkdir -p "$test_dir/Music/Old/Album (2001)" "$test_dir/Music/.rip-staging/x"
make_flac "$test_dir/Music/Old/Album (2001)/01 - A.flac" 1
make_flac "$test_dir/Music/Old/Album (2001)/02 - B.flac" 2
make_flac "$test_dir/Music/.rip-staging/x/01 - C.flac" 1
MUSIC_RIPTAG_LIBRARY=$test_dir/Music sh "$helper" --report >"$test_dir/report"
grep -q "^not verified	Artist/Album (2008)/02 - Two.flac$" "$test_dir/report" || fail '--report must list unverified tracks.'
[ "$(grep -c '^no rip status	Old/Album (2001)/$' "$test_dir/report")" -eq 1 ] ||
	fail '--report must list an album without status once.'
! grep -q 'It.s One' "$test_dir/report" || fail '--report must skip accurate tracks.'
! grep -q 'rip-staging' "$test_dir/report" || fail '--report must skip hidden folders.'

sh "$helper" >/dev/null 2>&1 && fail 'No arguments must fail.'
sh "$helper" "$test_dir/missing.log" "$album" >/dev/null 2>&1 && fail 'A missing log must fail.'

printf '%s\n' 'music-riptag tests passed.'
