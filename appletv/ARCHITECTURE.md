# Channel 62 for Apple TV: architecture

Written 2026-12-22. Built since then: the feed tools (section 2), loading the feed from the web (`Feed/FeedStore.swift`) and captions (section 5, `Captions/`). Facts marked UNVERIFIED still need a check.

## 1. The rule that decides everything

The app is a shell and the feed is the catalog. Adding, removing, renaming or reordering videos, rows and tabs happens only in the feed. An App Store release is needed only for new features, layout changes and bug fixes.

## 2. What was broken and had to be fixed first

The brief assumed the add-a-video tools worked. They didn't, and the Apple TV app would have inherited the problem. **Everything in this table except its last row was fixed on 2026-12-22** (ATV-001 and ATV-002). The table shows how it was before.

| Finding | Evidence | Effect |
|---|---|---|
| `npm run add-video` crashes | `scripts/add-video.mjs:66` reads `feed.rows`; the feed now has `sections` | Nobody can add a video with it |
| `add-video` doesn't upload to Bunny | It encodes into `docs/media/`, which GitHub Pages serves | Big files would fill GitHub's 1 GB limit |
| Neither tool can add captions | No caption option in `add-video.mjs` or `media_ops.py` | Captions are added by hand |
| Running `add-video` again on a video wipes its captions | It replaces the whole entry | Captions vanish without a warning |
| Studio saves only `docs/feed.json` | `DOCS_FEED_PATH` in `scripts/studio/media_ops.py` | Roku 1.3.2 and older read that file. **Roku 1.4.0 and newer read `feed-v2.json`, so once 1.5.0 is public, Studio's changes and its ON AIR switch stop reaching viewers** |
| Three hand-synced feed files | `docs/feed.json`, `docs/feed-v2.json`, `src/data/feed.json` | They can drift. `feed.json` differs by design: 5 tabs, with Data Media placed first inside App Demos |
| No check before publishing | Studio pushes straight to `main`, and `pages.yml` deploys whatever arrives | One bad entry reaches viewers |

**Decision:** `docs/feed-v2.json` becomes the only file that people and tools edit. `npm run sync-feed` produces `feed.json` for Roku devices that haven't updated yet. Studio and `add-video` run it by themselves.

I couldn't tell which Roku version is public today. If it is 1.3.2 or older, `feed.json` is what viewers see right now, so it must keep working exactly as it does.

## 3. Adding a video, end to end

```mermaid
flowchart TD
  A[Video file] -->|Studio or npm run add-video| B[Bunny Stream]
  A2[.srt caption files] --> C
  B --> C[docs/feed-v2.json<br/>the one edited file]
  C --> D[sync-feed<br/>writes legacy feed.json]
  C --> E[build-hls<br/>playlists, timed captions, scrubbing data]
  D --> F{validate-feed}
  E --> F
  F -->|problem found| X[Stop. Nothing is published]
  F -->|all good| G[Push, then GitHub checks again and deploys]
  G --> H[Roku app reads feed-v2.json]
  G --> I[Apple TV app reads feed-v2.json]
  I --> J[Top Shelf, search and Siri lists update from the same feed]
```

One command, `npm run publish-check`, runs `sync-feed`, `build-hls` and `validate-feed` in that order. `add-video` and Studio both call it, so the person adding a film never runs the steps by hand.

GitHub Pages lets browsers and apps keep a file for 10 minutes (`max-age=600`, measured), so a change shows up within about 10 minutes of the deploy.

`src/data/feed.json` is the copy inside the Roku package. It is updated only by `sync-feed --bundle`, which is run when making a Roku release. Version 1.5.0 has the feed of December 23, 2026 inside.

## 4. Feed changes

Every new field is optional. Roku ignores them, because `src/source/feedParser.bs` reads only the fields it names.

