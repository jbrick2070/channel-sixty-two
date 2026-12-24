# Channel 62 for Apple TV: sprint backlog

Written 2026-12-22. **Most of this isn't built yet.** Built so far, and run only in the simulator: the intro, the dial, the feed from the web (part of ATV-102), captions in Apple's player (ATV-103, ATV-306), the menus in nine languages (ATV-304), accessibility for Home and the dial (part of ATV-404) and the icon (ATV-405).

## How to read this

- Sprints are one week. **Points show relative size** (1 small, 8 very large), not hours. Compare the first two sprints with what really got done, then adjust the rest.
- **Test device:** *Sim* is the Apple TV simulator, *TV* is a real Apple TV, *PC* means no Apple device is needed.
- "(starting value)" marks a number to tune once it runs on a real TV.

**One change from the brief.** The brief starts with the app in Sprint 1. The add-a-video tools that Sprint 1 depends on don't work today, so I added Sprint 0 to repair them. Everything the brief asked of Sprint 1 is still in Sprint 1.

| Sprint | Result | Points |
|---|---|---|
| 0 | One command safely adds a video, and a bad entry can't be published | 22 |
| 1 | The app plays the real feed with captions, on TestFlight. New videos appear without a rebuild | 25 |
| 2 | A complete viewing app: details, resume, Watch Everything, search | 26 |
| 3 | Live broadcasting, and the app in seven languages | 20 |
| 4 | Top Shelf, iCloud, separate viewers, accessibility, icon, links, settings | 26 |
| 5 | Apple's own features: Siri, SharePlay, chapters, web links, caption search, moving previews | 24 |
| 6 | The station: always-on channels, a guide, My List | 24 |
| 7 | The [intro](INTRO.md): every feature demoed in 85 seconds, to the theme song. A first version is built | 21 |
| 8 | Proven at ten times the catalog, offline, and by outside testers | 13 |
| 9 | Submitted to the App Store | 18 |

**Every feature Apple TV allows is in the first release.** What's left out, and why, is at the end of [FEATURE_MATRIX.md](FEATURE_MATRIX.md). After each sprint there is a TestFlight build to try. The app could be submitted after Sprint 4 plus Sprints 8 and 9 if Jeffrey ever wants to go sooner; Sprints 5 to 7 only add to it.

**Rules for every story**

- Don't touch `src/`, the Roku package or the Roku portal until v1.6.1 is out. Any change in the portal cancels the scheduled release.
- Feed changes only add fields.
- `npm run validate-feed` passes before every push (from ATV-003 on).
- Never put keys, passwords or signing files in the repository. It is public.

---

## Sprint 0: fix the pipes

### ATV-001 One feed to edit, and a working `add-video` · 5 points · PC
**Built 2026-12-22.** Tests pass on copies of the feed with a stand-in for Bunny. Still to do: one real upload with `add-video` itself.

*As Jeffrey, I want one command to add a film with its captions, so I never edit three files.*

Build:
1. Make `scripts/add-video.mjs` read and write `docs/feed-v2.json`, and look rows up through `sections[].rows[]`. Row IDs are unique today, so `--row` alone is enough. If the row is missing, list the valid ones.
2. `--file` uploads to Bunny with the same helper Studio uses (`upload_video_to_bunny` in `scripts/studio/media_ops.py` calls the Bunny plugin). Use Bunny's playlist and thumbnail addresses.
3. Add `--captions en=a.srt,es=b.srt`. Copy each file to `docs/captions/<guid>/<code>.srt` and write the `subtitleTracks` entry.
4. Adding a video that already exists updates only the fields given, and keeps its captions.
5. New `scripts/sync-feed.mjs` writes `docs/feed.json` from `feed-v2.json`: move the Data Media rows to the front of App Demos, remove the Data Media tab, keep `feed.json`'s own `remoteFeedUrl`. `--bundle` also updates `src/data/feed.json`, and refuses to run before a Roku release unless `--roku-release` is given.

Done when:
- The first `sync-feed` run produces a `feed.json` with exactly the same content as today's. Roku viewers may be using that file right now.
- Adding a test video with two caption files changes only that entry, and running it again changes nothing.

