# Channel 62 for Apple TV

**A code visualizer that performs.** The app's own code falls down the screen. The line that's doing the work lights up while you see what it does, in time with the channel's theme song, "We Like You!". The show lasts 85 seconds and opens the channel's Apple TV app.

- **Real code.** Everything that falls is Swift from this app, copied from the source.
- **Real features.** Search, captions, the player and two screens in step really run. Live TV, Siri and Apple's home screen are drawn examples for now.
- **Real measurements.** Search times, caption switches, checksums, network round trips and an atomic clock are measured while you watch. If something can't be measured, it isn't made up.
- **On the beat.** 52 events follow the song's own measured beats. In the simulator they land about 10 ms from the beat, 92 ms at worst.
- **Works without internet.** Everything the show needs is inside the app.

## Turn the dial

The second idea in the app: the whole catalog as an old TV dial, from 62.0 to 63.0 MHz.

- **Slide a thumb, find a station.** There's one every 0.1, with snow and a whistle in between. Our song is at 62½.
- **It's already on.** What's playing follows from the clock alone, so everyone sees the same second of the same film. No server decides it.
- **The halves.** Stop between two stations, at 62.55 say, and both films share one picture. Click to swap which one is in front.
- **Click to keep it.** On a station, a click opens that film at this second, in Apple's own player.

Open it from Home with "Turn the dial".

So far there are the show, the dial, a first Home screen and Apple's player with captions in up to six languages per film. The menus speak nine languages: English, Spanish, French, German, Italian, Brazilian Portuguese, Polish, Japanese and Simplified Chinese. VoiceOver and large text work on Home and on the dial. The intro is a show and stays in English. New films arrive from the web without an app update. It runs in the Apple TV simulator and hasn't been tested on a real Apple TV yet.

## Run it

You need a Mac with Xcode 27 and the tvOS simulator.

1. Open `appletv/app/Channel62TV.xcodeproj`.
2. Choose an Apple TV simulator and press Run.

## Make your own version

**[REMIX.md](REMIX.md) has a prompt for your own AI** ("make it kawaii"), how to show your own code in any language, and a list of what to change, from easy to hard.

[INTRO.md](INTRO.md) explains how the show works and how everything stays on the beat. The plan for the full app is in [DESIGN.md](DESIGN.md), [ARCHITECTURE.md](ARCHITECTURE.md), [FEATURE_MATRIX.md](FEATURE_MATRIX.md) and [SPRINTS.md](SPRINTS.md).
