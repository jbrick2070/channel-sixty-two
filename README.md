# Channel 62 1/2

Public **Roku Streaming Store** channel built with **BrighterScript** and **Roku SceneGraph (RSG 1.3)** for **radio, movies, art, documentaries, music, experiments, and coding**:

- **Old-Time Radio** (public-domain radio videos & visualizers)
- **Video Art** (generative loops, CRT visuals, experimental pieces)
- **App Demos** (builder walkthroughs & software showcases)
- **Livestreams** (HLS `.m3u8` live broadcast slot + VOD fallback)

## Project Structure

- `src/manifest` — Roku channel manifest (`rsg_version=1.3`, `ui_resolutions=fhd`, `supports_input_launch=1`)
- `src/source/main.bs` — Entry point with cold/warm deep linking (`roInput`) and `roAppMemoryMonitor`
- `src/source/feedParser.bs` — Shared JSON-to-SceneGraph feed parser
- `src/components/MainScene.xml|bs` — Broadcast + Rails home UI, `AppLaunchComplete` beacon, fullscreen `Video` player with auto-play next
- `src/components/PlayAlong.xml|bs` — The code visualizer *We Like You! in Code*: a film drawn in advance, with live answers to the remote (its drawing scripts are in `roku-visualizer/`)
- `src/source/LiveShow.brs`, `src/source/LiveOpening.brs` — *We Like You! Live* and the channel's opening: drawn by the Roku itself with `roScreen` on top of the open scene, 60 pictures a second (how it works: `roku-visualizer/live/README.md`)
- `src/components/FeedTask.xml|bs` — Background HTTPS feed refresh from `remoteFeedUrl`
- `src/components/RailItem.xml|bs` — 16:9 poster tile component
- `src/data/feed.json` — Bundled instant-boot catalog (with local `pkg:/media/channel62_id.mp4` station ID clip)
- `docs/` — GitHub Pages static site (`feed-v2.json`, generated `feed.json`, captions, `live/` with the live show's film pictures, public-store `privacy.html`)
- `scripts/deploy.mjs` — Lints, builds, and sideloads to your Roku via `roku-deploy`
- `scripts/test-deeplink.mjs` — Tests cold (`/launch/dev`) and warm (`/input`) ECP deep links
- `assets/source/channel62-half-base.jpg` — Clean 62 ½ broadcast test-card base artwork
- `assets/source/channel62-testcard.jpg` — Generated 1920x1080 Channel 62 1/2 master front card (`CHANNEL` header + 7 minimalist icons)
- `AGENTS.md` — Roku hardware/developer setup notes for local tools and future AI sessions
- `scripts/generate_assets.py` — Generates broadcast-safe channel icons, splash screens, test-card UI backdrop, posters, and `channel62_id.mp4`

## Quick Start

1. Copy `.env.example` to `.env` and fill in your Roku IP (`192.168.26.140`) and password/password file path (`.env` is gitignored).
2. Verify lint + BrighterScript build:
   ```bash
   npm run verify
   ```
3. Sideload onto your Roku on the local network:
   ```bash
   npm run deploy
   ```
4. Test Roku deep linking (mandatory for public store certification):
   ```bash
   npm run deeplink -- launch ch62-station-id short-form
   npm run deeplink -- input ch62-station-id short-form
   ```

## Channel 62 1/2 Studio (Desktop App)

Double-click [Channel62-Studio.cmd](file:///d:/channel-sixty-two/Channel62-Studio.cmd) or run `npm run studio` to open the standalone Windows desktop app (**Channel 62 1/2 Studio**) for:
- Reordering, editing, or deleting items in your channel rows with thumbnail previews
- Uploading local videos to Bunny Stream, or adding external HTTPS / HLS URLs
- Adding `.srt` captions to a new or existing video
- Building Old-Time Radio MP4s from audio + cover art
- Flipping the **ON AIR LIVE** switch for `.m3u8` livestreams
- One-click publishing `docs/` to GitHub Pages and sideloading builds to your Roku

## Updating Content Without Rebuilding the App

`docs/feed-v2.json` is the only feed file to edit. Roku 1.4.0 and newer read it. `docs/feed.json`, for older versions, is generated from it: Studio and `add-video` do that by themselves, and after editing by hand you run `npm run sync-feed`. Viewers get the change after the next push to `main`.

```bash
# upload a video to Bunny, with captions, and put it first in a row
npm run add-video -- --file "C:\path\to\video.mp4" --row visual-shorts --title "My Video" --captions "en=C:\path\en.srt,es=C:\path\es.srt"
# link a video that is already online
npm run add-video -- --url "https://cdn.example.com/episode.mp4" --row radio-features --title "Radio Show" --duration "28:30"
# add captions to a video that is already in the feed
npm run add-video -- --id my-video --captions "de=C:\path\de.srt"
```

A wrong `--row` prints the list of rows. `npm run test:tools` tests both tools on copies of the feed. `npm run check-videos` re-checks the video pieces that failed last time (`-- --all` checks the whole catalog, about 10 minutes).

The copy inside the Roku package, `src/data/feed.json`, changes only when making a Roku release: `npm run sync-feed -- --bundle --roku-release`.

### Converting Audio + Art to Roku-Ready MP4 with FFmpeg

```bash
ffmpeg -loop 1 -i cover.jpg -i episode.mp3 \
  -c:v libx264 -tune stillimage -pix_fmt yuv420p -r 24 \
  -c:a aac -b:a 128k -shortest -movflags +faststart episode.mp4
```

## Public Streaming Store Pre-Submit Checklist

- [x] `rsg_version=1.3`, `ui_resolutions=fhd`, `supports_input_launch=1`
- [x] `roAppMemoryMonitor` enabled and wired to `MainScene`
- [x] Cold (`Main(args)`) and warm (`roInputEvent`) deep linking
- [x] `AppLaunchComplete` signal beacon fired once home UI loads
- [x] Non-transparent `1920×1080` and `1280×720` splash screens + `540×405` / `290×218` icons
- [x] Broadcast-safe color palette (`#161616`–`#EBEBEB`)
- [x] Free & ad-free (exempt from RAF and Roku Pay)
- [ ] Host `docs/privacy.html` and `docs/feed.json` over HTTPS (GitHub Pages or custom domain)
- [ ] Verify public-domain rights for all old-time radio items
- [ ] Run Roku Dashboard **Static Analysis** and **App Behavior Analysis** before final store submit
