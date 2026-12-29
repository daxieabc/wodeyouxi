// Reproducible, offline combat VFX export. Only the pinned MIT effect modules
// are sampled. Their actors, stage, camera, font and gameplay are never drawn.
import {readFileSync,writeFileSync,mkdirSync,copyFileSync} from 'node:fs';
import {resolve,join} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {buildCatalog} from './animal_combat_catalog.mjs';
import {customDefinitions,drawCustom} from './animal_combat_pixels.mjs';

const SHA='a84159688af3ca37a4be05a0d422b94451b2e24e';
const root=resolve(import.meta.dirname,'../..');
const upstream=resolve(process.argv[2]??join(root,'artifacts/pixelfx_trial_20261101/vendor/pixelfx-'+SHA));
const out=join(root,'assets/effects/animal_combat');
const artifact=join(root,'artifacts/animal_combat_animation_20261102/export');
const {createFx,createFrame,composite}=await import(pathToFileURL(join(upstream,'src/core/fx.js')));
const {encodePNG}=await import(pathToFileURL(join(upstream,'tools/lib/png.mjs')));
const directions=['right','down_right','down','down_left','left','up_left','up','up_right'];
const neutral=['#48454b','#69636b','#8e8490','#aaa3ab','#c1bab6','#d6cfbe','#ece6d2','#f9f4df'];
const green=['#35463d','#4c6651','#6a8362','#849d73','#a0b78a','#bed1a4','#d6e5c4','#eef1d7'];
const ice=['#455467','#5c7087','#7891a5','#8caec0','#a6c7d4','#c0dbe2','#dcecf0','#f3f4ed'];
mkdirSync(out,{recursive:true});mkdirSync(artifact,{recursive:true});

