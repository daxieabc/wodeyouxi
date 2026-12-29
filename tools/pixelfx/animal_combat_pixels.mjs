// Original hard-pixel animal effect families. These are drawn at native size:
// no antialiasing, blur, simulated illumination, weapons, or animal body art.
const TAU=Math.PI*2;
const palettes={
 neutral:['#5a5559','#8e8580','#b6ada1','#ddd5c0','#f5efdb'],
 water:['#4d6b7b','#7397a3','#9ebfc6','#c8e1e1','#eef2e8'],
 leaf:['#485e4b','#718464','#a2b58a','#cdd9ac','#edf0d3'],
 gold:['#6e6650','#998b60','#bfb27c','#d9ce9c','#f2e8c0'],
 violet:['#626079','#8b86a6','#b4adc5','#d9d0df','#f0e6eb'],
 ice:['#506478','#829bac','#a8c8d7','#d3e5eb','#f1f4ed'],
 crow:['#444a54','#6d747b','#939c9e','#bdc4c2','#e0e3d8'],
 red:['#6d4f50','#a16e64','#bd9180','#d8bba5','#eee0c6'],
 wood:['#675747','#8e7659','#b29b73','#d0bc8e','#ead9b4'],
 pink:['#805c6f','#a67588','#c991a4','#e4b7bf','#f3d8d5'],
 milk:['#747c7a','#a7b6ae','#cbd5c9','#e3e8d7','#f4f1e3'],
};
class Pixels {
 constructor(size){this.size=size;this.px=new Uint8Array(size*size*4);this.center=size/2;}
 dot(x,y,c,a=255){x=Math.round(x+this.center);y=Math.round(y+this.center);if(x<0||y<0||x>=this.size||y>=this.size)return;const n=(y*this.size+x)*4;const rgb=parseInt(c.slice(1),16);this.px[n]=rgb>>16;this.px[n+1]=(rgb>>8)&255;this.px[n+2]=rgb&255;this.px[n+3]=a;}
 line(x0,y0,x1,y1,c,width=1,a=255){const n=Math.max(1,Math.ceil(Math.hypot(x1-x0,y1-y0)*2));for(let i=0;i<=n;i++){const x=x0+(x1-x0)*i/n,y=y0+(y1-y0)*i/n;this.ellipse(x,y,(width-1)/2,(width-1)/2,c,a);}}
 ellipse(cx,cy,rx,ry,c,a=255){rx=Math.max(.35,rx);ry=Math.max(.35,ry);for(let y=Math.floor(cy-ry);y<=Math.ceil(cy+ry);y++)for(let x=Math.floor(cx-rx);x<=Math.ceil(cx+rx);x++)if(((x-cx)/(rx+.25))**2+((y-cy)/(ry+.25))**2<=1.15)this.dot(x,y,c,a);}
 arc(cx,cy,rx,ry,a0,a1,c,width=1,alpha=255){const n=Math.max(2,Math.ceil(Math.abs(a1-a0)*Math.max(rx,ry)*2));for(let j=0;j<n;j++){const a=a0+(a1-a0)*j/n,b=a0+(a1-a0)*(j+1)/n;this.line(cx+Math.cos(a)*rx,cy+Math.sin(a)*ry,cx+Math.cos(b)*rx,cy+Math.sin(b)*ry,c,width,alpha);}}
 poly(points,c,a=255){const xx=points.map(p=>p[0]),yy=points.map(p=>p[1]);for(let y=Math.floor(Math.min(...yy));y<=Math.ceil(Math.max(...yy));y++)for(let x=Math.floor(Math.min(...xx));x<=Math.ceil(Math.max(...xx));x++){let inside=false;for(let j=0,k=points.length-1;j<points.length;k=j++){const [xj,yj]=points[j],[xk,yk]=points[k];if((yj>y)!=(yk>y)&&x<(xk-xj)*(y-yj)/(yk-yj)+xj)inside=!inside;}if(inside)this.dot(x,y,c,a);}}
 plus(x,y,r,c,a=255){this.line(x-r,y,x+r,y,c,1,a);this.line(x,y-r,x,y+r,c,1,a);}
}
function def(key,mode,extra={}){return {key,mode,n:12,fps:30,size:48,palette:'neutral',...extra};}
const payload=(key,mode,palette,extra={})=>def(key,mode,{palette,loop:true,directional:true,size:40,n:12,fps:18,category:'payload',...extra});
const release=(key,mode,palette='neutral',extra={})=>def(key,mode,{palette,directional:true,n:9,fps:36,category:'release',...extra});
const status=(key,mode,palette='neutral')=>def(key,mode,{palette,loop:true,size:32,n:12,fps:12,category:'status'});
const shield=(key,mode,palette)=>def(key,mode,{palette,loop:true,size:88,n:16,fps:16,category:'shield'});
const zone=(key,mode,palette)=>def(key,mode,{palette,loop:true,size:128,n:20,fps:15,ground:true,category:'zone'});
export const customDefinitions=[
 release('bite','bite'),release('small_bite','small_bite'),release('wide_bite','wide_bite'),
 release('pincer','pincer'),release('double_pincer','double_pincer'),release('short_thrust','thrust'),
 release('throw_release','throw'),release('magic_release','release','violet'),release('leaf_release','release','leaf'),
 release('water_release','release','water'),release('frost_release','release','ice'),release('tongue_release','tongue_release','pink'),
 release('voice_release','voice','gold'),release('roar','voice','gold',{size:64,n:14,fps:30,large:true}),
 release('feather_fan','feather_fan','red',{size:64,n:12}),release('palm_sweep','palm_sweep','neutral',{size:64}),
 payload('velvet_orb','orb','violet'),payload('voice_orb','voice_orb','gold'),payload('frost_shard','crystal','ice'),
 payload('snowball','snowball','ice'),payload('crow_feather','feather','crow'),payload('rooster_feather','feather','red'),
 payload('green_feather','feather','leaf'),payload('moon_feather','feather','violet',{magic:true}),payload('white_feather','feather','ice',{magic:true}),
 payload('pebble','pebble','neutral'),payload('acorn','acorn','wood'),payload('wood_chip','wood','wood'),payload('seed_pod','seed','wood'),
 payload('leaf_water_orb','leaf_orb','water'),payload('leaf_bolt','leaf','leaf'),payload('gold_leaf','leaf','gold'),
 payload('saliva','drop','milk'),payload('earth_clod','earth','wood'),payload('milk_drop','drop','milk',{magic:true}),
 payload('tongue_tip','tongue','pink'),payload('water_drop','drop','water'),payload('sonic_drop','sonic_drop','water'),
 payload('quill','quill','wood'),payload('sand_orb','sand','gold'),payload('water_wave','wave','water',{size:64}),
 def('water_hit','burst',{palette:'water',n:12,size:48}),def('leaf_hit','leaf_burst',{palette:'leaf',size:48}),
 def('wood_hit','shards',{palette:'wood'}),def('sand_hit','sand_burst',{palette:'wood'}),
 def('magic_hit','magic_hit',{palette:'violet'}),def('voice_hit','voice_hit',{palette:'water',directional:true}),
 def('feather_hit','feather_burst',{palette:'neutral'}),def('shield_break','shield_break',{palette:'ice',size:64}),
 def('landing_dust','dust',{size:64,ground:true}),def('ground_wave','ground_wave',{size:96,n:16,fps:30,ground:true}),
 def('tide_burst','tide_burst',{palette:'water',size:128,n:20,fps:26,ground:true}),
 release('speed_lines','speed','neutral',{size:64,n:12,fps:28}),
 release('thorn_retort','thorn','wood'),
 def('heal_cast','heal_cast',{palette:'leaf',size:64,n:14,fps:28}),
 def('grass_heal','grass_heal',{palette:'leaf',size:80,n:18,fps:24,ground:true}),
 def('water_heal','water_heal',{palette:'water',size:80,n:18,fps:24,ground:true}),
 def('milk_heal','water_heal',{palette:'milk',size:80,n:18,fps:24,ground:true}),
 def('grass_aura','grass_aura',{palette:'leaf',size:80,n:16,fps:16,loop:true,ground:true,category:'aura'}),
 def('water_aura','water_aura',{palette:'water',size:80,n:16,fps:16,loop:true,ground:true,category:'aura'}),
 def('milk_aura','water_aura',{palette:'milk',size:80,n:16,fps:16,loop:true,ground:true,category:'aura'}),
 def('feather_aura','feather_aura',{palette:'ice',size:80,n:16,fps:16,loop:true,ground:true,category:'aura'}),
 shield('bamboo_shield','bamboo_shield','leaf'),shield('earth_shield','shield','neutral'),
 shield('ice_shield','ice_shield','ice'),shield('wood_shield','wood_shield','wood'),shield('leaf_shield','leaf_shield','leaf'),
 {...shield('guard_arc','guard','neutral'),directional:true},shield('sand_guard','sand_guard','neutral'),shield('wool_guard','wool_guard','milk'),
 shield('shell_guard','shell','leaf'),shield('embrace_arc','embrace','leaf'),
 zone('frost_zone','frost_zone','ice'),zone('grass_zone','grass_zone','leaf'),zone('water_zone','water_zone','water'),
 status('haste_sign','haste','gold'),status('guard_sign','guard_sign','neutral'),status('command_sign','command','gold'),
 status('hunt_mark','hunt','neutral'),status('fang_mark','fang','neutral'),status('petal_mark','petal','red'),
 status('growth_sign','growth','leaf'),status('armor_break_sign','armor_break','neutral'),status('magic_break_sign','armor_break','violet'),
 status('slow_sign','slow','water'),status('wither_feather_sign','wither','crow'),status('silence_sign','silence','violet'),
 status('charge_sign','charge','gold'),status('feather_blessing','feather_blessing','ice'),status('armor_sign','armor','neutral'),
 status('resist_sign','resist','violet'),status('anchor_sign','anchor','wood'),status('grass_blessing','grass','leaf'),
 status('disarm_sign','disarm','neutral'),status('milk_mark','drop_sign','milk'),status('grapple_mark','grapple','gold'),
 status('leaf_assist','leaf_sign','gold'),status('cleanse_sign','cleanse','water'),status('tide_mark','drop_sign','water'),
 status('weakness_sign','weakness','neutral'),status('taunt_sign','taunt','gold'),
 def('coin_sign','coin',{size:32,n:16,fps:20,palette:'gold',category:'settlement'}),
 def('moon_charge','charge_orbit',{palette:'violet',size:64,n:16,fps:20,loop:true,category:'charge'}),
 def('sonic_charge','charge_orbit',{palette:'water',size:80,n:16,fps:20,loop:true,category:'charge'}),
];
function feather(p,x,y,c,tilt=0,scale=1){
 const raw=[[-8,0],[-3,-4],[3,-4],[9,-1],[5,1],[0,3],[-5,3]];
 const rot=([a,b])=>[x+(a*Math.cos(tilt)-b*Math.sin(tilt))*scale,y+(a*Math.sin(tilt)+b*Math.cos(tilt))*scale];
 p.poly(raw.map(rot),c[1]);p.poly([[-6,0],[-1,-3],[6,-2],[8,-1],[0,1]].map(rot),c[2]);
 let a=rot([-9,1]),b=rot([7,-1]);p.line(...a,...b,c[3]);
 for(let i=-3;i<=4;i+=3){a=rot([i,0]);b=rot([i-2,-3]);p.line(...a,...b,c[3]);}
}
function leaf(p,x,y,c,tilt=0,scale=1){
 const rot=([a,b])=>[x+(a*Math.cos(tilt)-b*Math.sin(tilt))*scale,y+(a*Math.sin(tilt)+b*Math.cos(tilt))*scale];
 p.poly([[-8,1],[-4,-4],[2,-4],[9,-1],[5,3],[0,4]].map(rot),c[1]);
 p.poly([[-7,1],[-2,-3],[3,-3],[8,-1],[0,1]].map(rot),c[2]);const a=rot([-9,2]),b=rot([7,-1]);p.line(...a,...b,c[3]);
}
function drop(p,x,y,c,phase=0){
 p.poly([[x-9,y],[x-3,y-4],[x+3,y-4],[x+6,y-1],[x+6,y+2],[x+2,y+5],[x-3,y+3]],c[1]);
 p.ellipse(x+1,y,4,3,c[2]);p.line(x-2,y-2,x+1,y-2,c[4]);p.dot(x+3,y+2,c[3]);
 if(phase>.5)p.dot(x-10,y,c[2],153);
}
function smallDust(p,c,t,r=17){for(let j=0;j<9;j++){const a=j*TAU/9+.3,r0=3+t*r,x=Math.cos(a)*r0,y=Math.sin(a)*r0*.62;const s=1.8*(1-t)+.4;p.ellipse(x,y,s,s*.6,c[j%3+1],t<.5?204:153);}}
function ring(p,r,ry,c,phase=0,alpha=255){for(let j=0;j<4;j++)p.arc(0,0,r,ry,j*Math.PI/2+.11+phase,j*Math.PI/2+1.34+phase,c,1,alpha);}
function shieldOutline(p,c,t,mode){
 const pulse=Math.sin(t*TAU),rx=25,ry=22;
 if(mode==='guard'){p.arc(0,0,rx,ry,-1.12,1.12,c[1],3,204);p.arc(0,0,rx-2,ry-2,-.95,.95,c[3],1,255);p.arc(0,0,rx-1,ry-1,-.8+t*1.6,-.6+t*1.6,c[4],1);return;}
 if(mode==='embrace'){p.arc(0,0,25,19,-1.1,1.1,c[2],2,204);p.arc(0,0,25,19,Math.PI-1.1,Math.PI+1.1,c[2],2,204);p.arc(0,0,25,19,-.8+t*1.6,-.6+t*1.6,c[3],1);return;}
 if(mode==='sand_guard'){for(let j=0;j<18;j++){const a=j*TAU/18+t*.4;p.dot(Math.cos(a)*(rx+j%3),Math.sin(a)*ry,c[j%3+1],153+(j%2)*51);}return;}
 if(mode==='wool_guard'){for(let j=0;j<16;j++){const a=j*TAU/16;p.arc(Math.cos(a)*rx,Math.sin(a)*ry,2,2,a-1.5,a+1.5,c[2+(j%2)],1,204);}p.arc(0,0,rx,ry,t*TAU,t*TAU+.18,c[4],1);return;}
 ring(p,rx,ry,c[1],0,153);ring(p,rx-1,ry-1,c[3],0,204);
 for(let j=0;j<6;j++){const a=j*TAU/6+.2,x=Math.cos(a)*rx,y=Math.sin(a)*ry;
  if(mode==='ice_shield'){p.line(x,y,x-Math.cos(a)*5,y-Math.sin(a)*5,c[3],1,204);p.dot(x+Math.sin(a)*2,y-Math.cos(a)*2,c[4],204);}
  if(mode==='wood_shield'){p.line(x-Math.sin(a)*3,y+Math.cos(a)*3,x+Math.sin(a)*3,y-Math.cos(a)*3,c[2],2,204);p.line(x-Math.cos(a)*2,y-Math.sin(a)*2,x-Math.cos(a)*4,y-Math.sin(a)*4,c[1],1,204);}
  if(mode==='bamboo_shield'){p.line(x-Math.sin(a)*3,y+Math.cos(a)*3,x+Math.sin(a)*3,y-Math.cos(a)*3,c[3],1,204);if(j%2===0)leaf(p,x,y,c,a,.33);}
  if(mode==='leaf_shield'&&j%2===0)leaf(p,x,y,c,a,.4);
 }
 if(mode==='shell'){p.arc(0,0,20,16,Math.PI*1.05,Math.PI*1.95,c[2],1,153);for(let j=-1;j<=1;j++)p.line(j*9,-16,j*10,-9,c[2],1,153);}
 p.arc(0,0,rx,ry,-2.8+t*TAU,-2.42+t*TAU,c[4],1,pulse>0?255:204);
}
function statusIcon(p,c,t,mode){
 const y=Math.round(Math.sin(t*TAU)*.65),bright=(Math.sin(t*TAU)>0)?c[3]:c[2];
 const line=(x0,y0,x1,y1,color=c[2],w=1)=>p.line(x0,y0+y,x1,y1+y,color,w);
 const dot=(x0,y0,color=c[3])=>p.dot(x0,y0+y,color);
 if(['armor','armor_break','guard_sign','resist'].includes(mode)){
  const pts=[[-6,-6],[0,-8],[6,-6],[5,3],[0,7],[-5,3]];for(let j=0;j<pts.length;j++)line(...pts[j],...pts[(j+1)%pts.length],c[1]);
  line(-4,-5,0,-6,c[3]);line(0,-6,4,-5,c[3]);
  if(mode==='armor_break'){line(0,-5,-2,-1,c[4]);line(-2,-1,2,1,c[4]);line(2,1,0,5,c[4]);dot(7,5,c[2]);dot(-7,2,c[2]);}
  else if(mode==='resist'){p.plus(0,y,3,bright);dot(3,3,c[4]);}else{line(0,-3,0,3,bright);line(-2,-1,0,-3,bright);line(2,-1,0,-3,bright);}return;
 }
 if(mode==='slow'){p.arc(0,y,6,6,0,TAU,c[1]);line(0,-4,0,0,bright);line(0,0,3,2,bright);line(-3,7,0,9,c[3]);line(0,9,3,7,c[3]);return;}
 if(mode==='haste'||mode==='charge'){for(let j=0;j<2;j++){const x=j*5-4;line(x-2,-4,x+2,0,bright);line(x+2,0,x-2,4,bright);}if(mode==='charge')p.plus(-6,-6+y,1,c[4]);return;}
 if(mode==='silence'){p.poly([[-6,y-3],[-2,y-3],[2,y-6],[2,y+6],[-2,y+3],[-6,y+3]],c[1]);line(5,-4,8,4,c[3]);line(8,-4,5,4,c[3]);line(-7,7,6,-7,bright);return;}
 if(mode==='disarm'){p.arc(0,y,7,6,0,TAU,c[1]);line(-5,5,5,-5,bright,2);line(-4,-4,-1,-1,c[3]);line(4,4,1,1,c[3]);return;}
 if(mode==='weakness'){line(0,-5,0,5,bright,2);line(-4,1,0,5,bright,2);line(4,1,0,5,bright,2);dot(-6,-3);dot(6,-3);return;}
 if(mode==='wither'){feather(p,0,y,c,-.7,.65);line(-6,5,6,-5,c[3],2);return;}
 if(mode==='anchor'){line(0,-5,0,6,bright);line(-5,3,-3,6,c[2]);line(-3,6,0,7,c[2]);line(0,7,3,6,c[2]);line(3,6,5,3,c[2]);line(-4,-1,4,-1,c[3]);p.arc(0,-6+y,2,2,0,TAU,c[3]);return;}
 if(mode==='petal'){for(let j=0;j<5;j++){const a=j*TAU/5;p.ellipse(Math.cos(a)*4,Math.sin(a)*4+y,2,2,c[j%2+1]);}p.ellipse(0,y,2,2,bright);return;}
 if(mode==='fang'){for(let j=-1;j<=1;j++){const x=j*5;p.poly([[x-1,y-5],[x+2,y-5],[x,y+4]],j===0?bright:c[1]);}return;}
 if(mode==='hunt'){for(const [sx,sy]of[[-1,-1],[-1,1],[1,-1],[1,1]]){line(sx*7,sy*3,sx*7,sy*7,c[2]);line(sx*7,sy*7,sx*3,sy*7,c[2]);}dot(0,0,bright);return;}
 if(mode==='taunt'){line(0,-6,0,2,bright,2);p.ellipse(0,6+y,1,1,c[4]);p.arc(0,y,9,9,.15,1.2,c[1]);return;}
 if(mode==='command'){p.ellipse(0,2+y,4,3,c[2]);for(let j=-1;j<=1;j++)p.ellipse(j*4,-4+y+Math.abs(j),1,2,bright);p.arc(0,y,10,8,-.6,.6,c[1]);return;}
 if(mode==='growth'||mode==='grass'||mode==='leaf_sign'){line(0,6,0,-4,c[1]);leaf(p,-3,-1+y,c,-1,.45);leaf(p,3,-4+y,c,.5,.45);if(mode==='growth')p.plus(6,5+y,2,bright);return;}
 if(mode==='drop_sign'){p.poly([[0,y-7],[-5,y],[ -4,y+4],[0,y+6],[4,y+4],[5,y]],c[1]);p.ellipse(0,y+2,3,3,c[2]);line(-1,-2,-2,1,c[4]);return;}
 if(mode==='feather_blessing'){feather(p,0,y,c,-.8,.8);p.plus(6,5+y,2,bright);return;}
 if(mode==='grapple'){for(let j=0;j<5;j++){const a=j*TAU/5;p.ellipse(Math.cos(a)*6,Math.sin(a)*6+y,1,1,j===Math.floor(t*5)?c[4]:c[2]);}p.plus(0,y,2,c[1]);return;}
 if(mode==='cleanse'){p.arc(0,y,7,7,-2.7,2.5,c[2]);line(-6,-4,-6,-8,c[3]);line(-6,-8,-2,-7,c[3]);p.plus(0,y,3,bright);return;}
 throw Error('Unknown status '+mode);
}
export function drawCustom(d,i){
 const p=new Pixels(d.size),c=palettes[d.palette],t=d.loop?i/d.n:i/(d.n-1),s=Math.sin(t*TAU),m=d.mode;
 if(d.category==='status'){statusIcon(p,c,t,m);p.dot(Math.cos(t*TAU)*11,Math.sin(t*TAU)*10,c[2],102);return p.px;}
 if(d.category==='shield'){shieldOutline(p,c,t,m);return p.px;}
 if(d.category==='aura'){
  ring(p,24,16,c[2],0,153);p.arc(0,0,24,16,t*TAU,t*TAU+.2,c[3],1,204);
  for(let j=0;j<4;j++){const a=j*TAU/4+.7,x=Math.cos(a)*21,y=Math.sin(a)*13;
   if(m==='grass_aura'){p.line(x,y,x-2+s,y-3,c[1],1,153);p.line(x,y,x+2+s,y-4,c[2],1,204);}
   else if(m==='feather_aura')feather(p,x,y-1,c,a+s*.08,.35);
   else p.arc(x,y+Math.sin(t*TAU+j),3,1,0,Math.PI,c[2],1,153);
  }return p.px;
 }
 if(d.category==='zone'){
  const r=43;ring(p,r,r*.68,c[2],0,153);p.arc(0,0,r,r*.68,t*TAU,t*TAU+.4,c[3],1,204);
  for(let j=0;j<16;j++){const a=j*2.399,rr=12+(j%5)*6,x=Math.cos(a)*rr,y=Math.sin(a)*rr*.68;
   if(m==='grass_zone'){const wind=Math.sin(t*TAU+j)*1.5;p.line(x,y,x-2+wind,y-4,c[1],1,153);p.line(x,y,x+2+wind,y-3,c[2],1,204);}
   if(m==='frost_zone'){p.plus(x,y+Math.sin(t*TAU+j),j%3===0?2:1,c[j%2+2],153);}
   if(m==='water_zone')p.arc(x,y,3+(j%3),1.5,0,Math.PI,c[j%2+2],1,Math.sin(t*TAU+j)>0?153:102);
  }return p.px;
 }
 if(m==='feather'){
  feather(p,0,0,c,s*.1);if(d.magic){p.line(-13,1,-10,1,c[2],1,153);p.dot(-11,Math.round(s*3),c[3],153);}return p.px;
 }
 if(m==='leaf'){leaf(p,0,0,c,s*.13);p.line(-12,2,-10,2,c[2],1,153);p.dot(-10,-2+Math.round(s),c[3],153);return p.px;}
 if(m==='orb'||m==='leaf_orb'){
  p.ellipse(0,0,5,5,c[0],204);p.ellipse(0,-.5,4.5,4,c[2],204);p.arc(0,0,4,4,-2.7,-1.5,c[4],1);p.arc(0,0,2.5,2,t*TAU,t*TAU+2,c[3],1);
  p.line(-12,1,-8,1,c[1],1,153);p.dot(-8,s*3,c[2],153);if(m==='leaf_orb')leaf(p,1,0,palettes.leaf,.2+s*.1,.45);return p.px;
 }
 if(m==='voice_orb'||m==='sonic_drop'){
  if(m==='sonic_drop')drop(p,1,0,c,t);else p.ellipse(2,0,2,2,c[3]);
  for(let j=0;j<2;j++)p.arc(-4-j*5,0,4+j,6+j,-1.05,1.05,c[2+j],1,204);p.dot(-10,s*5,c[2],153);return p.px;
 }
 if(m==='crystal'){
  p.poly([[-9,0],[-2,-4],[8,0],[-2,4]],c[0]);p.poly([[-7,0],[-2,-3],[7,0]],c[3]);p.poly([[-7,0],[7,0],[-2,3]],c[1]);p.line(-4,0,5,0,c[4]);p.dot(-11,2+Math.round(s),c[2],153);return p.px;
 }
 if(m==='snowball'){p.ellipse(0,0,6,6,c[1]);p.ellipse(-1,-1,5,5,c[3]);p.ellipse(-2,-3,2,1,c[4]);p.dot(2+Math.round(s),2,c[2]);p.dot(-10,1,c[2],153);p.dot(-9,-3+Math.round(s),c[3],153);return p.px;}
 if(m==='pebble'||m==='earth'||m==='sand'){
  p.poly([[-6,-2],[-2,-5],[4,-4],[7,0],[4,4],[-3,5],[-6,2]],c[0]);p.poly([[-5,-2],[-1,-4],[4,-3],[2,1],[-3,2]],c[2]);p.poly([[2,1],[6,0],[3,4],[-2,4]],c[1]);
  p.dot(-2+Math.round(s),-2,c[3]);if(m!=='pebble')for(let j=0;j<4;j++)p.dot(-9-j%2*2,(j-1.5)*3+Math.round(s),c[j%2+1],153);return p.px;
 }
 if(m==='acorn'){
  p.poly([[-5,-4],[3,-5],[6,-1],[5,4],[0,6],[-4,4]],c[0]);p.poly([[-3,-2],[4,-2],[4,3],[0,5],[-3,3]],c[2]);p.poly([[-5,-4],[1,-6],[5,-3],[4,-1],[-5,0]],c[1]);p.line(-4,-3,3,-3,c[3]);p.line(-1,-6,0,-8,c[0]);p.line(-2,1,-1,3,c[3]);p.dot(2,1+Math.round(s),c[1]);return p.px;
 }
 if(m==='wood'||m==='seed'){
  const h=m==='seed'?3:4;p.poly([[-8,-h],[-5,-h-1],[6,-h+1],[8,1],[5,h],[-6,h]],c[0]);p.poly([[-7,-h+1],[5,-h+2],[7,1],[4,h-1],[-6,h-1]],c[2]);
  p.line(-5,0,5,1,c[1]);p.line(-4,-2,2,-1,c[3]);if(m==='seed')for(let j=-4;j<=4;j+=4)p.dot(j,1+Math.round(s*.6),c[0]);else p.dot(-4,2+Math.round(s*.6),c[1]);return p.px;
 }
 if(m==='drop'){drop(p,0,0,c,t);p.dot(-9,Math.round(s*2),c[2],153);if(d.magic)p.dot(0,-7,c[3],153);return p.px;}
 if(m==='tongue'){p.line(-11,0,2,0,c[1],3);p.line(-11,-1,3,-1,c[2],1);p.ellipse(4,0,4,2.5,c[2]);p.line(3,-1,5,-1,c[3]);p.dot(6,1+Math.round(s*.5),c[1]);return p.px;}
 if(m==='quill'){p.poly([[-10,-2],[8,0],[-10,2]],c[0]);p.line(-9,-1,7,0,c[3]);p.line(-7,1,0,0,c[1]);p.dot(-12,Math.round(s),c[2],153);return p.px;}
 if(m==='wave'){
  for(let j=0;j<3;j++){const x=6-j*6;p.arc(x,0,5,16-j*2,-1.2,1.2,c[3-j],j?1:2,j?153:255);}for(let j=0;j<6;j++)p.dot(-8+(j%2)*4,Math.round((j-2.5)*4+s),c[3],153);return p.px;
 }
 if(m==='bite'||m==='small_bite'||m==='wide_bite'){
  const w=m==='wide_bite'?16:m==='small_bite'?7:12,gap=2+7*Math.max(0,1-t*2.4);
  for(const sign of [-1,1]){p.arc(0,sign*gap,w,4,sign<0?Math.PI:0,sign<0?TAU:Math.PI,c[1],1);p.arc(0,sign*gap,w-1,3,sign<0?Math.PI:0,sign<0?TAU:Math.PI,c[3],1);
   for(let j=-1;j<=1;j++){const x=j*w*.52;p.poly([[x-1,sign*gap],[x+2,sign*gap],[x,sign*(gap-3)]],c[4]);}}
  if(t>.25&&t<.55)p.plus(w+2,0,2,c[3]);return p.px;
 }
 if(m==='pincer'||m==='double_pincer'){
  for(const shift of m==='double_pincer'?[-7,7]:[0])for(const sign of [-1,1]){const gap=(2+6*Math.max(0,1-t*2));p.line(-7,shift+sign*gap,0,shift+sign*(gap+2),c[1],2);p.line(0,shift+sign*(gap+2),7,shift+sign*gap,c[3],2);p.line(7,shift+sign*gap,9,shift+sign*1,c[4],1);}
  return p.px;
 }
 if(m==='thrust'||m==='throw'||m==='speed'){
  const L=m==='speed'?19:m==='thrust'?12:8;for(let j=-1;j<=1;j++){const y=j*5,x=t*5+Math.abs(j)*2;p.line(x-L,y,x-3,y,c[1],1,204);p.line(x-7,y,x,y,c[3],1,255);}return p.px;
 }
 if(m==='tongue_release'){p.line(-8,0,5+t*5,0,c[1],3);p.line(-8,-1,5+t*5,-1,c[3],1);return p.px;}
 if(m==='release'){
  const r=3+8*t;for(let j=0;j<4;j++){const a=j*Math.PI/2+.3;p.line(Math.cos(a)*(r-3),Math.sin(a)*(r-3),Math.cos(a)*r,Math.sin(a)*r,c[2],1);}
  if(t<.5)p.plus(1,0,Math.max(1,3-t*5),c[4]);return p.px;
 }
 if(m==='voice'){
  const max=d.large?21:12;for(let j=0;j<3;j++){const r=3+t*max-j*4;if(r>2)p.arc(-4,0,r,r*.7,-1.15,1.15,c[j%2+2],1,255-j*51);}return p.px;
 }
 if(m==='feather_fan'){for(let j=-1;j<=1;j++){const a=j*.5;feather(p,Math.cos(a)*(2+t*13),Math.sin(a)*(2+t*13),c,a,.65);}return p.px;}
 if(m==='palm_sweep'){const a=-1.3+t*2.2;p.arc(-5,0,22,15,a-.45,a,c[3],2);p.arc(-5,0,18,12,a-.45,a,c[1],1);return p.px;}
 if(m==='thorn'){for(let j=-1;j<=1;j++){const a=j*.35;p.line(Math.cos(a)*(3+t*5),Math.sin(a)*(3+t*5),Math.cos(a)*(12+t*7),Math.sin(a)*(12+t*7),c[3],1);}return p.px;}
 if(['burst','leaf_burst','shards','sand_burst','magic_hit','feather_burst'].includes(m)){
  const r=3+15*Math.sin(t*Math.PI/2);
  if(t<.2)p.plus(0,0,4-t*10,c[4]);
  for(let j=0;j<7;j++){const a=j*TAU/7+.2,x=Math.cos(a)*r,y=Math.sin(a)*r*.8;
   if(m==='leaf_burst')leaf(p,x,y,c,a,.28*(1-t)+.12);
   else if(m==='feather_burst')feather(p,x,y,c,a,.3*(1-t)+.1);
   else if(m==='magic_hit'){p.plus(x,y,t<.55?1:0,c[j%2+2]);}
   else if(m==='shards')p.line(x,y,x+Math.cos(a)*2,y+Math.sin(a)*2,c[j%3+1],1);
   else if(m==='sand_burst')p.ellipse(x,y,1.3*(1-t)+.2,1,c[j%3+1],204);
   else {p.ellipse(x,y,1.6*(1-t)+.3,1.5*(1-t)+.3,c[j%2+2],204);if(j%2===0)p.dot(x-1,y-1,c[4]);}
  }return p.px;
 }
 if(m==='voice_hit'){for(let j=0;j<3;j++){const r=3+t*17-j*4;if(r>1)ring(p,r,r*.7,c[3-j],0,255-j*51);}return p.px;}
 if(m==='shield_break'){for(let j=0;j<7;j++){const a=j*TAU/7,r=12+t*9,x=Math.cos(a)*r,y=Math.sin(a)*r;p.poly([[x,y-3],[x+3,y],[x,y+3],[x-2,y+1]],c[j%2+1]);p.line(x,y-3,x+3,y,c[3]);}return p.px;}
 if(m==='dust'){smallDust(p,c,t,21);ring(p,5+t*18,(5+t*18)*.64,c[2],0,153);return p.px;}
 if(m==='ground_wave'||m==='tide_burst'){
  const max=m==='tide_burst'?48:35;for(let j=0;j<3;j++){const r=3+t*max-j*8;if(r>2)ring(p,r,r*.68,c[3-j],0,204-j*51);}smallDust(p,c,t,max*.72);return p.px;
 }
 if(m==='heal_cast'){for(let j=0;j<5;j++){const a=j*TAU/5,r=16*(1-t);p.plus(Math.cos(a)*r,Math.sin(a)*r*.7,1,c[3],204);}p.plus(0,-2,2+Math.sin(t*Math.PI)*2,c[3]);return p.px;}
 if(m==='grass_heal'||m==='water_heal'){
  const r=10+16*Math.sin(t*Math.PI/2);ring(p,r,r*.65,c[2],0,204);
  for(let j=0;j<5;j++){const a=j*TAU/5+.4,x=Math.cos(a)*19,y=Math.sin(a)*12-5*t;
   if(m==='grass_heal'){p.line(x,y,x-2,y-4,c[1],1,204);p.line(x,y,x+3,y-3,c[2],1,204);}else p.arc(x,y,3,1.5,0,Math.PI,c[2],1,153);
   p.plus(x,y-5-5*t,2,palettes.leaf[3],204);
  }return p.px;
 }
 if(m==='charge_orbit'){
  const r=d.key==='sonic_charge'?21:16;for(let j=0;j<6;j++){const a=j*TAU/6+t*TAU,x=Math.cos(a)*r,y=Math.sin(a)*r*.7;p.line(x,y,x-Math.cos(a)*3,y-Math.sin(a)*3,c[j%2+2],1,204);}p.plus(0,0,2,c[3]);return p.px;
 }
 if(m==='coin'){const y=-t*6,rx=2+Math.abs(Math.cos(t*TAU))*3;p.ellipse(0,y,rx,6,c[1]);p.arc(0,y,rx-1,5,0,TAU,c[3],1);p.line(0,y-3,0,y+3,c[3]);p.plus(7,y-5,1,c[3],153);return p.px;}
 throw Error('Unknown custom effect mode '+m);
}
