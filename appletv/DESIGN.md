# Channel 62 for Apple TV: design

Written 2026-12-22 against Apple's current [tvOS design guidelines](https://developer.apple.com/design/human-interface-guidelines/designing-for-tvos). What's built by now is in [SPRINTS.md](SPRINTS.md) and [FEATURE_MATRIX.md](FEATURE_MATRIX.md).

## Vision

An independent TV station that happens to live on Apple TV. You turn it on, something is playing or one press away, and any film can be followed in your own language. It should feel like Apple made the furniture and Jeffrey made everything on the shelves.

Three promises:

1. **Two presses to a film.** Select a card, press Play. The Play/Pause button on a card skips even that.
2. **Every caption in one familiar place.** Apple's own subtitle menu, in the viewer's own caption style.
3. **Live feels live.** When the channel is on air, it's the first thing you see.

## Apple TV best practices this design follows

| Practice from Apple | What we do |
|---|---|
| Use the system focus effects | Standard card style: the focused card lifts, tilts and shines. No custom glow or outline |
| Never move focus by yourself | A feed refresh keeps focus on the same video, and waits if the viewer is mid-swipe |
| Every element must be reachable by swiping | No dead ends. Each screen has a focus map below |
| Back goes up one level | Player to details, details to row, row to sidebar, sidebar to the Apple TV home screen |
| Play/Pause plays | On any focused card it starts the video |
| Keep content clear of the edges | 80 pt left and right, 60 pt top and bottom. Artwork may run to the edge; text and buttons may not |
| Text for 8 feet away | 29 pt normal, 23 pt smallest, never light weights. System text styles, so tvOS 27's Larger Text setting works |
| Leave room for cards to grow | 40 pt between cards, 100 pt between rows |
| Use the system video player | `AVPlayerViewController`. No custom controls |
| Make live look live | Red ON AIR badge, first position, one press to play |
| Give search a main position | Its own entry in the sidebar |
| Glass for controls, not content | The sidebar and buttons use the system material. Posters and film pages stay clean |
| Dynamic Top Shelf over a still image | Moving previews and Continue Watching, with a still image as backup |

## Structure

```
Sidebar (from the feed, plus four fixed entries)
├─ Search                     fixed
├─ Guide                      fixed
├─ My List                    fixed
├─ Featured                   feed
├─ Shakespeare                feed
├─ Radio                      feed
├─ Film & Art                 feed
├─ App Demos                  feed
├─ Data Media                 feed
└─ Settings                   fixed
```

The sidebar closes while browsing, so films get the full width. A row of tabs across the top would run out of space as sections are added; a sidebar scrolls. A new feed section appears here with no code change.

## Screens

### Home and section pages

```
┌──────────────────────────────────────────────────────────────┐
│ (artwork of the focused video, edge to edge, fading to dark) │
│                                                              │
│  ● ON AIR   (only when live)                                 │
│  The Doorbell Under Fifth Avenue                             │
│  35 min · English · CC 1                                     │
│  Three ice cubes, a two-note doorbell, and someone waiting…  │
│                                                              │
│  Continue Watching                                           │
│  ┌────────┐ ┌────────┐ ┌────────┐ ┌────────┐                 │
│  │▓▓▓░░░░ │ │        │ │        │ │        │                 │
│  └────────┘ └────────┘ └────────┘ └────────┘                 │
│  Premieres & On Now                                          │
│  ┌────────┐ ┌────────┐ ┌────────┐ ┌────────┐                 │
└──────────────────────────────────────────────────────────────┘
```

- Four cards across, 410 pt wide, 16:9. That is Apple's four-column grid.
- The header shows the focused video, as the Roku spotlight does. It changes only after focus rests for 0.3 s (starting value), so fast swiping stays smooth.
- A card shows the poster, title, length, language and a caption count. A thin bar shows progress.
- **Watch Everything** is the first card in Featured: 143 videos, about 26 hours, counted from the feed.
- Continue Watching appears only when there is something to continue.
- An empty row or tab is never shown.

**Focus map**

