extends SceneTree
## Use an isolated profile (APPDATA and LOCALAPPDATA under .blessing_qa/).
## This exercises save/load, language changes and the real blessing picker.

var svc
var stock
var shop
var player
var locale
var tx
var recruit
var saves
var rules
var eco
var nest
var popup
var picks={}
var failed=[]
var checks=0
func _initialize():
	run.call_deferred()
func expect(ok, label):
	checks += 1
	if ok: return
	if label in failed:return
	failed.append(label)
	printerr("FAIL ",label)
func reset(chapter=0):
	player.chapter_blessing_choices.clear()
	player.blessings.clear()
	player.current_units_info.clear()
	player.bench_items_info.clear()
	player.recruit_state.clear()
	player.event_progress.clear()
	player.hero_id="warrior"
	player.design_version="expedition_v0.3"
	player.run_finished=false
	player.hp=3
	player.gold=8
	player.free_rerolls=0
	player.level=[1,6,8][chapter]
	player.xp=0
	player.interest_floor=-1
	player.candidate_ids=rules.default_ids()
	if chapter:
		for i in ["orange_cat","lion","duck"]:
			player.current_units_info.append({"state":load("res://data/units/"+i+".tres").duplicate(),"party_id":i,"items":[],"pos":Vector2(320 + 64 * player.current_units_info.size(),640)})
func pick(id):
	var def=svc.get_definition(id)
	reset(def.chapter)
	svc.enter_chapter(def.chapter,picks[id])
	expect(svc.choose(def.chapter,id),"confirm "+id)
func save_cycle():
	var snapshot=saves.new()
	snapshot.capture_player()
	expect(snapshot.save_data("user://choice.tres")==OK,"saved choice")
	var saved=saves.load_data("user://choice.tres")
	expect(saved!=null,"loaded choice")
	reset()
	saved.restore_player()
