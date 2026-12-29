// Bake the selected upstream PixelFX effects as small, transparent game sprites.
// Only the effect paint is rendered. No scene, acted sequence, audio or glow is exported.
import {createHash} from 'node:crypto';
import {copyFileSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';

const COMMIT = '88eeaaf3033987843265eb81f6061510c0dd664d';
const REPOSITORY = 'https://github.com/winkidney/pixelfx-godot';
const root = resolve(import.meta.dirname, '../..');
const upstream = resolve(process.argv[2] ?? join(root, 'artifacts/pixelfx_godot_integration_20261202/vendor', `pixelfx-godot-${COMMIT}`));
const gameAssetPath = 'assets/effects/pixelfx_adapted';
const output = join(root, gameAssetPath);
const {createFx, createFrame, composite} = await import(pathToFileURL(join(upstream, 'src/core/fx.js')));
const {encodePNG} = await import(pathToFileURL(join(upstream, 'tools/lib/png.mjs')));

const ash = ['#42454d','#646773','#888b94','#a2a7ae','#c5c7bf','#d7d7c7','#eae6ce','#f6f0d9'];
const amber = ['#5b483e','#775a47','#937854','#aa9264','#c1a676','#d6c08d','#e9d8ad','#f5e9cb'];
const ice = ['#394b59','#526678','#688394','#7e9bac','#9ab6c0','#b7cfd5','#d1dfdc','#ebefdf'];
const sage = ['#3f5548','#566c54','#70846a','#889e78','#a1b38b','#b4c49b','#cfdbb1','#e5ebc9'];
const fern = ['#394d41','#53684b','#637b4a','#779356','#8ba866','#a8bc79','#c4cf9a','#dde4b4'];
const lilac = ['#4c475e','#655a76','#7c6d90','#9783a3','#b19bb9','#c8b1c8','#e0cdd4','#f3e4df'];
const rose = ['#6d5360','#9a7479','#ba9693','#e6c6ad','#f3e1bb'];

const effects = {
  paw: {source:'melee/claw-swipe', time:[.03,.36], n:7, fps:32, span:40, pivot:[43,-23], options:{palette:ash,sparks:ash.slice(4)}},
  hit: {source:'impacts/hit-spark', time:[.008,.21], n:7, fps:34, span:34, options:{palette:amber,height:0}},
  thump: {source:'impacts/blunt-hit', time:[.025,.45], n:9, fps:30, span:44, options:{palette:amber,height:0,warm:'#dfd1ad',dust:'#a79783',clod:'#887762'}},
  water: {source:'water/splash', time:[.21,.91], n:12, fps:26, span:47, anchor:[.5,.62], options:{palette:ice,stone:false}},
  frost: {source:'ice/snowflake-burst', time:[.19,1.15], n:12, fps:26, span:46, pivot:[0,-48], options:{palette:ice,count:5}},
  toxin: {source:'nature/acid-splash', time:[.32,1.10], n:11, fps:25, span:47, anchor:[.5,.65], layer:'front', options:{palette:fern}},
  heal: {source:'holy/heal-aoe', time:[.34,2.15], n:13, fps:26, span:49, options:{palette:sage,reach:35}},
  block: {source:'impacts/shield-block', time:[.045,.54], n:11, fps:25, span:41, pivot:[16,-21], options:{palette:amber,sparks:amber.slice(4)}},
  leaf_wind: {source:'nature/leaf-storm', time:[.38,1.45], n:13, fps:25, span:50, anchor:[.5,.73], options:{palette:sage,leaves:[...fern.slice(0,4),...sage.slice(2,6),...amber.slice(1,5)]}},
  starfall: {source:'arcane/star-fall', time:[.25,1.20], n:17, fps:24, span:74, size:88, anchor:[.5,.62], options:{palette:lilac}},
  bloom: {source:'nature/healing-bloom', time:[1.03,2.52], n:14, fps:24, span:51, anchor:[.5,.73], options:{palette:sage,petals:rose,heart:amber.slice(4)}},
  quake: {source:'impacts/ground-slam', time:[.03,.98], n:14, fps:26, span:74, size:88, anchor:[.5,.59], options:{palette:amber,stone:'#7b6958',reach:62}},
  summon: {source:'spawn/spawn-portal', time:[.30,1.60], n:17, fps:24, span:51, anchor:[.5,.63], options:{palette:lilac}},
};

// Source-specific changes preserve the original motion and remove elements that
// don't belong over small animal sprites. A missing anchor fails the export.
const sourceEdits = {
  paw: [
    ['drips.draw(p);','/* Gore particles omitted. */'],
    ['if (c > 0.05 && k > 0)','if (false)'],
    ['ps.draw(p);','/* Separate combat events provide the contact sparks. */'],
  ],
  hit: [['R.range(170, 360)','R.range(65, 130)'],['R.range(70, 170)','R.range(28, 72)']],
  thump: [['length: 30','length: 10'],['for (let i = 0; i < 5; i++)','for (let i = 0; i < 2; i++)']],
  water: [['const SY = 0.22,','const SY = 0.47,']],
  heal: [
    ['const SY = 0.2,','const SY = 0.61,'],['length: 26','length: 8'],['length: 14','length: 5'],
    ['if (g > 0 && g < 1)','if (false)'],['wash(p);','/* Retain the ring and sprouts without the floor wash. */'],
    ['rise: R.range(18, 34)','rise: R.range(7, 12)'],
  ],
  block: [
    ['else p.blend(x, y, flash || hit > 0.35 ? C[6] : C[3], fade * Math.min(0.85, (flash ? 0.35 : 0.1 + 0.25 * rim * rim) + hit * 0.65));','/* The open lattice replaces the filled film. */'],
    ['GRID = 3.4','GRID = 2.25'],['< 0.13','< 0.085'],
    ['i < 14','i < 6'],['R.range(130, 300)','R.range(80, 165)'],
  ],
  leaf_wind: [['TOP = 64','TOP = 39'],['meta.duration, 28, seed','meta.duration, 16, seed'],['j < 16','j < 8']],
  starfall: [
    ['const N = 11, SPREAD = 46, H = 124','const N = 7, SPREAD = 60, H = 48'],
    ['const y = R.range(-3, 2)','const y = R.range(-22, 20)'],
    ['t0: 0.04 + i * 0.105 + R.range(0, 0.05), T: R.range(0.3, 0.4)','t0: i * 0.095 + R.range(0, 0.022), T: R.range(0.15, 0.22)'],
    ['for (let i = 0; i < (s.big ? 14 : 9); i++)','for (let i = 0; i < (s.big ? 7 : 4); i++)'],
  ],
  bloom: [['H = 36, NPET','H = 26, NPET'],['ease.outCubic(k), 0.18,','ease.outCubic(k), 0.46,']],
  quake: [['p.ellipse(0, 0, 30, 4.5,','p.ellipse(0, 0, 18, 3,']],
  summon: [['if (b > 0 && b < 0.45)','if (false)'],['0.34;','0.49;']],
};

async function effectModule(name, definition) {
  const file = join(upstream, 'src/fx', `${definition.source}.js`);
  let code = readFileSync(file, 'utf8');
  for (const [needle, replacement] of sourceEdits[name] ?? []) {
    if (!code.includes(needle)) throw Error(`${definition.source} adapter no longer matches ${needle}`);
    code = code.replace(needle, replacement);
  }
  code = code.replace(/from\s+(['"])(\.[^'"]+)\1/g, (_match, _quote, path) =>
    'from ' + JSON.stringify(pathToFileURL(resolve(file, '..', path)).href));
  const mod = await import('data:text/javascript;base64,' + Buffer.from(code).toString('base64'));
  // These modules may advertise an optional stock actor. Its timeline is not
  // called, and pure empty data avoids implicitly creating the game dummy.
  if (!mod.meta || mod.meta.bg === 'screen') throw Error(`Unexpected full-window effect: ${definition.source}`);
  return mod;
}

const stage = 320;
const center = stage / 2;

function boundsOf(pixels, width, threshold = 1) {
  let x0 = width, y0 = pixels.length / 4 / width, x1 = 0, y1 = 0, count = 0;
  for (let pixel = 0; pixel < pixels.length / 4; pixel++) {
    if (pixels[pixel * 4 + 3] < threshold) continue;
    const x = pixel % width, y = Math.floor(pixel / width);
    x0 = Math.min(x0, x); y0 = Math.min(y0, y);
    x1 = Math.max(x1, x + 1); y1 = Math.max(y1, y + 1);
    count++;
  }
  return count ? {bounds:[x0,y0,x1,y1],count} : null;
}

function union(a, b) {
  if (!a) return b;
  return [Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[2], b[2]), Math.max(a[3], b[3])];
}

function sourceFrames(mod, definition) {
  const [px, py] = definition.pivot ?? [0,0];
  const fx = createFx(mod, {...definition.options, seed:12, light:0, x:center-px, y:center-py, actor:{}});
  const frames = [];
  let last = 0, bounds = null;
  for (let index = 0; index < definition.n; index++) {
    const time = definition.time[0] + (definition.time[1]-definition.time[0])*index/(definition.n-1);
    fx.update(time-last);
    last = time;
    const frame = createFrame(stage, stage);
    fx.draw(frame, definition.layer);
    frame.light.fill(0);
    const rgba = composite(frame, new Uint8ClampedArray(stage*stage*4));
    const visible = boundsOf(rgba, stage, 40);
    if (visible) bounds = union(bounds, visible.bounds);
    frames.push(rgba);
  }
  if (!bounds) throw Error(`No painted pixels in ${definition.source}`);
  if (bounds[0] <= 0 || bounds[1] <= 0 || bounds[2] >= stage || bounds[3] >= stage) {
    throw Error(`Source frame crosses capture edge: ${definition.source}`);
  }
  return {frames,bounds};
}

function fittedScale(bounds, size, origin, span) {
  const [x0,y0,x1,y1] = bounds;
  const limits = [span/Math.max(x1-x0,y1-y0), 1.0];
  if (x0 < center) limits.push((origin[0]-2)/(center-x0));
  if (y0 < center) limits.push((origin[1]-2)/(center-y0));
  if (x1 > center) limits.push((size-origin[0]-2)/(x1-center));
  if (y1 > center) limits.push((size-origin[1]-2)/(y1-center));
  return Math.min(...limits);
}

function resample(pixels, size, origin, scale, fade, pigment) {
  const output = new Uint8Array(size*size*4);
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) {
    const sx = Math.floor(center+(x+.5-origin[0])/scale), sy = Math.floor(center+(y+.5-origin[1])/scale);
    if (sx < 0 || sy < 0 || sx >= stage || sy >= stage) continue;
    const i = (sy*stage+sx)*4, j = (y*size+x)*4;
    const alpha = pixels[i+3];
    if (alpha < 40) continue;
    const top = Math.min(pixels[i], pixels[i+1], pixels[i+2]);
    for (let channel = 0; channel < 3; channel++) {
      output[j+channel] = top > 240 ? pigment[channel] : pixels[i+channel];
    }
    output[j+3] = Math.round(alpha * fade / 17) * 17;
    if (!output[j+3]) output.fill(0,j,j+4);
  }
  return output;
}

function spriteFrames(name, definition, size) {
  const text = [`[gd_resource type="SpriteFrames" load_steps=${definition.n+2} format=3]`,
    `[ext_resource type="Texture2D" path="res://${gameAssetPath}/${name}.png" id="1"]`];
  const records = [];
  for (let frame = 0; frame < definition.n; frame++) {
    const id = `Frame_${frame}`;
    text.push(`[sub_resource type="AtlasTexture" id="${id}"]\natlas = ExtResource("1")\nregion = Rect2(${frame*size}, 0, ${size}, ${size})\nfilter_clip = true`);
    records.push(`{"duration": 1.0, "texture": SubResource("${id}")}`);
  }
  text.push(`[resource]\nanimations = [{"frames": [${records.join(',\n')}], "loop": false, "name": &"default", "speed": ${definition.fps}.0}]`);
  return text.join('\n\n') + '\n';
}

mkdirSync(output,{recursive:true});
const manifest = {upstream:REPOSITORY,commit:COMMIT,license:'MIT',effects:{}};
for (const [name, definition] of Object.entries(effects)) {
  const size = definition.size ?? 64;
  const origin = (definition.anchor ?? [.5,.5]).map(value => Math.round(size*value));
  const mod = await effectModule(name,definition);
  const {frames,bounds} = sourceFrames(mod,definition);
  const scale = fittedScale(bounds,size,origin,definition.span);
  const pigment = definition.options.palette.at(-1).slice(1).match(/../g).map(hex => parseInt(hex,16));
  const sheet = new Uint8Array(size * definition.n * size * 4);
  const counts = [];
  let painted = null;
  for (let frame = 0; frame < definition.n; frame++) {
    const fade = Math.min(1,(definition.n-1-frame)/Math.max(2,Math.floor(definition.n*.25)));
    const pixels = resample(frames[frame],size,origin,scale,fade,pigment);
    const visible = boundsOf(pixels,size);
    counts.push(visible?.count ?? 0);
    if (visible) painted = union(painted,visible.bounds);
    for (let line = 0; line < size; line++) {
      sheet.set(pixels.subarray(line*size*4,(line+1)*size*4),(line*size*definition.n+frame*size)*4);
    }
  }
  if (!painted || counts[0] < 5 || Math.max(...counts) < 20) throw Error(`${name} must be visible at release: ${counts.join(', ')}`);
  const png = encodePNG(size*definition.n,size,sheet);
  writeFileSync(join(output,`${name}.png`),png);
  writeFileSync(join(output,`${name}.tres`),spriteFrames(name,definition,size));
  manifest.effects[name] = {
    source_id:definition.source,resource:`res://${gameAssetPath}/${name}.tres`,origin,frame_size:[size,size],
    painted_span:Math.max(painted[2]-painted[0],painted[3]-painted[1]),bounds:painted,frames:definition.n,
    fps:definition.fps,duration:definition.n/definition.fps,counts,sha256:createHash('sha256').update(png).digest('hex'),
  };
  console.log(`${name} ${definition.source} ${counts[0]} first pixels, ${Math.max(...counts)} peak, ${manifest.effects[name].painted_span} px span`);
}
copyFileSync(join(upstream,'LICENSE'),join(output,'LICENSE'));
const upstreamNotice = readFileSync(join(upstream,'NOTICE.md'),'utf8');
writeFileSync(join(output,'NOTICE.md'), `${upstreamNotice.trim()}\n\n## Animal Expedition adaptation\n\nSource: ${REPOSITORY}/tree/${COMMIT}\n\nSelected effects were baked from the fork's original PixelFX source as small matte palette sprites. Their palettes, timing, size and density are adapted; no gallery font, characters, audio, stage art or whole actions are included. See the effect manifest for the precise upstream file names.\n`);
writeFileSync(join(output,'manifest.json'),JSON.stringify(manifest,null,2)+'\n');
