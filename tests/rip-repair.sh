#!/bin/sh
# Exercise rip-repair and rip-vote on a three-track disc whose middle track
# whipper skipped, with fake cd-paranoia and ctdb-cli commands.
set -eu

repo_root=$(
	CDPATH=
	export CDPATH
	cd -- "$(dirname -- "$0")/.."
	pwd
)
helper=$repo_root/chezmoi/dot_local/bin/executable_rip-repair
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT HUP INT TERM

fake_bin=$test_dir/bin
audio=$test_dir/audio
staging=$test_dir/staging
disc=$staging/DiscId1-
calls=$test_dir/calls
mkdir -p "$fake_bin" "$audio"

fail() {
	printf '%s\n' "$1" >&2
	exit 1
}

command -v flac >/dev/null 2>&1 || fail 'flac is needed for the rip-repair tests.'
python3 -c 'import numpy' 2>/dev/null || fail 'python-numpy is needed for the rip-repair tests.'
cp "$repo_root/chezmoi/dot_local/bin/executable_rip-vote" "$fake_bin/rip-vote"
chmod +x "$fake_bin/rip-vote"

# Three tracks of ten sectors (5880 samples) each; good/N.wav is the right
# audio, bad*.wav are reads of track 2 with errors in different places, and
# same.wav has the same error every time.
python3 -I - "$audio" <<'EOF'
import sys, wave
import numpy as np
out = sys.argv[1]
rng = np.random.default_rng(7)
def save(name, data):
    with wave.open(f"{out}/{name}", "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(44100)
        w.writeframes(data.astype("<i2").tobytes())
tracks = [rng.integers(-20000, 20000, (5880, 2)) for _ in range(3)]
for n, data in enumerate(tracks, 1):
    save(f"good{n}.wav", data)
for k, at in enumerate((100, 2000, 4000), 1):
    bad = tracks[1].copy(); bad[at:at + 50] = 0
    save(f"bad{k}.wav", bad)
same = tracks[1].copy(); same[3000:3050] = 0
save("same.wav", same)
save("disc.wav", np.concatenate(tracks))
changed = [t.copy() for t in tracks]; changed[0][10] += 1
save("changed.wav", np.concatenate(changed))
EOF
for n in 1 2 3; do
	flac --silent --force -o "$audio/good$n.flac" "$audio/good$n.wav"
done
expected="$(metaflac --show-md5sum "$audio/good1.flac") $(metaflac --show-md5sum "$audio/good2.flac") $(metaflac --show-md5sum "$audio/good3.flac")"

# The test doubles expand their arguments when they run, not here.
# shellcheck disable=SC2016
{
	printf '%s\n' '#!/bin/sh' \
		'printf "cd-paranoia %s\n" "$*" >>"$CALLS"' \
		'count=$(($(cat "$AUDIO/count" 2>/dev/null || echo 0) + 1)); echo "$count" >"$AUDIO/count"' \
		'for arg; do last=$arg; done' \
		'set -- $READS' \
		'shift $(((count - 1) % $#))' \
		'cp "$AUDIO/$1" "$last"' >"$fake_bin/cd-paranoia"
	printf '%s\n' '#!/bin/sh' \
		'printf "ctdb-cli %s\n" "$*" >>"$CALLS"' \
		'sums=""; for n in 1 2 3; do f=$(ls ./0$n\ -*.flac 2>/dev/null) && sums="$sums $(metaflac --show-md5sum "$f")"; done' \
		'case $1 in' \
		'verify)' \
		'  if [ "${sums# }" = "$EXPECTED" ]; then printf "Confidence: %s\nStatus: verified OK, confidence %s\n" "$CTDB_CONF" "$CTDB_CONF"' \
		'  else printf "Confidence: 1\nStatus: could not be verified\nEntry 1:\n  HasErrors: True, CanRecover: %s\n" "$CTDB_RECOVER"; fi ;;' \
		'repair)' \
		'  [ "$CTDB_RECOVER" = True ] || { echo "Errors detected but cannot be recovered."; exit 1; }' \
		'  cp "$AUDIO/$REPAIRED" "${2%.cue}_repaired.wav"; echo "Repair completed successfully!" ;;' \
		'esac' >"$fake_bin/ctdb-cli"
}
chmod +x "$fake_bin/cd-paranoia" "$fake_bin/ctdb-cli"

reset_disc() {
	rm -rf "$staging" "$audio/count"
	: >"$calls"
	mkdir -p "$disc"
	cp "$audio/good1.flac" "$disc/01 - One.flac"
	cp "$audio/good3.flac" "$disc/03 - Three.flac"
	printf '%s\n' 'FILE "01 - One.flac" WAVE' 'FILE "02 - Two.flac" WAVE' 'FILE "03 - Three.flac" WAVE' >"$disc/Artist - Album.cue"
	cat >"$disc/Artist - Album.log" <<EOF
Log created by: whipper 0.10.0 (internal logger)

Ripping phase information:
  Read offset correction: 6

TOC:
  1:
    Start sector: 0
    End sector: 9

  2:
    Start sector: 10
    End sector: 19

  3:
    Start sector: 20
    End sector: 29

Tracks:
  1:
    Filename: $disc/01 - One.flac
    Status: Copy OK

  2:
    Filename: $disc/02 - Two.flac
    Status: Track not ripped (skipped)

  3:
    Filename: $disc/03 - Three.flac
    Status: Copy OK

Conclusive status report:
  Health status: Some tracks were not ripped (skipped)
EOF
}

run_helper() {
	PATH=$fake_bin:$PATH RIP_CD_STAGING=$staging CALLS=$calls AUDIO=$audio EXPECTED=$expected \
		READS=${READS:-bad1.wav bad2.wav bad3.wav} CTDB_CONF=${CTDB_CONF:-5} \
		CTDB_RECOVER=${CTDB_RECOVER:-False} REPAIRED=${REPAIRED:-disc.wav} \
		sh "$helper" --device /dev/fake "$@"
}

md5() {
	metaflac --show-md5sum "$1"
}

reset_disc
run_helper >"$test_dir/out" 2>&1 || {
	cat "$test_dir/out" >&2
	fail 'Reads with errors in different places must repair the track by majority.'
}
[ "$(grep -c '^cd-paranoia' "$calls")" -eq 3 ] || fail 'rip-repair must read the track three times by default.'
grep -q '^cd-paranoia --sample-offset=6 --force-cdrom-device /dev/fake 2\[00:00:00.00\]-2\[00:00:00.09\] ' "$calls" ||
	fail 'rip-repair must read the sectors whipper used, at the logged offset.'
[ "$(md5 "$disc/02 - Two.flac")" = "$(md5 "$audio/good2.flac")" ] || fail 'The majority must give the right audio.'
[ "$(metaflac --show-tag=RIP_REPAIR "$disc/02 - Two.flac")" = 'RIP_REPAIR=majority of 3 reads, confirmed by CTDB' ] ||
	fail 'A repaired track must say how in RIP_REPAIR.'
! grep -q '^ctdb-cli repair' "$calls" || fail 'A confirmed majority needs no CTDB repair.'
grep -q '^Import with: rip-cd --resume$' "$test_dir/out" || fail 'rip-repair must point to the import.'

reset_disc
READS=same.wav CTDB_RECOVER=True run_helper >"$test_dir/out" 2>&1 || {
	cat "$test_dir/out" >&2
	fail 'A recoverable disc must be repaired from CTDB.'
}
[ "$(md5 "$disc/02 - Two.flac")" = "$(md5 "$audio/good2.flac")" ] || fail 'The CTDB repair must give the right audio.'
[ "$(md5 "$disc/01 - One.flac")" = "$(md5 "$audio/good1.flac")" ] || fail 'The repair must leave read tracks alone.'
[ "$(metaflac --show-tag=RIP_REPAIR "$disc/02 - Two.flac")" = 'RIP_REPAIR=majority of 3 reads, repaired from CTDB parity' ] ||
	fail 'A CTDB repair must say so in RIP_REPAIR.'
[ -z "$(find "$staging" -name '*.wav')" ] || fail 'The repaired disc image must not stay in staging.'

reset_disc
READS=same.wav run_helper >/dev/null 2>"$test_dir/err" && fail 'An unrecoverable disc must fail.'
[ ! -e "$disc/02 - Two.flac" ] || fail 'A failed repair must not leave the track behind.'
grep -q 'CTDB cannot repair this disc' "$test_dir/err" || fail 'An unrecoverable disc must be explained.'

reset_disc
READS=same.wav CTDB_RECOVER=True REPAIRED=changed.wav run_helper >/dev/null 2>"$test_dir/err" &&
	fail 'A repair that changes a read track must fail.'
grep -q 'would change track 1' "$test_dir/err" || fail 'A repair that changes a read track must say which.'
[ ! -e "$disc/02 - Two.flac" ] || fail 'A rejected repair must not leave the track behind.'

reset_disc
CTDB_CONF=1 run_helper >/dev/null 2>&1 && fail 'A match with only one CTDB rip must not count as confirmed.'
[ ! -e "$disc/02 - Two.flac" ] || fail 'An unconfirmed track must not stay behind.'

reset_disc
cp "$audio/good2.flac" "$disc/02 - Two.flac"
run_helper >/dev/null 2>&1 && fail 'A skipped track that already has a file must not be read again.'
[ ! -s "$calls" ] || fail 'rip-repair must check staging before reading the disc.'

reset_disc
run_helper --reads 1 >/dev/null 2>&1 && fail '--reads must need at least two reads.'

printf '%s\n' 'rip-repair tests passed.'