| From | Up | Down | Left | Right | Select | Back |
|---|---|---|---|---|---|---|
| First row | Stays | Next row, same column | Previous card; from the first card, sidebar | Next card | Details | Sidebar |
| Other rows | Row above | Row below | Same | Same | Details | First row, then sidebar |
| Sidebar | Entry above | Entry below | None | Content | Opens the section | Apple TV home screen |

### Video details

```
┌──────────────────────────────────────────────────────────────┐
│ (artwork, edge to edge)                                      │
│  Теория большого банана                                      │
│  10 min · Russian · Featured Premiere                        │
│  Short comedy film in Russian (with Hindi, Thai & isiZulu…)  │
│                                                              │
│  [ ▶ Resume from 4:12 ]  [ Start Over ]  [ + ]  [ Share ]    │
│                                                              │
│  Captions: English · Hindi · Russian · Thai · Zulu           │
│                                                              │
│  More from this row                                          │
└──────────────────────────────────────────────────────────────┘
```

- Focus starts on Play or Resume, so it's two presses from card to film.
- Caption languages are listed in plain sight. This is the channel's headline feature, and viewers shouldn't have to start a film to find out.
- A long description opens in full when selected.
- Top Shelf's More Info button opens this page.
- **+** adds the film to My List. **Share** shows a QR code to open the film's page on a phone. Watch Together appears when a FaceTime call is running.

Focus map: Play, then Start Over, My List and Share (right), then the description (down), then More from this row (down). Back returns to the exact card.

### Player

Apple's player, with these additions:

- **Info tab:** title, description, artwork, category.
- **Up Next tab:** the rest of the row.
- **Subtitles:** the system menu. Captions follow the viewer's Apple TV settings; a foreign-language film switches on captions in the viewer's language by itself when a match exists.
- **Scrubbing** shows a small picture preview.
- **Chapters tab** on films that have them.
- **Button row:** My List, Share, Channels, and Apple's own speed menu.
- **Near the end:** a card offers the next video and starts it by itself. In Watch Everything, it goes straight on.
- **Live:** no scrubbing into the future, and a LIVE marker.
- **Picture in Picture**, so a radio drama can keep playing while browsing.

If captions can't load, the film still plays and a short note says "Captions aren't available for this video right now."

### Search

- Searches titles, descriptions, categories and languages. Typing "thai" finds every film with Thai captions.
- **Said in a film:** a second row of results from the captions. Each shows the line, the film and the time, and opens at that second.
- Before typing, it shows languages and sections as quick choices.
- No results: "Nothing found for 'xyz'. Try a title or a language."

### Always-on channels and the guide

```
┌──────────────────────────────────────────────────────────────┐
│  GUIDE            7:00          7:30          8:00           │
│                     ┆ now                                    │
│  1 Premieres     [ The Doorbell Under… ┆    ][ Night Shift ] │
│  2 Shakespeare   [ Hamlet ┆ ][ Sonnet 18 ][ The Tempest    ] │
│  3 Radio         [ War of the Worlds ┆                     ] │
│  4 Night Rides   [ Art Night ┆ ][ Bike LA ][ Hot Yoga      ] │
└──────────────────────────────────────────────────────────────┘
```

- A channel is a row that never stops. Turn it on and it's already in the middle of something, at the same second for everyone.
- Swiping up or down in the player changes channel. A card with the number and name covers the wait.
- Choosing what's on now joins it. "From the beginning" is one press away.
- **These aren't live broadcasts,** so they never use the red badge. They say "Now playing". Red stays for the real thing.
- The short station ident plays between films here, and nowhere else.

Focus map: starts on what's on now. Left and right move through time, up and down through channels. Back returns to the sidebar.

### My List

One grid, newest first. Empty: "Nothing here yet. Press + on any film." Films added since the last visit carry a small NEW mark everywhere in the app.

### The intro

An 85-second demoscene show, set to the channel's theme song, on the first start, skipped with any button. [INTRO.md](INTRO.md) has the script, the rules and the manners.

### Settings

