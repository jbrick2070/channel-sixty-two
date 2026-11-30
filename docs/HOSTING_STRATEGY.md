# Channel 62 — Long-Term Hosting & Scaling Strategy

GitHub Pages is great for launching quickly, hosting `docs/feed.json`, `docs/privacy.html`, and a handful of smaller clips (`< 45 MB`). As your library of Old-Time Radio shows, Video Art, and App Demos grows, use this three-stage path so you never have to rewrite your Roku app.

## Phase 1: Now (GitHub Pages Only)
- **What lives here:** `docs/feed.json`, `docs/privacy.html`, `docs/index.html`, and short clips under `~45 MB` in `docs/media/`.
- **Limits to watch:** GitHub warns on files `> 50 MB`, hard-blocks files `> 100 MB`, and GitHub Pages enforces a soft `1 GB` site limit and `100 GB/month` bandwidth cap.
- **How Channel 62 Studio helps:** Shows total `docs/media/` usage and warns if an encoded video approaches GitHub limits.

## Phase 2: Growing Library (Cloudflare R2 + GitHub Pages Feed)
- **Keep on GitHub Pages:** `docs/feed.json` and `docs/privacy.html` (tiny text files, free HTTPS, versioned in git).
- **Move video/audio files to Cloudflare R2:**
  - **10 GB/month storage free**
  - **\$0 egress bandwidth fees** (even if thousands of Roku viewers stream your channel)
  - Public bucket URL (`https://pub-xxxx.r2.dev/...` or custom domain like `media.yourdomain.com`)
- **How to switch:** Upload big MP4s (30–60 min OTR episodes, high-bitrate video art) to R2, then paste the `https://...` URL into the **Add Video / URL** tab in **Channel 62 Studio**. Zero changes needed in the Roku app!

## Phase 3: Regular Livestreams (HLS `.m3u8`)
- Roku streams live video natively over **HLS (`.m3u8`, H.264 + AAC)**.
- **Options:**
  1. **Self-hosted (Free on a VPS or home box with HTTPS):** Run **Owncast** or **MediaMTX** -> push RTMP from OBS -> paste your public `https://.../stream.m3u8` URL into the **ON AIR Live Switch** tab in Channel 62 Studio.
  2. **Managed low-maintenance:** **Cloudflare Stream** or **Mux** (OBS RTMP in -> global CDN `.m3u8` out).
