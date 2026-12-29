"""Draw discrete matte pixel groups and pack the enemy-release accent atlas."""

from pathlib import Path
import json

from PIL import Image, ImageDraw, ImageFont


ARTIFACT = Path(__file__).resolve().parent
PRODUCTION = ARTIFACT.parents[1] / "assets/effects/enemy_skill_release/burst_accents.png"
CELL = 64
CENTER = 32
POPS = (.15, .31, .49, .66, .80, .91, .97, 1)
OPACITY = (255, 255, 245, 220, 176, 129, 81, 44)

INKS = {
    "stone": ("#594336", "#98704c", "#c79a63", "#e7c286"),
    "sand": ("#766048", "#ad885a", "#d5ac73", "#ebca91"),
    "spore": ("#4c5544", "#78805a", "#a7ad71", "#cfcd8f"),
    "wax": ("#654746", "#a56a57", "#cb996c", "#ead4a0"),
    "bone": ("#625a55", "#a29c88", "#d6c7a6", "#f1dec0"),
}

# Each letter is a contiguous flat color in the native pixel grid.
STAMPS = {
    "stone_wedge": (
        "....mm..",
        "..hhmm..",
        ".hlllm..",
        "mllllmd.",
        "mllmmmd.",
        ".mmddddd",
        "..ddddd.",
    ),
    "stone_heel": (
        "....mm...",
        "..hhlmmm.",
        ".hhllmmmd",
        "hlllmmmdd",
        ".mmmddddd",
        "...dddd..",
    ),
    "impact": (
        ".....ll.......",
        "....hhll......",
        ".mmhhhhhllm...",
        "mmllhhhhlllmmm",
        ".mllllllmmmd..",
        "...mmddddd....",
    ),
    "dust": (
        "......mmm..........",
        "....mlhhllm........",
        "..mlhhlhllllmmm....",
        ".mlhllllllllhlmm..",
        "mllmllllmmlllllmm..",
        ".mmmmlmmmmlmmmmmmd.",
        "..dmmmddddmmmmdddd.",
        "....dd.....ddd.....",
    ),
    "dust_tail": (
        "........mmm....",
        "...mmmhlllm....",
        "mmlhllllmmmd...",
        ".dmmllmmmmmdd..",
        "...ddddd.......",
    ),
    "spore_cap": (
        "...mlm...",
        "..lhllm..",
        ".lhhllmm.",
        "mllmmllmd",
        ".mmmmlmd.",
        "...mdd...",
        "....d....",
    ),
    "spore_drift": (
        "....l.....",
        "..lhllm...",
        ".mhlmllm..",
        "mlmlmmmlmd",
        ".mmmd.dmd.",
        "..d.......",
    ),
    "wax_drop": (
        "....l..",
        "...hlm.",
        "...hlm.",
        "..hllmd",
        ".hllmmd",
        "mlmmd..",
        "mmdd...",
    ),
    "cinder": (
        "....l.",
        "...hl.",
        "..hlm.",
        ".mlmd.",
        "mmmd..",
        "..d...",
    ),
    "bone_chip": (
        ".....hm..",
        "....hllm.",
        "...hllmmd",
        "..hllmdd.",
        ".hllmdd..",
        "hlmdd....",
        ".mm......",
    ),
    "bone_slice": (
        "..hlm...",
        ".hhllm..",
        "mllmmmd.",
        ".mllmddd",
        "..mmdd..",
        "...dd...",
    ),
    "bone_grain": (
        "..h...",
        ".hlm..",
        ".hlmd.",
        "mlmd..",
        "md....",
    ),
}


def color_rgba(hex_value, opacity):
    return tuple(bytes.fromhex(hex_value[1:])) + (int(opacity),)