func run():
	if "/.blessing_qa/" not in OS.get_user_data_dir().replace("\\","/"):
		push_error("Run with an isolated user data directory under .blessing_qa/.")
		quit(2)
		return
	svc=load("res://data/campaign/blessing_service.gd")
	stock=load("res://custom_nodes/recruit_inventory.gd")
	shop=load("res://custom_nodes/blessing_recruit.gd")
	player=root.get_node("PlayerStats")
	locale=root.get_node("GameLocale")
	rules=load("res://scenes/roster_selector/roster_rules.gd")
	tx=load("res://custom_nodes/adventure_event_transactions.gd")
	recruit=load("res://custom_nodes/recruit_service.gd")
	saves=load("res://data/save_game/save_game.gd")
	eco=load("res://custom_nodes/expedition_economy.gd")
	nest=load("res://custom_nodes/blessing_cultivation.gd")
	popup=load("res://scenes/arena/blessing_hover.gd")
	expect(locale.catalog_errors.size()==0,"locale "+str(locale.catalog_errors))
	for c in 3:
		reset(c)
		for seed_num in 200:
			player.chapter_blessing_choices.clear()
			var options=svc.enter_chapter(c,seed_num)
			expect(options.size()==3,"three choices")
			if c==0 and options[1].id=="starter_pair":
				var pair_id=player.chapter_blessing_choices["0"].pair_id
				var first=load("res://data/units/"+pair_id+".tres")
				expect(first.get_basic_attack_damage()>0 and first.gold_cost==1 and pair_id in player.candidate_ids,"one-slot attacker")
			var ids=[]
			for i in 3:
				var id=options[i].id
				if id not in picks: picks[id]=seed_num
				ids.append(id)
				expect(options[i].category==svc.LANES[c][i],"distinct lanes")
			var same=svc.enter_chapter(c,seed_num+1000)
			expect(same.map(func(d): return d.id)==ids,"stable draw")
		print("checked 200 draws act ",c+1)
	expect(picks.size()==svc.DEFINITIONS.size(),"all offered "+str(picks))
	print("seeds ",picks)
	for def in svc.DEFINITIONS:
		if def.id not in picks:continue
		pick(def.id)
		var c=def.chapter
		expect(not svc.choose(c,def.id),"reject duplicate "+def.id)
		expect(player.gold==8+def.get("gold",0) and player.free_rerolls==def.get("rolls",0),"grants "+def.id)
		expect(svc.is_chapter_ready(c),"ready "+def.id)
		if c==0:expect(player.level==1 and player.xp==0 and player.get_population_limit()==1,"level 1")
		locale.set_language("en")
		var full=svc.get_definition(def.id)
		for s in [full.name,full.description,full.duration,svc.LANE_NAMES[full.category]]:
			expect(locale.text(s)!=s,"translation "+s)
		locale.set_language("zh_CN")
		popup.plain_text(full)
		if c<2:
			svc.enter_chapter(c+1,16)
			expect(player.free_rerolls==0,"rolls expire")
	reset(1)
	player.hp=1
	player.level=10
	player.current_units_info.clear()
	player.blessings.append("lone_pioneer")
	for seed_num in 60:
		player.chapter_blessing_choices.clear()
		var draw=svc.enter_chapter(1,seed_num)
		expect(draw.map(func(d):return d.id)==["danger_bounty","extra_supplies","coordinated_rush"],"avoid dead options")
	reset()
	for j in 5:player.candidate_ids[j]="pig"
	for seed_num in 60:
		player.chapter_blessing_choices.clear()
		var draw=svc.enter_chapter(0,seed_num)
		expect(draw[1].id!="starter_pair","skip non-attacking pool")
	reset()
	for j in 5:player.candidate_ids[j]="duck"
	svc.enter_chapter(0,picks.starter_pair)
	expect(player.chapter_blessing_choices["0"].pair_id=="duck","allow magic basic attacks")
	reset()
	for j in 5:player.candidate_ids[j]="orange_cat"
	svc.enter_chapter(0,picks.starter_pair)
	expect(player.chapter_blessing_choices["0"].pair_id=="orange_cat","custom roster respected")
	player.recruit_state.owned_copies.orange_cat=44
	expect(not svc.choose(0,"starter_pair") and not svc.is_chapter_ready(0) and player.free_rerolls==0,"no stale grant")
	reset(1)
	player.restore_progression(9,56)
	for seed_num in 60:
		player.chapter_blessing_choices.clear()
		expect(svc.enter_chapter(1,seed_num)[1].id!="scar_journal","overcap XP")
	reset(2)
	player.current_units_info.clear()
	player.current_units_info.append({"state":load("res://data/units/rabbit.tres"),"party_id":"healer","items":[],"pos":Vector2(320,640)})
	for seed_num in 60:
		player.chapter_blessing_choices.clear()
		var draw=svc.enter_chapter(2,seed_num)
		expect(draw[1].id not in ["armor_rend","succession"] and draw[2].id!="last_stand","no impossible combat conditions")
	reset()
	var seeded=svc.enter_chapter(0,picks.starter_pair)
	var target_id=player.chapter_blessing_choices["0"].pair_id
	var title=seeded[1].description
	expect(load("res://data/units/"+target_id+".tres").name in title,"preview animal")
	save_cycle()
	expect(svc.enter_chapter(0,550)[1].description==title,"saved pair preview")
	expect(svc.choose(0,"starter_pair"),"choose pair after reload")
	expect(stock.owned(target_id)==2 and player.current_units_info.size()==2,"pair uses inventory")
	expect(player.current_units_info[0].pos!=player.current_units_info[1].pos and not tx.is_deployed(player.current_units_info[1]),"bench pair")
	save_cycle()
	expect(not svc.choose(0,"starter_pair") and stock.owned(target_id)==2 and player.free_rerolls==4 and player.current_units_info.size()==2,"no duplication restore")
	player.recruit_state.offers=[target_id,"","","",""]
	player.recruit_state.bought=[false,false,false,false,false]
	expect(recruit.purchase_offboard(0),"legal third")
	expect(stock.owned(target_id)==3 and player.current_units_info.size()==1 and player.current_units_info[0].state.tier==2,"merge star")
	pick("compound_interest")
	expect(eco.interest_for(80)==4 and eco.interest_for(30)==3,"compound cap")
	pick("light_purse")
	expect(svc.floor_bonus(13)==0,"no purse above 12")
	for n in 12:
		player.gold=12 if n<2 else 5
		var interest = 1 if n==1 else 0
		expect(eco.enter_floor(0,n)==interest+(2 if n<10 else 0),"purse checks pre-interest wallet and respects cap")
		expect(eco.enter_floor(0,n)==0,"purse duplicate")
	pick("woodland_cache")
	expect(svc.complete_battle("loss",false)==0,"cache defeat")
	for n in 6:
		expect(svc.complete_battle(str(n),true)==(20 if n==4 else 0),"cache payments")
		expect(svc.complete_battle(str(n),true)==0,"cache duplicate")
	expect(player.gold==28,"cache balance")
	pick("warm_nest")
	var plan=tx.plan_animals(["orange_cat"])
	tx.commit_animals(plan)
	var uid=tx.owned_units()[0].party_id
	expect(nest.begin_nest(uid) and stock.owned("orange_cat")==3,"nest holds copies")
	expect(nest.cancel_nest(uid) and nest.state().used==0 and stock.owned("orange_cat")==1,"nest refund")
	expect(nest.begin_nest(uid),"re-nest")
	for n in 3:
		nest.complete_room(str(n))
	nest.restore_ready()
	expect(player.current_units_info[0].state.tier==2 and nest.state().used==1,"nest star")
	pick("familiar_faces")
	player.current_units_info.append({"state":load("res://data/units/orange_cat.tres"),"party_id":"cat","items":[],"pos":Vector2(320,640)})
	var cat=player.current_units_info[0].state
	for n in 10:
		shop.enter_battle_node(str(n))
		for j in 3:
			var price=shop.purchase_price(cat)
			expect(price==(0 if n<9 and j<2 else 1),"discount limit")
			shop.purchased(cat,price)
	expect(player.chapter_blessing_choices._recruit.saved==18,"discount total")
	pick("scar_journal")
	expect(player.xp==8,"study instant")
	for n in 9:
		svc.complete_battle(str(n),false)
		svc.complete_battle(str(n),true)
	expect(player.xp==24,"study cap")
	pick("danger_bounty")
	for n in 4:
		expect(svc.elite_victory_bonus(1+n%2,str(n))==(8 if n<3 else 0),"bounty")
		expect(svc.elite_victory_bonus(1+n%2,str(n))==0,"bounty duplicate")
	pick("boundless_company")
	expect(player.get_population_limit()==9 and shop.effective_level()==8,"population")
	save_cycle()
	expect(player.get_population_limit()==9,"population restored")
	for language in ["zh_CN","en"]:
		locale.set_language(language)
		for c in 3:
			reset(c)
			var picker=load("res://scenes/blessing_picker/blessing_picker.tscn").instantiate()
			picker.configure(c,picks.starter_pair)
			root.add_child(picker)
			await process_frame
			var card=picker.cards.values()[0]
			for def in svc.DEFINITIONS:
				if def.chapter!=c:continue
				var view=svc.get_definition(def.id)
				card.get_node("Title").text=view.name
				card.get_node("Description").text=view.description
				await process_frame
				await process_frame
				for p in ["Title","Description","Plan"]:
					var l=card.get_node(p)
					expect(l.get_line_count()<=l.get_visible_line_count(),"fit "+language+" "+view.id+" "+p+" "+str(l.get_line_count())+" / "+str(l.get_visible_line_count()))
			picker.free()
	print("BLESSING_CHECKS ",checks," FAILURES ",failed.size())
	quit(0 if failed.is_empty() else 1)
