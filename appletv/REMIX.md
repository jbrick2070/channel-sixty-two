# Make it yours

This is a **code visualizer**: it turns real code into falling text and lights up the line that's doing the work, in time with music. Show your own code, change the whole look, or both.

## Show your own code

Any programming language works.

1. Put a comment `intro:begin name` above each piece you want to show, and `intro:end` below it. Comments can start with `//`, `#`, `--`, `;` or `'`.
2. Run `node appletv/scripts/intro-snippets.mjs --from <your folder> --ext py,js`. This writes `Resources/snippets.json`.
3. In `Resources/cues.json`, change the `"code"` entries: `"snippet"` is the name of a piece, and `"line"` is part of the line to light up.

Everything you mark can be read on screen, so keep passwords and keys out of it.

## Restyle it with your own AI

Make it kawaii, noir, medieval, whatever you like. Give your own coding AI the prompt below. It runs on your account, and the channel neither pays for it nor sees it.

You need a Mac with Xcode 27 and the tvOS simulator, Node.js, and an AI that can edit files on that Mac.

### Paste this into your AI

Fill in the two lines in capitals first.

```
Restyle the Apple TV app in the folder appletv of this repository.

STYLE: kawaii. Pastel pink and mint, round letters, hearts, very sweet and a little silly.
CHANNEL NAME: My Channel

Read appletv/REMIX.md and appletv/INTRO.md first. Do the steps under "Easy" in REMIX.md, then stop
and show me screenshots of every demo before you go on to "Medium".

Rules:
- Every demo must stay easy to understand. The demo comes before the joke.
- In cues.json change only "text" and "title". Keep the ids, event names, beats and {placeholders}.
- Keep text readable over the moving code, and never smaller than it is now.
- Nothing may flash more than three times a second. Keep what Reduce Motion and VoiceOver do.
- Never set AVPlayerItem.textStyleRules to nil. It crashes tvOS 27.3. Use an empty list.
- Test with the launch arguments -introOffline YES -introMute YES, so you don't keep calling the public
  atomic clock. It allows one request every 4 seconds at most.
- After changing code between "intro:begin" and "intro:end", run: node appletv/scripts/intro-snippets.mjs
- A line starting with "INTRO SCRIPT:" in the app's output is a mistake in cues.json. Fix it.
```

## What to change

Paths start at `appletv/app/Channel62TV/`.

**Easy: a new look and new jokes**

| What | Where |
|---|---|
| Main colours | `Theme` at the end of `Intro/IntroView.swift` |
| Falling code | `draw` in `Intro/CodeRain.swift` |
| ½'s rainbow letters | `CopperBars` in `Intro/PixelText.swift` |
| 62's letters | `Voices` in `Intro/IntroView.swift` |
| The hopping marigold (a heart? a star?) | `marigold` in `Intro/LyricsView.swift` |
| Everything the two characters say | `"text"` in `Resources/cues.json` |
| Every button and description, in nine languages | `languages/`, then run `node appletv/scripts/make-languages.mjs --check`. It names what still needs a translation |
| How each demo is drawn | `Intro/DemoViews.swift` |
| How two films mix, the snow and the picture's edges | `Dial/Bleed.metal` |
| The dial's numbers, scale and hints | `Dial/DialView.swift` |

**Medium: your own pictures**

| What | Where |
|---|---|
| Name under the app's icon | `INFOPLIST_KEY_CFBundleDisplayName` in the Xcode project. Change `PRODUCT_BUNDLE_IDENTIFIER` too |
| The dial's stations | Nothing to do: every row in `feed.json` with at least 30 minutes of film becomes one. The film named in `Feed.ourSong` gets 62.5, then rows fill up from the middle: 62.6, 62.4, 62.7 and so on. Only ten rows fit, so an eleventh has no station; its films are still on Home |
| App icon | `scripts/icon/`: `shapes.py` draws the outlines, `scene.py` lights them in Blender, `make.py` cuts the layers. Or put your own pictures into `Assets.xcassets` with Xcode |
| Corner logo | `Resources/logo.png`, see-through, about 2.2 times as wide as it is high |
| Card in the finale | `Resources/testcard.jpg`, and `testcard-empty.jpg` without the logo, both 1920x1080. The logo's place on it is `onCard` in `Station/StationLogo.swift` |
| Film clips | Replace a `Resources/clip-*.mp4` with one of the same name and length, then run `node appletv/scripts/make-intro-media.mjs --sums`. `clip-manhattan` is harder: its captions in five languages are part of the demo |

**Hard: your own station**

| What | Where |
|---|---|
| Song | `scripts/theme-beats.json` (when each beat falls), `scripts/theme-lyrics.txt` (when each word is sung) and the numbers at the top of `scripts/make-theme.mjs`. An AI can measure the beats with the Python library librosa. The demos are counted in beats, so they follow a new tempo |
| Films | Your catalog on the web, and its address in `Feed/FeedStore.swift`. The app loads it every ten minutes, so without this your films are replaced by ours. Put a copy into `Resources/feed.json` for the first start. Some demos name a film, so search the code for its ID |

## Other uses

It was made for Apple TV, but the parts work on their own.

| Part | Files | Where it could go |
|---|---|---|
| A show timed to a song, with jokes and events counted in beats | `Intro/IntroScript.swift`, `Song.swift`, `Music.swift` | Any Apple device. These three already compile on a Mac by themselves |
| A dial that tunes between films | the `Dial` folder and `Station/Channels.swift` | iPhone, iPad and Mac with other controls. It needs streams or files that `AVPlayer` can open, and their lengths |
| Bouncing lyrics and pixel letters | `Intro/LyricsView.swift`, `PixelText.swift` | iPhone and iPad with a new layout. They're drawn for a 1920x1080 screen. A Mac version also needs other font code |
| The timing itself | `Resources/cues.json`, `theme.json` | Plain JSON, so a web page or game can read it |

If you publish your version, use your own name, logo, song and films. The films in this catalog stream from Channel 62's own servers.
