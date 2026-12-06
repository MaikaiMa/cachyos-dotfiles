# Music genres

The genre rules for the CD library in `~/Music` (mirrored to
`proton:Music/CD`), the vocabulary that beets and
[`scripts/music-genres.sh`](../scripts/music-genres.sh) share, and the plan to
bring the 60 albums that already exist in line. The rip flow itself (whipper,
beets, `rip-cd`) is described in `docs/music.md`.

Status: genre choices and the storage format decided on 2026-12-06. The
device test with the first CD from `rip-cd` comes next; nothing in the
existing library has been changed yet.

## Rules

1. **Genres belong to the album.** Every track carries the genres of its
   album. The scan below confirms this already holds for the existing files.
2. **One to three genres.** The first is exactly one *family*. Up to two
   *subgenres* follow; they may come from another family, which is how a
   crossover album is described (Pendulum: Electronic; Drum And Bass;
   Electronic Rock).
3. **Only names from the vocabulary**, spelled exactly as listed. The
   spelling is what beets writes (Python title case), so a new rip and a
   corrected old album end up identical.
4. **The family follows the album's overall sound, judged per album.** Rock
   is not a filler, and the family does not follow from the subgenre: a pop
   punk album is Punk, while *Hybrid Theory* sounds like rock overall and is
   Rock; Nu Metal; Rap Metal, and *Fallen* sounds like metal and is Metal; Nu
   Metal; Alternative Metal.
5. **Fewer is fine.** A subgenre earns its place when it says something the
   family does not. "Punk" alone is a complete answer for *Smash*.
