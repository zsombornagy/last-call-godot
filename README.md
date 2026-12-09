# LAST CALL

A rain-soaked alley at night. A payphone is ringing. Answer it.

A frightened woman on the line is so glad you picked up. The lights are about to go out, she says, and something in the street can only move in the dark. Run, and find the other phone: that's the way out. The missing posters on the walls say who answered this phone before you.

Finish it and the night starts again, but not quite the same. Someone else is missing now, and someone new is on the line.

A short, playable real-time rendering demo in **Godot 4.7**. It is a personal project built with AI: Claude Code wrote the code, shaders and sound tools, and assembled the scene from free scanned assets.

![The lights go out, then the lightning shows who is standing in the street](docs/preview.gif)

| | |
|---|---|
| ![Alley](docs/hero.jpg) | ![Street mouth](docs/mouth.jpg) |
| ![Neon](docs/neon.jpg) | ![Figure](docs/figure.jpg) |

## Download

Mac and Windows builds are on the [releases page](https://github.com/zsombornagy/last-call-godot/releases/latest).

- **The first launch can take a few minutes** while shaders compile. Later launches are quick.
- **macOS:** the app isn't notarised, so macOS blocks it the first time. Try to open it, then go to System Settings → Privacy & Security and click Open Anyway.
- **Windows:** SmartScreen may warn about an unknown publisher. Click More info, then Run anyway. Needs a GPU with Vulkan support.

## Run from source

1. Install [Godot 4.7](https://godotengine.org/download) (standard build).
2. Clone this repo and open `project.godot`. The first import takes about a minute.
3. Press F5.

| Key | |
|---|---|
| WASD, Shift | Walk, run |
| E | Answer the phone |
| F | Flashlight |
| P | Photo mode: wheel zooms, Q/E move down/up, right click toggles depth of field, left click saves |
| F3 | Frame rate |
| Esc | Pause, graphics quality, rain, volume |

## How it works

### Glowing air around the lamps

![Without and with the glow](docs/compare_scatter.jpg)

On a rainy night you see a haze around every lamp, because light bounces off the water drops in the air towards you. Games usually fake this with "volumetric fog": they divide the space in front of the camera into thousands of small cells, work out how much light reaches each cell, and add it all up. That is slow and tends to look grainy.

Here, each lamp's glow is worked out exactly instead ([`scatter.gdshader`](shaders/scatter.gdshader)). For a single light in evenly misty air, there is a known formula for how much light reaches your eye along each line of sight. Every pixel runs that formula once per nearby lamp; for spotlights the line is clipped to the cone of the beam. There is nothing to step through and nothing to blur, so the glow is smooth and cheap. The cost of the shortcut is that the glow ignores shadows: a beam doesn't get cut off by a wall in front of it.

### Rain that wets everything

![Dry and wet](docs/compare_wet.jpg)

Every material in the scene is replaced, as it loads, by one shared "wet surface" shader ([`wet_surface_body.gdshaderinc`](shaders/include/wet_surface_body.gdshaderinc)). It does what water does to real surfaces: porous ones like brick and asphalt get darker, everything gets shinier, and water runs down the walls in streaks. On the ground ([`ground.gdshader`](shaders/ground.gdshader)), puddles fill the low spots between the cobbles first, and raindrops make rings in them. The falling rain has no colour of its own: a streak only shows where a lamp lights it, as in a real photo.

### Reflections in the puddles

![Without and with reflections](docs/compare_ssr.jpg)

The puddles show the lamps and walls above them. Godot does this in two layers. **Screen-space reflections** take what is already drawn on screen and mirror it: sharp and accurate, but they can't show anything off-screen. **Reflection probes** fill in the rest: they are 360° snapshots of the alley taken from a few points. They are "box-projected", meaning they are corrected to line up with the walls of the box they sit in.

### A maze that loops back on itself

![The maze from above](docs/maze.jpg)

Behind the shutter is a maze of 6 m squares ([`maze.gd`](scripts/maze.gd)), laid out from a fixed seed and dressed in the same building pieces as the alley. Each edge of the maze connects to the opposite edge through a pair of identical S-shaped passages ([`passage.gd`](scripts/passage.gd)). In the middle of an S you can't see either end, and at that moment the game quietly moves you into the twin passage on the other side. You don't notice the jump, but however far you run in one direction, you come back in from the other side.

### Rooms behind the windows

Every lit window shows a room about 3 m deep, but there is nothing behind the glass ([`window_interior.gdshader`](shaders/window_interior.gdshader)). For each pixel, the shader works out where your line of sight would hit the walls, floor and ceiling of an imaginary box behind the window, and paints that spot with wallpaper, floorboards or a ceiling. Then it layers furniture in front as flat cut-outs at fixed depths: a sofa or table, a wardrobe or bed, a hanging lamp, curtains or blinds. Because the hit point is worked out from where you stand, the room shifts with your viewpoint the way a real one would. A seed per window picks the room, so no two neighbours match. The corner shop's shelves use the same shader.

### Other pieces

- **The neon sign** reads 여관 ("inn"). Each stroke of the letters is a bent tube of real geometry with its own light, so it lights the wall unevenly, the way real neon does ([`alley.gd`](scripts/alley.gd)).
- **The level is code.** [`alley.gd`](scripts/alley.gd) places every wall, window and drainpipe from modular pieces on a 3 m grid. It runs in the editor too, so you can walk round the set there.
- **The lightning** is the only light once the power fails. The figure only appears if you were already looking its way when a flash began, and is gone when the flash ends ([`figure.gd`](scripts/figure.gd), [`weather.gd`](scripts/weather.gd)).
- **Sound.** The rain is a CC0 field recording, made into a loop by [`make_rain.py`](tools/make_rain.py). Everything else is synthesised from scratch by [`make_audio.py`](tools/make_audio.py): thunder, the ringer, the shutter, footsteps on wet asphalt. The two callers' voices were designed and recorded with ElevenLabs, then put through a simulated phone line by [`make_voice.py`](tools/make_voice.py).
- **Speed.** The game picks a render resolution for your screen and adjusts it as it runs, then upscales with AMD FSR 2, so a 4K display doesn't mean rendering 4K pixels.

### What Godot provides

These are built into Godot, set up in [`environment.tres`](scenes/environment.tres) and [`main.gd`](scripts/main.gd):

- **SDFGI**: bounced light. Light that hits a wall lights the wall opposite, which is most of what makes a night scene look real instead of black.
- **SSAO**: darkens creases and corners, where light finds it hard to reach.
- **SSIL**: small-scale bounced colour, such as the red of the neon on the ground below it.
- **TAA**: smooths jagged edges by blending each frame with the previous ones.
- **AgX tonemapping**: turns very bright lights into screen colours without them flattening into plain white blobs.

## Command line

```sh
godot --path . -- --shots=/some/dir                                  # render the stills
godot --path . --write-movie t.avi --fixed-fps 60 -- --trailer       # render the trailer
godot --path . -- --selftest=/some/dir                               # play through the whole demo, saving screenshots
godot --path . -- --bench [--off=ssr,shadows,...]                    # frame time from each still, vsync off
godot --path . -- --docs=/some/dir                                   # the README's before/after pictures (then tools/make_docs.py)
```

## Credits and licence

Code, shaders and synthesised audio are [MIT](LICENSE). The models and textures come free from [Poly Haven](https://polyhaven.com) (CC0), where volunteer and freelance artists scan real objects and model props; the scene looks the way it does because of their work. [CREDITS.md](CREDITS.md) lists each artist, the rain recording, the fonts and the voice.