```jsonc
{
  "channel": {
    "hls": { "base": "https://jbrick2070.github.io/channel-sixty-two/hls/" },
    "live": { "url": "https://…/video.m3u8", "title": "Live from the studio", "startsAt": "2027-02-14T03:00:00Z" },
    "topShelf": ["featured-doorbell-under-fifth-avenue"],
    "captionSearch": "https://jbrick2070.github.io/channel-sixty-two/hls/captions.json",
    "channels": [{ "number": 1, "title": "Premieres", "rows": ["live"] }],
    "strings": { "Radio — Japanese": { "de": "Radio — Japanisch" }, "FEATURED PREMIERE": { "de": "PREMIERE" } }
  },
  "sections": [{
    "id": "shakespeare", "title": "Shakespeare",
    "symbol": "theatermasks",
    "rows": [{ "id": "shakespeare-en", "title": "…", "items": [{
      "audioLanguage": "ru",
      "durationSeconds": 600.4,
      "addedAt": "2026-12-22",
      "previewUrl": "https://…/playlist.m3u8",
      "titles": { }, "descriptions": { },
      "chapters": [{ "t": 0, "title": "Opening" }],
      "subtitleTracks": [{ "language": "chi", "label": "…", "url": "…", "tag": "zh-Hant", "kind": "subtitles" }]
    }] }]
  }]
}
```

| Field | Why | If missing |
|---|---|---|
| `channel.hls.base` | Where the generated playlists live. One line to change if hosting moves | App plays `streamUrl`, without captions |
| `channel.live` | One permanent live address (section 8) | No live features |
| `channel.topShelf` | Item IDs to feature on the Apple TV home screen | First 8 items of the first row |
| `channel.strings` | Translations of section, row and category names, looked up by the English text. **Without this, a new row would stay in English until an app release**, because Roku keeps its translations inside the app. The first version is filled from `src/locale/` | Built-in translation, then the English text |
| `titles`, `descriptions` | Translations of one film's title and description | The plain `title` and `description` |
| `symbol` | Tab icon (SF Symbols name) | A generic play icon |
| `appleTV` (on an item) | `false` hides one film on Apple TV only, `true` shows one that the app itself holds back (`Feed.waiting`). Written exactly like this, with a big TV | Shown, unless it's in `Feed.waiting` |
| `audioLanguage` | Spoken language, so captions can switch on by themselves | Taken from the table below |
| `channel.captionSearch` | Every caption line with its time, for search inside films | Search covers titles only |
| `channel.channels` | Names, numbers and rows of the always-on channels | Every row with at least 30 minutes of film becomes one |
| `durationSeconds` | Exact length, written by `build-hls`. Channels need it, and `durationLabel` is only a rounded text | Film is left out of the channels |
| `addedAt` | For the NEW mark, written by `add-video` | No mark |
| `previewUrl` | Short clip for Top Shelf | Still picture |
| `chapters` | Chapter times and names | No Chapters tab |
| `tag`, `kind` | Exact caption language and type | Taken from the caption's file name; type is `subtitles` |

