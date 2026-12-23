# Roku bugs

Found on 2026-12-22 by reading the code, the feed and Roku's documentation. None of the app bugs was reproduced on a Roku, so test each one there before and after its fix.

**Nothing in `src/` changes before January 5, 2027.** A new package or a change in the Roku portal cancels the scheduled 1.4.1 release.

## To fix in the app, after January 5

| # | What the viewer notices | Cause | Fix |
|---|---|---|---|
| 1 | On a slow connection, new videos may not appear at launch | `FeedTask.bs` downloads the feed uncompressed (245 KB, 34 KB compressed) and gives up after 5 seconds without trying again | `xfer.EnableEncodings(true)`, a longer wait, one retry |
| 2 | The selection jumps back to the first video a moment after launch, if the viewer has already started browsing | `applyFeed` calls `selectSection`, which always jumps to `[0, 0]` | Remember the selected video's ID and select it again |
| 3 | Rarely, after the first video, the next or selected video is the wrong one | If the new feed arrives while a video is playing, `applyFeed` replaces `m.feedRoot` but the list on screen keeps the old content. Positions then point into two different feeds | Keep the new feed aside and apply it in `stopPlayback` |
| 4 | Letting Premieres & On Now play on ends in the STANDBY card and the station ID test tone | `playNextInRow` plays every entry. Watch Everything already skips the station ID | Skip `ch62-live-slot` (unless live) and `ch62-station-id` |
| 5 | A film watched halfway in one row starts from the beginning in another | Resume points are saved per entry ID, and one video can have up to three entries | Save them per video address, and read the old ones once |
| 6 | None yet; a risk as the catalog grows | Resume points for removed videos are never deleted, and Roku's storage for an app is small | Delete those not in the feed after it loads |
| 7 | "No stream URL is configured…" is always English | `startPlayback` doesn't use `tr()` | Use `tr()` and add it to the translations |
| 8 | "MUSIC DOCUMENTARY" and several language names are always English | Missing from `src/locale/` | Add them |
| 9 | Without internet, Roku may not pick the right captions for 4 languages | The feed inside the package still has the old language codes (see below) | `npm run sync-feed -- --bundle --roku-release` as part of the release |

## Fixed on 2026-12-22, outside the app

| What was wrong | Fix |
|---|---|
| French, German, Greek and Chinese captions had codes Roku doesn't document (`fra deu ell zho`). [Roku's content metadata page](https://github.com/rokudev/dev-doc/blob/v2.0/docs/DEVELOPER/getting-started/architecture/content-metadata.md) (its GitHub copy; the live site wasn't readable) asks for ISO 639-2/B and uses the code to match captions to the audio language | 16 entries now say `fre ger gre chi`, in both feeds. **Reaches viewers at the next publish.** Not yet tested on a Roku |
| Studio saved only the feed for older Rokus, so its edits and the ON AIR switch wouldn't reach Roku 1.4.0 and newer | It saves `feed-v2.json` and generates `feed.json` |
| After going off air, the STANDBY card stayed first in the row | It moves back to the end |
| Adding a video again removed its captions | They are kept |
| Two videos with titles in, say, Russian got the same ID, so the second replaced the first | Each gets its own ID |
| `npm run add-video` crashed | Rewritten, with uploads and captions |

## Damaged videos

On 2026-12-22, 64 pieces of 25 videos (out of 113,200 pieces in 142 videos) returned error 502, which can stop a video or make it stutter. The likely cause is [Bunny's Frankfurt storage failure](https://status.bunny.net/incidents/xcpqc4l7lx29) of December 15.

All 25 were uploaded again as new videos, 9 from the originals and 16 from the full-length MP4 that Bunny keeps of each video. Every piece of every new copy was checked.

**Don't delete the 25 old videos or their caption folders yet.** The feed inside the Roku 1.4.1 package still uses them when a Roku can't download the current one. They can go after a later Roku release with an updated feed inside.
