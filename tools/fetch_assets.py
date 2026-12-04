#!/usr/bin/env python3
"""Download the CC0 Poly Haven assets used by this project.

Assets are committed to the repo, so you only need this to re-fetch or add some.
Writes assets/polyhaven/<id>/ and regenerates CREDITS.md. Standard library only.
"""
import concurrent.futures as cf
import hashlib
import json
import pathlib
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "polyhaven"
API = "https://api.polyhaven.com"

# id -> texture resolution
MODELS = {
    "modular_factory_facade": "2k", "modular_urban_apartments_facade": "2k",
    "modular_fire_escape": "1k",
    "rollershutter_door": "2k",
    "utility_box_01": "1k", "utility_box_02": "1k", "power_box_01": "1k",
    "exterior_aircon_unit": "1k", "street_lamp_01": "1k",
    "security_light": "1k", "industrial_wall_lamp": "1k", "water_manhole_cover": "2k",
    "fire_hydrant": "1k", "covered_car": "2k", "metal_trash_can": "1k", "trashbag": "1k",
    "cardboard_box_01": "1k", "old_tyre": "1k", "barrel_stove": "1k",
    "concrete_road_barrier": "1k", "plastic_crate_02": "1k",
    "plastic_crate_03": "1k", "korean_public_payphone_01": "2k", "security_camera_01": "1k",
    "plastic_monobloc_chair_01": "1k", "street_rat": "1k", "Barrel_01": "1k",
    "potted_plant_04": "1k", "metal_stool_01": "1k",
}
TEXTURES = {
    "asphalt_02": "2k", "cobblestone_embedded_asphalt": "2k",
}
TEXTURE_MAPS = {"Diffuse": "diff", "nor_gl": "nor_gl", "arm": "arm", "Displacement": "disp"}


def get(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "asset-fetch/1.0"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def save(url: str, md5: str, dest: pathlib.Path) -> None:
    if not dest.resolve().is_relative_to(OUT.resolve()):
        raise ValueError(f"refusing to write outside {OUT}: {dest}")
    if dest.exists() and hashlib.md5(dest.read_bytes()).hexdigest() == md5:
        return
    data = get(url)
    if hashlib.md5(data).hexdigest() != md5:
        raise ValueError(f"checksum mismatch: {url}")
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(data)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    jobs, credits = [], []
    for kind, wanted in (("models", MODELS), ("textures", TEXTURES)):
        info = json.loads(get(f"{API}/assets?t={kind}"))
        for name, res in wanted.items():
            files = json.loads(get(f"{API}/files/{name}"))
            if kind == "models":
                g = files["gltf"][res]["gltf"]
                jobs.append((g["url"], g["md5"], OUT / name / f"{name}.gltf"))
                for rel, inc in g["include"].items():
                    jobs.append((inc["url"], inc["md5"], OUT / name / rel))
            else:
                for key, suffix in TEXTURE_MAPS.items():
                    f = files[key][res]["jpg"]
                    jobs.append((f["url"], f["md5"], OUT / name / f"{name}_{suffix}.jpg"))
            credits.append((info[name]["name"], name, ", ".join(info[name]["authors"])))
    with cf.ThreadPoolExecutor(8) as ex:
        for f in [ex.submit(save, *j) for j in jobs]:
            f.result()
    lines = [
        "# Credits", "",
        "## 3D models and textures", "",
        "All from [Poly Haven](https://polyhaven.com), released under "
        "[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). "
        "Attribution isn't required, but these artists deserve it:", "",
        "| Asset | Artist |", "|---|---|",
    ]
    lines += [f"| [{t}](https://polyhaven.com/a/{i}) | {a} |" for t, i, a in sorted(credits)]
    lines += ["", "## Everything else", "",
              "Shaders, scripts, neon signage and all audio (synthesised by `tools/make_audio.py`) "
              "were made for this project.", "",
              "Typeface: [Barlow Condensed](https://github.com/jpt/barlow) by The Barlow Project Authors, "
              "SIL Open Font License 1.1 (`fonts/OFL.txt`).", "",
              "Built with [Godot Engine](https://godotengine.org) (MIT).", ""]
    (ROOT / "CREDITS.md").write_text("\n".join(lines))
    print(f"{len(jobs)} files OK")


if __name__ == "__main__":
    main()
