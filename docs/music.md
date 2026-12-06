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
| Library | `~/Music/Artist/Album (Year)/NN - Title.flac`, with `cover.jpg` |
| beets configuration | `chezmoi/dot_config/beets/config.yaml` |
| Genre whitelist and tree | `~/.config/beets/genres/` (see [Genres](#genres)) |
| beets database | `~/.config/beets/library.db`, machine-local |
| Rip staging | `~/Music/.rip-staging`, empty between CDs |
| whipper rip logs | `~/.local/state/rip-cd/logs/` |
| beets import log | `~/Music/.beets-import.log` |

Each imported album gets MusicBrainz tags, a JPEG cover in the folder and in
the files, synced lyrics from LRCLIB embedded in the files and written next
to each track as a sidecar (see [Lyrics sidecars](#lyrics-sidecars)), up to
three genres from Last.fm, and ReplayGain tags.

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
2. runs `beet import --move` on the rip, which looks up the release,
   renames the files into `~/Music`, and adds cover, lyrics, genres and
   ReplayGain;
3. archives whipper's log and removes the staging folder once beets has
   taken every track.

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

## Fixing a wrong or missing match with the barcode

The barcode under the CD case is the most reliable way to name the right
release. Pass it when ripping, with or without spaces:

```fish
rip-cd --barcode 8712345678901
```

`rip-cd` looks the barcode up in MusicBrainz, asks which release to use when
several share it, and passes that release to whipper and to beets. A rip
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

`--force` also replaces sidecars that are newer than their track. Two things
are not cleaned up automatically: when lyrics change from plain to synced,
the old `.txt` stays next to the new `.lrc`, and removing lyrics from the
tags leaves the sidecar in place.

For the existing collection, whose `.lrc` files were made separately, embed
those lyrics before beets writes the files, or the sidecars are rewritten
from whatever lyrics beets fetches.

## Syncing to Proton Drive

The library is local; Proton Drive holds a copy. Push new and changed files:

```fish
music-sync
```

`music-sync` runs `rclone copy --checksum` from `~/Music` to
`proton:Music/CD`. It never deletes on Drive: a folder renamed locally
leaves its old copy on Drive. It compares SHA-1 checksums because Proton
Drive keeps no modification times and a tag edit can keep the file size the
same, so it reads the whole library on every run. Preview first with:

```fish
music-sync --dry-run
```

To also remove files on Drive that no longer exist locally:

```fish
music-sync --mirror
```

`--mirror` makes a dry run, lists every file it would delete, and continues
only after typing `delete`. Deleted files are moved to
`proton:Music/.deleted/<date>/`, not destroyed; empty that folder in Proton
Drive once you are sure. Never use `--mirror` before the existing collection
is in the local library: with an incomplete `~/Music` it would move most
of the collection on Drive to the backup folder.

The `proton` rclone remote is the one set up for the Proton Drive mount; see
[proton-drive.md](proton-drive.md). `music-sync` does not use the mount.

## Genres

lastgenre picks at most three genres per album from the Last.fm tags of the
album, keeps only genres from the whitelist, and maps specific genres to the
broader ones in the canonical tree. Both files come from the genre work and
live in `chezmoi/dot_config/beets/genres/`:

- `whitelist.txt`: the allowed genre names, one per line;
- `canonical.yaml`: the tree from specific to broad genres.

Change the vocabulary there, not in `config.yaml`. beets reads both files at
start-up, so every `beet` command fails while one is missing. After a
change, re-apply genres to the library with a preview first:

```fish
beet lastgenre --pretend
```

```fish
beet lastgenre --force
```

## The existing collection

The 60 albums already on Proton Drive are not in the beets library yet.
Bringing them in means copying them to `~/Music` and importing them with
beets, which adds MusicBrainz IDs and may rename folders. That is a separate
step; until it is done, use only the plain `music-sync`.