6. **One GENRE field per genre** in the files, not one `A; B; C` string; see
   [one field or several](#one-field-or-several).

## Vocabulary

Seven families and 26 subgenres. The source of truth is
[`whitelist.txt`](../chezmoi/dot_config/beets/genres/whitelist.txt);
[`canonical.yaml`](../chezmoi/dot_config/beets/genres/canonical.yaml) maps
about 120 other names (MusicBrainz genres, the old spellings) onto it.

| Family | Subgenre | Meaning |
| --- | --- | --- |
| Rock | | Guitar band music that is not clearly one of the other families |
| | Alternative Rock | The 90s–2010s alternative mainstream; grunge, art and goth rock collapse here |
| | Pop Rock | Rock with pop song structure and polish (The Fray, Train) |
| | Hard Rock | Heavy, riff-led rock that stops short of metal |
| | Post-Grunge | The radio-friendly heavy rock after grunge (3 Doors Down, Daughtry) |
| | Indie Rock | Indie, Britpop and garage revival bands (Blur, Kaiser Chiefs) |
| | Soft Rock | Mellow, acoustic-leaning rock |
| | Electronic Rock | Rock built on synths and programmed beats |
| Metal | | Metal in any form |
| | Nu Metal | Down-tuned, groove-based metal of around 2000, often with rap or DJ |
| | Alternative Metal | Metal outside the classic forms (System of a Down) |
| | Rap Metal | Metal with rapped vocals as the lead (Rage Against the Machine) |
| | Metalcore | Metal combined with hardcore breakdowns and screams |
| Punk | | Punk and its pop and hardcore offspring |
| | Pop Punk | Fast, melodic, punk-rooted pop songs (New Found Glory) |
| | Emo | Confessional, emotional punk and emo pop |
| | Post-Hardcore | Hardcore-rooted music with melody and screams |
| | Ska Punk | Punk with ska rhythms and horns |
| Pop | | Pop in any form |
| | Synth-Pop | Synthesiser-led pop; electropop collapses here |
| | Dance-Pop | Pop made for the dance floor, Eurodance included |
| | Indie Pop | Pop from the indie scene (Kate Nash) |
| | Traditional Pop | Vocal pop from before rock and roll: crooners, vocal groups, standards (The Ink Spots); vocal jazz and doo-wop collapse here |
| Electronic | | Electronic music in any form |
| | Downtempo | Slow, atmospheric electronic music; ambient and chill-out collapse here |
| | Trip Hop | Downtempo with hip hop beats |
| | Breakbeat | Electronic music on sampled breaks, big beat included (Moby) |
| | Drum And Bass | Fast breakbeat with heavy bass; jungle collapses here |
| Hip Hop | | Hip hop and rap |
| | Alternative Hip Hop | Hip hop outside the mainstream forms (Gorillaz) |
| Folk | | Folk and acoustic songwriting |
| | Folk Rock | Folk played with a rock band (Mumford & Sons) |
| | Singer-Songwriter | Songs carried by one writer and an acoustic guitar |

*Drum And Bass* has a capital *A* because beets title-cases every genre it
writes. Renaming it to *Drum and Bass* is possible, but every new rip would
then need a manual fix.

## One field or several

FLAC (Vorbis comments) allows the same field more than once, so there are two
ways to store three genres:

- **One string**, `GENRE=Rock; Pop Punk; Emo`: how every file is stored now.
  Players that do not split it show one genre called "Rock; Pop Punk; Emo",
  and genre browsing breaks into one entry per combination.
- **Several fields**, `GENRE=Rock`, `GENRE=Pop Punk`, `GENRE=Emo`: the
  Vorbis-native form.

**Decided: several fields.** It is the Vorbis-native form, and beets 2.7
and later stores `genres` as a list and writes it as separate GENRE fields,
so new rips get this form without extra steps.

The player has to keep up with that, not the other way round. The main
player is Poweramp, on a FiiO M21 and on a Samsung Galaxy Z Fold 8; the
laptop player is still open. Poweramp has no official documentation on
this. Forum posts (mostly 2023) say it splits one GENRE field on
configurable characters (Settings > Library > Scanner, "Symbols to Split
Multiple Genres"), and one user reports it reads only one instance of a
repeated field. It is also reported to read synced lyrics from the LYRICS
tag and from `.lrc` sidecars. Sources:
[multiple genre separator](https://forum.powerampapp.com/topic/18536-multiple-genre-separator/),
[how Poweramp reads multiple genres](https://forum.powerampapp.com/topic/19183-how-poweramp-reads-multiple-genres/),
[synchronized embedded lyrics](https://forum.powerampapp.com/topic/19165-synchronized-embedded-lyrics/),
[pairing LRC lyrics](https://forum.powerampapp.com/topic/27113-pairing-lrc-lyrics).

That uncertainty is why the first ripped CD is the device test (step 1 under
[next steps](#next-steps-for-the-existing-albums)). If Poweramp fails it,
the fallback is another player app, with Symfonium as the first candidate,
not another tag format.

## Old to new mapping

The 38 names in use now, with how often they occur over the 60 albums. This
is the general direction; the album table decides per album, because several
old names were used loosely (Grunge on post-grunge albums, Rock on almost
everything).

| Old | Albums | New |
| --- | --- | --- |
| Rock | 45 | Rock as a family only where the album is mainly rock; otherwise dropped |
| Pop Rock, Pop rock | 23 | Pop Rock |
| Hard Rock, Hard rock | 14 | Hard Rock where it is the main sound; otherwise dropped |
| Alternative Rock | 9 | Alternative Rock |
| Alternative | 1 | Alternative Rock |
| Emo | 8 | Emo |
| Nu Metal | 8 | Nu Metal; the family follows the album (Rock or Metal) |
| Electronic | 8 | Electronic as a family |
| Punkpop | 7 | Pop Punk |
| Pop | 7 | Pop as a family where the album is pop; otherwise dropped |
| Grunge | 6 | Post-Grunge (none of these albums is grunge) or dropped |
| Hip Hop | 5 | Hip Hop as a family; Alternative Hip Hop for crossover albums |
| Rap | 1 | Hip Hop |
| Post-hardcore | 5 | Post-Hardcore |
| Punkrock | 4 | Punk as a family |
| Punk | 2 | Punk as a family, or dropped where the album is not punk |
| Indie | 4 | Indie Rock |
| Lo-fi | 1 | Indie Rock |
| Alternative Metal, ALternative Metal | 4 | Alternative Metal |
| Downtempo | 4 | Downtempo |
| Ambient | 3 | Downtempo |
| Accoustic | 3 | Singer-Songwriter, with family Folk |
| Electronic Rock | 3 | Electronic Rock |
| Folk Rock | 3 | Folk Rock, with family Folk |
| Soft Rock | 3 | Soft Rock |
| Synth-pop | 3 | Synth-Pop |
| Electropop | 1 | Synth-Pop |
| Dance | 1 | Dance-Pop |
| Drum n Bass | 2 | Drum And Bass |
| Metalcore | 2 | Metalcore |
| Breakbeat | 1 | Breakbeat |
| Trip Hop | 1 | Trip Hop |
| Power Pop | 1 | Pop Rock |
| Ska | 1 | Ska Punk |
| Gothic | 1 | Dropped (Evanescence becomes Metal; Nu Metal; Alternative Metal) |
| Trailing `;` | 1 | Removed (Avril Lavigne, *Under My Skin*) |

## Albums

The genres for all 60 albums. `scripts/music-genres.sh` reads the Proposed
column of this table directly, so editing a row here is how a decision is
recorded. *Decided (Jn)* rows follow a decision in the next section; *Start
(J1)* rows are a starting recommendation to revisit per album.

<!-- album-genres:start -->
| Album | Current | Proposed | Note |
| --- | --- | --- | --- |
| 3 Doors Down/The Better Life (2000) | Pop Rock; Grunge | Rock; Post-Grunge; Hard Rock |  |
| 30 Seconds to Mars/A Beautiful Lie (2005) | Rock; Hard Rock; Post-hardcore; Emo | Rock; Alternative Rock; Emo |  |
| 3OH!3/Want (2008) | Electropop; Electronic; Dance | Pop; Synth-Pop; Dance-Pop |  |
| A Day To Remember/You're Welcome (2021) | Rock; Hard Rock; Punkrock; Metalcore | Punk; Pop Punk; Metalcore | Start (J1), change per row |
| Alien Ant Farm/truANT (2003) | Rock; Hard Rock; Punk; Grunge | Rock; Alternative Rock; Alternative Metal |  |
| Avril Lavigne/Let Go (2002) | Rock; Pop Rock; Punkpop; Grunge; Emo | Rock; Pop Rock; Pop Punk | Decided (J5) |
| Avril Lavigne/Under My Skin (2004) | Rock; Pop Rock; Punkpop; Grunge; | Rock; Alternative Rock; Post-Grunge |  |
| Blur/Blur (1997) | Pop Rock; Indie; Alternative Rock; Lo-fi | Rock; Indie Rock; Alternative Rock |  |
| Breaking Benjamin/Phobia (2006) | Rock; Hard Rock; Alternative Metal | Rock; Hard Rock; Alternative Metal | Decided (J3) |
| Bring Me the Horizon/amo (2019) | Rock; Hard Rock; Post-hardcore; Emo; Electronic Rock | Rock; Alternative Rock; Electronic Rock | Start (J1), change per row |
| Bring Me the Horizon/POST HUMAN SURVIVAL HORROR (2020) | Rock; Hard Rock; Post-hardcore; Emo; Electronic Rock | Metal; Metalcore; Nu Metal | Start (J1), change per row |
| Daughtry/Daughtry (2006) | Grunge; Pop Rock | Rock; Post-Grunge; Pop Rock |  |
| Enter Shikari/The Mindsweep (2015) | Post-hardcore; Electronic Rock | Punk; Post-Hardcore; Electronic Rock | Start (J1), change per row |
| Evanescence/Fallen (2003) | Rock; Gothic; Nu Metal | Metal; Nu Metal; Alternative Metal | Decided (J2) |
| Fall Out Boy/American Beauty American Psycho (2015) | Pop Rock; Punkpop; Rock | Rock; Pop Rock; Pop Punk | Decided (J4) |
| Fall Out Boy/From Under The Cork Tree (2005) | Pop Rock; Punkpop; Rock; Emo | Punk; Pop Punk; Emo | Decided (J4) |
| Fall Out Boy/Save Rock and Roll (2013) | Pop Rock; Punkpop; Rock | Rock; Pop Rock; Pop Punk | Decided (J4) |
| Gary Jules/Trading Snakeoil for Wolftickets (2001) | Rock; Pop Rock; Folk Rock | Folk; Singer-Songwriter; Folk Rock | Decided (J6) |
| Ginger Ninja/Wicked Map (2010) | Rock; Alternative Rock; Pop rock | Rock; Alternative Rock; Pop Rock |  |
| Go Back To The Zoo/Benny Blisto (2010) | Rock; Indie | Rock; Indie Rock |  |
| Gorillaz/Demon Days (2005) | Alternative; Pop Rock; Hip Hop | Rock; Alternative Rock; Alternative Hip Hop | Decided (J7) |
| Hard-Fi/Stars of CCTV (2006) | Pop Rock; Rock; Indie | Rock; Indie Rock |  |
| I Prevail/TRUE POWER (2022) | Metalcore; Post-hardcore; Hard Rock | Metal; Metalcore; Post-Hardcore | Start (J1), change per row |
| Jack Johnson/Brushfire Fairytales (2001) | Rock; Pop; Soft Rock; Accoustic | Folk; Singer-Songwriter; Soft Rock | Decided (J6) |
| Jack Johnson/In Between Dreams (2005) | Rock; Pop; Soft Rock; Accoustic | Folk; Singer-Songwriter; Soft Rock | Decided (J6) |
| Jack Johnson/To the Sea (2010) | Rock; Pop; Soft Rock; Accoustic | Folk; Singer-Songwriter; Soft Rock | Decided (J6) |
| Kaiser Chiefs/Employment (2005) | Rock; Pop Rock; Indie | Rock; Indie Rock |  |
| Kate Nash/Made of Bricks (2007) | Rock; Pop Rock; Pop | Pop; Indie Pop | Decided (J5) |
| Le Peuple de L'Herbe/P.H. Test-Two (2002) | Electronic; Drum n Bass; Trip Hop | Electronic; Trip Hop; Drum And Bass |  |
| Limp Bizkit/Chocolate Starfish and the Hot Dog Flavored Water (2000) | Rock; Nu Metal; Hip Hop | Rock; Nu Metal; Rap Metal | Decided (J2) |
| Linkin Park/Hybrid Theory (2000) | Rock; Nu Metal; Hard Rock | Rock; Nu Metal; Rap Metal | Decided (J2) |
| Linkin Park/Meteora (2003) | Rock; Nu Metal; Hard Rock | Rock; Nu Metal; Rap Metal | Decided (J2) |
| Linkin Park/Minutes to Midnight (2007) | Rock; Nu Metal; Hard Rock | Rock; Alternative Rock; Hard Rock | Decided (J2) |
| Linkin Park/Reanimation (2002) | Rock; Nu Metal; Hard Rock; Hip Hop | Rock; Nu Metal; Alternative Hip Hop | Decided (J2, J7) |
| Marky Mark/Feel the Vibe (1997) | Hip Hop; Electronic; Pop | Pop; Dance-Pop | Decided (J8) |
| Moby/Play (1999) | Electronic; Downtempo; Breakbeat | Electronic; Downtempo; Breakbeat |  |
| Mumford & Sons/Babel (2012) | Rock; Pop; Folk Rock | Folk; Folk Rock | Decided (J6) |
| Mumford & Sons/Sigh No More (2009) | Rock; Pop; Folk Rock | Folk; Folk Rock | Decided (J6) |
| New Found Glory/Catalyst (2004) | Rock; Pop Rock; Punkrock | Punk; Pop Punk | Decided (J4) |
| Nothing More/Carnal (Deluxe) (2025) | Rock; Hard Rock; ALternative Metal | Rock; Hard Rock; Alternative Metal | Decided (J3) |
| ODESZA/A Moment Apart (2017) | Electronic; Synth-pop; Downtempo; Ambient | Electronic; Downtempo; Synth-Pop |  |
| ODESZA/In Return (2014) | Electronic; Synth-pop; Downtempo; Ambient | Electronic; Downtempo; Synth-Pop |  |
| ODESZA/The Last Goodbye (2022) | Electronic; Synth-pop; Downtempo; Ambient | Electronic; Downtempo; Synth-Pop |  |
| Panic! At the Disco/A Fever You Can't Sweat Out (2005) | Rock; Pop Rock; Emo; Power Pop | Punk; Pop Punk; Emo | Decided (J4) |
| Panic! At the Disco/Pray For The Wicked (2018) | Rock; Pop Rock; Alternative Rock | Pop; Pop Rock | Decided (J5) |
| Papa Roach/Infest (2000) | Rock; Nu Metal | Rock; Nu Metal; Rap Metal | Decided (J2) |
| Pendulum/In Silico (2008) | Electronic; Rock; Drum n Bass; Alternative Rock | Electronic; Drum And Bass; Electronic Rock |  |
| Rage Against the Machine/Rage Against the Machine (1992) | Rock; Punk; Alternative Metal; Nu Metal | Metal; Rap Metal; Alternative Metal | Decided (J2) |
| Simple Plan/Still Not Getting Any (2004) | Rock; Punkpop; Emo | Punk; Pop Punk; Emo | Decided (J4) |
| Smash Mouth/Fush Yu Mang (1997) | Rock; Pop Rock; Ska | Rock; Alternative Rock; Ska Punk |  |
| System of a Down/Mezmerize (2005) | Rock; Hard Rock; Alternative Metal | Metal; Alternative Metal |  |
| The Fray/How to Save a Life (2005) | Pop Rock; Alternative Rock | Rock; Pop Rock; Alternative Rock |  |
| The Notorious B.I.G/Greatest Hits (Amended Version) (2007) | Hip Hop; Rap | Hip Hop |  |
| The Offspring/Americana (1998) | Rock; Punkrock; Alternative Rock | Punk; Pop Punk | Decided (J4) |
| The Offspring/Smash (1994) | Rock; Punkrock; Alternative Rock | Punk | Decided (J4) |
| Three Days Grace/One-X (2006) | Rock; Grunge; Hard rock | Rock; Post-Grunge; Hard Rock | Decided (J3) |
| Train/Drops of Jupiter (2001) | Rock; Pop Rock; Alternative Rock | Rock; Pop Rock |  |
| With Confidence/Better Weather (2016) | Rock; Pop Rock; Punkpop; Emo | Punk; Pop Punk | Decided (J4) |
| Yellowcard/When You're Through Thinking, Say Yes (2011) | Rock; Pop Rock | Punk; Pop Punk | Decided (J4) |
| You Me at Six/Sinners Never Sleep (2011) | Rock; Pop Rock; Alternative Rock | Rock; Alternative Rock |  |
<!-- album-genres:end -->

## Decisions

Made on 2026-12-06. Each one can still be changed by editing the album rows.

- **J1. Post-hardcore and metalcore bands: Punk or Metal?** Decided per
  album; the table holds a starting recommendation per row. A Day to
  Remember and Enter Shikari start as Punk, I Prevail and *POST HUMAN* as
  Metal, *amo* as Rock.
- **J2. The nu metal era: Rock or Metal?** Per album, by overall sound.
  Evanescence's *Fallen* and Rage Against the Machine are Metal. Linkin Park
  (*Hybrid Theory*, *Meteora*, *Minutes to Midnight*, *Reanimation*), Papa
  Roach's *Infest* and Limp Bizkit are Rock, keeping Nu Metal and Rap Metal
  as subgenres.
- **J3. Heavy radio rock: Rock or Metal?** Rock: Breaking Benjamin, Nothing
  More and Three Days Grace, with Hard Rock or Post-Grunge.
- **J4. Pop punk: Punk or Rock?** Punk: New Found Glory, Simple Plan, With
  Confidence, Yellowcard, The Offspring, Fall Out Boy's *From Under the Cork
  Tree* and Panic! at the Disco's *A Fever You Can't Sweat Out*. The later
  Fall Out Boy albums are Rock; Pop Rock; Pop Punk.
- **J5. Pop or Rock?** Avril Lavigne's *Let Go* is Rock; Kate Nash and
  Panic! at the Disco's *Pray for the Wicked* are Pop.
- **J6. Folk or Rock?** Folk: Jack Johnson, Gary Jules and Mumford & Sons.
- **J7. Which family comes first on a crossover album?** An album that mixes
  two families still gets one family first; the other family's style goes
  in as a subgenre. *Demon Days* is Rock; Alternative Rock; Alternative Hip
  Hop. *Reanimation*, a remix album, is Rock; Nu Metal; Alternative Hip Hop,
  in line with J2.
- **J8. Marky Mark, *Feel the Vibe*.** Pop; Dance-Pop.

## What the scan found

The scan read the Vorbis tags of the first track of every album, and of every
track (165) of 12 albums: Reanimation, Greatest Hits, Demon Days, Play, The
Last Goodbye, Want, truANT, P.H. Test-Two, In Silico, Under My Skin, Feel the
Vibe and amo. Within each album every track has the same GENRE string as the
first, so album-level genres change nothing about what is grouped together.

Other findings that matter for the next steps:

- **Track counts.** On 11 albums TOTALTRACKS is one higher than the number of
  files. *When You're Through Thinking, Say Yes* (Yellowcard) has a real gap:
  track 06 is missing (on the standard release that is "Hide"). The other ten
  are numbered without gaps and are probably counting an enhanced-CD data
  track or a hidden track: *A Beautiful Lie* (13 vs 12), *truANT* (13 vs 12),
  *Let Go* (14 vs 13), *Meteora* (14 vs 13), *Reanimation* (21 vs 20),
  *Catalyst* (16 vs 15), *Infest* (14 vs 13), *Still Not Getting Any* (12 vs
  11), *One-X* (14 vs 13) and *Drops of Jupiter* (12 vs 11). For *truANT*,
  all 12 files say 13 and the last file is 12 - Hope; matching the release
  in MusicBrainz settles whether a track is missing.
- **Covers.** 55 albums have a folder image named `Artist - Album.jpg`
  (players and beets look for `cover.jpg`), 18 of them under 100 KB. Five
  have none: *Let Go*, *The Mindsweep*, *Benny Blisto*, *Feel the Vibe* and
  *One-X*. Every track embeds a WebP cover.
- **Lyrics.** 681 tracks have an `.lrc` sidecar (synced) and 25 a `.txt`
  (plain); 56 have neither: *In Return* (13) and *A Moment Apart* (16) by
  ODESZA, *The Last Goodbye* (4), *P.H. Test-Two* (12), *Feel the Vibe* (4),
  *Want* (2), *Wicked Map* (2), *Benny Blisto* (2) and *Chocolate Starfish*
  (1). Most of the ODESZA and Le Peuple de L'Herbe gaps are instrumentals.
- **No MusicBrainz IDs** in any file.

## Next steps for the existing albums

### Two approaches

**(a) Import the library into beets.** Copy the library to `~/Music`, run
`beet import` with MusicBrainz matching and apply the genre table afterwards.
It gains MusicBrainz IDs, label, catalogue number, barcode and ISRCs where
MusicBrainz has them, and lets beets handle covers, lyrics and later rips the
same way for the whole library. It costs an interactive match per album, and
the import also rewrites titles and artist names to MusicBrainz spelling, so
every album needs a look. Automatic genres cannot produce the curated ones:
MusicBrainz votes do not follow the family-first rules, so `music-genre`
only suggests and you confirm.

**(b) Map genres only.** Run `scripts/music-genres.sh` on the files and leave
everything else alone. It is fast, reviewed in advance and touches nothing
but GENRE. The library stays without MusicBrainz IDs, so beets cannot fetch
covers from the Cover Art Archive or re-sync metadata, and old albums and new
rips stay two different worlds.

### Recommendation: (b) first, then (a)

Map the genres on a local copy first, then import into beets with the curated
genres already in the files. beets reads the separate GENRE fields into its
`genres` list and keeps them: no beets plugin sets genres on import (the
`lastgenre` plugin is off because Last.fm refuses its key, and the
MusicBrainz plugin's own `genres` option stays off).

1. **Device test with the first ripped CD.** Rip one CD with `rip-cd`
   (`docs/music.md`). It comes out the way the whole library will be: genres
   as separate GENRE fields, synced lyrics in the LYRICS tag, and a `.lrc`
   sidecar next to each track written by `music-lrc`. Copy that album to the
   FiiO M21, let Poweramp rescan, and check:

   - **Genres:** in Genres, the album appears under each of its genres as a
     separate entry, not under only the first and not under one combined
     name.
   - **Lyrics:** a track with vocals shows its lyrics in time with the song.
     To confirm the embedded tag works on its own, remove that track's
     `.lrc` from the player, rescan, and check again.

   Repeat on the Fold. The existing 60 albums wait until this passes. If
   Poweramp fails, try Symfonium (or another player) with the same files
   before changing anything in the plan.
2. **Copy the library locally** with rclone directly, not through the slow
   mount; 762 FLACs, about 19 GiB. Proton stays the untouched backup until
   the last step.

   ```fish
   rclone copy --progress proton:Music/CD ~/Music
   ```

3. **Review the genre changes** without writing anything:

   ```fish
   ./scripts/music-genres.sh ~/Music
   ```

4. **Map the genres:**

   ```fish
   ./scripts/music-genres.sh --apply ~/Music
   ```

   A second dry run reports every file as already right. The script does not
   preserve modification times on purpose: a tag change can leave the file
   size equal, and sync tools must still see the file as changed.
5. **Embed the existing lyrics** from the `.lrc` and `.txt` files into the
   LYRICS tag (synced text from `.lrc`, plain from `.txt`), before beets
   writes these files. From then on the tag is the source: `music-lrc`, which
   beets runs through its hook plugin, rewrites the sidecars from the tag
   after every write and carries them along when beets moves or copies a
   track (`docs/music.md`, "Lyrics sidecars"). Skipping this step would make
   `music-lrc` replace the existing sidecars with whatever lyrics beets
   fetches. `music-lrc` only exports tag to sidecar, so embedding the
   existing sidecars needs a small one-off script (a follow-up). The sidecars
   stay.
6. **Import into beets** as described in `docs/music.md`, with MusicBrainz
   matching, and check each album's proposed changes. The import keeps the
   curated genres, because nothing in the beets config sets genres; do not
   run `music-genre` over these albums unless you want to revisit one. The
   import is also
   where the track count questions are answered; re-rip Yellowcard's track
   06 with `rip-cd`.
7. **Covers.** With MusicBrainz IDs in place, fetch art again
   (`rip-cd --cover auto QUERY`, Cover Art Archive first) and embed it as JPEG,
   also for the five albums without one, which replaces the WebP images.
   Remove the old `Artist - Album.jpg` files first, or beets' filesystem
   source reuses them. Covers live only inside the files.
8. **Lyric gaps.** Let the lyrics plugin (LRCLIB, synced) try the 56 tracks
   without lyrics and the 25 plain-text ones, album by album. Instrumentals
   stay empty.
9. **Sync to Proton** once the local library is checked, through the flow in
   `docs/music.md`.

### Barcodes

A barcode identifies the exact release. When beets cannot decide, search
MusicBrainz for the barcode (`barcode:` in the release search), and give
beets the release ID at its prompt. These albums are likely to need it:

- **Editions:** *Want* (tags say Deluxe, 15 tracks), *Greatest Hits (Amended
  Version)* (clean versus explicit), *Carnal (Deluxe)*, *Feel the Vibe* (a
  single with several mix versions), *Play* and *Blur* (many regional
  editions and reissues), *P.H. Test-Two* (French release).
- **Track count doubts:** *When You're Through Thinking, Say Yes*, *truANT*
  and *Reanimation*, then the other eight albums from the track count list,
  where the barcode tells whether the extra track is a data track.

The other albums are single, widely available releases that beets should
match on its own.
