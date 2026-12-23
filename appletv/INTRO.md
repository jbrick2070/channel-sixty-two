# Channel 62 1/2 for Apple TV: the intro

**Built on 2026-12-22 and running in the Apple TV simulator.** It hasn't run on a real Apple TV yet. The app is in `appletv/app`.

An 85-second demoscene show, set to the channel's theme song, that plays the first time the app opens. Falling code on a dark screen, two characters arguing, the song's words bouncing along, and every feature shown working.

## The rule that decides everything

**The best demo of each feature comes first.** Code rain, chat and jokes support it.

- **Show it, don't say it.** Each feature gets one moment that proves it, using the app's own screens, real films and real captions.
- **The demo fills at least two thirds of the screen.** Rain runs behind it, dimmed. Chat sits in a strip below.
- **If a joke gets in the way of a demo, the joke goes.**
- **Test:** five people who have never seen the app watch once, then say what each demo showed. Any demo that fewer than four of them get right is rebuilt (starting value). We run the same test with the chat switched off. If people understand less with the chat on, the chat gets cut back.

## The two characters

| | **62** | **½** |
|---|---|---|
| Looks like | Green falling code, small neat letters, left side | Fat multicoloured pixel letters, right side |
| Talks like | Lower case, dry, exact, never surprised | ALL CAPS, 1989 bulletin board, wildly overconfident |
| Wants | To be left alone to work | To be recognised as the important half |

**The feud:** they argue about which of them is the channel. 62 thinks ½ is a rounding error. ½ thinks 62 has no personality. At the end they crash together and make the logo: **62½**.

62's rain is **real code from this app**. During each demo, the code doing the work lights up.

## The song

**"Channel Sixty-Two (We Like You!)" is the channel's theme song.** Its music video is Jeffrey's statement as an artist, and the channel's welcome. So it's always the first film on Home, large at the top, and selected when the intro ends. The app does this itself, whatever order the feed has.

- The intro uses one unbroken piece of the original recording, from "Turn the static into sunshine" to "on Channel Sixty-Two!", and then the song's real last chord.
- **Every beat was measured** (197 beats, typically within 5 ms), because the band speeds up and slows down a little. Demos and jokes are placed on those beats.
- **The words are on screen in time with the singing**, and a marigold hops from word to word. They come from Jeffrey's lyric sheet.
- **The words take part in the demos:** see the last column below.

## Run sheet

Times are where each demo starts. `▒▒` is a number measured on the viewer's own Apple TV at that moment. The exact script is `appletv/app/Channel62TV/Resources/cues.json`.

