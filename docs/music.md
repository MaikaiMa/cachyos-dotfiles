# Music CDs

CDs are ripped and tagged in the terminal: whipper rips, beets tags and files
the result into `~/Music`, and `music-sync` copies the library to Proton
Drive at `proton:Music/CD`. `~/Music` holds only this library; the `CD/` and
`FLAC/` folders exist only on Drive, and rips never go to
`proton:Music/FLAC`. See
[ADR-0034](adr/ADR-0034-rip-cds-with-whipper-and-beets-into-a-local-library-synced-to-proton-drive.md)
for why.

| Piece | Where |
| --- | --- |
| Library | `~/Music/Artist/Album (Year)/NN - Title.flac`, cover embedded |
| beets configuration | `chezmoi/dot_config/beets/config.yaml` |
| Genre whitelist and tree | `~/.config/beets/genres/` (see [Genres](#genres)) |
| beets database | `~/.config/beets/library.db`, machine-local |
| Rip staging | `~/Music/.rip-staging`, empty between CDs |
| whipper rip logs | `~/.local/state/rip-cd/logs/`, copied to `proton:Music/.riplogs` |
| beets import log | `~/Music/.beets-import.log` |

Each imported album gets MusicBrainz tags, a JPEG cover inside the files (see
[Covers](#covers)), synced lyrics embedded in the files and written next to each
track as a sidecar (see [Lyrics sidecars](#lyrics-sidecars)), up to three
genres you confirm (see [Genres](#genres)), its rip status (see
[Rip status](#rip-status)), and ReplayGain tags.

## One-time drive setup

Connect the USB drive and insert a well-known pressed CD (not a CD-R): the
offset search compares the rip with AccurateRip, which only knows common
releases. List the drive, then let whipper measure it:

```fish
whipper drive list
```

```fish
whipper drive analyze
```

```fish
whipper offset find
```

`drive analyze` records whether the drive caches audio, and `offset find`
records its read offset. Both are stored per drive model in
`~/.config/whipper/whipper.conf`. That file is machine-specific and not
managed by the dotfiles; whipper rewrites it itself. A different drive needs
these steps again. `rip-cd` refuses to rip until the offset is set.

## Ripping a CD

Insert the CD and run:

```fish
rip-cd
```

`rip-cd` checks that whipper and beets are installed, that a drive is
present, that its offset is set, and that the genre files exist. Then it:

1. rips the disc with whipper into `~/Music/.rip-staging/<disc id>/`,
   verifying every track against AccurateRip, and ejects it;
2. writes each track's AccurateRip result into its tags with `music-riptag`
   and lists any track that is not verified (see [Rip status](#rip-status));
3. runs `beet import --move` on the rip, which looks up the release,
   renames the files into `~/Music`, and adds cover, lyrics from LRCLIB and
   ReplayGain;
4. archives whipper's log as `Artist - Album (YYYY-MM-DD).log` and removes
   the staging folder once beets has taken every track;
5. suggests genres with `music-genre` and sets them once you press Enter
   (see [Genres](#genres));
6. asks lrcmux for synced lyrics for every track that got only plain or no
   lyrics from LRCLIB: beets stops at the first source with any lyrics, so a
   plain LRCLIB entry would otherwise hide a synced one elsewhere;
7. checks the lyrics against the audio with `music-lrc-align --retime`
   (see [Making synced lyrics from plain ones](#making-synced-lyrics-from-plain-ones)):
   plain lyrics that are left get their timing from the audio, and synced
   lyrics that were timed against another recording are re-timed, about 30
   seconds per track that needs it; only results rated good are written,
   rough ones stay as they were and wait in `~/.cache/music-lrc-align` for
   review;
8. prints a short report per album: folder, release (country, label,
   catalogue number, barcode), rip status, genres, lyrics and the cover:
   its size, its source and, with `chafa` in Ghostty, the image itself.

Show that report again for the last imported album:

```fish
rip-cd --report
```

or for any album with a beets query:

```fish
rip-cd --report 'albumartist:Blood Red Shoes'
```

When several MusicBrainz releases share the disc's table of contents,
whipper lists them with barcode and catalogue number and asks which one to
use; compare with the CD case and enter the release ID it shows. beets then
only asks when its own match is not strong.

If a rip fails halfway, run `rip-cd` again with the same disc: whipper
verifies the tracks that are already there and rips the rest. A finished rip
that was not imported blocks the next one until it is imported or dropped:

```fish
rip-cd --resume
```

```fish
rip-cd --discard
```

### Multi-disc releases

Rip every disc without importing, then import them together as one album:

```fish
rip-cd --no-import
```

```fish
rip-cd --resume --multi-disc
```

Only stage discs of one release at a time; `--multi-disc` imports all of
staging as a single album.

### Damaged discs

whipper reads every track twice and tries a track up to five times before
it gives up, and then `rip-cd` stops. Clean the disc first: a soft cloth,
water or a drop of washing-up liquid, wiping straight from the centre
outward. A scratch on the label side has damaged the data layer itself;
cleaning and polishing cannot bring that back, but a repair often can.
When a scratch still stops the rip, rip the rest of the disc and skip the
tracks that cannot be read:

```fish
rip-cd --keep-going
```

`rip-cd` lists the tracks it could not read and stops before the import.
Leave the disc in the drive and repair them:

```fish
rip-cd --repair
```

`rip-cd --repair` runs `rip-repair`, which:

1. reads each skipped track three more times with `cd-paranoia` (whipper's
   read engine), at the drive offset and sector range whipper used;
2. keeps, per sample, the value most reads agree on: a scratch gives
   different wrong samples on each read, the right ones come back the same;
3. checks the whole disc against the
   [CUETools database](http://cue.tools/wiki/CUETools_Database) (CTDB) with
   `ctdb-cli`. CTDB stores, besides a checksum, a little parity data per
   disc, enough to rebuild a rip with clicks and short dropouts bit for bit,
   but not seconds of damage. When the disc differs, `rip-repair` repairs it
   from that parity and checks that every track whipper read stays exactly
   the same.

A track is only kept when CTDB confirms the whole disc with at least two
other rips; a single matching rip may be an earlier, damaged rip of this very
disc. The track gets a `RIP_REPAIR` tag that says how, and the rip status
`repaired` on import:

```fish
rip-cd --resume
```

When CTDB cannot repair it, more reads narrow the damage down, and another
drive sometimes reads a scratch better:

```fish
rip-repair --reads 7
```

`--max-retries 0` lets whipper itself try a track without limit (this can
take long). As a last resort, fill a gap with the same track from an earlier
rip of this album, for example the copy on Proton Drive, under the name
`rip-cd` lists, in the staging folder it names. Its rip status becomes
`replaced`; without any file the album is imported with the gap.

```fish
rclone copyto 'proton:Music/CD/Artist/Album (1992)/06 - Title.flac' ~/Music/.rip-staging/DiscId-/'06 - Title.flac'
```

An earlier rip can look complete and still be damaged: EAC writes its best
guess for sectors it cannot read and only notes "suspicious position" in its
log, where whipper writes nothing. Two rips of the same disc are identical
when their audio checksums match, whatever their tags; compare the tracks
both rips have before trusting the earlier one:

```fish
metaflac --show-md5sum ~/Music/.rip-staging/DiscId-/'01 - Title.flac'
```

## Fixing a wrong or missing match with the barcode

The barcode under the CD case is the most reliable way to name the right
release. Pass it when ripping, with or without spaces:

```fish
rip-cd --barcode 8712345678901
```

`rip-cd` looks the barcode up in MusicBrainz, asks which release to use when
several share it, and passes that release to whipper and to beets. When
MusicBrainz does not know the barcode, which happens with Dutch pressings
(barcodes starting with 871), `rip-cd` says so and rips anyway: pick the
release at the beets prompt with `I`, as described below. A rip
that is already waiting in staging can be matched the same way:

```fish
rip-cd --resume --barcode 8712345678901
```

A MusicBrainz release URL or ID works too, for example from a search by
catalogue number on musicbrainz.org:

```fish
rip-cd --resume --release https://musicbrainz.org/release/11111111-2222-3333-4444-555555555555
```

At the beets prompt itself, `E` (Enter search) only searches by artist and
album name, so it cannot use a barcode. Use `I` (enter Id) instead: find the
release by barcode on musicbrainz.org (search for `barcode:8712345678901`
with the release type and advanced query syntax), and paste the release URL
or ID at the prompt. `S` skips the album, which leaves it in staging for a
later `rip-cd --resume --barcode`.

A disc that MusicBrainz does not know at all is still ripped, without tags;
add the release to MusicBrainz first, or tag it by hand with `U` (use as-is)
and `beet modify`.

## Covers

beets takes the cover from the Cover Art Archive first, then Apple Music,
Amazon and AlbumArt.org. The Cover Art Archive belongs to MusicBrainz and
holds images of exactly the matched release, or of another edition of the
same album; they are uploaded by users, so quality varies from a clean
master to a faded sleeve scan. Apple serves the label's master artwork, but
when Apple lacks the album, beets takes Apple's first search hit, which is
another album (an obscure Dutch debut got a single's cover), so Apple only
comes in when the archive has nothing. The
cover is scaled to at most 1500 px, saved as JPEG at quality 90 (about
400-600 KB) and embedded in every track; no image file stays in the folder.
Apple delivers 1200 px through beets: its highest-resolution address,
which beets' `high_resolution` option uses, answers with an error.

The report shows each cover. When it is wrong or poor, replace it on the
last imported album with an image file or URL; it is scaled and converted
the same way, WebP and PNG included:

```fish
rip-cd --cover ~/Downloads/front.png
```

or fetch it again from the sources above, or replace it on another album:

```fish
rip-cd --cover auto 'albumartist:Blood Red Shoes'
```

A poor scan is worth replacing with Apple's artwork when Apple has the
album. For a larger Apple cover, open the album on music.apple.com, copy the
image address of the artwork and replace the size at its end, such as
`600x600bb.webp`, with `3000x3000bb.jpg`; Apple serves the original up to
that size.

## Checking plain lyrics with Claude

When a track still has only plain lyrics (a `.txt` sidecar), ask Claude Code
for a second look with the `check-lyrics` skill, deployed to
`~/.claude/skills/check-lyrics/`. Run `/check-lyrics` in any Claude session,
optionally with a beets query such as `albumartist:Blood Red Shoes`. It
searches LRCLIB and lrcmux again with title and artist variants, checks each
candidate against the track length and the plain words, and shows what it
found. Every candidate must also pass `music-lrc-check` (below), which
rejects lyrics timed against another recording of the song. Nothing changes
until you approve a candidate; it then writes the lyrics through
`beet modify`, so the tag, the database and the `.lrc` stay in step. When
nothing exists anywhere, it offers to time the plain lyrics from the audio
with `music-lrc-align` (below).

## Checking lyrics timing

Synced lyrics on LRCLIB are often timed against another release: a live
take, a radio edit, a compilation with a longer intro. Their last timestamp
can still fall inside the track, so a length check does not catch them.
`music-lrc-check` listens instead: whisper-cpp transcribes the track without
seeing the lyrics, and every LRC line is matched to the moment its words are
heard. It reports `fits` (exit 0), `off` with the median offset and any drift
(exit 1), or `unsure` when whisper heard too few lines (exit 2).

```fish
music-lrc-check ~/Music/Artist/Album/'01 - Track.flac'
music-lrc-check --lrc candidate.lrc ~/Music/Artist/Album/'01 - Track.flac'
music-lrc-check -v ~/Music/Artist
```

A folder checks every track below it that has a `.lrc` sidecar; `-v` prints
the offset of each line. A track takes about 5 seconds on the Radeon GPU
through `ggml-vulkan`, which whisper-cpp picks up by itself, or about 15
seconds on 8 CPU threads (`MUSIC_LRC_CHECK_THREADS`). Without `-sns` whisper
hears rock vocals as "(singing in foreign language)", and its word timestamps
only come from DTW with flash attention off; the helper sets both.

The helper needs `whisper-cpp` and `ggml-vulkan` (`packages/pacman.txt`) and
an English model, by default `ggml-small.en.bin` (466 MiB) from the
whisper.cpp model page on Hugging Face. Download it once:

```fish
mkdir -p ~/.local/share/whisper-cpp/models
curl -fL -o ~/.local/share/whisper-cpp/models/ggml-small.en.bin https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.en.bin
```

Another model can be set with `MUSIC_LRC_CHECK_MODEL`; `ggml-large-v3-turbo`
was tried and timed no better than `small.en`.

## Making synced lyrics from plain ones

When no synced lyrics exist anywhere, `music-lrc-align` times the plain
lyrics from the audio; `rip-cd` runs it after every import. The words stay
exactly as in the plain lyrics, only blank lines between verses go: whisper's
own transcription only decides when each line starts. whisper-cpp transcribes the track twice: once with the
lyrics as a prompt carried through the whole song, which hears the most, and
once without, which confirms it. Every line gets the moment its words are
heard; lines neither run heard are placed between their neighbours. On one
test album, 77 % of the lines landed within a second of hand-made LRC files.
Repeated one-word shouts are the weak spot: whisper tends to skip them.

```fish
music-lrc-align ~/Music/Artist/Album
music-lrc-align --write ~/Music/Artist/Album/'04 - Track.flac'
```

It handles every track with a `.txt` sidecar and reports `good` (at least
70 % of the lines heard and no more than 4 guessed lines in a row) or
`rough`. Without `--write` nothing in the library changes: the result goes
to `~/.cache/music-lrc-align/ARTIST/ALBUM/TRACK.lrc` for review. With
`--write`, good results are stored through `beet modify` with
`lyrics_backend=music-lrc-align`, so the tag, the database and the `.lrc`
sidecar stay in step and the `.txt` goes away; `--force` stores rough ones
too. The plain lyrics stay in the cache folder as `TRACK.txt`; to go back,
store them again with `beet modify -y path:TRACK.flac lyrics="$(cat TRACK.txt)"`.
A track takes about 30 seconds on the GPU; it uses the same model and
settings as `music-lrc-check`.

`--retime` also takes tracks with synced lyrics (a `.lrc` sidecar). It first
checks their timing as `music-lrc-check` does, which costs one whisper run;
only when that reports `off` does it time their words again, leaving the old
version in the cache folder as `TRACK.old.lrc`. Use it for a borrowed LRC
that belongs to another recording:

```fish
music-lrc-align --retime --write ~/Music/Artist/Album/'11 - Track.flac'
```

## Lyrics sidecars

beets embeds lyrics in the FLAC `LYRICS` tag but cannot write sidecar files,
and not every player reads the tag. The managed helper `music-lrc` exports
the tag next to each track, with the track's name:

| Embedded lyrics | Sidecar |
| --- | --- |
| synced (lines start with `[mm:ss.xx]`) | `NN - Title.lrc` |
| plain text | `NN - Title.txt`, like the existing collection; never `.lrc` |
| none | no sidecar; an existing one is left alone |

beets runs it through its `hook` plugin, so nothing extra is needed after
`rip-cd`:

- every time beets writes a track's tags (import, `beet lyrics`,
  `beet modify`, `beet write`), the sidecar is rewritten from the tags;
- when beets moves or copies a track (`beet move`, a changed path format,
  an import with `--move` or copy), its `.lrc` and `.txt` go along.

The tags are the source. A sidecar that differs from them is replaced when
the track is newer, and kept, with a message, when the sidecar is newer: that
is treated as a hand edit. Running it again changes nothing.

It also runs on its own, for example on the whole library or on one album
of the existing collection:

```fish
music-lrc
```

```fish
music-lrc ~/Music/Artist
```

`--force` also replaces sidecars that are newer than their track. When
lyrics change from plain to synced, the old `.txt` is removed; removing
lyrics from the tags leaves the sidecar in place.

For the existing collection, whose `.lrc` files were made separately, embed
those lyrics before beets writes the files, or the sidecars are rewritten
from whatever lyrics beets fetches.

## Rip status

Every ripped track carries the result of its rip in its own tags, so the
status travels with the file to Proton Drive and any player or computer:

| Tag | Value |
| --- | --- |
| `RIP_STATUS` | `accurate`, `not verified`, `not in accuraterip`, `copy error`, `repaired` or `replaced` |
| `RIP_CONFIDENCE` | for `accurate`: how many AccurateRip submissions match |
| `RIP_DATE` | the day it was ripped |
| `RIP_LOG` | the whipper log in `proton:Music/.riplogs` |

`not verified` and `copy error` are worth a closer look: clean the disc and
rip it again. `repaired` marks a track whipper could not read that
`rip-repair` rebuilt and CTDB confirmed; `replaced` marks one whose file
came from elsewhere; see [Damaged discs](#damaged-discs). `not in
accuraterip` only means nobody submitted this pressing; the rip itself read
the same twice. List every track that is not accurate,
and every album ripped before these tags existed:

```fish
music-riptag --report
```

beets keeps these tags when it rewrites a file, but does not know them, so
`beet ls` cannot search them; `music-riptag --report` and `metaflac
--show-tag=RIP_STATUS` can. To tag an album again from its log:

```fish
music-riptag ~/.local/state/rip-cd/logs/'Artist - Album (2026-12-06).log' ~/Music/Artist/'Album (2008)'
```

It matches tracks by their track number.

## Syncing to Proton Drive

The library is local; Proton Drive holds a copy. Push new and changed files,
and the rip logs to `proton:Music/.riplogs`:

```fish
music-sync
```

`music-sync` runs `rclone copy --checksum` from `~/Music` to
`proton:Music/CD`: it uploads only files that are new or whose contents
changed, so retagged tracks, new genres, lyrics and covers go up with a
plain `music-sync`. It never deletes on Drive: a file or folder removed or
renamed locally leaves its old copy on Drive. It compares SHA-1 checksums because Proton
Drive keeps no modification times and a tag edit can keep the file size the
same, so it reads the whole library on every run.

When Proton aborts an upload (`502 Bad Gateway`), it leaves a draft of that
file behind, and every retry fails with "a draft exist". Only this machine
uploads to `Music/CD`, so `music-sync` lets rclone replace such drafts: rclone's
own retry or the next run finishes the file. One `422 ... already exists`
notice during that run is the draft being replaced.

Preview first with:

```fish
music-sync --dry-run
```

To also remove files on Drive that no longer exist locally, such as a track
that beets renamed after a retag:

```fish
music-sync --mirror
```

`--mirror` only looks inside the album folders that exist in `~/Music`
(`Artist/Album (Year)`): albums that are only on Drive, also other albums
of the same artist, stay untouched. It makes a dry run, lists every file it
would delete, and continues only after typing `delete`. Deleted files are
moved to `proton:Music/.deleted/<date>/`, not destroyed; empty that folder
in Proton Drive once you are sure. A whole album folder that was renamed
locally, for example after a corrected year, is not in scope: delete its
old name on Drive by hand.

The `proton` rclone remote is the one set up for the Proton Drive mount; see
[proton-drive.md](proton-drive.md). `music-sync` does not use the mount.

## Genres

Last.fm, which beets' `lastgenre` plugin relies on, now refuses its API key
("Pro Required"), so genres come from MusicBrainz and you confirm them.
`music-genre` reads the release group's genres on MusicBrainz, maps each one
onto the vocabulary through the canonical tree, and suggests a family (the
one with the most votes) followed by at most two subgenres:

```text
Blood Red Shoes - Fire Like This
  MusicBrainz: alternative rock, garage rock, grunge, indie rock, post-punk, punk, punk rock, rock
  Genres [Rock; Alternative Rock; Indie Rock]:
```

Press Enter to accept, or type genres from the vocabulary separated by `;`,
family first. `?` lists the vocabulary and `-` leaves the album alone.
`rip-cd` runs it for every imported album; without a terminal it takes the
suggestion. Run it yourself for any album with a beets query:

```fish
music-genre 'albumartist:Blood Red Shoes'
```

The vocabulary lives in `chezmoi/dot_config/beets/genres/` (rules in
[music-genres.md](music-genres.md)):

- `whitelist.txt`: the allowed genre names, families first;
- `canonical.yaml`: the tree that maps MusicBrainz genres onto them.

beets writes the genres as separate `GENRE` fields, in the order given.

## The existing collection

The 60 albums already on Proton Drive are not in the beets library yet.
Bringing them in means copying them to `~/Music` and importing them with
beets, which adds MusicBrainz IDs and may rename folders. That is a separate
step; until it is done, use only the plain `music-sync`.