def stamp(frame, material, shape, center, scale=1, rotation=0, opacity=255):
    pattern = STAMPS[shape]
    width = max(map(len, pattern))
    patch = Image.new("RGBA", (width, len(pattern)))
    palette = dict(zip("dmlh", (color_rgba(value, opacity) for value in INKS[material])))
    for y, line in enumerate(pattern):
        for x, ink in enumerate(line):
            if ink in palette:
                patch.putpixel((x, y), palette[ink])
    if scale != 1:
        extent = (max(1, round(patch.width * scale)), max(1, round(patch.height * scale)))
        patch = patch.resize(extent, Image.Resampling.NEAREST)
    if rotation:
        patch = patch.rotate(rotation, Image.Resampling.NEAREST, expand=True)
    x = round(CENTER + center[0] - patch.width / 2)
    y = round(CENTER + center[1] - patch.height / 2)
    frame.alpha_composite(patch, (x, y))


def chips(frame, material, index, drift, opacity=1):
    progress = POPS[index]
    for x, y, travel_x, lift, fall, shape, size, rot in drift:
        if index >= 5 and size < .60:
            continue
        point = (x + travel_x * progress, y - 4 * lift * progress * (1 - progress) + fall * progress)
        scale = size * (1 - index * .064)
        stamp(frame, material, shape, point, scale, rot + 11 * index, OPACITY[index] * opacity)


def stone(frame, index):
    if index < 4:
        stamp(frame, "stone", "impact", (0, 3), (0.88, 1.45, 1.24, .91)[index], opacity=(240, 255, 202, 106)[index])
    chunks = (
        (-3, 0, -15, 10, 2, "stone_wedge", 1.17, -11),
        (4, -2, 15, 12, 2, "stone_heel", 1.05, 24),
        (0, -2, -1, 18, -1, "stone_heel", .87, -32),
        (5, 2, 19, 4, 7, "stone_wedge", .71, -65),
        (-5, 3, -17, 5, 8, "stone_heel", .79, 54),
        (1, 1, 10, 14, 10, "stone_wedge", .42, 4),
    )
    chips(frame, "stone", index, chunks)


def sand(frame, index):
    p = POPS[index]
    # Wind pushes the layered lobes slightly off center.
    size = (.58, .85, 1.13, 1.28, 1.34, 1.38, 1.37, 1.32)[index]
    for dx, dy, speed, weight, angle, shape in (
        (-7, 1, -9, .94, 11, "dust"),
        (-1, 3, 9, 1.20, -9, "dust_tail"),
        (0, -3, 3, 1.12, -4, "dust"),
        (5, -5, 13, .88, 10, "dust"),
    ):
        ink = OPACITY[index] * (.88 if dy == 3 else .95)
        stamp(frame, "sand", shape, (dx + speed*p, dy - 6*p), size*weight, angle, ink)
    grains = (
        (-1, 1, -22, 6, 4, "dust_tail", .30, 39),
        (2, -3, 20, 9, -4, "dust_tail", .28, -2),
        (3, 0, 4, 16, -4, "dust_tail", .23, 47),
    )
    chips(frame, "sand", index, grains, .86)


def spores(frame, index):
    if index < 5:
        stamp(frame, "spore", "spore_drift", (0, 5), .75 + index * .25, opacity=(215, 247, 225, 151, 93)[index])
    drift = (
        (-6, 1, -13, 9, -8, "spore_cap", 1.18, -18),
        (2, -4, -4, 16, -7, "spore_cap", 1.10, 33),
        (6, 1, 15, 6, -10, "spore_cap", 1.20, 6),
        (3, 2, 10, 11, 6, "spore_drift", .75, -52),
        (-4, 1, -11, 14, 5, "spore_drift", .71, 34),
        (0, 4, -1, 8, 8, "spore_cap", .56, 6),
        (-1, -1, -5, 25, -2, "spore_cap", .49, 52),
    )
    chips(frame, "spore", index, drift)


