// Presentation choices from the approved 65-row plan. Combat rules remain in
// animal_passives.json and unit resources; these entries never apply gameplay.
import {readFileSync} from 'node:fs';
import {join} from 'node:path';

export const eventFields=['release','projectile','impact','skill','cast_windup','skill_release','skill_projectile','skill_impact','heal','shield','status','zone','aura','stack','reflect','armor_break','magic_break','disarm','slow','haste','cleanse','evade','guard','charge','mark','buff','silence','healing_reduction','weakness','armor','resist','taunt','thorn','income'];
// release, payload, hit. Empty payloads intentionally mean close contact.
const attacks={
 orange_cat:['claw_swipe','','hit_spark'],calico_cat:['claw_swipe','','hit_spark'],
 ragdoll:['magic_release','velvet_orb','magic_hit'],lion:['claw_swipe','','blunt_hit'],
 snow_leopard:['claw_swipe','','hit_spark'],tiger:['claw_swipe','','blunt_hit'],
 black_cat:['claw_swipe','','hit_spark'],beagle:['bite','','blunt_hit'],
 shiba:['bite','','hit_spark'],corgi:['bite','','blunt_hit'],fennec:['voice_release','voice_orb','magic_hit'],
 wolf:['bite','','hit_spark'],arctic_fox:['frost_release','frost_shard','frost_hit'],
 husky:['bite','','hit_spark'],duck:['water_release','water_orb','water_hit'],
 penguin:['frost_release','snowball','frost_hit'],crow:['throw_release','crow_feather','feather_hit'],
 rooster:['throw_release','rooster_feather','feather_hit'],owl:['magic_release','moon_feather','magic_hit'],
 parrot:['throw_release','green_feather','feather_hit'],ostrich:['short_thrust','','blunt_hit'],
 red_crowned_crane:['magic_release','white_feather','magic_hit'],black_bear:['short_thrust','','blunt_hit'],
 panda:['short_thrust','','blunt_hit'],brown_bear:['short_thrust','','blunt_hit'],polar_bear:['frost_release','','frost_hit'],
 mouse:['throw_release','pebble','hit_spark'],squirrel:['throw_release','acorn','wood_hit'],
 chinchilla:['small_bite','','blunt_hit'],capybara:['water_release','leaf_water_orb','water_hit'],
 beaver:['throw_release','wood_chip','wood_hit'],rabbit:['leaf_release','leaf_bolt','leaf_hit'],
 lop_rabbit:['leaf_release','','leaf_hit'],goat:['short_thrust','','blunt_hit'],zebra:['short_thrust','','blunt_hit'],
 pig:['','',''],deer:['leaf_release','leaf_bolt','leaf_hit'],alpaca:['water_release','saliva','water_hit'],
 sheep:['throw_release','earth_clod','sand_hit'],cow:['water_release','milk_drop','water_hit'],
 rhino:['short_thrust','','blunt_hit'],hippo:['short_thrust','','blunt_hit'],elephant:['short_thrust','','blunt_hit'],
 giraffe:['throw_release','seed_pod','wood_hit'],gorilla:['short_thrust','','blunt_hit'],macaque:['short_thrust','','blunt_hit'],
 golden_monkey:['leaf_release','gold_leaf','leaf_hit'],turtle:['small_bite','','blunt_hit'],
 frog:['tongue_release','tongue_tip','water_hit'],gecko:['claw_swipe','','hit_spark'],
 crocodile:['wide_bite','','blunt_hit'],otter:['water_release','water_drop','water_hit'],
 crab:['pincer','','hit_spark'],seal:['water_release','water_orb','water_hit'],
 dolphin:['voice_release','sonic_drop','water_hit'],manatee:['water_release','leaf_water_orb','water_hit'],
 orca:['voice_release','','voice_hit'],blue_whale:['voice_release','sonic_drop','voice_hit'],
 red_panda:['claw_swipe','','hit_spark'],raccoon:['claw_swipe','','hit_spark'],sloth:['claw_swipe','','hit_spark'],
 koala:['claw_swipe','','blunt_hit'],kangaroo:['short_thrust','','leaf_hit'],
 hedgehog:['throw_release','quill','hit_spark'],meerkat:['magic_release','sand_orb','sand_hit'],
};
const skills={
 orange_cat:{skill_impact:'claw_swipe',haste:'speed_lines',buff:'haste_sign'},
 calico_cat:{skill_impact:'claw_swipe',mark:'petal_mark',stack:'petal_mark'},
 ragdoll:{skill_release:'heal_cast',heal:'heal_ring'},
 lion:{skill_release:'roar',buff:'command_sign',mark:'hunt_mark',armor_break:'armor_break_sign'},
 snow_leopard:{skill_release:'speed_lines',skill_impact:'landing_dust',armor_break:'armor_break_sign',mark:'hunt_mark',charge:'speed_lines'},
 tiger:{skill_release:'bite',skill_impact:'wide_bite',stack:'fang_mark',mark:'hunt_mark'},
 black_cat:{skill_release:'speed_lines',skill_impact:'claw_swipe',haste:'speed_lines',evade:'speed_lines',charge:'speed_lines'},
 beagle:{skill_impact:'shield_break',charge:'guard_sign',armor_break:'shield_break',mark:'guard_sign'},
 shiba:{haste:'speed_lines',buff:'growth_sign'},corgi:{guard:'guard_arc',taunt:'taunt_sign',skill_release:'guard_arc',charge:'speed_lines'},
 fennec:{skill_release:'voice_release',skill_projectile:'voice_orb',skill_impact:'voice_hit'},
 wolf:{skill_impact:'bite'},arctic_fox:{skill_release:'frost_release',zone:'frost_zone',skill_impact:'frost_hit',slow:'slow_sign'},
 husky:{haste:'speed_lines',skill_impact:'bite',mark:'hunt_mark',charge:'speed_lines'},duck:{skill_release:'water_release',skill_projectile:'water_orb',skill_impact:'water_hit'},
 penguin:{skill_release:'frost_release',skill_projectile:'snowball',skill_impact:'frost_hit',slow:'slow_sign'},
 crow:{healing_reduction:'wither_feather_sign',status:'wither_feather_sign'},
 rooster:{skill_release:'feather_fan',skill_projectile:'rooster_feather',skill_impact:'feather_hit'},
 owl:{cast_windup:'moon_charge',charge:'moon_charge',skill_release:'magic_release',skill_projectile:'moon_feather',skill_impact:'magic_hit'},
 parrot:{skill_release:'roar',skill_projectile:'sonic_drop',silence:'silence_sign',status:'silence_sign'},
 ostrich:{charge:'charge_sign',skill_impact:'blunt_hit'},red_crowned_crane:{skill_release:'roar',heal:'heal_ring',buff:'feather_blessing',aura:'feather_aura'},
 black_bear:{guard:'guard_arc',buff:'armor_sign'},panda:{shield:'bamboo_shield',buff:'growth_sign'},
 brown_bear:{skill_release:'guard_arc',shield:'earth_shield',guard:'guard_arc'},
 polar_bear:{skill_release:'frost_release',shield:'ice_shield',guard:'guard_arc',heal:'heal_ring'},
 mouse:{armor_break:'armor_break_sign',stack:'armor_break_sign'},
 squirrel:{skill_projectile:'acorn',skill_impact:'wood_hit'},chinchilla:{resist:'sand_guard',buff:'resist_sign'},
 capybara:{skill_release:'heal_cast',zone:'water_zone',heal:'water_heal',aura:'water_aura'},
 beaver:{skill_release:'guard_arc',shield:'wood_shield',guard:'anchor_sign'},
 rabbit:{skill_release:'leaf_release',heal:'grass_heal',buff:'grass_blessing',aura:'grass_aura'},
 lop_rabbit:{heal:'heal_ring',buff:'grass_blessing',mark:'grass_blessing',aura:'grass_aura'},goat:{skill_impact:'landing_dust',armor:'armor_sign',charge:'speed_lines'},
 zebra:{charge:'charge_sign',skill_impact:'landing_dust',mark:'charge_sign'},pig:{income:'coin_sign'},
 deer:{skill_release:'leaf_release',zone:'grass_zone',heal:'grass_heal'},
 alpaca:{reflect:'water_release',skill_projectile:'saliva',skill_impact:'water_hit',disarm:'disarm_sign'},
 sheep:{guard:'wool_guard',buff:'wool_guard'},cow:{skill_release:'heal_cast',heal:'milk_heal',buff:'milk_mark',mark:'milk_mark',aura:'milk_aura'},
 rhino:{skill_release:'speed_lines',skill_impact:'landing_dust',guard:'anchor_sign',charge:'speed_lines',slow:'slow_sign',disarm:'disarm_sign'},
 hippo:{skill_release:'ground_wave',skill_impact:'blunt_hit',slow:'slow_sign',guard:'guard_arc'},
 elephant:{skill_release:'ground_wave',skill_impact:'blunt_hit',slow:'slow_sign',shield:'earth_shield',disarm:'disarm_sign'},
 giraffe:{skill_release:'throw_release',skill_projectile:'seed_pod',skill_impact:'wood_hit'},
 gorilla:{skill_release:'palm_sweep',skill_impact:'blunt_hit',disarm:'disarm_sign'},
 macaque:{stack:'grapple_mark'},golden_monkey:{skill_release:'leaf_release',buff:'leaf_assist',skill_impact:'leaf_hit',heal:'heal_ring'},
 turtle:{guard:'shell_guard',armor:'armor_sign',buff:'shell_guard'},
 frog:{skill_release:'tongue_release',skill_projectile:'tongue_tip',skill_impact:'water_hit',slow:'slow_sign'},
 gecko:{shield:'leaf_shield',haste:'speed_lines',evade:'speed_lines'},
 crocodile:{skill_release:'wide_bite',skill_impact:'wide_bite',slow:'slow_sign'},
 otter:{shield:'wood_shield',skill_release:'guard_arc'},crab:{skill_release:'double_pincer',skill_impact:'hit_spark',disarm:'disarm_sign',slow:'slow_sign',armor:'armor_sign'},
 seal:{skill_release:'water_release',skill_projectile:'water_wave',skill_impact:'water_hit'},
 dolphin:{skill_release:'water_release',skill_projectile:'sonic_drop',heal:'water_heal',cleanse:'cleanse_sign'},
 manatee:{skill_release:'water_release',heal:'water_heal',mark:'tide_mark'},
 orca:{skill_release:'voice_release',skill_impact:'voice_hit',magic_break:'magic_break_sign'},
 blue_whale:{cast_windup:'sonic_charge',charge:'sonic_charge',skill_release:'voice_release',skill_impact:'tide_burst',zone:'tide_burst'},
 red_panda:{evade:'speed_lines',charge:'charge_sign',skill_impact:'claw_swipe',mark:'charge_sign'},
 raccoon:{charge:'charge_sign',skill_impact:'claw_swipe',weakness:'weakness_sign'},sloth:{heal:'heal_ring'},
 koala:{skill_release:'embrace_arc',disarm:'disarm_sign',slow:'slow_sign',shield:'leaf_shield',guard:'embrace_arc',weakness:'weakness_sign'},
 kangaroo:{skill_release:'guard_arc',heal:'heal_ring',guard:'guard_arc',charge:'speed_lines'},
 hedgehog:{reflect:'thorn_retort',thorn:'thorn_retort',skill_projectile:'quill',skill_impact:'hit_spark'},
 meerkat:{skill_release:'magic_release',skill_projectile:'sand_orb',skill_impact:'sand_hit'},
};
export function buildCatalog(root){
 const roster=JSON.parse(readFileSync(join(root,'data/roster/animal_passives.json')));
 const utilities=JSON.parse(readFileSync(join(root,'data/roster/animal_utilities.json')));
 const plan=JSON.parse(readFileSync(join(root,'tools/pixelfx/plan_data.json')));
 const animals={};
 for(const a of roster){
  if(!attacks[a.id]||!skills[a.id])throw new Error('Unmapped animal '+a.id);
  const row=plan.find(r=>r[0]===a.id),unit=readFileSync(join(root,'data/units',a.id+'.tres'),'utf8');
  const c=Object.fromEntries(eventFields.map(k=>[k,'']));
  [c.release,c.projectile,c.impact]=attacks[a.id];Object.assign(c,skills[a.id]);
  c.skill=c.skill_release || c.buff || c.shield || c.heal;
  c.attack_enabled=a.can_attack===true;c.attack_range=Number(unit.match(/^attack_range = (\d+)/m)?.[1]??1);
  c.damage_kind=a.can_attack?(a.uses_ability_power?'magic':'physical'):'none';
  c.projectile_style=a.id==='frog'?'tongue':'sprite';
  c.release_scale=1;c.projectile_scale=1;c.impact_scale=1;
  if(['gecko','turtle','chinchilla'].includes(a.id)){c.release_scale=.65;c.impact_scale=.7;}
  if(['lion','tiger','brown_bear','black_bear','rhino','hippo','elephant','gorilla'].includes(a.id)){c.release_scale=1.15;c.impact_scale=1.1;}
  if(['mouse','squirrel','rabbit','crow','parrot'].includes(a.id))c.projectile_scale=.9;
  if(a.id==='frog')c.tongue_color='#c98d9d';
  const bodyEcho={
   black_cat:{events:['movement'],style:'silhouette',opacity:.18,buff:'animal_black_cat'},
   red_panda:{events:['evade'],style:'outline',opacity:.24},
   gecko:{events:['escape'],style:'silhouette',opacity:.10,rearOffset:3},
  }[a.id];
  if(bodyEcho){
   c.body_afterimage=true;c.body_afterimage_events=bodyEcho.events;
   c.body_afterimage_style=bodyEcho.style;c.body_afterimage_opacity=bodyEcho.opacity;
   if(bodyEcho.buff)c.body_afterimage_buff=bodyEcho.buff;
   if(bodyEcho.rearOffset)c.body_afterimage_rear_offset=bodyEcho.rearOffset;
  }
  c.name=a.name;c.active_skill=a.active_skill?.name??'';
  c.gameplay_events=a.passives.map(p=>({name:p.name,kind:p.kind,description:p.description}));
  c.utility_events=(utilities.find(u=>u.id===a.id)?.traits??[]).map(p=>({name:p.name,kind:p.kind,mode:p.mode,description:p.description,location:'settlement'}));
  c.approved_attack=row[2];c.approved_skill=row[4];c.approved_sources=[...new Set([...row[3],...row[5]])];
  animals[a.id]=c;
 }
 return {version:1,source_plan:'tools/pixelfx/plan_data.json',gameplay_authority:['data/roster/animal_passives.json','data/roster/animal_utilities.json','data/units/*.tres'],manifest:'res://assets/effects/animal_combat/manifest.json',event_fields:eventFields,notes:'Visuals only. Emit at actual release/contact/status events. Loops require a lifetime token; pig income belongs to settlement. Body animations stay separate.',animals};
}
