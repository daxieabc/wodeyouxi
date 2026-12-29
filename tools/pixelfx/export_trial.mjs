// Offline export of three pixelfx effects. No actor, skeleton or combat logic is baked in.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { resolve, join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';

const SHA = 'a84159688af3ca37a4be05a0d422b94451b2e24e';
const root = resolve(import.meta.dirname, '../..');
const upstream = resolve(process.argv[2] ?? join(root, 'artifacts/pixelfx_trial_20261101/vendor/pixelfx-' + SHA));
const out = join(root, 'assets/effects/pixelfx_trial');
const { createFx, createFrame, clearFrame, composite } = await import(pathToFileURL(join(upstream, 'src/core/fx.js')));
const { encodePNG } = await import(pathToFileURL(join(upstream, 'tools/lib/png.mjs')));
const directions = ['right', 'down_right', 'down', 'down_left', 'left', 'up_left', 'up', 'up_right'];
mkdirSync(out, { recursive: true });
const definitions = [
  { name: 'claw', source: 'melee/claw-swipe', n: 12, fps: 40, size: 96, sample:1, pivot: [48,48], localPivot: [20,-22], times: [.035,.80], directional: true,
    options: { light:.12, palette:['#353842','#535765','#777986','#a4a2a0','#c5bda6','#e0d4b5','#eee5cc','#fff5df'], sparks:['#eee5cc','#d8caa8','#a29d91','#6c6e78'] } },
  { name: 'hit', source: 'impacts/hit-spark', n: 10, fps: 40, size: 64, pivot: [32,32], localPivot:[0,0], times:[0,.48], directional:true,
    options: { light:.13, height:0, palette:['#4b4338','#7d6450','#aa8c64','#c5b280','#dfd1a6','#efe6c9','#fff5df'] } },
  { name: 'heal', source: 'holy/heal-aoe', n: 24, fps: 20, size:128, pivot:[64,88], localPivot:[0,0], times:[.12,2.9], directional:false,
    options: { light:.12, reach:70, palette:['#253b32','#3b5945','#53775a','#73976a','#9ab57f','#bdd29c','#d9e5bc','#f0f1d7'] } },
];
const manifest = { upstream:'https://github.com/patch-gg/pixelfx', commit:SHA, license:'MIT', directions, effects:{} };
for (const d of definitions) {
  let mod = await import(pathToFileURL(join(upstream, 'src/fx/' + d.source + '.js')));
  if (d.name === 'heal') {
    // The stock ring is side-on (SY=.2); reproject the ground plane for this top-down game.
    const original = readFileSync(join(upstream, 'src/fx/holy/heal-aoe.js'), 'utf8');
    const adapted = original.replace('const SY = 0.2,', 'const SY = 0.55,')
      .replaceAll('"../../core/index.js"', JSON.stringify(pathToFileURL(join(upstream, 'src/core/index.js')).href))
      .replaceAll('"./_lib.js"', JSON.stringify(pathToFileURL(join(upstream, 'src/fx/holy/_lib.js')).href));
    if (adapted === original || !adapted.includes('const SY = 0.55,')) throw Error('Healing projection adapter no longer matches upstream');
    mod = await import('data:text/javascript;base64,' + Buffer.from(adapted).toString('base64'));
  }
  const rows = d.directional ? 8 : 1, w = d.n*d.size, h = rows*d.size;
  const layers = d.name === 'heal' ? ['back','front'] : ['front'];
  const sheets = Object.fromEntries(layers.map(layer => [layer,new Uint8Array(w*h*4)]));
  for (let dir=0; dir<rows; dir++) {
    const angle=dir*Math.PI/4, [lx,ly]=d.localPivot;
    const sample=d.sample??2;
    const fx=createFx(mod,{ ...d.options,seed:8,angle,
      x:d.pivot[0]*sample-(lx*Math.cos(angle)-ly*Math.sin(angle)),
      y:d.pivot[1]*sample-(lx*Math.sin(angle)+ly*Math.cos(angle)) });
    let last=0;
    for(let i=0;i<d.n;i++) {
      const time=d.times[0]+(d.times[1]-d.times[0])*i/(d.n-1);
      if(time>last) fx.update(time-last);
      last=time;
      for(const layer of layers) {
        const frame=createFrame(d.size*sample,d.size*sample);
        clearFrame(frame); fx.draw(frame,layer);
        // Keep the hard pixel marks. The stock additive bloom becomes a large
        // translucent disk on the game's bright paper board.
        frame.light.fill(0);
        const rgba=composite(frame,new Uint8ClampedArray(frame.w*frame.h*4));
        const fade=Math.min(1,(d.n-1-i)/2);
        for(let y=0;y<d.size;y++) for(let x=0;x<d.size;x++) {
          const src=((y*sample)*frame.w+x*sample)*4, dst=((dir*d.size+y)*w+i*d.size+x)*4;
          sheets[layer].set(rgba.subarray(src,src+4),dst);
          sheets[layer][dst+3]=Math.round(rgba[src+3]*fade/17)*17;
        }
      }
    }
  }
  const files={};
  for(const [layer,pixels] of Object.entries(sheets)) {
    const name=`${d.name}_${layer}.png`, png=encodePNG(w,h,pixels);
    writeFileSync(join(out,name),png);
    files[layer]={file:name,sha256:createHash('sha256').update(png).digest('hex'),bytes:png.length};
    const text=[`[gd_resource type="SpriteFrames" load_steps=${d.n*rows+2} format=3]`,
      `[ext_resource type="Texture2D" path="res://assets/effects/pixelfx_trial/${name}" id="1"]`];
    const animations=[];
    for(let row=0;row<rows;row++) {
      const frames=[];
      for(let i=0;i<d.n;i++) {
        const id=`Frame_${row}_${i}`;
        text.push(`[sub_resource type="AtlasTexture" id="${id}"]\natlas = ExtResource("1")\nregion = Rect2(${i*d.size}, ${row*d.size}, ${d.size}, ${d.size})`);
        frames.push(`{"duration": 1.0, "texture": SubResource("${id}")}`);
      }
      animations.push(`{"frames": [${frames.join(',\n')}], "loop": false, "name": &"${d.directional?directions[row]:'default'}", "speed": ${d.fps}.0}`);
    }
    text.push(`[resource]\nanimations = [${animations.join(',\n')}]\nmetadata/pivot = Vector2(${d.pivot.join(', ')})`);
    writeFileSync(join(out,`${d.name}_${layer}.tres`),text.join('\n\n')+'\n');
  }
  manifest.effects[d.name]={...d,localPivot:undefined,width:w,height:h,files};
}
writeFileSync(join(out,'manifest.json'),JSON.stringify(manifest,null,2)+'\n');
console.log(JSON.stringify(manifest.effects,null,2));