def wax(frame, index):
    if index < 4:
        stamp(frame, "wax", "wax_drop", (0, 1), (1.45, 1.55, 1.20, .72)[index], 0, OPACITY[index])
    drift = (
        (-2, -2, -14, 16, 7, "wax_drop", 1.18, -40),
        (2, -2, 15, 17, 7, "wax_drop", .98, 25),
        (-4, 3, -17, 9, 7, "cinder", .93, 35),
        (5, 5, 12, 5, 9, "cinder", .81, -23),
        (1, -6, 0, 15, 0, "wax_drop", .65, 27),
        (-1, 1, -9, 12, -11, "cinder", .55, 51),
        (2, -2, 10, 19, -5, "cinder", .54, -16),
    )
    chips(frame, "wax", index, drift)


def bone(frame, index):
    if index < 3:
        stamp(frame, "bone", "impact", (0, 0), (.71, .97, .68)[index], -9, (237, 249, 166)[index])
    drift = (
        (-3, 1, -19, 10, 5, "bone_chip", 1.29, 79),
        (3, -2, 18, 12, 4, "bone_chip", 1.25, -15),
        (0, -2, 2, 20, -5, "bone_slice", 1.13, 15),
        (6, 2, 13, 4, 11, "bone_slice", .95, 65),
        (-7, 2, -12, 4, 9, "bone_slice", .80, 25),
        (1, -1, 14, 20, -1, "bone_grain", .85, 47),
        (0, 2, -2, 8, 10, "bone_grain", .57, -54),
    )
    chips(frame, "bone", index, drift)


def main():
    rows = (("Ochre stone", stone), ("Sand dust", sand), ("Moss spores", spores),
            ("Wax and cinders", wax), ("Bone and porcelain", bone))
    artifact_atlas = Image.new("RGBA", (512, 320))
    verification = []
    for row, (name, paint) in enumerate(rows):
        coverage = []
        for index in range(8):
            cell = Image.new("RGBA", (CELL, CELL))
            paint(cell, index)
            bounds = cell.getchannel("A").getbbox()
            assert bounds and min(bounds[0], bounds[1], CELL - bounds[2], CELL - bounds[3]) >= 3, (name, index, bounds)
            artifact_atlas.paste(cell, (CELL * index, CELL * row))
            coverage.append(list(bounds))
        verification.append({"row": row, "material": name, "per_frame_bounds": coverage})
    production_folder = PRODUCTION.parent
    production_folder.mkdir(parents=True, exist_ok=True)
    artifact_atlas.save(PRODUCTION, optimize=True)
    with Image.open(PRODUCTION) as verified:
        assert verified.mode == "RGBA" and verified.size == (512, 320)
        assert verified.tobytes() == artifact_atlas.tobytes()

    header = 26
    sidebar = 168
    zoom = 2
    paper = Image.new("RGBA", (sidebar + 512*zoom, header + 320*zoom), "#31392f")
    draw = ImageDraw.Draw(paper)
    font = ImageFont.truetype("C:/Windows/Fonts/consola.ttf", 15)
    for row, (name, _) in enumerate(rows):
        top = header+row*CELL*zoom
        draw.text((8, top+CELL-10), name, fill="#e8dfcb", font=font)
        for idx in range(8):
            left = sidebar+idx*CELL*zoom
            material = "#3e4639" if (row+idx)%2 else "#465144"
            draw.rectangle((left, top, left+CELL*zoom-1, top+CELL*zoom-1), fill=material)
            if row == 0:
                draw.text((left+CELL-5, 4), str(idx+1), fill="#e8dfcb", font=font)
    paper.alpha_composite(artifact_atlas.resize((1024, 640), Image.Resampling.NEAREST), (sidebar, header))
    paper.convert("RGB").save(ARTIFACT / "burst_accents_preview.png")
    (ARTIFACT / "burst_accents_manifest.json").write_text(json.dumps({
        "source": "authored native pixels",
        "alignment": [32, 32],
        "frame_size": [64, 64],
        "row_order": verification,
        "first_frame": "Contact; frames 1-2 relative intensity peak, then disperse",
    }, indent=2) + "\n", encoding="utf-8")
    print(f"PASS {PRODUCTION} 512x320 RGBA, all 40 cells inside the gutters.")


if __name__ == "__main__":
    main()
