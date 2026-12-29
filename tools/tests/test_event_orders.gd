extends SceneTree
## Run headless with APPDATA and LOCALAPPDATA isolated under .orders_check/.

class Piece extends Node:
	var stats
	var effects := self
	var item_handler := self
	var equipped_items: Array = []
	var buffs := {}
	func add_modifier(kind, amount, relative, key):
		buffs[key]=[kind,amount,relative]

var passed := 0
var failed := []

func _initialize() -> void:
	verify.call_deferred()

func piece(id, tile, tier=1, wear=false):
	var a := Piece.new()
	a.stats = load("res://data/units/%s.tres"%id).duplicate()
	a.stats.tier=tier
	a.set_meta("party_id", id)
	a.set_meta("deployment_tile",tile)
	if wear: a.equipped_items.append(load("res://custom_nodes/adventure_event_items.gd").create("event_harvest_acorn"))
	return a

func check(ok, label):
	if not ok:
		failed.append(label)
		push_error(label)
	else: passed+=1

func verify():
	var runtime = load("res://custom_nodes/adventure_event_runtime.gd")
	var player = root.get_node("PlayerStats")
	if not OS.get_user_data_dir().replace("\\","/").contains("/.orders_check/"):
		push_error("Run with an isolated user data directory under .orders_check/.")
		quit(2)
		return
	var room_script=load("res://data/room/room.gd")
	var room=room_script.new()
	room.type=room_script.Type.MONSTER
	player.event_progress={"quests":[],"effects":[]}
	for id in runtime.CONTRACTS: player.event_progress.quests.append(runtime.contract(id))
	for id in runtime.ORDERS: player.event_progress.effects.append(runtime.order(id))
	var p=[piece("orange_cat",Vector2i(1,3),2,true),piece("calico_cat",Vector2i(2,3),3,true),piece("beagle",Vector2i(6,3)),piece("shiba",Vector2i(1,5))]
	var act=runtime.begin_battle(room,p,[],"one")
	check(act.checks.line and act.checks.stars and act.checks.families and act.checks.kit and not act.checks.spread, "contracts at opening")
	check(act.targets.front.size()==3 and act.targets.back.size()==1, "rows")
	check(act.targets.solo.size()==2 and act.targets.close.size()==2, "touch")
	check(act.targets.kinship.size()==4 and act.targets.equipped.size()==2, "kind and items")
	check(p[0].buffs.event_front_armor[1]==8 and p[0].buffs.event_equipped[1]==0.12 and not p[0].buffs.has("event_back"), "front modifiers")
	check(p[3].buffs.event_solo_power[1]==15 and p[3].buffs.event_back[1]==0.15 and not p[3].buffs.has("event_equipped"), "back modifiers")
	p[1].set_meta("deployment_tile",Vector2i(5,5))
	p[1].equipped_items.clear()
	check(runtime.begin_battle(room,p,[],"one").checks.kit, "opening locked")
	var saved = load("res://data/save_game/save_game.gd").new()
	saved.capture_player()
	check(saved.event_progress == player.event_progress, "saved contract progress")
	var result=runtime.finish_battle(room,false,"one")
	check(result.ready.size()==4 and result.gold==0 and runtime.pending_options().size()==4,"loss and rewards")
	check(runtime.finish_battle(room,true,"one").is_empty() and player.event_progress.effects[0].remaining==2,"settlement duplicate")
	check(runtime.begin_battle(room,p,[],"one").is_empty(), "opening repeated")
	check(room.event_state.contract_note == result.contract_note, "room retains contract result")
	room.event_state.dummy={"seconds":15}
	runtime.begin_battle(room,p,[],"practice")
	check(runtime.finish_battle(room,true,"practice").is_empty() and player.event_progress.effects[0].remaining==2, "practice skipped")
	room.event_state.erase("dummy")
	room.chapter_index=1
	room.type=room_script.Type.BOSS
	runtime.begin_battle(room,p,[],"boss")
	var boss=runtime.finish_battle(room,true,"boss")
	check(boss.ready.size()==1 and boss.gold==1 and player.event_progress.effects[0].remaining==1,"spread across chapters")
	player.event_progress.quests=[runtime.contract("stars")]
	room.battle_retry_count+=1
	runtime.begin_battle(room,[p[3]],[],"")
	runtime.finish_battle(room,false,"")
	check(player.event_progress.effects.is_empty() and player.event_progress.quests[0].remaining==1,"order expiry")
	room.battle_retry_count+=1
	runtime.begin_battle(room,[p[3]],[],"")
	check(runtime.finish_battle(room,false,"").expired.size()==1 and runtime.pending_options().is_empty() and runtime.status_summary().is_empty(),"quest expiry")
	player.event_progress={"quests":[runtime.contract("spread")],"effects":[runtime.order("back")]}
	var grid = load("res://custom_nodes/unit_grid.gd").new()
	for a in p: grid.units[a.get_meta("deployment_tile")]=a
	var report=runtime.status_summary(grid)
	check(report.size()==2 and report[0].contains("已满足") and report[1].contains("2只受益"),"live grid preview")
	grid.free()
	var hud = load("res://scenes/map/map_hud.gd").new()
	root.add_child(hud)
	check(hud._journey_note.visible and not hud.event_rewards_button.visible,"map preview")
	player.event_progress.quests[0].ready=true
	hud.update_stats()
	check(not hud._journey_note.visible and hud.event_rewards_button.visible,"map claim")
	hud.free()
	var arena=load("res://scenes/arena/arena.tscn").instantiate()
	root.add_child(arena)
	arena.loot_room=room
	arena.unit_spawner.game_state.current_phase=0
	arena.battle_header._update_event_rewards()
	await process_frame
	await process_frame
	check(arena.battle_header._journey_note.visible and arena.battle_header.event_rewards_button.visible,"battle preview")
	print("status pos=",arena.battle_header._journey_note.get_rect()," ready=",arena.battle_header.event_rewards_button.get_rect())
	arena.queue_free()
	await process_frame
	for a in p: a.free()
	check(load("res://scenes/arena/battle_header.gd").can_instantiate(),"header")
	check(load("res://scenes/map/map_hud.gd").can_instantiate(),"map")
	check(load("res://custom_nodes/battle_handler.gd").can_instantiate(),"handler")
	print("ORDERS_QA passed=",passed," failures=",failed)
	quit(0 if failed.is_empty() else 1)