| Time | What the viewer sees | 62 | ½ | Real measurement | What the song's words do |
|---|---|---|---|---|---|
| **0:00 Handshake** | Colour bars melt into falling code. Four calls really go out, and each answer lights up. The app checks its eight film clips | `SYN` · "8 clips. all intact." | "HELLO WORLD!! I'M THE ½!!" · "CHECKSUM? I BARELY KNOW 'UM. ACK." | Round trips, and the first clip's SHA-256 | "Turn the static into sunshine": words are static until they're sung |
| **0:06 Live** | Normal Home. ON AIR lights up red and the live card slides in. The selected film doesn't move | "listening for a signal." · "on air. by itself." | "WE'RE LIVE?! I'M NOT WEARING PIXELS!" | None. A label says it's an example | "Stay tuned!" |
| **0:13 Always-on channels** | Three swipes, three channels, each already in the middle of something | "11 channels. same second for everyone." | "NOTHING'S ON." twice · "OOH! DON'T TOUCH IT!" | Swipe to picture: `▒▒ ms` | They roll like an old TV at each swipe. ½ answers "Don't touch that dial!" |
| **0:20 Exact time** | ½ phones for the time and gets put on hold. 62 asks a real atomic clock, and the digits snap into place | "wrong atoms. please stop calling them." · "your apple tv is ▒▒ ms off." | "HELLO, ATOMIC ENERGY AGENCY?" · "♪ THEY PUT ME ON HOLD ♪" | Distance from NIST, the US standards lab | No singing here: the marigold keeps the beat on a row of notes. The song is the hold music |
| **0:26 Find any line** | "see manhattan" is typed letter by letter. The film opens on the exact second someone says it | "two words. the exact second." | "LEMME TYPE." · in step with the film's next line: "YES! NICE BACKGROUND!" | `19,083 caption lines · ▒▒ ms` | "Conan wears a jeweled headband, leather vest and library shoes" |
| **0:33 Your own list** | 62's list. Then every card flips over to ½'s | "my list." · "…your list." | "SHHH! THIS IS A LIBRARY!" · "ALL AFTER MIDNIGHT. IT'S RESEARCH." | None | They flip with the cards, on "flips a pancake" |
| **0:39 Speed round** | Chapter, rewind strip, next film, picture in picture | Names each one | "WAIT." three times · "i'm tiny." | Frames drawn a second | They shrink with the film |
| **0:45 Captions** | One film plays on while its real captions change: English, Hindi, Russian, Thai, Zulu, then the viewer's own | "same film. same second." · "17 languages on this channel." | "HELLO!" "नमस्ते!" "ПРИВЕТ!" "สวัสดี!" "SAWUBONA!" | Switch to new caption: `▒▒ ms` | The "WE LIKE YOU!" chant changes language too |
| **0:51 Easy to read** | The page grows in three steps | "or just listen." | "BIG." "BIGGER." "TOO BIG." | None | They grow too, on "Round wire glasses" |
| **0:56 Just ask** | A spoken request appears word by word, and that film opens | "found it." | "PLAY GOLDEN GATE GLIDE ON CHANNEL 62." · "VOICE OF AN ANGEL. AN 8-BIT ANGEL." | None | They dim while the song turns down for the voice |
| **1:01 Watch together** | Two homes, one film. One person pauses and **everything** stops: both films, the code, the song | "two homes. one film." · "you paused everyone." | "SNACK BREAK!" | Gap between the two films: `▒▒ ms` | They freeze and pick up where they were |
| **1:08 Resume in another room** | ½ crashes mid-word and takes the song with it. One yellow pixel jumps to the bedroom TV, which carries on | "resume. other room." | "I NEVER CRASH. I'M THE RELIABLE HA" · "…LF OF THIS CHANNEL." | `frames lost: ▒▒` | "Marigolds on every shoulder" falls to pieces, then comes back |
| **1:14 One channel** | The end of the music video, full screen, with the poodle landing on "WE LIKE YOU!". 62 and ½ crash together on "Sixty-Two!" and make the logo. It shrinks into the corner as Home appears | "yes." · `ACK` | "SO WHICH ONE OF US IS THE CHANNEL?" · "ME TOO!" | None | Huge |

**About the numbers**

- They are measured while the demo runs, and shown even when they aren't flattering. A number that can't be measured isn't shown.
- The results stay on the Apple TV. The calls below carry no diagnostics and no tracking.
- "17", "11", "8" and "19,083" are counted, not typed in, so they grow with the channel.

**The four real calls**

| Who | Why the app calls | What the intro shows | Without an answer |
|---|---|---|---|
| GitHub | To check for a newer catalog, as at every start | Round trip | "no answer", in grey |
| Bunny | To fetch the start of the first film on Home | Round trip, and the code of the Bunny server that replied | "no answer", in grey |
| Apple | To confirm this copy of the app is genuine | "genuine copy", if Apple's signed record says so. No time is shown: the record is often already on the device | Line left out |
| NIST atomic time | To keep the always-on channels on the same second for everyone (ATV-601) | Milliseconds off | 62: "line's busy. using our own watch." |

