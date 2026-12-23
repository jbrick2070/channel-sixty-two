# Roku bugs

Found on 2026-12-22 by reading the code, the feed and Roku's documentation.

## Fixed in version 1.5.0 (goes out with 1.6.0)

| # | What the viewer noticed | Fix |
|---|---|---|
| 1 | On a slow connection, new videos might not appear at launch | The feed is downloaded compressed (34 KB instead of 245 KB), with 10 seconds instead of 5 and one more try |
| 2 | The selection jumped back to the first video a moment after launch | The selected video is remembered by its ID and selected again |
| 3 | Rarely, after the first video, the next or selected video was the wrong one | A feed that arrives during a video waits until the video is closed |
| 4 | Letting Premieres & On Now play on ended in the STANDBY card and the station ID test tone | Both are skipped when videos play one after another. They can still be chosen |
| 5 | A film watched halfway in one row started from the beginning in another | Resume points are saved per video address. Those saved by older versions still work |
| 7 | "No stream URL is configured…" was always English | Translated |
| 8 | "MUSIC DOCUMENTARY" and several language names were always English | Translated |
| 9 | Without internet, Roku might not pick the right captions for 4 languages | The package has the current feed inside |

1 to 5 were tested on the Roku Express with a feed that failed once and then arrived 6 seconds late.

## Still open

| # | What the viewer notices | Cause | Fix |
|---|---|---|---|
| 6 | None yet; a risk as the catalog grows | Resume points for removed videos are never deleted, and Roku's storage for an app is small | Delete those not in the feed after it loads |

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

**Don't delete the 25 old videos or their caption folders yet.** The feed inside Roku 1.3.2 still uses them when a Roku can't download the current one. They can go once 1.5.0 is public and Rokus have updated.
