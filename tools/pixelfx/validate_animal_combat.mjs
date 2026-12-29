// Validate the published pixel gouache atlases and their roster mappings.
import assert from 'node:assert/strict';
import {readFileSync, existsSync, writeFileSync, mkdirSync} from 'node:fs';
import {resolve, join} from 'node:path';
import {inflateSync} from 'node:zlib';
import {createHash} from 'node:crypto';
const root=resolve(import.meta.dirname,'../..');
const dir=join(root,'assets/effects/animal_combat');
const artStyle = 'pixel_gouache_storybook';
const directions = ['right', 'down_right', 'down', 'down_left', 'left', 'up_left', 'up', 'up_right'];
const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
assert.ok(existsSync(join(dir,'manifest.json')), 'Animal combat manifest must be exported');
const manifest=JSON.parse(readFileSync(join(dir,'manifest.json')));
assert.equal(manifest.version, 2, 'Animal combat artwork uses the v2 manifest');
assert.equal(manifest.art_style, artStyle, 'Manifest declares the painted atlas style');
assert.deepEqual(manifest.directions, directions, 'Atlas rows match the combat facing order');
const catalog=JSON.parse(readFileSync(join(root,'data/roster/animal_fx_catalog.json')));
const roster=JSON.parse(readFileSync(join(root,'data/roster/animal_passives.json')));
assert.deepEqual(Object.keys(catalog.animals).sort(),roster.map(a=>a.id).sort(),'All 65 authoritative animals need visual entries');
const notice = readFileSync(join(dir, 'NOTICE.md'), 'utf8');
assert.match(notice, /pixel gouache storybook/i, 'Notice identifies the replacement artwork');
assert.match(notice, /tools\/animal_skill_fx/, 'Notice identifies the artwork sources and legacy attribution');