Depends on: nothing

### ATV-002 Studio saves the right feed · 3 points · PC
**Built 2026-12-22.** Tests pass on copies of the feed. Still to do: one real upload and one real publish.

*As Jeffrey, I want Studio to change what viewers really see.*

Build: point `DOCS_FEED_PATH` in `media_ops.py` at `feed-v2.json`; write accented and non-Latin letters as they are (`ensure_ascii=False`), or the file grows and every line changes; run `sync-feed` after each save; check `feed-v2.json` in `check_pages_feed`; add a captions picker; keep existing captions in `upsert_feed_item`.

Done when: saving without a change leaves `feed-v2.json` identical; `scripts/studio/test_studio.py` passes; the live switch changes both feed files.

Depends on: ATV-001

### ATV-003 `npm run validate-feed` and the publishing gate · 5 points · PC
*As Jeffrey, I want a broken entry stopped before viewers see it.*

Build: the nine checks in ARCHITECTURE.md section 6, with `--offline` and a plain-language message naming the entry. Run it inside Studio's `publish_docs_to_github` before `git push`. Add a `validate` job to `.github/workflows/pages.yml` that `deploy` needs.

Done when: six deliberately broken feeds each fail with the right message (missing title, repeated ID, dead video, dead poster, dead caption, unknown language); today's feed passes once ATV-006 is done; a bad push to a test branch doesn't deploy.

Depends on: ATV-001, ATV-006

### ATV-004 A test feed that Roku never sees · 2 points · PC
*As a tester, I want to publish test videos without them appearing on the live channel.*

Build: `docs/feed-staging.json`, and `--feed staging` for `add-video` and `validate-feed`.

Done when: a test video appears in the staging feed online, and both Roku feeds are unchanged.

Depends on: ATV-001

### ATV-005 Apple setup · 3 points · Sim
*As a developer, I want everything Apple needs in place before I write the app.*

Jeffrey approves each step first: install the tvOS simulator on the Mac mini (several GB); register the app ID; create the App Store Connect record with the chosen name; create an App Store Connect API key and store it on the Mac.

Done when: `xcrun simctl list runtimes` shows tvOS; the app record exists; a test call with the key works. The answers to the first three open questions are recorded.

Depends on: Jeffrey's answers

### ATV-006 Every piece of every video loads · 1 point · PC
*As a viewer on a slow connection, I want these films to start.*