- **The atomic energy agency is a joke. Nobody is really called.** NIST is the real one. It runs [public time servers](https://tf.nist.gov/tf-cgi/servers.cgi) set by atomic clocks, free to ask. Tested from the PC on December 22: it answered in 67 ms.
- **NIST's rule:** never more than one request every 4 seconds. The app asks once per start, and only when the intro, the guide or a channel needs it.
- NIST sees the viewer's internet address, as GitHub and Bunny already do. The privacy policy says so (ATV-407).
- **With no internet** the show still runs in full, from clips inside the app. 62 says "line's busy. using our own watch."
- iCloud isn't on the list, because Apple gives apps no way to time it.

**About the captions demo.** It uses 1:00.0 to 1:06.0 of `featured-big-banana-ru`. Its real lines there are "Can everybody see Manhattan?" and "Yeah. Nice background.", which exist in all five languages today.

## How everything stays in step

There is **one clock**: the song. Pictures, code, chat, words and demos all ask it what time it is, and nothing runs on its own timer.

Demos and events are counted in **beats of the song**. Chat lines have no time of their own. Each is tied to something that happens in the demo:

```jsonc
{ "id": "captions", "beats": 16, "title": "Captions",
  "events": [ { "name": "hi", "beat": 2, "lead": 0.1 } ],
  "chat":   [ { "who": "half", "on": "hi", "text": "नमस्ते!" } ],
  "code":   [ { "on": "hi", "snippet": "captions", "line": "item.select(" } ] }
```

- `lead`: seconds a feature needs before its result shows. It starts that much early, so the result lands on the beat.
- `hold`: the song waits that long, because the picture does too (the pause and the crash).

**Measured in the simulator on 2026-12-22:** 52 events, typically 10 ms from the beat, the worst 67 to 92 ms in four runs (the first channel picture). Without internet: typically 12 ms, the worst 86 ms. The song never drifts from the original recording.

| Part | How it's built |
|---|---|
| Clock | `AVAudioPlayerNode.playerTime(forNodeTime:)`. The player also runs when muted, so the clock is always there |
| Song | `appletv/scripts/make-theme.mjs` cuts `theme.m4a` and writes `theme.json` (beats and words) from the original recording, `theme-beats.json` and `theme-lyrics.txt` |
| Film clips | Eight clips inside the app, 26 MB, made by `appletv/scripts/make-intro-media.mjs`. The first launch never waits for the internet |
| Captions | The clip's real caption tracks, switched with `AVPlayerItem.select(_:in:)` |
| Round trips | `URLSessionTaskMetrics`, Apple's own timing for each request. NIST by `NWConnection` over UDP |
| Two TVs in step | Two real players joined by `AVPlaybackCoordinationMedium` |
| Code rain | `appletv/scripts/intro-snippets.mjs` copies code between `// intro:begin <name>` and `// intro:end`. Only marked code can appear |
| Logo | `StationLogo` lies on top of the intro, Home and every film. It drifts a few points so it can't wear into a screen |

**Launch options for test builds:** `-introStart 45` starts at a second, `-introOffline YES` acts as if there's no internet, `-introMute YES`, `-introLog YES` writes the timings, `-introSkip YES` opens Home. Test builds play the intro at every start. The store build plays it once (checked).

**Watch out:** never set `AVPlayerItem.textStyleRules` to nil. It crashes tvOS 27.3. Use an empty list.

## Manners

- **It plays once**, on the first normal opening. Apple's advice is that such a thing should be [fast, fun and optional](https://developer.apple.com/design/human-interface-guidelines/onboarding), and shouldn't come back after it was skipped.
- **Any button skips it at once,** including Back. "Press any button to skip" is on screen from the first second.
- **Watch it again** with the button on Home. "Play at every start" comes with the Settings screen, off by default.
- **It never stands in the way.** Opening a film from the Apple TV home screen, Siri or a link goes straight to the film. If the channel is on air, the intro waits for another day.
- **Apple's launch screen stays plain purple.** Apple says a launch screen isn't a place for a show, so ours starts right after it. Home loads behind the intro.
- **Sound:** starts softly, and stays silent if the viewer's own music is already playing.
- **Reduce Motion on:** the rain stands still, the words don't hop or fall, and the crash has no flying blocks.
- **VoiceOver on:** the intro doesn't start by itself. Home opens. A spoken version is still to be made.
- **No flashing.** Nothing flashes more than three times a second.
- **½'s crash is clearly a joke.** It lasts under a second, happens inside the picture, and looks like no real error screen.

## Rights

- No film quotes, names, lettering or symbols from *The Matrix*. The idea of falling code is fine; our code, our letters.
- Every clip must be cleared in ATV-007. Nothing from the full-length "Very Helpful".
- Apple's home screen, Siri's voice and Siri's picture don't appear. Those moments are drawn in the channel's own style.

## Words in seven languages

Jokes don't translate word for word. Each language gets lines that are funny there, tied to the same events, at most eight words, and long enough on screen to read: 1.5 s, except single words. A native speaker or a second model checks each one, plus the five greetings and the translated "WE LIKE YOU!" chant (Hindi, Russian, Thai, Zulu), which nobody has checked yet.
