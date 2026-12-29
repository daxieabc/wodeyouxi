extends SceneTree
## Measure transitions in the real menu, roster and expedition. Only run in an isolated profile.
var rows: Array[Dictionary] = []
var tag := OS.get_environment("PERF_CASE")
var report: String
var started := 0
var rendered := false
var bad := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_user_data_dir().contains("transition_perf_20261214") or not tag.is_valid_identifier():
		quit(2)
		return
	report="res://artifacts/transition_perf_20261214/"+tag+".json"
	rendered = DisplayServer.get_name() != "headless"
	root.size=Vector2i(1280,720)
	if rendered: root.mode=Window.MODE_WINDOWED
	root.get_node("GameLocale").set_language("zh_CN")
	seed(21736)
	var profiles=load("res://custom_nodes/save_slots.gd")
	profiles.directory="user://transition_"+str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(profiles.directory)
	if profiles.create_profile(0,"切换测试")!=OK or profiles.select(0)!=OK:
		quit(1)
		return
	var hero=load("res://custom_nodes/hero_progression.gd")
	var config:ConfigFile=hero._read()
	config.set_value("onboarding","unlocked_heroes",["warrior","ranger","wizard","priest"])
	if hero._save(config)!=OK or hero.choose_journey_guide(false)!=OK:
		quit(1)
		return
	await _step("main",func(): change_scene_to_file("res://scenes/main/main.tscn"),true)
	for turn in 2:
		for pair in [["SaveSlots","SaveSlotsButton"],["AnimalCollection","MenuContainer/CollectionButton"],["Bestiary","MenuContainer/BestiaryButton"]]:
			await _step(pair[0],func(): current_scene.get_node(pair[1]).pressed.emit())
			var modal=current_scene.get_node_or_null(pair[0])
			if not modal: return _fail(pair[0])
			await _step(pair[0]+".close",func(): modal._close())
		await _step("settings",func(): current_scene.settings_button.pressed.emit(),true)
		if "--extended" in OS.get_cmdline_user_args():
			for tab in [1, 2, 0]:
				await _step("settings.tab_"+str(tab),func():current_scene.navigation[tab].pressed.emit())
				if current_scene._tab != tab:return _fail("tab")
		await _step("settings.back",func(): current_scene._back(),true)
		await _step("leaders",func(): current_scene.start_button.pressed.emit(),true)
		if not current_scene.has_node("RosterSelector") and not current_scene.has_method("set_current_character"): return _fail("leaders")
		for index in [1,2,3,0]:
			await _step("leader_"+str(index),func(): current_scene.cards[index].pressed.emit())
		await _step("roster",func(): current_scene.start_button.pressed.emit())
		var roster=current_scene.get_node_or_null("RosterSelector")
		if not roster:return _fail("roster")
		await _step("recommend",func(): roster.get_node("DefaultButton").pressed.emit())
		await _step("use_recommend",func(): roster.library_overlay.action.pressed.emit())
		if turn==0:
			await _step("roster.back",func(): roster._back())
			await _step("leaders.back",func(): current_scene._back(),true)
		else:
			if roster.start_button.disabled:return _fail("disabled")
			await _step("depart",func():roster.start_button.pressed.emit(),true,12)
	var run=current_scene
	if not is_instance_valid(run._blessing_layer):return _fail("no blessing")
	var picker=run._blessing_layer.get_child(0)
	await _step("blessing",func(): picker.cards.values()[0].pressed.emit())
	await _step("map",func():picker.confirm_button.pressed.emit(),false,10)
	if "--extended" in OS.get_cmdline_user_args():
		await _step("map.pause",func():run.map._open_menu())
		if not paused:return _fail("pause")
		await _step("map.settings",func():run.pause_menu.settings_button.pressed.emit())
		await _step("map.settings.back",func():run.pause_menu.settings_screen._back())
		await _step("map.unpause",func():run.pause_menu.back_to_game_button.pressed.emit())
		if paused:return _fail("unpause")
	if "--save-route" in OS.get_cmdline_user_args():
		await _step("map.save_and_quit",func():run._save_and_quit(),true)
		if current_scene.continue_button.disabled:return _fail("map.save")
		await _step("map.resume",func():current_scene.continue_button.pressed.emit(),true)
		run=current_scene
		if not run.map.visible: return _fail("map.resume")
	var combat=load("res://data/room/room.gd").Type.MONSTER
	for spot in run.map.rooms.get_children():
		if spot.available and spot.room.type==combat:
			var click:=InputEventAction.new()
			click.action=&"select"
			click.pressed=true
			await _step("arena",func():spot._on_input_event(root,click,0),false,14)
			break
	var arena=run._current_arena()
	if not is_instance_valid(arena) or not arena.visible:return _fail("arena")
	if "--extended" in OS.get_cmdline_user_args():
		var book=get_first_node_in_group("journey_handbook")
		await _step("handbook",func():book.get_parent().help_button.pressed.emit())
		if not book.is_open:return _fail("handbook")
		for page in range(1,book.TOPICS.size()):
			await _step("handbook."+str(page),func():book.next_button.pressed.emit())
			if book.current_page!=page:return _fail("handbook page")
		await _step("handbook.close",func():book.close_button.pressed.emit())
		if paused:return _fail("handbook close")
	var tile: Vector2i=arena.arena_unit_grid.get_first_empty_tile()
	var pos:Vector2=arena.game_area.get_global_from_tile(tile)-arena.HALF_CELL_SIZE
	await _step("deploy",func():arena.unit_spawner.spawn_player_unit(load("res://data/units/orange_cat.tres").duplicate(),pos))
	if "--save-route" in OS.get_cmdline_user_args():
		await _step("battle.save_and_quit",func():run._save_and_quit(),true)
		if current_scene.continue_button.disabled:return _fail("battle.save")
		await _step("battle.resume",func():current_scene.continue_button.pressed.emit(),true,14)
		run=current_scene
		arena=run._current_arena()
		if not is_instance_valid(arena) or not arena.visible:return _fail("battle.resume")
	var button=arena.get_node("UI/StartBattleButton")
	if not button.can_start_battle():return _fail("battle")
	await _step("combat",func():button.pressed.emit(),false,18)
	print("FLOW FINISHED ",tag," ",rows.size())
	quit(0 if not bad else 1)

