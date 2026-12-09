# Credits

## 3D models and textures

All from [Poly Haven](https://polyhaven.com), a free library of 3D models and textures. They are released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), so anyone can use them without asking or giving credit. Each one was scanned or modelled by a volunteer or freelance artist, listed below with the asset they made.

| Asset | Artist |
|---|---|
| [Asphalt 02](https://polyhaven.com/a/asphalt_02) | Rob Tuytel |
| [Barrel Stove](https://polyhaven.com/a/barrel_stove) | MP |
| [Barrel_01](https://polyhaven.com/a/Barrel_01) | Jorge Camacho |
| [Cardboard Box 01](https://polyhaven.com/a/cardboard_box_01) | Rahul Chaudhary |
| [Cobblestone Embedded Asphalt](https://polyhaven.com/a/cobblestone_embedded_asphalt) | Amal Kumar |
| [Concrete Road Barrier](https://polyhaven.com/a/concrete_road_barrier) | Amal Kumar |
| [Covered Car](https://polyhaven.com/a/covered_car) | MP |
| [Exterior Aircon Unit](https://polyhaven.com/a/exterior_aircon_unit) | Monsta3D |
| [Fire Hydrant](https://polyhaven.com/a/fire_hydrant) | Gonçalo Felício |
| [Industrial Wall Lamp](https://polyhaven.com/a/industrial_wall_lamp) | Kuutti Siitonen |
| [Korean Public Payphone 01](https://polyhaven.com/a/korean_public_payphone_01) | UM JOORIN |
| [Metal Stool 01](https://polyhaven.com/a/metal_stool_01) | Ulan Cabanilla |
| [Metal Trash Can](https://polyhaven.com/a/metal_trash_can) | GurJas Studios |
| [Modular Factory Facade](https://polyhaven.com/a/modular_factory_facade) | James Ray Cock |
| [Modular Fire Escape](https://polyhaven.com/a/modular_fire_escape) | Juniix |
| [Modular Urban Apartments Facade](https://polyhaven.com/a/modular_urban_apartments_facade) | James Ray Cock |
| [Old Tyre](https://polyhaven.com/a/old_tyre) | MP |
| [Plastic Crate 02](https://polyhaven.com/a/plastic_crate_02) | Fabi_G |
| [Plastic Crate 03](https://polyhaven.com/a/plastic_crate_03) | Pacific Penguin |
| [Plastic Monobloc Chair 01](https://polyhaven.com/a/plastic_monobloc_chair_01) | Kuutti Siitonen |
| [Potted Plant 04](https://polyhaven.com/a/potted_plant_04) | James Ray Cock |
| [Power Box 01](https://polyhaven.com/a/power_box_01) | Rico Cilliers, Yann Kervran |
| [Rollershutter Door](https://polyhaven.com/a/rollershutter_door) | MP |
| [Security Camera 01](https://polyhaven.com/a/security_camera_01) | Alexander Otterbeck, Yann Kervran |
| [Security Light](https://polyhaven.com/a/security_light) | Maximilian Schuster |
| [Street Lamp 01](https://polyhaven.com/a/street_lamp_01) | Josh Dean |
| [Street Rat](https://polyhaven.com/a/street_rat) | Sean Buckley |
| [Trashbag](https://polyhaven.com/a/trashbag) | Benny Weimer |
| [Utility Box 01](https://polyhaven.com/a/utility_box_01) | James Ray Cock |
| [Utility Box 02](https://polyhaven.com/a/utility_box_02) | James Ray Cock |
| [Water Manhole Cover](https://polyhaven.com/a/water_manhole_cover) | Raunox |

## Sound

The rain is a field recording, [rain heavy on balcony in alley slight echo + distant wet city traffic](https://freesound.org/people/kyles/sounds/635627/) by kyles on Freesound, released under CC0. [`make_rain.py`](tools/make_rain.py) cuts it into a seamless loop.

Every other sound (thunder, the ringer, the shutter, footsteps, the stingers) is synthesised by [`make_audio.py`](tools/make_audio.py).

## Everything else

Shaders, scripts and neon signage were made for this project. The missing-person posters, their faces and the barrier stripes are drawn by [`make_posters.py`](tools/make_posters.py); the people on them are invented.

Typeface: [Barlow Condensed](https://github.com/jpt/barlow) by The Barlow Project Authors, SIL Open Font License 1.1 (`fonts/OFL.txt`).

Chalk writing (`art/chalk`, drawn by [`make_chalk.py`](tools/make_chalk.py)) uses the typeface [Rock Salt](https://fonts.google.com/specimen/Rock+Salt) by Sideshow, Apache License 2.0 (`tools/fonts/LICENSE-RockSalt.txt`).

Built with [Godot Engine](https://godotengine.org) (MIT).

## Voice

Both callers are voices designed for this project with [ElevenLabs](https://elevenlabs.io) Voice Design and spoken by its v3 text-to-speech model. The recorded takes are kept in `tools/voice/`, and [`make_voice.py`](tools/make_voice.py) puts them through a simulated phone line.
