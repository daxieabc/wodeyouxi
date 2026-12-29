"""Validate and publish eight-pose combat effects without changing their event keys."""

import argparse
import hashlib
import json
from pathlib import Path
import shutil
from zipfile import ZIP_DEFLATED, ZipFile

from PIL import Image

WORK = Path(__file__).resolve().parent
PROJECT = WORK.parents[1]
ASSETS = PROJECT / "assets/effects/animal_combat"
FRAMES = 8
STYLE = "pixel_gouache_storybook"


def load_contract():
    archive = WORK / "replaced_assets.zip"
    if archive.exists():
        with ZipFile(archive) as legacy:
            return json.loads(legacy.read("animal_combat/manifest.json"))
    return json.loads((ASSETS / "manifest.json").read_text(encoding="utf-8"))


def validate_pixels(staged, entry, directions):
    width, height = entry["frame_size"]
    clips = directions if entry["directional"] else ["default"]
    with Image.open(staged) as atlas:
        if atlas.mode != "RGBA" or atlas.size != (width * FRAMES, height * len(clips)):
            raise ValueError(f"{staged.stem}: incorrect atlas geometry {atlas.mode} {atlas.size}")
        bounds = [width, height, 0, 0]
        for line, direction in enumerate(clips):
            fingerprints = set()
            for column in range(FRAMES):
                x = column * width
                y = line * height
                exposure = atlas.crop((x, y, x + width, y + height))
                box = exposure.getchannel("A").getbbox()
                fingerprints.add(hashlib.sha256(exposure.tobytes()).digest())
                if box is None:
                    if column <= 4 or entry["loop"]:
                        raise ValueError(f"{staged.stem}/{direction}/{column}: invisible contact or loop")
                    continue
                if box[0] < 1 or box[1] < 1 or box[2] > width - 1 or box[3] > height - 1:
                    raise ValueError(f"{staged.stem}/{direction}/{column}: pigment touches a cell edge {box}")
                bounds = [min(bounds[0], box[0]), min(bounds[1], box[1]),
                          max(bounds[2], box[2]), max(bounds[3], box[3])]
            if len(fingerprints) < 4:
                raise ValueError(f"{staged.stem}/{direction}: only {len(fingerprints)} distinct frames")
    contents = staged.read_bytes()
    digest = hashlib.sha256(contents).hexdigest()
    if digest == entry["sha256"]:
        raise ValueError(f"Old pixels found for {staged.stem}")
    return bounds, digest, len(contents)


def gd_resource(entry, directions):
    width, height = entry["frame_size"]
    directions = directions if entry["directional"] else ["default"]
    ext = f"res://assets/effects/animal_combat/{entry['atlas']}"
    entries = [f'[gd_resource type="SpriteFrames" load_steps={FRAMES * len(directions) + 2} format=3]',
               "", f'[ext_resource type="Texture2D" path="{ext}" id="paint"]']
    clips = []
    for row, direction in enumerate(directions):
        frame_defs = []
        for column in range(FRAMES):
            name = f"Frame_{row}_{column}"
            entries.extend(("", f'[sub_resource type="AtlasTexture" id="{name}"]',
                            'atlas = ExtResource("paint")',
                            f"region = Rect2({column * width}, {row * height}, {width}, {height})",
                            "filter_clip = true"))
            frame_defs.append(f'{{"duration": 1.0, "texture": SubResource("{name}")}}')
        frames = ", ".join(frame_defs)
        fps = f"{entry['fps']:.13g}"
        loop = str(entry["loop"]).lower()
        clips.append(f'{{"frames": [{frames}], "loop": {loop}, "name": &"{direction}", "speed": {fps}}}')
    px, py = entry["pivot"]
    entries.extend(("", "[resource]", "animations = [", ",\n".join(clips), "]",
                    f"metadata/pivot = Vector2({px}, {py})", "metadata/cosmetic_only = true",
                    f"metadata/ground = {str(entry['ground']).lower()}",
                    f'metadata/art_style = "{STYLE}"', ""))
    return "\n".join(entries)


def save_baseline():
    archive = WORK / "replaced_assets.zip"
    if archive.exists():
        return
    with ZipFile(archive, "w", ZIP_DEFLATED) as backup:
        for folder in (ASSETS, ASSETS.with_name("pixelfx_trial")):
            for path in sorted(folder.iterdir()):
                if path.is_file():
                    backup.write(path, f"{folder.name}/{path.name}")
    with ZipFile(archive) as backup:
        if backup.testzip() is not None:
            raise ValueError("Could not verify archived previous artwork")


def build():
    template = load_contract()
    directions = template["directions"]
    export = WORK / "package"
    export.mkdir(exist_ok=True)
    effects = {}
    for name, entry in template["effects"].items():
        staged = WORK / "staged" / entry["atlas"]
        bounds, digest, byte_count = validate_pixels(staged, entry, directions)
        properties = {k: v for k, v in entry.items() if k not in {"source_ids", "source_render_scale"}}
        properties.update(frames=FRAMES, fps=FRAMES / float(entry["duration"]),
                          bounds=bounds, sha256=digest, bytes=byte_count)
        (export / f"{name}.tres").write_text(gd_resource(properties, directions),
                                            encoding="utf-8", newline="\n")
        effects[name] = properties
    result = {"version": 2, "art_style": STYLE, "directions": directions, "effects": effects}
    (export / "manifest.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n",
                                          encoding="utf-8", newline="\n")
    return result


def install(result):
    save_baseline()
    for key, entry in result["effects"].items():
        png = entry["atlas"]
        shutil.copyfile(WORK / "staged" / png, ASSETS / png)
        resource = key + ".tres"
        shutil.copyfile(WORK / "package" / resource, ASSETS / resource)
    shutil.copyfile(WORK / "package" / "manifest.json", ASSETS / "manifest.json")
    for name, entry in result["effects"].items():
        if hashlib.sha256((ASSETS / entry["atlas"]).read_bytes()).hexdigest() != entry["sha256"]:
            raise ValueError(f"Installed image differs for {name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--install", action="store_true")
    options = parser.parse_args()
    result = build()
    if options.install:
        install(result)
    clips = sum(8 if entry["directional"] else 1 for entry in result["effects"].values())
    print(json.dumps({"effects": len(result["effects"]), "clips": clips,
                      "poses": clips * FRAMES, "installed": options.install}))


if __name__ == "__main__":
    main()
