# LAST CALL

A rain-soaked alley at night. A payphone is ringing. Answer it.

Someone on the line tells you not to talk. The lights go out. Someone is standing in the street, and the shutter behind you is open. The posters on the walls say who last answered this phone, and the alleys behind the shutter don't let you out.

A short, playable real-time rendering demo in **Godot 4.7**. It is a personal project I built with AI: I set the direction, and Claude Code wrote the code, shaders and audio synthesis, and assembled the scene from CC0 scanned assets.

![The lights go out](docs/preview.gif)

**[Watch the 44-second trailer](docs/trailer.mp4)** (in-engine, 1080p60, with sound)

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

**Light scattering without volumetrics** ([`scatter.gdshader`](shaders/scatter.gdshader)). The glow around each lamp is the closed-form single-scattering integral for a point light, clipped to the cone for spotlights. There is no ray marching and no noise. The trade-off is that beams aren't shadowed by geometry.

**Windows with rooms behind them** ([`window_interior.gdshader`](shaders/window_interior.gdshader)). Every window ray-traces a fake 3 m room in the fragment shader, then layers flat "cards" over it at fixed depths. Rooms get wallpaper, pictures, a doorway to a lit hall, a bookcase, wardrobe or bed, a sofa or a table, a hanging lamp, curtains or blinds, and sometimes a TV with someone watching it, or a person standing at the glass. The convenience store uses the same shader. There is no geometry behind the glass.

**A maze that repeats** ([`maze.gd`](scripts/maze.gd), [`passage.gd`](scripts/passage.gd)). The alleys behind the shutter are a seeded maze of 6 m squares, dressed in the same facade kit and merged into chunked MultiMeshes. Its opposite edges are joined by pairs of identical S-bent passages. From the middle leg of a passage neither end is visible, so crossing it moves you seamlessly into its twin: run in any direction and you come back in at the other side.

**Rain that affects everything** ([`wet_surface_body.gdshaderinc`](shaders/include/wet_surface_body.gdshaderinc), [`ground.gdshader`](shaders/ground.gdshader)). Imported materials are swapped at load for one shader in which porous surfaces darken, roughness drops and water sheets down walls. Puddles fill by height between the cobbles and carry procedural ripples. Rain streaks have no colour of their own: they only show where a light catches them.

**A neon sign made of tubes** ([`alley.gd`](scripts/alley.gd)). The sign reads 여관 ("inn"). Each stroke is swept into tube geometry and paired with real area lights.

**The level is code.** [`alley.gd`](scripts/alley.gd) assembles the street from modular facade pieces on a 3 m grid. It's a `@tool` script, so the set also appears in the editor.

**All audio is synthesised** by [`make_audio.py`](tools/make_audio.py): rain, thunder, the ringer, the shutter, and heel-and-toe footsteps on wet asphalt in walking and running sets. The caller speaks through macOS text-to-speech put down a synthetic phone line ([`make_voice.py`](tools/make_voice.py)).

It also uses Godot's SDFGI, screen-space reflections, SSAO, SSIL, box-projected reflection probes, TAA and AgX tonemapping.

## Command line

```sh
godot --path . -- --shots=/some/dir                                  # render the stills
godot --path . --write-movie t.avi --fixed-fps 60 -- --trailer       # render the trailer
godot --path . -- --selftest=/some/dir                               # play through the whole demo, saving screenshots
godot --path . -- --bench [--off=ssr,shadows,...]                    # frame time from each still, vsync off
```

## Credits and licence

Code, shaders and audio are [MIT](LICENSE). Models and textures are CC0 from [Poly Haven](https://polyhaven.com), whose artists did the scanning and modelling that make this look the way it does. They are listed in [CREDITS.md](CREDITS.md).
