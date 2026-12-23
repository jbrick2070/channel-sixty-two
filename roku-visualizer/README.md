# Channel 62 1/2 code visualizer for Roku

The channel's own Roku code falls down the screen, and the "We Like You!" music video appears, made of that code. It starts with the real line that plays a film on the channel, `m.videoPlayer.control = "play"`, and ends when the code turns into the picture.

It's a separate app. The channel in `src/` doesn't change.

## How a small Roku can do this

This one is a film, because every picture has effects that a Roku can't compute. For a show that the Roku draws itself, see [live/](live/README.md). Here the work is split:

- **Drawn in advance:** `render/show.py` draws every frame on a PC. Every letter in the falling code comes from the Roku app's source files, in reading order.
- **Live on the Roku:** the remote. OK throws marigolds, and the arrows sweep light across the picture. The Roku shows the line of code your button just ran and how many milliseconds you were from the beat. The `*` button shows real numbers: pictures shown and missed, and free memory.

The milliseconds include the delay of your remote and your TV.

## Make it

You need Python with numpy, Pillow and OpenCV, plus ffmpeg and Node.js. The fonts come from Windows.

```
python roku-visualizer/render/show.py --work <folder> --still 3.4 60 80        look at single frames
python roku-visualizer/render/show.py --work <folder> --out <folder>/show.mkv  draw the whole show
python roku-visualizer/render/parts.py --work <folder> --url <address of the film>
node roku-visualizer/deploy.mjs                                                put it on your Roku
```

The film isn't in this repo. Draw it with the second command, turn it into an MP4 with ffmpeg (H.264, 60 frames a second, about 14 Mbps, with the song starting at 2 seconds), and put it on any web server your Roku can reach. `parts.py` writes that address to `app/data/show.json`, which stays on your computer.

## Check it for flashing

Fast flashing can cause seizures in some people. Check your version before you show it to anyone:

```
python roku-visualizer/render/flashes.py <folder>/show.mkv                      check a finished film
python roku-visualizer/render/try_flashes.py --work <folder> 18-27 34-37        check only some seconds, without making the film
```

The limit comes from the web accessibility rules (WCAG 2.3.1): no more than three flashes in any second over a quarter of the central view. This check is our own script, not a certified test.

The check looks at the film only. The light and the marigolds from your remote come on top, so the app keeps them faint and few. If you make them brighter, leave more time between them.

## Make your own version

Change `scene()` in `render/show.py`. It lists every part of the show with its second in the song. The jokes are in `TALK`.