func _fail(label:String) -> void:
	bad=true
	push_error("Transition failed: "+label)
	quit(1)

func _step(label:String, action:Callable, switched:=false, samples:=4) -> void:
	await process_frame
	started=Time.get_ticks_usec()
	action.call()
	var init:=Time.get_ticks_usec()-started
	if switched:
		for i in 180:
			if current_scene!=null:break
			await process_frame
		if not current_scene:
			_fail(label)
			return
	var ready:=Time.get_ticks_usec()-started
	if rendered:await RenderingServer.frame_post_draw
	else:await process_frame
	var first:=Time.get_ticks_usec()-started
	var prev:=Time.get_ticks_usec()
	var peak:=0
	for i in samples:
		await process_frame
		var now:=Time.get_ticks_usec()
		peak=maxi(now-prev,peak)
		prev=now
	var row:={"screen":label,"sync_ms":init/1000.0,"ready_ms":ready/1000.0,"first_ms":first/1000.0,"tail_ms":peak/1000.0,"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),"memory_mb":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,"vram_mb":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576.0}
	rows.append(row)
	print("FLOW ",label," %.1f / %.1f / %.1f / %.1f ms %.0f MiB"%[row.sync_ms,row.ready_ms,row.first_ms,row.tail_ms,row.memory_mb])
	var file:=FileAccess.open(report,FileAccess.WRITE)
	file.store_string(JSON.stringify({"rendered":rendered,"steps":rows},"  "))
	file.close()