**Done 2026-12-22.** Pieces of 25 videos returned error 502, most likely because of [Bunny's Frankfurt storage failure](https://status.bunny.net/incidents/xcpqc4l7lx29). Each one was uploaded again as a new video, every piece was checked, and the feed now points to the new copies.

The old videos and their caption folders stay until a Roku release has the new feed inside its package.

Check again with `npm run check-videos -- --all` before the first Apple TV build.

Depends on: nothing

### ATV-007 Rights sheet · 3 points · PC
*As Jeffrey, I want an answer ready if Apple asks about a title.*

One line per title on the private list: source, what was used, permission or reasoning, proof on file, and decision (show, hide on Apple TV, ask a lawyer). Keep it outside the repository, which is public.

Done when: every listed title has a decision by Jeffrey.

Depends on: Jeffrey

---

## Sprint 1: the feed-driven app, with captions

### ATV-101 `build-hls`: captions and scrubbing data for every video · 5 points · PC
*As Jeffrey, I want captions prepared for Apple TV without doing anything extra.*

Build: `scripts/build-hls.mjs`, starting from `spikes/caption-wrapper/gen-wrapper.mjs` and `gen-iframes.mjs`, following ARCHITECTURE.md section 5. Add `channel.hls.base` to the feed. Add `npm run publish-check`, and have `add-video` and Studio call it.

Done when:
- `docs/hls/` has a folder for all 142 Bunny videos and all 140 caption tracks.
- A second run changes no files. Changing one `.srt` rebuilds only that video.
- `--check` fails when a file is deleted.
- Chinese appears as `zh-Hans` and `zh-Hant`, and Spanish (MX) as `es-MX`.

Depends on: ATV-001, ATV-003

### ATV-102 Reading the feed · 5 points · Sim
*As a viewer, I want the catalog to appear at once, even offline.*

Build: `Channel62Kit/Feed`, following ARCHITECTURE.md sections 4 and 7: models with optional new fields, item-by-item reading, saved copy, built-in copy, `ETag` refresh, `Staging` build setting.

Done when: tests cover today's real feed (224 entries), a feed with one bad entry (223 load), unknown fields, an empty feed (last good one stays), the `pkg:/` entries (hidden), and no internet on first launch.

Depends on: ATV-001

### ATV-103 Player with captions · 5 points · **TV**
**Built 2026-12-23, without ATV-101:** the app makes the playlists itself (ARCHITECTURE.md section 5, option d). Still open: the checks on a real Apple TV, the note when captions are missing, and scrubbing pictures.

*As a viewer, I want to pick my caption language in Apple's own menu.*

Build: `Channel62Kit/Playback` around `AVPlayerViewController`; the generated playlist first, Bunny's plain stream after 8 s (starting value). Captions sit on the dial's deep purple box (`Theme.captionBox`, through `textStyleRules`), unless the viewer has a caption style of their own.

Done when, on a real Apple TV:
- The Russian short offers five caption languages, and its first line appears at 3.0 s, give or take 0.1 s.
- Captions stay in time after skipping, pausing and Picture in Picture.
- Rewind and fast-forward show moving pictures. These are the two results the Mac test couldn't settle.
- With a caption file deliberately missing, the film still plays within 10 s and the note appears.

Depends on: ATV-101, ATV-102

### ATV-104 Build and upload from the Mac mini · 3 points · Sim, then TV
*As a developer, I want one command that puts a build on TestFlight.*

Build: `appletv/scripts/release.sh`: test, archive, sign, upload, with a build number that counts up.

Done when: it works over SSH while the Mac's screen is locked, or the one manual step it needs is written down. No secret appears in the log.

Depends on: ATV-005

### ATV-105 Sidebar, rows and cards · 5 points · Sim
*As a viewer, I want to browse every section with the remote.*

Build: the home and section pages from DESIGN.md: sidebar from `sections[]`, four cards across, system focus effect.

Done when: all six sections, 23 rows and their cards appear in feed order; the focus map holds in both directions; adding a seventh section to a test feed shows a seventh entry with no code change; the Reduce Motion setting is respected.

Depends on: ATV-102

### ATV-106 The proof: a new video with no rebuild · 2 points · **TV**
*As Jeffrey, I want to add a film without touching Xcode.*

1. Install the TestFlight build (staging feed).
2. Run `npm run add-video -- --feed staging --file test.mp4 --row visual-shorts --title "Test" --captions en=en.srt,es=es.srt`, then push.
3. Reopen the app.

Done when: the video appears and plays with both captions; the build number hasn't changed; the live Roku feeds haven't changed; and one film in the build plays with at least three caption languages.

Depends on: all of Sprint 1

**If there is no Apple TV to test on, Sprint 1 can't be finished.** TestFlight builds run only on a real device. Everything else can be built in the simulator.

---

## Sprint 2: a complete viewer

### ATV-201 Details page · 3 points · Sim
*As a viewer, I want to see the caption languages before I start a film.*
Done when: focus starts on Play or Resume; caption languages are listed by name; Back returns to the same card.
Depends on: ATV-105

### ATV-202 Focused-video header and fast pictures · 5 points · **TV**
*As a viewer, I want smooth scrolling with large artwork.*
Done when: posters are shrunk to card size before being kept; the header changes 0.3 s after focus rests (starting value); scrolling the 58-card row on the slowest available Apple TV shows no visible stutter, measured in Instruments.
Depends on: ATV-105

### ATV-203 Resume and Continue Watching · 5 points · Sim
*As a viewer, I want to carry on where I stopped.*
Done when: positions past 10 s are saved, and cleared within 15 s of the end (Roku rules); a video listed in three rows shows the same progress in all three; the position survives force-quitting the app.
Depends on: ATV-103

### ATV-204 Next video and Watch Everything · 5 points · Sim
*As a viewer, I want the channel to keep playing.*
Done when: the next video in the row is offered near the end and starts by itself; Watch Everything plays each of the 143 videos once, skips live and standby entries, and skips a video that fails; the last video in a row leads to the first (Roku rule); Settings can turn autoplay off.
Depends on: ATV-103

### ATV-205 Search · 3 points · Sim
*As a viewer, I want to find a film by name or language.*
Done when: "banana", "банан" and "thai" each find the right films; accents don't matter; results appear as you type with 2,240 entries loaded.
Depends on: ATV-102

### ATV-206 Player extras · 3 points · **TV**
*As a viewer, I want the player to work like every other Apple TV app.*
Done when: the Info tab shows title, description and artwork; Up Next lists the row; Picture in Picture works while browsing; an iPhone's remote shows the title and can pause.
Depends on: ATV-103

### ATV-207 Try again and go back · 2 points · Sim
*As a viewer, I want a clear message when something fails.*
Done when: each case in DESIGN.md "When things go wrong" shows its message and never a blank screen.
Depends on: ATV-103

---

## Sprint 3: live, and seven languages

### ATV-301 On air by itself · 5 points · **TV**
*As Jeffrey, I want to press Start Streaming in OBS and be on Apple TV.*
Build: `Channel62Kit/Live` and the card, following ARCHITECTURE.md section 8. Add `channel.live` to the feed.
Done when: with the app open, the card appears within 90 s of starting OBS and disappears within 3 minutes of stopping; focus never jumps; a 10-second drop-out doesn't hide the card; sound stops when leaving the player.
Depends on: ATV-105, and Jeffrey's choice of live provider

### ATV-302 Studio tells Roku too · 3 points · PC, Roku
*As Jeffrey, I want one start button for both platforms.*
Build: a "Watch for my stream" option in Studio that checks the live address every 30 s (starting value) and calls the existing `update_live_channel_config` when the state changes, then publishes.
Done when: a Roku opened after the 10-minute cache time shows the live card first; ending the stream puts it back to standby.
Depends on: ATV-002, ATV-301

### ATV-303 Broadcast rehearsal · 2 points · **TV**
*As Jeffrey, I want one full practice show before an audience sees it.*
Done when: a 30-minute private test ran on the staging feed, the delay from camera to TV was measured, the recording was added as a normal video, and a one-page "how to go live" checklist exists.
Depends on: ATV-301

### ATV-304 The app in seven languages · 5 points · Sim
**Built 2026-12-23** in English, Spanish, French, German, Italian, Brazilian Portuguese, Polish, Japanese and Simplified Chinese. One Spanish and one French for everyone.
*As a viewer in Montréal or São Paulo, I want buttons in my language.*
Build: one String Catalog. Bring over the matching translations from `src/locale/`. Write proper plural forms.
Done when: German, English, Spanish (Spain, Mexico), French (Canada), Italian and Portuguese (Brazil) have no missing text; the German screens don't cut words off; a native speaker or second model has checked each language.
Depends on: ATV-105

### ATV-305 Translations from the feed · 3 points · PC, Sim
*As Jeffrey, I want to translate a new row without an app update.*
Build: fill `channel.strings` from `src/locale/`; fill `audioLanguage` from the table in ARCHITECTURE.md section 4.
Done when: a new row with a German name in the feed shows it on a German Apple TV with no rebuild; all 224 entries have a spoken language or are marked as having none; Roku behaves as before.
Depends on: ATV-102, ATV-003

### ATV-306 Captions choose themselves · 2 points · **TV**
*As an English speaker, I want English captions on a Russian film without looking for them.*
Done when: on an Apple TV set to English, the Russian short starts with English captions; on one set to Thai, with Thai captions; English films start without captions unless the viewer's settings ask for them.
Depends on: ATV-103, ATV-305

---

## Sprint 4: part of the Apple TV home

### ATV-401 Top Shelf · 5 points · **TV**
*As a viewer, I want to start watching from the home screen.*
Build: the full-screen kind (`TVTopShelfCarouselContent`, details style) with still pictures. ATV-506 adds the moving ones.
Done when: it shows live first, then the film to continue ("Continue, 12 min left"), then the eight picks from `channel.topShelf`; Play starts the video and More Info opens its page; changing the picks in the feed changes the shelf with no rebuild; the still image appears if the feed can't load.
Depends on: ATV-203, ATV-301, ATV-406

### ATV-402 Resume on another Apple TV · 5 points · **TV** (two, or one plus the simulator)
*As a viewer, I want to start in the living room and finish in the bedroom.*
Done when: a position reaches the second device; the newest position wins; 1,200 test entries are trimmed to 500 without an error; the app works normally when signed out of iCloud.
Depends on: ATV-203

### ATV-403 Everyone gets their own list · 3 points · **TV**
*As a family member, I don't want to see someone else's half-watched films.*
Done when: two Apple TV users have separate Continue Watching rows; Top Shelf follows the user; switching while a video plays saves the first person's position.
Depends on: ATV-402

### ATV-404 Accessibility · 5 points · **TV**
**Built 2026-12-23 for the screens there are.** Still open: a real Apple TV, a person who uses VoiceOver, and films with a spoken description, which Apple's Audio Descriptions box needs.
*As a blind or low-vision viewer, I want to use the whole app.*
Done when: every screen can be used with VoiceOver and the screen covered; Larger Text cuts nothing off; Reduce Motion, Increase Contrast and Bold Text are respected; Xcode's accessibility check reports no errors.
Depends on: ATV-201, ATV-205

### ATV-405 Icon and still image · 3 points · **TV**
**Built 2026-12-23:** four layers and both Top Shelf pictures, made by `scripts/icon/make.py`. Still open: the check on a real Apple TV and Jeffrey's approval.

*As a viewer, I want to spot the channel from across the room.*
Build: the three-layer icon and the 2320x720 pt image from DESIGN.md, made from `assets/source/`.
Done when: the icon tilts with depth on a real TV, and Jeffrey approves both.
Depends on: nothing

### ATV-406 Links into the app · 2 points · Sim
*As a developer, I want the same IDs as Roku to open the same films.*
Done when: `channel62://item/<id>` opens all 224 IDs; an unknown ID opens Home; it works from a closed app and an open one.
Depends on: ATV-201

### ATV-407 Settings and privacy · 3 points · Sim
*As a viewer, I want to clear my history and read the policy.*
Build: the Settings page; an Apple TV section in `docs/privacy.html`; the privacy manifest with the reasons for using saved settings (`CA92.1`, and `1C8F.1` for the shared app group).
The policy names every service that sees a viewer's internet address: GitHub, Bunny, the live provider and NIST's time servers.
Done when: clearing history empties the row, iCloud, My List and Top Shelf; the policy opens inside the app; the archive's privacy report shows no missing reasons.
Depends on: ATV-203

---

## Sprint 5: Apple's own features

### ATV-501 "Play … on Channel 62" · 5 points · **TV** (tvOS 27.3 or later)
*As a viewer, I want to ask for a film out loud.*
Build: `.video.playContent` with MediaIntents, using the feed's titles, their translations and row names. Add the Siri capability. Shown only where the system supports it.
Done when: Siri opens three named films, one of them with a non-English title, from a closed app and an open one; an unknown title opens Search with the words filled in; an Apple TV on tvOS 26 shows no trace of the feature.
Depends on: ATV-406

### ATV-502 Watch together · 5 points · **TV** (two, with two Apple accounts)
*As a viewer, I want to watch with a friend in another city.*
Build: a `GroupActivity` for one film, and the player joined with `playbackCoordinator.coordinateWithSession`. A Watch Together button on the details page. Add the Group Activities capability.
Done when: pause, play and skip on one TV happen on the other; both stay within half a second for ten minutes; each person has their own caption language; someone without the app is offered the App Store.
Depends on: ATV-103, ATV-201

### ATV-503 Chapters · 3 points · PC, TV
*As a viewer of a two-hour set, I want to jump to a part.*
Build: `chapters` in the feed, shown with `AVNavigationMarkersGroup`. `npm run chapters -- --id <id>` suggests times from picture changes and silences; Jeffrey names and approves them in Studio. Start with the films over 20 minutes.
Done when: every film over 20 minutes has at least four approved chapters; choosing one lands within a second; a film without chapters shows no empty tab.
Depends on: ATV-101, ATV-103

### ATV-504 Web links and a code for your phone · 3 points · PC, **TV**
*As a viewer, I want to send a film to a friend.*
Build: a second public repository, `jbrick2070.github.io`, holding `.well-known/apple-app-site-association` and an empty `.nojekyll`, so GitHub serves it. `build-hls` also writes a small page per film under `docs/watch/<id>/` with title, picture and where to watch. The details page gets a Share button showing a QR code. Add the Associated Domains capability.
Done when: opening a film's link on an Apple TV with the app opens the film; the same link in a phone's browser shows its page; the QR code scans from three metres away.
Depends on: ATV-406, and Jeffrey's OK for the second repository

### ATV-505 Search inside captions · 5 points · PC, Sim
*As a viewer, I want to find the scene where someone says "doorbell".*
Build: `build-hls` also writes one search file with every caption line and its time. Today that's 19,083 lines, 0.42 MB to download. The app fetches it the first time Search opens and keeps it.
Done when: "doorbell" and "манхэттен" each open the right film at the right second; results appear within 0.2 s on the slowest available Apple TV (starting value); the search works in every caption language; without the file, normal search still works.
Depends on: ATV-101, ATV-205

### ATV-506 Moving previews on the home screen · 3 points · PC, **TV**
*As a viewer, I want to see a film move before I open it.*
Build: `npm run preview -- --id <id> --start 1:20` cuts 20 seconds (starting value) and uploads it to Bunny as its own video. `previewUrl` in the feed. Top Shelf uses it as `previewVideoURL`.
Done when: all eight Top Shelf picks play a preview by themselves; a pick without one shows its still picture; only films cleared in ATV-007 have one.
Depends on: ATV-007, ATV-401

---

## Sprint 6: the station

### ATV-601 Always-on channels · 5 points · Sim, then TV
*As a viewer, I want to turn it on and have something already playing.*
Build: `Channel62Kit/Channels`, following ARCHITECTURE.md section 9. Every row with at least 30 minutes of film becomes a channel; that's 11 today. What's on is worked out from the clock, so everyone sees the same second and no server is needed. The clock is checked against NIST once per start, never more often than every 4 seconds, and an answer more than 10 minutes off is ignored (starting value).
Done when: two Apple TVs show the same moment of the same film, within a second; a feed update never interrupts what's playing; without an answer from NIST it still works; tests cover midnight, summer time, and an empty row.
Depends on: ATV-101, ATV-204

**Built 2026-12-23 in the simulator, as "the dial":** ten of the 11 rows sit at 62.0 to 63.0 MHz around our song at 62.50, all on the atomic clock's second. The eleventh, Radio Play & AI Workflows, doesn't fit on the scale. Still to do on a real Apple TV: how many films it can decode at once, memory on the 2 GB model, and two sets side by side.

### ATV-602 Swipe to change channel · 3 points · **TV**
*As a viewer, I want to flip channels like on an old TV.*
**Try this first:** Apple made this gesture for live streams, and it's UNVERIFIED that it works with recorded films. Spend the first hour on that alone. If it doesn't, a Channels button in the player does the same job.
Build: `skipToNextChannel` and `skipToPreviousChannel`, with a card showing the channel's number and name while the picture loads. A one-time hint explains the swipe.
Done when: ten flips in a row never show a blank screen; the picture appears within 2 s (starting value); captions keep the viewer's language from channel to channel.
**Partly built 2026-12-23:** the dial tunes with a slide or with presses, and shows snow while a picture loads. In the simulator a film appears after 0.2 to 3 s, so the 2 s goal isn't always met yet for films nobody watched lately. The slide's feel needs a real Siri Remote.
Depends on: ATV-601

### ATV-603 The guide · 5 points · Sim
*As a viewer, I want to see what's on now and next.*
Build: the Guide screen from DESIGN.md: channels down the side, the next four hours across, a line at "now". It keeps playing in Picture in Picture while the guide is open.
Done when: focus starts on what's on now; choosing a film that's on joins it, or starts it from the beginning; times are in the viewer's own time zone; it scrolls smoothly on the slowest available Apple TV.
Depends on: ATV-601

### ATV-604 My List and what's new · 4 points · Sim
*As a viewer, I want to keep films for later and spot new ones.*
Build: My List as one saved entry in iCloud. `add-video` writes `addedAt`, and films added since the last visit get a NEW mark. The app asks the system to fetch the feed in the background. A number on the app icon is offered in Settings, off by default, because the system asks permission for it.
Done when: a film added on one Apple TV appears on a second; each Apple TV user has their own list; NEW disappears after the film was opened; the permission question never appears unless the setting is turned on.
Depends on: ATV-402, ATV-403

### ATV-605 Player buttons · 2 points · **TV**
*As a viewer, I want the useful buttons without leaving the film.*
Build: My List, Share and Channels in the player's button row; From the Beginning and Watch Together in the Info tab; Apple's speed menu. Turn on matching the TV's frame rate to the film.
Done when: each button works while playing; a 24-frame film switches the TV to 24 when the viewer's settings allow it.
Depends on: ATV-206, ATV-504, ATV-601, ATV-604

### ATV-606 The station ident · 2 points · **TV**
*As a viewer, I want it to feel like a real station.*
Build: the short Channel 62 1/2 ident between films on the always-on channels, with `AVPlayerInterstitialEvent`. A new version from the test card, since today's clip is made for Roku.
Done when: it plays between films and never inside one; it never plays before a film the viewer chose; the schedule counts it, so channels stay in step.
Depends on: ATV-601

### ATV-607 Captions that describe sounds · 3 points · PC, TV
*As a deaf viewer, I want to know that the phone is ringing.*
Build: English captions with sounds for the eight Top Shelf films, drafted by a tool and corrected by a person who watched the film. Marked `kind: "sdh"`, with Apple's two accessibility marks in the playlist.
Done when: the player lists them as SDH; a person has checked each one from start to end; no other track claims to be SDH.
Depends on: ATV-101

---

## Sprint 7: the intro

Everything here follows [INTRO.md](INTRO.md). Its first rule: the best demo of each feature decides.

### ATV-701 One clock, falling code, two voices · 5 points · Sim, then TV
*As a viewer, I want everything to land on the beat.*
Build: `Channel62TV/Intro` with the music clock, the cue file, the code rain, both text styles, and `appletv/scripts/intro-snippets.mjs`.
Done when: every chat line is tied to a demo event and none has a time of its own; in a 120-frame phone video of the TV, no line is more than 0.1 s from its event; it runs at 60 frames a second on an Apple TV 4K; only marked code can reach the screen.
Depends on: ATV-105

### ATV-702 Eleven demos · 8 points · **TV**
*As a first-time viewer, I want to see what this app can do.*
Build: the demos in the run sheet, each from the app's own screens and real films. Work in the run sheet's order, and finish one before starting the next.
Done when: the five-person test in INTRO.md passes for every demo, with and without chat; every clip is cleared in ATV-007; a feature that didn't make the build isn't shown.
Depends on: ATV-007, ATV-701, Sprints 3 to 6

### ATV-703 Music and real measurements · 3 points · **TV**
*As a nerd, I want the numbers to be true.*
Build: the theme song (chosen, see INTRO.md); checksums; the calls to GitHub, Bunny, Apple and NIST; the timings.
Done when: each number is checked once against a second method; with the network cable pulled, every call shows "no answer" and the show goes on in time; nothing is sent beyond those four calls.
Depends on: ATV-601, ATV-701

### ATV-704 Good manners · 3 points · **TV**
*As a viewer in a hurry, I want to skip it.*
Build: everything under "Manners" in INTRO.md, and the two Settings entries.
Done when: every button skips within a tenth of a second; it doesn't return on the second start; Siri, Top Shelf and links go straight to the film; Reduce Motion and VoiceOver behave as written; a check finds no more than three flashes a second.
Depends on: ATV-701, ATV-407

### ATV-705 Funny in seven languages · 2 points · none
*As a viewer in Berlin, I want jokes that work in German.*
Done when: each language has its own lines, tied to the same events; no line is over eight words or cut off; each language was read by a second person or model.
Depends on: ATV-304, ATV-702

---

## Sprint 8: prove it

### ATV-801 Ten times the catalog · 5 points · **TV** (Apple TV HD if possible)
*As Jeffrey, I want to grow to 1,500 films without a slow app.*
Done when, with a generated 2,240-entry feed: the home screen is usable within 3 s of launch from the saved copy (starting value); memory stays level after ten minutes of scrolling; search stays instant; `build-hls` and `validate-feed` finish within GitHub's time limits.
Depends on: ATV-202, ATV-205

### ATV-802 Bad networks · 3 points · **TV**
*As a viewer with poor Wi-Fi, I want the app to cope.*
Done when: tested with no internet, 1 Mbps, GitHub blocked, and Bunny blocked. Each gives the behaviour in DESIGN.md.
Depends on: ATV-207

### ATV-805 Outside testers · 3 points · **TV**
*As Jeffrey, I want real people to find the problems before Apple does.*
Done when: at least five testers in two languages (starting value) have used it for a week; every crash is fixed; each comment is fixed or logged.
Depends on: Sprints 1 to 7. Apple reviews the first build for outside testers, so submit it early in the week.

### ATV-806 Check the video playlists with Apple's tool · 2 points · PC, Mac
*As a developer, I want to know our playlists meet Apple's rules.*
Done when: Apple's `mediastreamvalidator` has run on five generated playlists and every "must fix" is resolved or explained. The tool isn't on the Mac; installing it needs Jeffrey's OK.
Depends on: ATV-101. Do it earlier if captions misbehave in ATV-103.

---

## Sprint 9: submit

### ATV-901 Store page in seven languages · 5 points · none
*As someone browsing the App Store, I want to know what this channel is.*
Done when: name, subtitle (30 characters each at most), description and keywords exist in all seven; the caption languages are stated correctly; no other platform is named.
Depends on: ATV-304

### ATV-902 Screenshots · 3 points · **TV** or Sim
*As someone browsing, I want to see the real app.*
Five shots at 3840x2160: Home, a film with captions on, details with languages, Search, Watch Everything.
Done when: all seven languages have a set; only titles cleared in ATV-007 appear.
Depends on: ATV-007, ATV-304

### ATV-903 Apple's questions · 2 points · none
*As Jeffrey, I want every form answered truthfully.*
Jeffrey answers age rating, content rights, privacy label, encryption and EU trader status. The privacy policy text is also pasted into the separate Apple TV Privacy Policy field, which Apple requires.
Done when: App Store Connect shows nothing missing.
Depends on: ATV-007, ATV-407

### ATV-904 Notes for the reviewer · 2 points · none
*As a reviewer, I want to understand this app in two minutes.*
Include: who makes the channel; that no account is needed; how to find captions; that live appears only during broadcasts, with a video of it working (Apple expects features to be accessible, so also keep a test broadcast running during review); a short rights statement and an offer to send proof; how automated captions were made and checked.
Done when: someone who has never seen the app can follow them.
Depends on: ATV-007

### ATV-905 Full check · 3 points · **TV**
*As Jeffrey, I want the version we submit to be the version we tested.*
Done when: every acceptance test in FEATURE_MATRIX.md marked "Ship in v1" passes on the exact build being submitted, on a real Apple TV.
Depends on: everything above

### ATV-906 Submit · 1 point · none
*As Jeffrey, I want to choose the launch moment.*
Done when: Jeffrey has approved the submission, "Manually release this version" is selected, and the build is waiting for review.
Depends on: ATV-901 to ATV-905, ATV-907

### ATV-907 App Store preview video · 2 points · **TV**
*As someone browsing the App Store, I want to see it move.*
Build: a cut of the intro, recorded from a real Apple TV. Apple allows 15 to 30 seconds and only footage from the app itself, played without sound at first, so the text must carry it. Suggested: Captions, Channels, Find any line, On air.
Done when: it's accepted by App Store Connect and shows only films cleared in ATV-007.
Depends on: ATV-007, ATV-702

---

## After the first release

Neither of these is an Apple TV feature.

| ID | What | Points | Needs |
|---|---|---|---|
| ATV-1001 | iPhone and iPad version | 8 | Its own design |
| ATV-1002 | Roku uses the same caption playlists | 3 | A new Roku release, after 1.6.1 |
