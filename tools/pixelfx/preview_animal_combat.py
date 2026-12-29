"""Make review artifacts from exported RGBA atlases, never modify game assets."""
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / 'artifacts/animal_combat_animation_20261102/export'
ASSETS = ROOT / 'assets/effects/animal_combat'
MANIFEST = json.loads((ASSETS / 'manifest.json').read_text(encoding='utf-8'))
CATALOG = json.loads((ROOT / 'data/roster/animal_fx_catalog.json').read_text(encoding='utf-8'))
FONT = ImageFont.truetype('C:/Windows/Fonts/consola.ttf', 13)
TITLE = ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf', 24)
SMALL = ImageFont.truetype('C:/Windows/Fonts/consola.ttf', 11)
ART.mkdir(parents=True, exist_ok=True)


def checker(w, h):
    im = Image.new('RGBA', (w, h))
    d = ImageDraw.Draw(im)
    for y in range(0, h, 8):
        for x in range(0, w, 8):
            d.rectangle((x, y, x + 7, y + 7), fill='#e9e5da' if (x // 8 + y // 8) % 2 else '#dedacd')
    return im


def cell(key, frame, row=0):
    e = MANIFEST['effects'][key]
    w, h = e['frame_size']
    return Image.open(ASSETS / e['atlas']).convert('RGBA').crop((frame * w, row * h, (frame + 1) * w, (row + 1) * h))


def stamp(key, frame, size=82, row=0, zoom=True):
    e = MANIFEST['effects'][key]
    im = cell(key, frame, row)
    bounds = e['bounds']
    if zoom:
        span = max(bounds[2] - bounds[0], bounds[3] - bounds[1])
        scale = min(3.0, (size - 10) / span)
    else:
        scale = 1
    im = im.resize((round(im.width * scale), round(im.height * scale)), Image.Resampling.NEAREST)
    bg = checker(size, size)
    bg.alpha_composite(im, (round((size-im.width)/2), round((size-im.height)/2)))
    return bg


groups = {
    '01_contact_and_impact': [k for k,e in MANIFEST['effects'].items() if e['category'] in ('release','impact') and 'heal' not in k],
    '02_flight_payloads': [k for k,e in MANIFEST['effects'].items() if e['category']=='payload'],
    '03_support_and_zones': [k for k,e in MANIFEST['effects'].items() if e['category'] in ('shield','zone','charge','aura') or 'heal' in k],
    '04_status_signs': [k for k,e in MANIFEST['effects'].items() if e['category'] in ('status','settlement')],
}
for name, keys in groups.items():
    cw, ch, cols = 286, 142, 4
    canvas = Image.new('RGBA', (cw*cols+32, ((len(keys)+cols-1)//cols)*ch+92), '#f6f2e9')
    d = ImageDraw.Draw(canvas)
    d.text((16,12), name.replace('_',' '), font=TITLE, fill='#302f35')
    d.text((16,45), '3 frames per family | nearest pixel zoom | checkered areas are transparent | no actor art', font=FONT, fill='#595760')
    for j,key in enumerate(keys):
        e=MANIFEST['effects'][key]; x=16+(j%cols)*cw; y=78+(j//cols)*ch
        d.text((x,y), key, font=FONT, fill='#37363e')
        fractions=(0.08,0.32,0.6) if not e['loop'] else (0.0,0.33,0.66)
        for k,fraction in enumerate(fractions):
            frame=round(fraction*(e['frames']-1))
            canvas.alpha_composite(stamp(key,frame),(x+k*88,y+20))
        label=f"{e['frames']}f / {e['duration']:.2f}s / {'loop' if e['loop'] else 'one shot'} / {'8dir' if e['directional'] else 'fixed'}"
        d.text((x,y+108),label,font=SMALL,fill='#65616b')
    canvas.convert('RGB').save(ART/(name+'.png'))

# Full eight-direction contact/payload checks. Each row is one true atlas row.
direction_keys=['claw_swipe','bite','pincer','frost_shard','crow_feather','leaf_bolt','seed_pod','tongue_tip','water_wave','guard_arc']
canvas=Image.new('RGBA',(len(direction_keys)*106+130,8*100+70),'#f6f2e9');d=ImageDraw.Draw(canvas)
for j,key in enumerate(direction_keys):
    d.text((130+j*106,10),key[:13],font=SMALL,fill='#37363e')
    e=MANIFEST['effects'][key]
    for row,direction in enumerate(MANIFEST['directions']):
        if j==0:d.text((10,70+row*100),direction,font=FONT,fill='#37363e')
        canvas.alpha_composite(stamp(key,max(1,e['frames']//3),size=94,row=row),(130+j*106,40+row*100))
canvas.convert('RGB').save(ART/'05_eight_directions.png')

# Catalog is shown at native world size; blank cards explicitly mean no attack.
cw,ch,cols=245,126,5
canvas=Image.new('RGBA',(cw*cols+32,((len(CATALOG['animals'])+cols-1)//cols)*ch+82),'#f6f2e9');d=ImageDraw.Draw(canvas)
d.text((16,12),'65 animals / release - payload - impact / native world pixel size',font=TITLE,fill='#302f35')
for j,(animal,a) in enumerate(CATALOG['animals'].items()):
    x=16+(j%cols)*cw;y=60+(j//cols)*ch
    d.text((x,y),animal,font=FONT,fill='#37363e')
    for k,slot in enumerate(('release','projectile','impact')):
        key=a[slot]
        if key:
            e=MANIFEST['effects'][key]
            canvas.alpha_composite(stamp(key,max(1,e['frames']//3),size=74,zoom=False),(x+k*78,y+20))
    d.text((x,y+100),'NO ATTACK' if not a['attack_enabled'] else f"{a['damage_kind']} / range {a['attack_range']}",font=SMALL,fill='#65616b')
canvas.convert('RGB').save(ART/'06_roster_native_scale.png')

review={'sheets':[str(p.relative_to(ROOT)).replace('\\','/') for p in sorted(ART.glob('*.png'))], 'effect_count':len(MANIFEST['effects']),'animals':len(CATALOG['animals']),'art_authoring':'offline PixelFX adaptation + original hard pixels','body_animation_status':'not part of this export; body art is separate'}
(ART/'preview_index.json').write_text(json.dumps(review,indent=2)+'\n',encoding='utf-8')
print(json.dumps(review,indent=2))