// Every adapter asserts its source anchor, so an upstream change cannot silently
// reintroduce blood drips, side-view ground projections or fixed-flight stages.
function replaceChecked(text,from,to){if(!text.includes(from))throw Error('Upstream adapter anchor missing: '+from);return text.replace(from,to);}
function removeBetween(text,start,end){const a=text.indexOf(start),b=text.indexOf(end,a);if(a<0||b<a)throw Error('Upstream adapter block missing: '+start);return text.slice(0,a)+text.slice(b);}
async function adapted(d){
 let text=readFileSync(join(upstream,'src/fx',d.source+'.js'),'utf8');
 if(d.key==='claw_swipe'){
  text=replaceChecked(text,'drips.draw(p);','// Blood-like drips omitted from neutral animal contact.');
  text=replaceChecked(text,'if (c > 0.05 && k > 0)','if (false)');
  text=replaceChecked(text,'ps.draw(p);','// Keep the three claw strokes; contact sparks have their own event.');
 }
 if(d.key==='hit_spark'){
  text=replaceChecked(text,'R.range(170, 360)','R.range(55, 105)');
  text=replaceChecked(text,'R.range(70, 170)','R.range(30, 65)');
 }
 if(d.key==='blunt_hit'){
  text=replaceChecked(text,'length: 30','length: 9');
  text=text.replaceAll('for (let i = 0; i < 5; i++)','for (let i = 0; i < 0; i++)');
 }
 if(d.key==='heal_ring'){
  text=replaceChecked(text,'const SY = 0.2,','const SY = 0.65,');
  text=replaceChecked(text,'length: 26','length: 6');
  text=replaceChecked(text,'length: 14','length: 4');
  text=replaceChecked(text,'if (g > 0 && g < 1)','if (false)');
  text=replaceChecked(text,'rise: R.range(18, 34)','rise: R.range(7, 12)');
  text=text.replaceAll('i < 16','i < 4').replaceAll('i < 10','i < 4');
 }
 if(d.key==='water_orb'){
  text=replaceChecked(text,'[0, -52 + Math.sin(ph * TAU) * 2]','[0, Math.sin(ph * TAU) * 0.5]');
  text=removeBetween(text,'  // light gathers on the floor','  for (const m of motes');
  text=removeBetween(text,'  // drips: one swells','  // where the lens');
  text=replaceChecked(text,'+ sag;',';');
  text=replaceChecked(text,'R + 5 + (i % 3) * 3','R + 2 + (i % 3)');
 }
 text=text.replace(/from\s+(["'])(\.[^"']+)\1/g,(_m,_q,p)=>'from '+JSON.stringify(pathToFileURL(resolve(join(upstream,'src/fx',d.source+'.js','..'),p)).href));
 return import('data:text/javascript;base64,'+Buffer.from(text).toString('base64'));
}
const library=[
 {key:'claw_swipe',source:'melee/claw-swipe',size:64,n:12,fps:40,directional:true,times:[.025,.43],localPivot:[43,-23],diameter:42,options:{palette:neutral,sparks:neutral.slice(4)},category:'release'},
 {key:'hit_spark',source:'impacts/hit-spark',size:64,n:9,fps:36,directional:true,times:[.002,.14],localPivot:[0,0],diameter:50,options:{height:0,palette:neutral}},
 {key:'blunt_hit',source:'impacts/blunt-hit',size:48,n:10,fps:32,directional:false,times:[.008,.38],localPivot:[0,0],diameter:31,alphaCut:125,options:{height:0,palette:neutral,warm:'#d6cfbe',dust:'#a89e90',clod:'#89817a'}},
 {key:'frost_hit',source:'ice/snowflake-burst',size:48,n:12,fps:32,directional:false,times:[.16,.75],localPivot:[0,-48],diameter:30,options:{count:4,palette:ice}},
 {key:'heal_ring',source:'holy/heal-aoe',size:88,n:20,fps:26,directional:false,times:[.28,2.65],localPivot:[0,-6],diameter:62,options:{reach:42,palette:green},ground:true},
 {key:'water_orb',source:'water/water-orb',size:40,n:12,fps:18,directional:true,times:[0,2.75],localPivot:[0,0],diameter:20,loop:true,options:{radius:6,palette:ice}},
];
function stats(px,size){let minx=size,miny=size,maxx=-1,maxy=-1,count=0;for(let y=0;y<size;y++)for(let x=0;x<size;x++)if(px[(y*size+x)*4+3]){minx=Math.min(minx,x);maxx=Math.max(maxx,x);miny=Math.min(miny,y);maxy=Math.max(maxy,y);count++;}return {bounds:count?[minx,miny,maxx+1,maxy+1]:null,count};}
function resample(px,sourceSize,size,scale,angle=0){
 const result=new Uint8Array(size*size*4),c=Math.cos(angle),s=Math.sin(angle);
 for(let y=0;y<size;y++)for(let x=0;x<size;x++){
  const dx=(x-size/2+.5)/scale,dy=(y-size/2+.5)/scale;
  const sx=Math.floor(sourceSize/2+c*dx+s*dy),sy=Math.floor(sourceSize/2-s*dx+c*dy);
  if(sx>=0&&sy>=0&&sx<sourceSize&&sy<sourceSize){const src=(sy*sourceSize+sx)*4;result.set(px.subarray(src,src+4),(y*size+x)*4);}
 }return result;
}
function fadeFrame(px,i,d){
 const fade=d.loop?1:Math.min(1,(d.n-1-i)/Math.max(2,Math.floor(d.n*.23)));
 for(let k=0;k<px.length;k+=4){let a=px[k+3];if(a<(d.alphaCut??50))a=0;else a=Math.round(a*fade/51)*51;px[k+3]=a;if(!a){px[k]=0;px[k+1]=0;px[k+2]=0;}}
 return px;
}
function contactEdge(px,size){
 // A one-pixel neutral edge survives the paper-colored board. The upstream
 // flare remains the shape; this only adds coverage beside opaque hard pixels.
 const out=px.slice();for(let y=1;y<size-1;y++)for(let x=1;x<size-1;x++){
  const k=(y*size+x)*4;if(px[k+3]<204)continue;
  for(const [dx,dy]of[[1,0],[-1,0],[0,1],[0,-1]]){const at=((y+dy)*size+x+dx)*4;if(px[at+3]===0){out[at]=139;out[at+1]=130;out[at+2]=118;out[at+3]=153;}}
 }return out;
}
function framesResource(d){
 const rows=d.directional?8:1,lines=[`[gd_resource type="SpriteFrames" load_steps=${d.n*rows+2} format=3]`,`[ext_resource type="Texture2D" path="res://assets/effects/animal_combat/${d.key}.png" id="1"]`],animations=[];
 for(let row=0;row<rows;row++){
  const frames=[];for(let i=0;i<d.n;i++){const id=`Frame_${row}_${i}`;lines.push(`[sub_resource type="AtlasTexture" id="${id}"]\natlas = ExtResource("1")\nregion = Rect2(${i*d.size}, ${row*d.size}, ${d.size}, ${d.size})`);frames.push(`{"duration": 1.0, "texture": SubResource("${id}")}`);}
  animations.push(`{"frames": [${frames.join(',\n')}], "loop": ${!!d.loop}, "name": &"${d.directional?directions[row]:'default'}", "speed": ${Number(d.fps).toFixed(1)}}`);
 }
 lines.push(`[resource]\nanimations = [${animations.join(',\n')}]\nmetadata/pivot = Vector2(${d.size/2}, ${d.size/2})\nmetadata/cosmetic_only = true\nmetadata/ground = ${!!d.ground}`);return lines.join('\n\n')+'\n';
}
const manifest={version:1,upstream:'https://github.com/patch-gg/pixelfx',commit:SHA,license:'MIT',directions,effects:{},notes:'Nearest-filtered RGBA. No humanoid actors, bloom/light channel, fixed flight paths, floor reflections or gameplay. Pivots are in atlas cell pixels. Status/zone/payload loops require runtime lifetime ownership.'};
for(const definition of [...library,...customDefinitions]){
 const d={n:10,fps:30,size:48,directional:false,loop:false,...definition};
 const bases=[];
 if(d.source){
  const mod=await adapted(d),stage=384,fx=createFx(mod,{...d.options,seed:8,light:0,x:stage/2-d.localPivot[0],y:stage/2-d.localPivot[1]});
  let last=0,maxRadius=1;
  for(let i=0;i<d.n;i++){
   const t=d.times[0]+(d.times[1]-d.times[0])*i/(d.n-1);if(t>last)fx.update(t-last);last=t;
   const f=createFrame(stage,stage);fx.draw(f);f.light.fill(0);const pixels=composite(f,new Uint8ClampedArray(stage*stage*4));
   for(let k=3;k<pixels.length;k+=4)if(pixels[k]<(d.alphaCut??50))pixels[k]=0;
   const {bounds}=stats(pixels,stage);if(bounds)maxRadius=Math.max(maxRadius,...bounds.map(v=>Math.abs(v-stage/2)));
   bases.push(pixels);
  }
  d.render_scale=Math.min(1,d.diameter/(maxRadius*2));
  for(let i=0;i<bases.length;i++)bases[i]=resample(bases[i],stage,d.size,d.render_scale);
 }else for(let i=0;i<d.n;i++)bases.push(drawCustom(d,i));
 const rows=d.directional?8:1,w=d.n*d.size,h=rows*d.size,sheet=new Uint8Array(w*h*4),bounds=[];
 for(let row=0;row<rows;row++)for(let i=0;i<d.n;i++){
  let px=resample(bases[i],d.size,d.size,1,row*Math.PI/4);
  if(d.key==='hit_spark'&&i<4)px=contactEdge(px,d.size);
  px=fadeFrame(px,i,d);
  bounds.push(stats(px,d.size).bounds);
  for(let y=0;y<d.size;y++)sheet.set(px.subarray(y*d.size*4,(y+1)*d.size*4),((row*d.size+y)*w+i*d.size)*4);
 }
 const png=encodePNG(w,h,sheet);writeFileSync(join(out,d.key+'.png'),png);writeFileSync(join(out,d.key+'.tres'),framesResource(d));
 const used=bounds.filter(Boolean),combined=used.length?[Math.min(...used.map(b=>b[0])),Math.min(...used.map(b=>b[1])),Math.max(...used.map(b=>b[2])),Math.max(...used.map(b=>b[3]))]:null;
 manifest.effects[d.key]={resource:`res://assets/effects/animal_combat/${d.key}.tres`,directional:!!d.directional,pivot:[d.size/2,d.size/2],duration:Number((d.n/d.fps).toFixed(4)),loop:!!d.loop,source_ids:[d.source??'custom/'+d.mode],atlas:d.key+'.png',frame_size:[d.size,d.size],frames:d.n,fps:d.fps,bounds:combined,ground:!!d.ground,category:d.category??(d.loop?'payload':'impact'),sha256:createHash('sha256').update(png).digest('hex'),bytes:png.length};
 if(d.ground)manifest.effects[d.key].ground_radius=d.category==='zone'?43:d.key==='ground_wave'?38:d.key==='tide_burst'?51:d.key==='landing_dust'?26:d.key==='heal_ring'?31:27;
 if(d.category==='shield')manifest.effects[d.key].body_radius=25;
 if(d.source)manifest.effects[d.key].source_render_scale=Number(d.render_scale.toFixed(4));
}
copyFileSync(join(upstream,'LICENSE'),join(out,'LICENSE'));
const notice=readFileSync(join(upstream,'NOTICE.md'),'utf8');
writeFileSync(join(out,'NOTICE.md'),notice+'\n## AnimalExpedition export\n\nPinned PixelFX commit: `'+SHA+'`. The effect renderer and selected effects retain their MIT attribution above. No gallery font or stock actor art is exported.\n\nOriginal animal-specific payload silhouettes, status signs, support contours and top-down regions are authored in `tools/pixelfx/animal_combat_pixels.mjs`. Adaptations in `export_animal_combat.mjs` omit additive lights, scars and blood-like drips, remove water stage/reflections, shorten contact timing and reproject healing ground to top-down. Palette and animation ownership are independent of gameplay.\n');
writeFileSync(join(out,'manifest.json'),JSON.stringify(manifest,null,2)+'\n');
writeFileSync(join(root,'data/roster/animal_fx_catalog.json'),JSON.stringify(buildCatalog(root),null,2)+'\n');
writeFileSync(join(artifact,'export_summary.json'),JSON.stringify({effect_count:Object.keys(manifest.effects).length,roster_count:65,pinned_commit:SHA,generated_files:Object.values(manifest.effects).map(e=>e.resource),no_cloud_jobs:true,body_assets_changed:false},null,2)+'\n');
console.log(`Exported ${Object.keys(manifest.effects).length} effects and 65 animal visual entries to ${out}`);