function decodePNG(buf){
 let w,h,chunks=[];
 for(let o=8;o<buf.length;){const n=buf.readUInt32BE(o),t=buf.toString('ascii',o+4,o+8),d=buf.subarray(o+8,o+8+n);if(t==='IHDR'){w=d.readUInt32BE(0);h=d.readUInt32BE(4);assert.equal(d[8],8);assert.equal(d[9],6);}if(t==='IDAT')chunks.push(d);o+=n+12;}
 const raw=inflateSync(Buffer.concat(chunks)),px=Buffer.alloc(w*h*4),stride=w*4;
 for(let y=0;y<h;y++){const filter=raw[y*(stride+1)];for(let x=0;x<stride;x++){const a=x>=4?px[y*stride+x-4]:0,b=y?px[(y-1)*stride+x]:0,c=y&&x>=4?px[(y-1)*stride+x-4]:0;let p=0;if(filter===1)p=a;else if(filter===2)p=b;else if(filter===3)p=Math.floor((a+b)/2);else if(filter===4){const q=a+b-c,pa=Math.abs(q-a),pb=Math.abs(q-b),pc=Math.abs(q-c);p=pa<=pb&&pa<=pc?a:pb<=pc?b:c;}else assert.equal(filter,0);px[y*stride+x]=(raw[y*(stride+1)+x+1]+p)&255;}}
 return {w,h,px};
}
const report={version:manifest.version,art_style:artStyle,effects:{},animals:roster.length,issues:[]};
for(const [key,e] of Object.entries(manifest.effects)){
 assert.equal(e.resource, 'res://assets/effects/animal_combat/' + key + '.tres');
 assert.equal(e.atlas, key + '.png');
 const resource = readFileSync(join(root, e.resource.slice(6)), 'utf8');
 const [pivotX, pivotY] = e.pivot;
 assert.ok(resource.includes('metadata/art_style = "' + artStyle + '"'), key + ' resource uses the painted art style');
 assert.ok(resource.includes('metadata/pivot = Vector2(' + pivotX + ', ' + pivotY + ')'), key + ' resource pivot matches its descriptor');
 assert.equal(e.frames, 8, key + ' must have eight painted exposures');
 assert.ok(Number.isFinite(e.duration) && e.duration > 0, key + ' needs a positive duration');
 assert.equal(e.fps, e.frames / e.duration, key + ' fps must match the playback duration');
 const bytes = readFileSync(join(dir, e.atlas));
 assert.equal(bytes.length, e.bytes, key + ' PNG size differs from its descriptor');
 const digest = sha256(bytes);
 assert.equal(digest, e.sha256, key + ' PNG hash differs from its descriptor');
 const {w,h,px}=decodePNG(bytes);
 const [cw,ch]=e.frame_size, rows=e.directional?directions.length:1, n=e.frames;
 assert.equal(w,cw*n,key+' atlas width');assert.equal(h,ch*rows,key+' atlas rows');
 let count=0,transparent=0,boundary=0,finalAlpha=0,counts=[],unique=new Set(),rowUnique=Array.from({length:rows},()=>new Set());
 for(let r=0;r<rows;r++)for(let f=0;f<n;f++){
   let frame=Buffer.alloc(cw*ch*4),active=0;
   for(let y=0;y<ch;y++)for(let x=0;x<cw;x++){
    const at=((r*ch+y)*w+f*cw+x)*4,local=(y*cw+x)*4;
    px.copy(frame,local,at,at+4);const a=px[at+3];
    if(a){active++;count++;if(x===0||y===0||x===cw-1||y===ch-1)boundary++;}else transparent++;
    if(f===n-1)finalAlpha=Math.max(finalAlpha,a);
   }
   const hash=sha256(frame);counts.push(active);unique.add(hash);rowUnique[r].add(hash);
   if(e.loop || f<5)assert.ok(active>0,key+' needs visible pixels in row '+r+' frame '+f);
 }
 assert.ok(count>0 && transparent>count,key+' must be nonempty and mostly transparent');
 assert.equal(boundary,0,key+' opaque marks touch atlas cell edge');
 assert.ok(unique.size>=Math.min(4,n),key+' must contain actual frame variation');
 for(let row=0;row<rows;row++)assert.ok(rowUnique[row].size>=4,key+' needs distinct exposures in direction '+row);
 if(key==='hit_spark')assert.ok(Math.max(...counts)>=20,'Hit spark must remain a readable multi-pixel contact after downsampling');
 report.effects[key]={frames:n,rows,visible_pixels:count,peak_frame_pixels:Math.max(...counts),unique_frames:unique.size,boundary_pixels:boundary,loop:e.loop,final_frame_peak_alpha:finalAlpha,sha256:digest};
}
for(const a of roster){
 const c=catalog.animals[a.id];
 for(const slot of catalog.event_fields){
  assert.equal(typeof c[slot],'string',a.id+' missing '+slot);
  if(c[slot])assert.ok(manifest.effects[c[slot]],a.id+' unknown '+slot+' effect '+c[slot]);
 }
 if(a.can_attack){assert.ok(c.impact,a.id+' needs hit feedback');if(c.attack_range>1)assert.ok(c.projectile,a.id+' needs true flight payload');}
 else for(const slot of ['release','projectile','impact','skill_release','skill_impact'])assert.equal(c[slot],'',a.id+' cannot attack');
 if(c.projectile)assert.equal(manifest.effects[c.projectile].loop,true,a.id+' projectile must remain visible during flight');
}
assert.equal(catalog.animals.pig.attack_enabled,false);
assert.equal(catalog.animals.otter.damage_kind,'physical');
assert.equal(catalog.animals.polar_bear.damage_kind,'magic');
assert.equal(catalog.animals.orca.projectile,'');
assert.equal(catalog.animals.lop_rabbit.projectile,'');
const artifact=join(root,'artifacts/animal_skill_fx_remake_20261202');mkdirSync(artifact,{recursive:true});
writeFileSync(join(artifact,'validation.json'),JSON.stringify(report,null,2)+'\n');
console.log(`PASS: ${Object.keys(manifest.effects).length} animated transparent families, ${roster.length} animals, no clipped frames or blank loops.`);
