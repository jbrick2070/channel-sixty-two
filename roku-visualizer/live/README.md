# We Like You! Live

A code visualizer that a Roku draws itself, picture by picture, while the song plays. It's a title in the channel. There's no film. On a Roku Express, the smallest Roku, it stays close to 60 pictures a second with several hundred things on the screen.

| Seconds | What you see | What is real |
|---|---|---|
| 0 | Marigolds carry questions to three servers and come home with the answers | The channel list, the video server and NIST's atomic clock are really asked, and timed. The small pictures of the music video arrive here too |
| 7 | Pong on the beat, with a crowd | You can play: up and down. It plays by itself until you do |
| 20 | "How much can your Roku draw?" | It adds marigolds on every beat until pictures are late. That's its limit |
| 27, 51 | The music video, made of code | Small pictures, made huge, shine through a wall of the show's own code. The letters are holes |
| 44 | Everybody sings | Every Roku gets as big a crowd as it can draw in time |
| 63 | Pong, twice as fast | |
| 71 | All of it at once, then the results | |

The left panel shows the code of the part that's running. A line lights up when it has just run. The right panel shows readings taken at that moment. OK scores your timing against the beat.

## How a small Roku can do this

- `roScreen` draws straight to the screen. The channel's own screen stays open underneath and waits.
- Letters, words and flowers are made once, before the song starts, and then only placed.
- Four times a second, `LivePower` checks how long the drawing takes. Time left over becomes more rain, more flowers or a bigger crowd. If pictures are late, it takes some away. Stronger Rokus get more by themselves.
- The music video's small pictures come from the web while the show runs, because a Roku app has to stay under 4 MB. `roTextureManager` unpacks them beside the drawing. If they don't arrive, Pong takes their place.
- The clock starts when the player reports the start of the sound, so late pictures can't push the show out of time.

## Make it

You need Python with numpy, Pillow and OpenCV, plus ffmpeg. The font comes from Windows.

```
python roku-visualizer/live/make.py          pictures, song and data
python roku-visualizer/live/make.py --code   only the code panel, after a change in LiveShow.brs
```

The show is one file, `src/source/LiveShow.brs`. The small pictures go to `docs/live/`, everything else into `src/`. To put only the show on your Roku:

```
node roku-visualizer/live/try.mjs
```

## Check it for flashing

Fast flashing can cause seizures in some people. Check your version before you show it to anyone. `try.mjs --send http://<your computer>/shots` makes the Roku draw the show slowly and post a small copy of every picture (160 x 90, RGBA) to your computer. `../render/flashes_core.py` counts the flashes. The limit is WCAG 2.3.1: no more than three flashes in any second over a quarter of the central view. This is our own script, not a certified test.