| Setting | Default |
|---|---|
| Play the next video automatically | On |
| Clear watch history and My List | Asks first |
| Watch the intro | – |
| Play the intro at every start | Off |
| Number of new films on the app icon | Off. Turning it on makes Apple TV ask permission |
| Privacy | Shows the policy in the app, which Apple requires |
| About | Version, contact, credits, content rights |

Caption size and colour stay in Apple TV's own settings. We link to an explanation instead of duplicating them.

### Live

| State | What the viewer sees |
|---|---|
| Off air, nothing planned | No live card at all |
| Show scheduled | "Live Saturday 7:00 PM", in the viewer's own time zone |
| On air | Red ON AIR badge, first in Featured, first on Top Shelf, one press to play |
| Goes on air while browsing | The card slides in at the front. Focus doesn't move |
| Show ends while watching | "That's the end of tonight's broadcast," then back to Featured |

### When things go wrong

| Situation | What happens |
|---|---|
| No internet at launch | The saved catalog shows, with "You're offline. Videos will play when you're connected again." |
| A video won't play | "This video isn't available right now." Buttons: Try Again, Go Back |
| Same in Watch Everything | Skips to the next one without stopping |

## Top Shelf

Full-screen, one film at a time, in this order:

1. **On air:** the live show.
2. **Something to continue:** the last unfinished film, marked "Continue, 12 min left". Play resumes it.
3. **Eight picks** from the feed.

- The still picture shows first, then a 20-second preview starts by itself.
- Buttons: Play and More Info.
- Bunny's posters are 1920x1080, which fills the screen.
- Backup still image: 2320x720 pt, the test card, with no fake buttons.

The full-screen kind was chosen over a row of small cards because it's the only one that plays previews. The price: just one film to continue instead of a whole row. The full row is on Home.

## Look

The test card is the brand: deep purple, yellow numerals, colour bars.

| Role | Colour | From |
|---|---|---|
| Background | `#181628` to `#1D1634` | Roku app |
| Main text | `#EBEBEB` | Roku app |
| Secondary text | `#D4CCE4` | Roku app |
| Brand accent, progress bars | `#EBE01E` | Test card numerals |
| Category and details line | `#EB7820` | Roku app |
| Links and small highlights | `#24D4E6` | Roku app |
| ON AIR only | `#DA3030` | Roku app |

- Colour bars appear in three places only: the start of the intro, the icon, and the end of a page. Used everywhere they'd fight the posters.
- Red means live and nothing else. It is a badge background with large bold white text, because red text on the purple is too faint (3.8:1).
- Text over artwork always sits on a dark fade, with at least 4.5:1 contrast.
- Font: Apple's system font. The chunky 62½ lettering stays in the logo. The intro's two characters have their own lettering, used nowhere else.
- With Reduce Motion on, artwork cross-fades instead of moving.

**App icon** (800x480 px, layered for the tilt effect):

| Layer | Content |
|---|---|
| Back | Purple-to-magenta gradient with the faint grid |
| Middle | Test-card circle and corner marks |
| Front | The yellow 62½ |

The word CHANNEL and the seven small symbols are left out. Apple advises against small text in icons, and they'd be unreadable on a TV.

## Accessibility

- VoiceOver stays short: "The Doorbell Under Fifth Avenue, 35 minutes. Button." A short description follows only after a pause; a long one is under More Content.
- The live badge is read as "On air now", and never shown by colour alone.
- All text follows the Larger Text setting. Cards grow taller instead of cutting titles off.
- Titles in other scripts (Greek, Cyrillic) carry their language so VoiceOver pronounces them correctly.
- Layout uses leading and trailing sides, so Arabic or Hebrew could be added later.

## Words

Short and friendly, in plain language. "Watch Everything", not "Initiate marathon playback". All interface text is ready for the seven Roku languages: German, English, Spanish (Spain and Mexico), French (Canada), Italian and Portuguese (Brazil). About 60 of the Roku app's 91 texts are section, row and category names that can be reused as they are. The remote-control hints ("PRESS OK…") aren't needed on Apple TV.
