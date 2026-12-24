# We Like You! Live

A code visualizer that a Roku draws itself, picture by picture, while the song plays. It's a title in the channel. There's no film. On a Roku Express, the smallest Roku, it stays close to 60 pictures a second with several hundred things on the screen.

It has two parts:

- **The opening** (`src/source/LiveOpening.brs`), 7 seconds, when the channel starts. Any button skips it. After it has been seen twice, the channel goes straight home. It never shows when the channel was opened for a certain video, when Autoplay is off in the Roku's settings, or while the Audio Guide is on. At the end one marigold escapes from it: in the menu it sits on the top edge of the big box, and every few moves it rolls to the other end. It never covers anything.
- **The show** (`src/source/LiveShow.brs`), 82 seconds, a title in the channel. It asks: **Watch**, with nothing to do, or **Play**, with Pong in every part of the show. If nobody presses a button for 10 seconds, it starts by itself, and the results page goes back to the menu after 15. Where Autoplay is off or the Audio Guide is on, both wait. The Audio Guide reads the choices and the results aloud. In *Watch Everything* the film version plays instead, so nothing there needs a button.

| Seconds | Watch | What is real |
|---|---|---|
| 0 | Marigolds carry questions to three servers and come home with the answers | The channel list, the video server and NIST's atomic clock are really asked, and timed. Every answer gets a SHA-256 checksum. The small pictures of the music video arrive here too |
| 7 | Pong on the beat, with a crowd | A look at the Roku itself: model, Roku OS, TV mode, Wi-Fi or cable |
| 20 | "How much can your Roku draw?" | It adds marigolds on every beat until pictures are late. That's its limit. Then exactly that many marigolds write the number: if it drew 1083, 1083 marigolds write 1083 |
| 27, 51 | The music video, made of code | Small pictures, made huge, shine through a wall of the show's own code. The letters are holes |
| 44 | Everybody sings | Every Roku gets as big a crowd as it can draw in time. A piece of a real video is downloaded to measure the stream's speed |
| 63 | Pong, twice as fast | |
| 71 | All of it at once, then a giant 62½ made of flowers and toys, then the results | |

Marigolds, books, spatulas, fish, little 62 TVs and news cameras take turns bouncing, each while the music video shows them.

The left panel shows the code of the part that's running. A line lights up when it has just run. The right panel shows readings taken at that moment.

In Play, up and down move your paddle, and OK scores your timing against the beat. OK on the beat while the ball is on your paddle is a smash: ½ can't return it. A missed marigold flies on and bursts, and a new one is served from that side, a little faster, so that the game stays on the beat.

Every game ends as a painting. Each flight of the ball is a thread between the two paddles. An early press bends its thread up, a late one bends it down. A press on the beat grows a marigold, and a smash spreads out like a fan.

## How a small Roku can do this

- `roScreen` draws straight to the screen. The channel's own screen stays open underneath and waits.
- Letters, words and flowers are made once, before the song starts, and then only placed.
- Four times a second, `LivePower` checks how long the drawing takes. Time left over becomes more rain, more flowers or a bigger crowd. If pictures are late, it takes some away. Stronger Rokus get more by themselves.
- The music video's small pictures come from the web while the show runs, because a Roku app has to stay under 4 MB. `roTextureManager` unpacks them beside the drawing. If they don't arrive, Pong takes their place.
- The two pictures of the music video that follow each other are blended while they are small (130 x 74). Blending them at full size was a little too much for the graphics chip: one picture in 18 came late.
- Checksums are worked out 16 KB for each picture, for the same reason.
- The wall in front of the film is made of the show's own code, so a change to the code changes its letters. Check for flashing again before a release.
- The clock starts when the player reports the start of the sound, so late pictures can't push the show out of time. If no sound starts within 8 seconds, the show goes on without it.
- The painting is drawn on the results page, a few threads per picture, so it costs the game nothing.

## Make it

You need Python with numpy, Pillow and OpenCV, plus ffmpeg. The font comes from Windows.

```
python roku-visualizer/live/make.py          pictures, song and data
python roku-visualizer/live/make.py --code   only the code panels, after a change in either .brs file
python roku-visualizer/live/make.py --opening   only the opening's sound and data
python roku-visualizer/live/make.py --toys   only the toys and the giant 62½
```

The opening uses the show's functions. The small pictures go to `docs/live/`, everything else into `src/`. To put only the show on your Roku:

```
node roku-visualizer/live/try.mjs                 asks Watch or Play
node roku-visualizer/live/try.mjs --mode play     or watch
node roku-visualizer/live/try.mjs --opening
```

## Check it for flashing

Fast flashing can cause seizures in some people. Check your version before you show it to anyone. `try.mjs --send http://<your computer>/shots` makes the Roku draw the show slowly and post a small copy of every picture (160 x 90, RGBA) to your computer. `../render/flashes_core.py` counts the flashes. The limit is WCAG 2.3.1: no more than three flashes in any second over a quarter of the central view. This is our own script, not a certified test.