**Language rules.** The feed uses `chi` for both Chinese scripts, so the language comes from the caption file name (the three-letter codes in the feed follow Roku's rule, ISO 639-2/B):

- `zh` becomes `zh-Hans` (all three current files were checked and are Simplified) and `zht` becomes `zh-Hant`.
- `es` becomes `es-MX` when the label says "(MX)", otherwise `es`.
- Every other code (`be de el en fr ga hi it ja ko pa pt ru th zu`) is used as it is.
- Apple's player shows its own name for a language, not our label. "isiZulu" appears as "Zulu", and "English / Chinese" appears as "English".

Starting values for `audioLanguage`, from today's `language` text:

| Feed text | Code | Feed text | Code |
|---|---|---|---|
| English, English / ES-MX, English / ES-MX Subs | `en` | Greek / EN | `el` |
| Spanish (MX) / EN | `es-MX` | Mandarin | `zh` |
| Español | `es` | Japanese | `ja` |
| Français | `fr` | Italiano | `it` |
| Russian | `ru` | Português | `pt` |
| Punjabi | `pa` | Visual | none |

**Entries the app must skip or replace:**

- `ch62-live-slot` and `ch62-station-id` stream from `pkg:/`, a path that exists only inside the Roku package. The app hides both. If Studio has switched the live slot to a real address, the app shows it as the live card, even without `channel.live`.
- A `pkg:/images/…` poster becomes the built-in placeholder.
- The same video can appear under up to three IDs (224 entries, 144 different videos). Resume points and "Watch Everything" use the video itself, not the entry ID.

## 5. Captions: the decision

**Changed on 2026-12-23: option (d), built.** The app writes the playlist itself, when a film opens, and serves it to Apple's player from a tiny web server inside the app (127.0.0.1, only reachable on that Apple TV). Nothing extra has to be generated or published: a new film in the feed has its captions at once. The spike had measured options (a) to (c); details are in [the spike report](spikes/caption-wrapper/README.md).

| Option | Result | Decision |
|---|---|---|
| (a) Generated playlist pointing at Bunny's video and **our** `.vtt` with a timing header | Exact timing, system subtitle menu, correct language tags | Works, but every film needs extra files on the web. Still the way to get scrubbing pictures |
| (a) Same, pointing at Bunny's own `.vtt` | Captions 1.44 s early | Rejected |
| (b) Playlists built inside the app, handed over with `AVAssetResourceLoaderDelegate` | The player refuses caption files from an in-app address, so they must be hosted anyway | Rejected: more code for no gain |
| (c) Drawing captions ourselves | Not tested. We'd have to rebuild the subtitle menu, the viewer's caption style, Picture in Picture and AirPlay support | Rejected |
| **(d) Playlists built inside the app, served from 127.0.0.1** | Same result as (a). Checked 2026-12-23: all 106 films with captions open in Apple's player on the Mac with the right languages, all 233 caption files are read completely, and in the simulator a line that starts at 9.733 s is on screen at 9.75 s | **Built** |

How (d) works, in `app/Channel62TV/Captions/`:

- The app reads Bunny's own playlist, copies its quality levels with full addresses, and adds the spoken language and one entry per caption file. With the spoken language named, the player turns captions on by itself for a viewer who speaks another one. Someone with captions always on, whose language a film doesn't have, would get none from the player; the app then picks another of their languages, else English, else the first (`FilmPlayer.help`). It looks at what the player really chose, also when the setting changes during a film. Once the setting is no longer "always on", the player decides again.
- Caption files are converted from the feed's `.srt` when the player asks for them. All films use one start time, 1.4375 s, because the first picture of all 144 lies between 1.433 and 1.442 s.
- A missing caption file becomes an empty one, so the film still plays. If the player can't open our playlist within 30 s (starting value), or says it can't, the film starts from Bunny without captions.
- The words sit on the dial's deep purple box, through a `STYLE` block in the caption file. `textStyleRules` had no effect on tvOS 27.3.
- When the app comes back from sleep, it asks its own server for a sign of life and restarts it at the same address if there is none. UNVERIFIED on a real Apple TV.
- Whoever picked another caption style in the Apple TV's Settings gets exactly that one, without our `STYLE` block, because the player would let ours win. The app sees it by the name of the active style (`MACaptionAppearanceCopyActiveProfileID`). A change during a film loads the film again at about the same second. A paused film waits with that until it plays on: loaded while paused, Apple's time bar jumped to the beginning (tvOS 27.3 simulator).
- The dial draws its captions itself. It starts with the lines built into the app and takes the web's as soon as they arrive, so new and corrected translations show up there too.
- The dial's captions follow the viewer's own caption style too: font, colours and size (`CaptionLook.swift`). Without one, they're white on deep purple. They stand on the upper edge of the dial's words, however large those are.
- `Info.plist` allows local connections (`NSAllowsLocalNetworking`). All other traffic stays https.
- For watching together (ATV-502), the address differs on every Apple TV. `AVPlayerPlaybackCoordinator` needs the film's ID as its identifier.

The rest of this section describes option (a). It isn't built.

`scripts/build-hls.mjs` writes one folder per Bunny video:

```
docs/hls/<bunny-guid>/
  master.m3u8     Bunny's own quality levels (copied line by line), audio language, captions, scrubbing data
  <code>.m3u8     one per caption track
  <code>.vtt      converted from the .srt, with X-TIMESTAMP-MAP set to this video's first timestamp
  iframes.m3u8    scrubbing thumbnails, pointing into Bunny's 240p files
docs/hls/index.json   fingerprints, so unchanged videos are skipped
```

Rules for the generator:

- Read the first video timestamp from each video. Today they fall between 1.433 s and 1.442 s.
- Copy each video's own `#EXT-X-STREAM-INF` lines, because the quality levels differ between videos.
- Running it twice changes nothing. `--check` writes nothing and exits with an error if any folder is out of date.
- Retry a failed download three times. If the 240p opening piece is broken, read the timestamp from another quality level.
- Build a folder for every Bunny video, including the 37 without captions, because they still gain scrubbing thumbnails.

Size: about 3 MB of scrubbing data plus 2 MB of captions today, and roughly 50 MB at ten times the catalog. GitHub's limit is 1 GB per site.

| What can go wrong | What the viewer would see | Protection |
|---|---|---|
| A caption file is missing | **The video never starts** (measured) | `validate-feed` blocks it. The app also waits 8 s (starting value), then plays Bunny's plain stream and says captions are unavailable |
| Bunny re-encodes a video | Broken quality level or drifting captions | `build-hls --check` in `validate-feed`, and a weekly GitHub run |
| GitHub Pages is down | No captions, no feed update | Saved feed plus Bunny's plain stream |
| Bunny adds captions to its own playlists | Nothing breaks | Clear `channel.hls.base` in the feed; no app release |

The same playlists could later give Roku proper HLS captions. That needs a new Roku release.

## 6. The check before publishing

`npm run validate-feed` stops the publish and names the entry when it finds:

1. A missing or duplicate `id`, or a missing `title`, `streamUrl` or `posterUrl`.
2. Two copies of a video that disagree on captions, language or duration.
3. A playlist, poster or caption address that doesn't load, or a broken opening piece at any quality level.
4. A caption language outside the known list, or two tracks with the same language on one video.
5. A caption line that ends after the video does.
6. A missing or out-of-date `docs/hls` folder.
7. A `feed.json` that doesn't match what `sync-feed` would write.
8. A `pkg:/` address on anything except the two known standby entries.
9. A section, row or category name with no translation. This one is a warning and doesn't stop the publish.

`--offline` skips the network checks for a quick local run. In GitHub, `pages.yml` gets a `validate` job that `deploy` depends on, so a bad push can't go live even if someone skips the local check.

Two entries fail rule 3 today: `art-dead-air` (240p) and `art-paik-2-cage` (480p).

## 7. The app

**Minimum system: tvOS 26.0.** tvOS 27 dropped the Apple TV HD and the first Apple TV 4K; tvOS 26 is their last version. Starting at 26 keeps them, and newer features switch on where the system supports them. Apple currently requires the tvOS 26 SDK or later for uploads, and the Mac has 27.3.

**Layout of the project** (`appletv/app/`):

| Part | Job |
|---|---|
| `Channel62TV` (app) | SwiftUI screens, navigation, settings, the intro |
| `TopShelf` (extension) | Live, Continue Watching and moving previews on the Apple TV home screen |
| `Channel62Kit` (local Swift package) | `Feed` (models, loading, saving), `Playback`, `Library` (resume points, My List), `Live`, `Channels`, `Search`. No screens, so it can be tested quickly |

No outside libraries.

**Reading the feed safely.** Each list is read item by item. A bad item is skipped and logged, and the rest of the feed still loads. Unknown fields are ignored. If a whole feed is unreadable or empty, the app keeps the last good one.

**Loading order:**

1. Show the saved feed at once, or the copy built into the app on first launch.
2. Ask GitHub for a newer one, using the saved `ETag` so an unchanged feed costs almost nothing.
3. Swap in the new feed without moving the viewer's focus and never during playback, the intro, or while somebody looks through the rows further down.
4. Check again when the app returns to the screen, and every 10 minutes while the home screen is showing.

tvOS may delete saved files when space is short, so the built-in copy is always there as the last resort. Every app version saves its own copy, so an update never starts with a list older than the one it brought along. The intro always uses the built-in copy, which fits its posters and clips.

**Film lengths come from the feed alone:** `durationSeconds` if it's there, else `durationLabel`. The dial's schedule is worked out from them, so a length known only to one app version would put its dial at another second than everyone else's.

**Ten times the catalog.** A 2,240-entry feed (1.7 MB) decoded in about 10 ms on the Mac mini. An Apple TV HD is far slower, so ATV-801 measures it on the device. GitHub compresses today's 245 KB feed to 34 KB in transit. Rows and cards load only as they come on screen, and posters (1920x1080, about 135 KB) are shrunk to card size before they are kept in memory.

**Playing a video:**

1. Use the generated playlist when there is one, otherwise `streamUrl`.
2. Hand it to `AVPlayerViewController` with title, description, artwork and category.
3. Resume from the saved point when it is past 10 s (the Roku rule).
4. Offer the next item near the end. At the end, clear the resume point if playback got within 15 s of the finish (the Roku rule).
5. If the video isn't ready in 8 s, switch to Bunny's plain stream.

**Resume points.** Saved on the device first, then in iCloud's key-value store, one small entry per video with position, length and time. That store allows 1,024 entries and 1 MB, so the app keeps the newest 500 (starting value). When two devices disagree, the newer one wins. The `runs-as-current-user-with-user-independent-keychain` setting gives each person on the Apple TV their own history. The Top Shelf extension needs the same setting.

## 8. Going live

**The aim: press Start Streaming in OBS and the app goes on air by itself.** No feed edit, no push, no app update.

1. A live provider gives the channel one permanent address. It goes into `channel.live.url` once.
2. The app checks that address at launch, when it returns to the screen, and every 60 s (starting value) while browsing.
3. When the stream is running, the ON AIR card moves to the front of Featured with a red badge, and one press plays it. Top Shelf shows it first.
4. When it stops, the card disappears. Two failed checks in a row are needed, so a short drop-out doesn't make it flicker.
5. If `startsAt` is in the future, the card shows the date and time.

The app never leaves an empty "standby" card on screen, because App Review can treat that as placeholder content.

| Provider | What it costs | Good | Not so good |
|---|---|---|---|
| **Cloudflare Stream Live (recommended now)** | $1 per 1,000 minutes watched, plus at least $5 a month for storage, because recording must be on for Apple TV and Roku playback. Sending and encoding are free | One permanent address per channel; reports live or idle; records the show | A new account and a second video provider |
| **Bunny Stream Live (switch when it's ready)** | Free encoding during the preview, then a proposed $0.03 a minute at 1080p ($1.80 an hour), plus delivery | Same company as the rest of the channel. A "Channel" stream keeps one permanent link | Closed preview by invitation; needs a new video library; no live captions; Channel streams can't be recorded |
| Your own PC (MediaMTX, Owncast) | Free | Full control | Opens your home network to the internet, and your upload speed limits the audience. Not recommended |

Example on Cloudflare: a one-hour show with 25 viewers is 1,500 minutes, about $1.50.

Moving between providers means changing one line in the feed. After a show, the recording goes into the catalog through Studio like any other video.

**Roku:** v1.5.0 reads the feed only at launch and needs the old on/off switch. ATV-302 makes Studio watch the live address and flip that switch in `feed-v2.json`, so Roku viewers see the show the next time they open the channel.

UNVERIFIED: whether Cloudflare's live-or-idle check works without an access key. [Its documentation](https://developers.cloudflare.com/stream/stream-live/watch-live-stream/) shows one in the example, yet says Cloudflare's own web player makes the same check. If it does need a key, the app checks the video address itself instead, since a key must never ship inside an app.

## 9. Always-on channels

**No server, no schedule to maintain.** Each channel plays its films in feed order, forever. What's on right now follows from the time:

```
total    = sum of (film length + ident length)
position = (now − midnight UTC of January 1, 2027) mod total
```

Walk through the films until `position` falls inside one. That's the film, and how far in to start. Every Apple TV does the same sum and gets the same answer.

- **The clock.** Apple TVs set their own, usually well. The app also asks `time.nist.gov` once per start and corrects by the difference. The PC used for this plan was 3.8 seconds off on December 22, so the check earns its place. No answer within a second: use the Apple TV's clock.
- **When the feed changes,** the sum changes too. Whoever is watching finishes the film they're on, then joins the new schedule.
- **Hidden films** (`"appleTV": false`), live slots and films without `durationSeconds` are left out.
- **Today:** 11 channels, from 34 minutes to almost 12 hours long.

## 10. Links into the app

- `channel62://item/<id>`, `channel62://live` and `channel62://watch-everything` open the same IDs Roku uses. Top Shelf and Siri use them.
- Web links (`https://jbrick2070.github.io/channel-sixty-two/watch/<id>/`) open the same films. They need a file at the root of `jbrick2070.github.io`. That site doesn't exist today (404), so it means creating a second repository (ATV-504).

## 11. Accounts and settings to create

| Item | Proposed value | Who |
|---|---|---|
| App ID | `com.jbrick2070.channel62` | Jeffrey confirms; it can't be changed later |
| Top Shelf ID | `com.jbrick2070.channel62.topshelf` | Follows from the first |
| App group | `group.com.jbrick2070.channel62` | Shares the feed and resume points with Top Shelf |
| Capabilities, from the start | iCloud key-value storage, User Management, App Groups, background audio (needed for Picture in Picture), background refresh | Sprint 0 |
| Capabilities, added in Sprint 5 | Group Activities (SharePlay), Siri, Associated Domains | ATV-501, 502, 504 |
| Second public repository | `jbrick2070.github.io` | Jeffrey approves (ATV-504) |
| Team | `C2QJ3SGZST` | Exists |

## 12. Building on the Mac mini

Checked on December 22: Xcode 27.3 with the tvOS 27.3 simulator.

```
xcodebuild -downloadPlatform tvOS
xcodebuild test    -scheme Channel62TV -destination 'platform=tvOS Simulator,name=Apple TV 4K (3rd generation)'
xcodebuild archive -scheme Channel62TV -destination 'generic/platform=tvOS' -archivePath build/Channel62.xcarchive
xcodebuild -exportArchive -archivePath build/Channel62.xcarchive -exportOptionsPlist ExportOptions.plist -allowProvisioningUpdates
```

- The first line installs the simulator, several GB.
- Upload needs an App Store Connect API key. The key never enters the repository.
- Signing over SSH failed when it was tried (December 2026). The archive builds over SSH; signing and uploading start with a double-click in the Mac's own session. No script ever holds the Mac's password.

**Test feed.** `docs/feed-staging.json` is a second public feed that Roku never reads. A `Staging` build points at it, so test videos never appear on the live Roku channel. The App Store build contains only the real address.

## 13. Languages and accessibility

Built 2026-12-23. The words live in `languages/`: `app.json` lists the app's own texts with a note on where each is used, and `<code>.json` has one language, the app's texts and those of the feed (rows, labels, languages, descriptions). `node appletv/scripts/make-languages.mjs --check` turns them into the two string catalogs that Xcode reads, and names every text that has no translation yet. Film titles stay as they are.

Each language was translated by one AI model and checked by another. No native speaker has read them yet.

- **VoiceOver says little.** A film is its title and length; a short description follows only after a pause, and a long one is under More Content. The dial says the station and the film. The tests in `VoiceOverTests.swift` run the real VoiceOver and read what it says (Xcode 27).
- **Large text.** tvOS 27 has a text size for the whole system. Home gives the words the full width and leaves out the picture behind them.
- **Reduce Motion, Dim Flashing Lights and Increase Contrast** are followed on the dial. With VoiceOver, or with video previews switched off, the intro doesn't start by itself.
- `IntroTests.swift` runs Apple's own accessibility check on Home and on the dial, in normal and in the largest text.

## 14. When a release is needed

| Change | App release? |
|---|---|
| New video, row or tab; new order; new titles or translations | No |
| New caption language on a video | No, if the code is on the known list. A new code also needs one line in the validator |
| New Top Shelf picks, previews, live provider or live schedule | No |
| New channels, chapters or caption search data | No |
| New jokes or demos in the intro | Yes |
| Moving the playlists to another host | No |
| Moving the feed itself to another address | **Yes.** To avoid it, keep `feed-v2.json` at its present address or redirect from there |
| Another language for the app's own texts, or a translation of a new row or description | Yes. Until then, a new text from the feed shows in English |
| New screen, new feature, bug fix | Yes |
