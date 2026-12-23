# Spike: how to get captions into Apple's player

Run on 2026-12-22 against the live Bunny streams. The code here is throwaway test code, not app code.

**What this proves, and what it doesn't.** The tests ran on the Mac mini (macOS 27.2.1, AVFoundation), because no tvOS simulator runtime is installed and no Apple TV is paired. tvOS uses the same framework, but every result below still has to be confirmed on a real Apple TV in Sprint 1 (story ATV-103).

## Results

Test video: `0a68567e-3b21-4ebd-aedb-88785cc20125` (the Russian short, five caption languages). The first Russian line should appear at 3.000 s and the second at 17.500 s.

| Test | First line | Second line | Verdict |
|---|---|---|---|
| Wrapper pointing at Bunny's own `.vtt` | 1.558 s | 16.058 s | Captions show, but 1.44 s early |
| Wrapper with our own `.vtt`, no timing header | 1.558 s | 16.058 s | Same error |
| **Wrapper with our own `.vtt` plus `X-TIMESTAMP-MAP`** | **3.000 s** | **17.500 s** | **Exact** |
| Playlists supplied in-app (`AVAssetResourceLoaderDelegate`) | none | none | Fails: error -12881, "custom url not redirect" on the `.vtt` |
| Bunny's playlist as it is today | none | none | Our caption tracks aren't there |

Why captions run early: Bunny's video doesn't start at timestamp zero. It starts at about 1.44 s, and a caption file without a timing header is read as if it started at zero.

Other findings:

- **All language tags came through correctly**, including `zh-Hans` and `zh-Hant` as separate choices (video `3e2612cc-3c99-4105-a287-666f59953cd9`).
- **Naming the film's spoken language turns captions on automatically.** With the audio marked `ru`, a player set to English picked the English captions by itself. The feed doesn't hold a clean language code for this yet.
- **A missing caption file stops playback.** With a 404 `.vtt` selected, the video never started. With captions off, the same video played normally. The app needs a fallback, and the feed check has to catch missing files.
- **macOS 27 offered its own "English (US) Transcribed" track** on Bunny's plain playlist. That is the system's generated-subtitles feature. Whether tvOS does the same for our streams is UNVERIFIED.

## Scrubbing thumbnails

Bunny has no I-frame playlist. `gen-iframes.mjs` builds one that points into Bunny's existing 240p files, so nothing extra has to be hosted except a small text file (about 20 KB for a 10-minute film).

| Playing at 8x for 10 s | Distinct frames shown | Player reports fast-forward support |
|---|---|---|
| With the I-frame playlist | 81 | yes |
| Without it | 24 | no |

Rewind was not proven: the test started too close to the beginning of the film. At 16x with captions on, the clock stayed at 4.0 s in a test with no video output attached, so high speeds need checking on a real device.

## Survey of all 142 Bunny videos

- 142 of 142 playlists and posters load. All 140 caption tracks load on both GitHub Pages and Bunny, with identical timings.
- The first two pieces of every quality level were checked too (1,314 files). Two failed every time with error 502: `art-paik-2-cage` at 480p and `art-dead-air` at 240p. Later pieces weren't checked.
- First video timestamp: between 1.4333 s and 1.4417 s, depending on the encode. The generator reads it for each video instead of assuming one number.
- Highest quality: 89 videos at 1080p, 52 at 720p, and 1 small portrait video (`otr-space-radio`, 282x352). All are 8-bit H.264, so there is no 4K or HDR to offer.

## Run it again

On the PC:

```
node gen-wrapper.mjs <bunny-guid> <output-folder>
node gen-iframes.mjs <bunny-guid> <output-folder>/a3-own-vtt-map
```

On the Mac, with this folder and the output copied over:

```
swiftc -O probe.swift -o probe
node serve.mjs <output-folder> 8362 &
./probe http://127.0.0.1:8362/a3-own-vtt-map/master.m3u8 ru 24
```

`probe` prints each caption with the time the player showed it. Compare that with the `.srt`.
