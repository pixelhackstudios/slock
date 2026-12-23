# Slock's website

https://pixelhackstudios.github.io/slock/ — one page, cut like a trailer, made from the game itself: the logo, maze,
pellets, pickups, Swurms and controller are the game's own models and textures, exported from the real game code, and
Slock slides by the game's rules, played by an autopilot. Scrolling dives through the logo into the maze, then moves the
camera from shot to shot.

Built with [Vite](https://vite.dev), [three.js](https://threejs.org) and [Lenis](https://lenis.darkroom.engineering).
GitHub builds and publishes it whenever `website/` changes on `main` (`.github/workflows/pages.yml`).

## Run it on your computer

You need [Node.js](https://nodejs.org) 22 or newer.

```
cd website
npm install
npm run dev
```

Then open the address it prints (http://localhost:5173/slock/).

## Where things are

| | |
|---|---|
| `index.html`, `src/styles.css` | The page: its words and its look |
| `src/main.js` | Starts everything; the scrolling, the words that pop up, the labels on the controller |
| `src/director.js` | What the camera does and what's going on in the maze, for each part of the page |
| `src/quality.js` | Turns the picture's detail down a notch when a computer can't keep up |
| `src/downloads.js`, `src/film.js`, `src/player.js` | The download buttons, the film, and the soundtrack player |
| `src/world/world.js` | The game's world in three.js: puts the rest of `src/world/` together |
| `src/world/look.js`, `post.js`, `city.js` | The Night look, ported from the game's materials and shaders: glow, blur, speed, the dark city |
| `src/world/slock.js`, `autopilot.js`, `run.js` | How Slock moves, the autopilot that plays, and the fast run up the course |
| `src/world/stage.js`, `smash.js`, `pad.js`, `shelf.js` | The logo, the walls being smashed, the controller, the powerups |
| `public/world/`, `public/slock.ttf` | Exported from the game (don't edit by hand; see below) |
| `public/media/` | The film of a run, recorded in the game, and the music (`music/`, from the game's `sounds/theme-music/`) |

## After changing the game

When the maze kit, textures, pickups, logo, controller or lettering change, export the world again (from the repository root, with Godot 4.7):

```
godot --path . --script website/tools/export_world.gd -- 20261005 6
cd website && npm run world
```

The first line writes the first six sections of the course with seed 20261005 into `public/world/`, the second
compresses them (run it once after each export: compressing twice loses a little detail).

To record the film again (Godot's movie maker, a minute or two; a change to the game changes the run, so watch it before
you use it, and don't commit `run.avi`):

```
godot --path . --disable-vsync --write-movie run.avi --fixed-fps 60 --script website/tools/record_run.gd
ffmpeg -ss 0.1 -i run.avi -vf format=yuv420p -c:v libx264 -preset slow -b:v 4500k -maxrate 8000k \
  -bufsize 10000k -pass 1 -an -f null /dev/null
ffmpeg -ss 0.1 -i run.avi -vf format=yuv420p -c:v libx264 -preset slow -b:v 4500k -maxrate 8000k \
  -bufsize 10000k -pass 2 -movflags +faststart -c:a aac -b:a 128k -ar 48000 \
  -af "loudnorm=I=-16:TP=-1.5:LRA=11" website/public/media/run.mp4
```

and pick a frame for `public/media/run.jpg` (the picture shown before it plays).

When the game's music changes, make the site's copies again (from the repository root), and update the list of songs
at the top of `src/player.js`:

```
for f in sounds/theme-music/*.ogg; do
  ffmpeg -y -i "$f" -map_metadata -1 -c:a aac -b:a 96k -movflags +faststart "website/public/media/music/$(basename "$f" .ogg).m4a"
done
```
