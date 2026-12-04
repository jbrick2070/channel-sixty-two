# Channel 62 — Agent & Project Setup Notes

## Roku Target & Credentials
- **Developer Portal:** `https://developer.roku.com` (Owner: Jeffrey A Brick / `jbrick2070@gmail.com`, Individual account, Channel ID: `898106`, Access Code: `Channel62`)
- **Public Roku Channel Store URL:** `https://channelstore.roku.com/details/76f0b7645947c67481c1250c2ee94b06:8ff428bd96feceafce3e378cdbb94f9c/channel-62-1-2` (`https://my.roku.com/account/add?channel=Channel62`)
- **Target Test Hardware:** Roku Express (`3960S2`), Roku OS `16.0.4`, native UI `720p` (Developer Mode enabled)
- **Local Config (`.env`, gitignored):**
  - `ROKU_HOST=192.168.26.140`
  - `ROKU_USERNAME=rokudev`
  - `ROKU_PASSWORD_FILE=C:\Users\jeffr\.ssh\roku.txt`
- **Security Rule:** Never read, echo, log, or commit the contents of `C:\Users\jeffr\.ssh\roku.txt`, `C:\Users\jeffr\.ssh\roku-signing-password.txt`, or `.env`. Use `scripts/deploy.mjs` and `scripts/package.mjs` (via `scripts/roku-env.mjs`) to deploy and sign Store packages.
- **Bunny.net Media Hosting:** Connected via the global `bunny-stream` Antigravity plugin (`C:\Users\jeffr\.gemini\config\plugins\bunny-stream\`), reading `BUNNY_KEY_FILE=C:\Users\jeffr\.ssh\bunnynetkey.txt` from `C:\Users\jeffr\.gemini\config\connectors\bunny-stream\.env`. Never read or log `bunnynetkey.txt`.
  - **Channel 62 Bunny Stream Library ID:** `825880`
  - **Pull Zone ID / CDN Hostname:** `7107253` / `vz-7a3163dd-09e.b-cdn.net` (`https://vz-7a3163dd-09e.b-cdn.net/<guid>/playlist.m3u8`)

## Key Commands
- `npm run assets` — Regenerate Roku icons (`540x405`, `290x218`), splash screens (`1920x1080`, `1280x720`), posters, and `src/media/channel62_id.mp4` from `assets/source/channel62-testcard.jpg`.
- `npm run verify` — Run `@rokucommunity/bslint` + BrighterScript compiler (`bsc`).
- `npm run deploy` — Lint, compile `out/channel-sixty-two.zip`, and sideload onto the Roku at `ROKU_HOST`.
- `npm run package` — Generate/reuse Roku signing key, sideload, sign on hardware, and download `out/channel-sixty-two.pkg` for Roku Store submission.
- `npm run deeplink -- launch <contentId> <mediaType>` — Test cold ECP deep link (`/launch/dev`).
- `npm run deeplink -- input <contentId> <mediaType>` — Test warm ECP deep link (`/input`). Note: if ECP returns `403`, enable *Settings > System > Advanced system settings > Control by mobile apps* on the Roku.

## Public Store Certification Requirements Baked In
- `src/manifest` sets `rsg_version=1.3`, `ui_resolutions=fhd`, `supports_input_launch=1`.
- All UI coordinates and dimensions in `src/components/*.xml` are divisible by 3 so `ui_resolutions=fhd` scales cleanly to the `720p` Roku Express.
- Colors stay within Roku broadcast-safe bounds (`#161616` to `#EBEBEB`).
- `src/source/main.bs` wires `roAppMemoryMonitor` and `roInput` (`roInputEvent`) on a shared `roMessagePort`.
- `src/components/MainScene.bs` fires `signalBeacon("AppLaunchComplete")` after the initial feed renders.
- `docs/feed.json` and `docs/privacy.html` are prepared for GitHub Pages (`https://jbrick2070.github.io/channel-sixty-two/`).
