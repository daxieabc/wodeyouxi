extends SceneTree
## Formal menu → leader → roster → map → arena; all player data is isolated.
const OUT := "res://artifacts/animal_combat_animation_20261102/formal"
const BODY_STATUS := preload("res://components/combat_body_status.gd")
var failures: Array[String] = []
var seen := {}
var captured := {}
var visual := false
var animal := "calico_cat"
var capture_dir := OUT
var skill_trace: Array[Dictionary] = []
var ranged_contacts: Array[Dictionary] = []
var capture_images := {}
var baseline := false
var requested_tier := 1
var owl_casts := {}
var owl_samples := {}
var owl_body_events: Array[Dictionary] = []
var owl_actor_ref: WeakRef
var owl_fx_script: Script
var rooster_casts := {}
var rooster_projectiles := {}
var rooster_body_events: Array[Dictionary] = []
var rooster_actor_ref: WeakRef
var rooster_fx_script: Script
var rooster_monitoring := false
var rooster_impact_observer: Callable

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	visual = "--capture-fx" in OS.get_cmdline_user_args()
	baseline = "--baseline" in OS.get_cmdline_user_args()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--animal="):
			animal = argument.trim_prefix("--animal=")
		if argument.begins_with("--tier="):
			requested_tier = argument.trim_prefix("--tier=").to_int()
	_check(animal in ["rooster", "owl", "seal", "dolphin", "orange_cat", "calico_cat", "black_cat", "lion", "tiger", "snow_leopard", "duck", "penguin", "ostrich", "brown_bear", "polar_bear", "rhino", "hippo", "elephant", "giraffe", "gorilla", "macaque", "golden_monkey", "turtle", "frog", "gecko", "crocodile", "otter", "manatee", "orca", "blue_whale", "red_panda", "raccoon", "sloth", "koala", "crab", "kangaroo", "hedgehog", "meerkat", "chinchilla", "mouse", "capybara", "beaver", "rabbit", "lop_rabbit", "goat", "zebra", "squirrel"], "a current animal")
	_check(requested_tier in [1,2,3] and (animal in ["owl", "rooster"] or requested_tier == 1), "tier selection is 1/2/3 for owl and rooster; other animals retain existing tier1 behavior")
	_check(not baseline or animal == "red_panda", "baseline is only current red-panda native-effect preparation")
	_check(OS.get_user_data_dir().contains("animal_combat_animation_20261102"), "isolated data directory")
	if not failures.is_empty():
		_finish()
		return
	if visual:
		capture_dir = OUT.path_join(animal + ("_tier%d" % requested_tier if animal in ["owl", "rooster"] else "") + ("_baseline" if baseline else ""))
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(capture_dir))
	var settings = root.get_node("GameSettings")
	settings.values["reduce_motion"] = false
	root.size = Vector2i(1280,800)
	if visual: root.mode = Window.MODE_WINDOWED
	var slots = load("res://custom_nodes/save_slots.gd")
	slots.directory = "user://pixelfx_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(slots.directory)
	_check(slots.create_profile(0,"特效检查") == OK, "create QA profile")
	_check(slots.select(0) == OK, "select QA profile")
	Engine.max_fps = 60
	load("res://custom_nodes/hero_progression.gd").choose_journey_guide(false)
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	current_scene.start_button.pressed.emit()
	await scene_changed
	current_scene.start_button.pressed.emit()
	await process_frame
	var roster = current_scene.get_node("RosterSelector")
	_check(not roster.start_button.disabled, "formal roster can start")
	if not failures.is_empty():
		_finish()
		return
	roster.start_button.pressed.emit()
	await scene_changed
	await create_timer(.8).timeout
	var run = current_scene
	_check(run.map.visible, "formal map opened")
	if run.has_node("ChapterBlessing"):
		var picker = run.get_node("ChapterBlessing").get_child(0)
		picker.select_blessing(picker.offers[0].id)
		picker.confirm_button.pressed.emit()
		await process_frame
	var room_script = load("res://data/room/room.gd")
	var selected_room: Node = null
	for room in run.map.rooms.get_children():
		if room.available and room.room.type == room_script.Type.MONSTER:
			selected_room = room
			break
	_check(selected_room != null, "available formal combat room")
	if not selected_room:
		_finish()
		return
	var click := InputEventAction.new()
	click.action = &"select"
	click.pressed = true
	selected_room._on_input_event(root,click,0)
	await create_timer(.8).timeout
	var arena = run._current_arena()
	Engine.max_fps = 60
	_check(arena != null, "formal arena opened")
	if not arena:
		_finish()
		return
	# Supply one fixed QA animal through the existing spawner, inside this real room.
	var stats = load("res://data/units/" + animal + ".tres").duplicate()
	if animal in ["owl", "rooster"]:
		stats.tier = requested_tier
		var owl_health: Array[int] = [3000,3000,3000]
		stats.max_health = owl_health
		# Retain each species native AD/AP, mana, projectile, skill and idle geometry.
	else:
		stats.max_health.assign([3000,3000,3000])
		stats.attack_damage.assign([8,8,8])
	if animal in ["dolphin", "crab", "rhino", "hippo", "elephant", "giraffe", "gorilla", "golden_monkey", "manatee", "orca", "blue_whale", "kangaroo", "meerkat", "capybara", "beaver", "rabbit", "lop_rabbit"]: stats.starting_mana = 0
	var tile = arena.arena_unit_grid.get_first_empty_tile()
	var player = arena.unit_spawner.spawn_player_unit(stats,arena.game_area.get_global_from_tile(tile)-arena.HALF_CELL_SIZE)
	_check(player != null, "reviewed animal deployed on normal board")
	await process_frame
	if animal in ["dolphin", "golden_monkey", "otter", "manatee", "kangaroo", "capybara", "beaver", "rabbit", "lop_rabbit"]:
		# Real support partners are required for this support skill to be legal.
		for partner_id in (["mouse", "squirrel"] if animal == "golden_monkey" else (["goat", "squirrel"] if animal in ["manatee", "capybara", "dolphin"] else ["goat"])):
			var partner_stats = load("res://data/units/"+partner_id+".tres").duplicate()
			partner_stats.max_health.assign([4000,4000,4000] if animal=="beaver" else [3000,3000,3000])
			partner_stats.attack_damage.assign([8,8,8])
			var partner_tile = arena.arena_unit_grid.get_first_empty_tile()
			var partner = arena.unit_spawner.spawn_player_unit(partner_stats,arena.game_area.get_global_from_tile(partner_tile)-arena.HALF_CELL_SIZE)
			_check(partner != null, "support partner deployed through formal spawner")
			await process_frame
		# This isolated new profile starts below a three-animal formation cap.
		# Buy real experience through the existing shop, preserving start guards.
		var needed: int = arena.arena_unit_grid.get_all_units().size()
		var xp_button: Button = arena.card_shop.get_node("VBoxContainer/Actions/XPButton")
		var qa_stats: Node = root.get_node("PlayerStats")
		qa_stats.gold += 100
		for purchase in 20:
			if qa_stats.get_population_limit() >= needed: break
			_check(not xp_button.disabled, "formal experience purchase available")
			if xp_button.disabled: break
			xp_button.pressed.emit()
			await process_frame
		_check(qa_stats.get_population_limit() >= needed, "formal upgrades support legal three-animal team")
		_check(arena.get_node("UI/StartBattleButton").can_start_battle(), "formal support formation can start without bypass")
	if animal == "otter": node_added.connect(_observe_otter_opening)
	arena.get_node("UI/StartBattleButton").pressed.emit()
	await create_timer(.6).timeout
	if animal == "otter": node_added.disconnect(_observe_otter_opening)
	var actors := get_nodes_in_group("player_units")
	_check(not actors.is_empty(), "formal combat started")
	if actors.is_empty():
		_finish()
		return
	for foe in get_nodes_in_group("enemy_units"):
		if animal in ["owl", "rooster"]:
			var owl_foe_health: Array[int] = [3000,3000,3000]
			foe.stats.max_health = owl_foe_health
		else:
			foe.stats.max_health.assign([3000,3000,3000])
		foe.stats.health = 3000
	var cat = actors[0]
	for actor in actors:
		if actor.stats.get_unit_id() == animal: cat = actor
	if animal in ["rooster", "owl", "seal", "dolphin", "black_cat", "snow_leopard", "giraffe", "gorilla", "macaque", "golden_monkey", "turtle", "frog", "gecko", "crocodile", "otter", "manatee", "orca", "blue_whale", "red_panda", "raccoon", "sloth", "koala", "crab", "kangaroo", "hedgehog", "meerkat", "chinchilla", "mouse", "capybara", "beaver", "rabbit", "lop_rabbit", "goat", "zebra", "squirrel"]:
		for foe in get_nodes_in_group("enemy_units"):
			foe.hurt_box.hurt.connect(func(damage: float, source: Dictionary):
				var reference = source.get("actor") as WeakRef
				if reference and reference.get_ref() == cat and source.get("normal_attack", false):
					ranged_contacts.append({"recipient":foe.get_instance_id(), "at":Time.get_ticks_msec(), "damage":damage, "source":cat.get_instance_id()})
			)
	if not baseline:
		_check(cat.skin.sprite_frames.get_frame_count(&"attack_down") in [8,16], "AI uses the current reviewed attack frames")
		var attack_texture = cat.skin.sprite_frames.get_frame_texture(&"attack_down", 4)
		_check(attack_texture is AtlasTexture and attack_texture.atlas.resource_path.get_file().begins_with("attack_"), "AI impact uses current artwork")
		if animal == "mouse":
			_check(attack_texture.atlas.resource_path == "res://assets/animals/mouse/attack_8f_contour.png", "formal mouse uses its current combat attack atlas")
		elif animal in ["rooster", "owl", "seal", "dolphin", "red_panda", "raccoon", "sloth", "koala", "crab", "kangaroo", "hedgehog", "meerkat", "chinchilla", "capybara", "beaver", "rabbit", "lop_rabbit", "goat", "zebra", "squirrel"]:
			_check(attack_texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"), "formal animal uses the newly reviewed atlas")
	if animal in ["rooster", "owl", "seal", "dolphin", "black_cat", "snow_leopard", "rhino", "hippo", "elephant", "giraffe", "gorilla", "golden_monkey", "turtle", "frog", "gecko", "crocodile", "otter", "manatee", "orca", "blue_whale", "red_panda", "raccoon", "sloth", "koala", "crab", "kangaroo", "hedgehog", "meerkat", "chinchilla", "mouse", "capybara", "beaver", "rabbit", "lop_rabbit", "goat", "zebra", "squirrel"]:
		cat.get_animal_passives().visual_event_emitted.connect(func(owner: Node, event: String, context: Dictionary):
			if owner != cat: return
			var target = context.get("target")
			if event == "status" and is_instance_valid(target):
				var key: String = str(context.get("key", ""))
				var mask := 0
				if animal in ["mouse", "snow_leopard"] and key == "armor_break": mask = BODY_STATUS.ARMOR
				if animal == "orca" and key == "magic_break": mask = BODY_STATUS.MAGIC
				if mask != 0:
					var material := target.skin.material as ShaderMaterial
					var status: int = target.skin.combat_body_status
					_check((status & mask) != 0 and material != null and int(material.get_shader_parameter("body_status_mask")) == status,
						"the actual victim's shader updates before the combat status event")
					seen[animal + "_status_target"] = target.get_instance_id()
					if animal == "mouse": seen["mouse_armor_bound"] = target.effects.debuffs.has("animal_mouse")
					if animal == "orca": seen["orca_break_visual"] = (status & mask) != 0
					skill_trace.append({"event":"body_shader", "key":key, "recipient":target.get_instance_id(), "mask":status, "frame":cat.skin.frame})
			if animal == "owl": _observe_owl_service(cat, event, context)
			if animal == "rooster": _observe_rooster_service(cat, event, context)
			if animal=="black_cat":
				if event=="cast_start":seen["black_cast_origin"]=cat.get_battle_center()
				if event=="skill_hit":
					_check(cat.skin.frame==4 and cat.skin.current_action==&"cast","real pursuit landing retains reviewed pose")
					_check(cat.get_battle_center().distance_to(target.get_battle_center())<=100.1,"native pursuit lands within100px")
					seen["black_landing_travel"]=cat.get_battle_center().distance_to(seen.get("black_cast_origin",cat.get_battle_center()))
					seen["black_landing_target"]=target.get_instance_id()
				if event=="status" and context.get("key","")=="haste":
					_check(target==cat and cat.effects.buffs.has("animal_black_cat"),"real kill owns native self haste")
					seen["black_kill_haste"]=true
			if animal=="snow_leopard":
				if event=="cast_start":seen["snow_cast_origin"]=cat.get_battle_center()
				if event=="skill_hit":
					_check(cat.skin.frame==4 and cat.skin.current_action==&"cast","real landing retains reviewed pounce pose")
					_check(cat.get_battle_center().distance_to(target.get_battle_center())<=100.1,"landing occurs in native reach")
					seen["snow_landing_travel"]=cat.get_battle_center().distance_to(seen.get("snow_cast_origin",cat.get_battle_center()))
					seen["snow_landing_target"]=target.get_instance_id()
					_space_snow_followup(cat,target)
				if event=="status" and context.get("key","")=="armor_break":
					_check(cat.skin.current_action==&"attack" and cat.skin.frame==4,"break follows actual ordinary contact")
					_check(target.get_instance_id()==int(seen.get("snow_landing_target",0)) and target.effects.debuffs.has("animal_snow"),"break belongs to native landing target")
					seen["snow_actual_break"]=true
			if animal=="seal":
				var cast_key: String=str(context.get("cast_id",0))
				var casts: Dictionary=seen.get("seal_cast_receipts",{})
				if event=="cast_start":
					_check(cat.stats.mana==0 and cat.effects.cast_locked,"seal native AI spends70mana and locks cast")
					seen["seal_ai_cast"]=true
				if event=="cast_resolve" and is_instance_valid(target):
					_check(int(context.get("cast_id",0))>0,"seal release carries a real service cast id")
					_check(cat.skin.current_action==&"cast" and cat.skin.frame==4,"seal native wave release uses reviewed frame4")
					var origin: Vector2=cat.get_battle_center()
					var axis: Vector2=origin.direction_to(target.get_battle_center())
					_check(not axis.is_zero_approx(),"seal wave has a real aim axis")
					casts[cast_key]={"origin":origin,"axis":axis,"hits":[],"links":0}
				if event=="skill_hit" and is_instance_valid(target):
					_check(casts.has(cast_key),"seal accepted skill hit follows its native release")
					if casts.has(cast_key):
						var receipt: Dictionary=casts[cast_key]
						var delta: Vector2=target.get_battle_center()-Vector2(receipt.origin)
						var axis: Vector2=receipt.axis
						var accepted: int=int(context.get("effective",0))+int(context.get("shield_damage",0))
						_check(cat.skin.current_action==&"cast" and cat.skin.frame==4 and accepted>0 and context.get("damage_kind","")=="magic","seal real magic packet is accepted at release4")
						_check(target.stats.team!=cat.stats.team and delta.length()<=256.1 and delta.dot(axis)>=-.1 and absf(delta.cross(axis))<=30.1+target.stats.get_body_radius(),"seal victim belongs to actual forward256 line corridor")
						_check(not receipt.hits.any(func(hit):return hit.recipient==target.get_instance_id()) and receipt.hits.size()<3,"seal native penetration visits at most3 distinct recipients")
						receipt.hits.append({"recipient":target.get_instance_id(),"point":target.get_battle_center(),"projected":maxf(0.0,delta.dot(axis)),"effective":int(context.get("effective",0)),"shield_damage":int(context.get("shield_damage",0))})
						var recipients: Array=seen.get("seal_skill_recipients",[])
						if target.get_instance_id() not in recipients: recipients.append(target.get_instance_id())
						seen["seal_skill_recipients"]=recipients
				if event=="skill_link":
					_check(casts.has(cast_key),"seal path belongs to a real native cast")
					if casts.has(cast_key):
						var receipt: Dictionary=casts[cast_key]
						var furthest: float=-1.0
						var furthest_id: int=0
						for hit in receipt.hits:
							if float(hit.projected)>furthest:
								furthest=float(hit.projected)
								furthest_id=int(hit.recipient)
						var expected_end: Vector2=Vector2(receipt.origin)+Vector2(receipt.axis)*furthest
						_check(furthest>=0.0 and is_instance_valid(target) and target.get_instance_id()==furthest_id,"seal wave service target is the furthest accepted recipient")
						_check(Vector2(context.from).distance_to(receipt.origin)<.1 and Vector2(context.to).distance_to(expected_end)<.1,"seal single straight wave ends at furthest accepted projection, not an off-axis body center")
						receipt.links+=1
						_check(receipt.links==1,"seal emits one wave snapshot per resolved cast")
						var paths: Array=seen.get("seal_wave_paths",[])
						paths.append({"cast_id":cast_key,"from":context.from,"to":context.to,"at":Time.get_ticks_msec()})
						seen["seal_wave_paths"]=paths
				seen["seal_cast_receipts"]=casts
			if animal=="dolphin":
				if event=="cast_start":
					_check(cat.stats.mana==0 and cat.effects.cast_locked,"formal AI spends mana and locks actual native cast")
					seen["dolphin_ai_cast"]=true
				if event=="cast_resolve":
					_check(cat.skin.current_action==&"cast" and cat.skin.frame==4,"native healing release uses reviewed frame4")
					seen["dolphin_last_benefit"]=cat.get_battle_center()
				if event=="heal" and is_instance_valid(target):
					_check(int(context.get("effective",0))>0 and int(context.get("cast_id",0))>0,"healing receipt is an accepted native cast benefit")
					var patients: Array=seen.get("dolphin_healed_recipients",[])
					if target.get_instance_id() not in patients: patients.append(target.get_instance_id())
					seen["dolphin_healed_recipients"]=patients
					var by_cast: Dictionary=seen.get("dolphin_heal_casts",{})
					var cast_key: String=str(context.get("cast_id",0))
					var this_cast: Array=by_cast.get(cast_key,[])
					if target.get_instance_id() not in this_cast: this_cast.append(target.get_instance_id())
					by_cast[cast_key]=this_cast
					seen["dolphin_heal_casts"]=by_cast
				if event=="cleanse" and is_instance_valid(target):
					var cleaned: Array=seen.get("dolphin_cleaned_recipients",[])
					if target.get_instance_id() not in cleaned: cleaned.append(target.get_instance_id())
					seen["dolphin_cleaned_recipients"]=cleaned
					for key in ["enemy_seal","enemy_slow","enemy_sunder","enemy_blight"]:
						_check(not target.effects.debuffs.has(key),"native dolphin removes "+key)
					if target.get_instance_id()==int(seen.get("dolphin_cleanse_patient",0)): seen["dolphin_actual_cleanse"]=true
				if event=="skill_link" and is_instance_valid(target):
					_check(Vector2(context.from).distance_to(seen.get("dolphin_last_benefit",cat.get_battle_center()))<.1 and Vector2(context.to).distance_to(target.get_battle_center())<.1,"native healing snapshot joins real consecutive benefit positions")
					seen["dolphin_last_benefit"]=target.get_battle_center()
					seen["dolphin_actual_link"]=true
			if animal=="squirrel" and event=="skill_link":
				var state: Dictionary=cat.get_animal_passives()._state(cat)
				var first=instance_from_id(int(state.last_target))
				_check(int(state.hits)%4==0 and is_instance_valid(first) and first!=target,"actual fourth normal contact chooses another recipient")
				if is_instance_valid(first):
					_check(Vector2(context.from).distance_to(first.get_battle_center())<.1 and Vector2(context.to).distance_to(target.get_battle_center())<.1,"bounce uses actual first and second recipient positions")
					_check(first.get_battle_center().distance_to(target.get_battle_center())<=128.1,"native secondary radius respected")
					seen["squirrel_bounce_origin"]=true
					skill_trace.append({"event":"squirrel_bounce_geometry","primary":first.get_instance_id(),"secondary":target.get_instance_id(),"from":str(context.from),"to":str(context.to),"accepted_normal_hits":state.hits})
			if animal=="zebra" and event=="passive_hit":
				_check(cat.skin.frame==4 and cat.skin.current_action==&"attack","zebra native empowered contact uses current body frame4")
				_check(not cat.get_animal_passives()._state(cat).used.get("run_ready",true),"accepted hit consumes native distance reserve")
				seen["zebra_charge_consumed"]=true
			if animal == "goat":
				if event=="passive_hit":
					seen["goat_pre_push"]=target.get_battle_center()
					_check(cat.skin.frame==4 and cat.skin.current_action==&"attack","native strengthened contact uses current frame4")
				if event=="movement":
					_check(seen.has("goat_pre_push") and is_equal_approx(seen["goat_pre_push"].distance_to(target.get_battle_center()),30.0),"formal native navigation moves enemy30px before effect")
					seen["goat_actual_push"]=true
			skill_trace.append({"event":event,"key":str(context.get("key","")),"stacks":int(context.get("stacks",0)),"recipient":target.get_instance_id() if is_instance_valid(target) else 0,"frame":cat.skin.frame,"action":str(cat.skin.current_action),"playing":cat.skin.is_playing(),"actor":str(cat.get_battle_center()),"target":str(target.get_battle_center()) if is_instance_valid(target) and target.has_method("get_battle_center") else "","distance":cat.get_battle_center().distance_to(target.get_battle_center()) if is_instance_valid(target) and target.has_method("get_battle_center") else -1})
		)
	var fx = load("res://components/pixel_combat_fx.gd")
	for index in 8:
		var effect: Node2D = fx.emit_on(cat,"claw",cat.get_battle_center(),Vector2.from_angle(index*PI/4.0))
		_check(effect != null and effect.layers[0].animation == fx.DIRECTIONS[index], "baked pixel direction %d" % index)
		if not is_instance_valid(effect): continue
		var expected_scale := clampf(float(fx.catalog_for(cat).get("release_scale", 1.0)), 0.25, 3.0)
		_check(is_zero_approx(effect.global_rotation), "baked direction without runtime rotation")
		_check(is_equal_approx(effect.scale.x, effect.scale.y) and effect.scale.x <= expected_scale + 0.001,
			"directional release scales uniformly within the catalog ceiling")
		effect.queue_free()
	await process_frame
	var before_health = cat.stats.health
	var fx_only = fx.emit_on(cat,"hit",cat.get_battle_center())
	_check(cat.stats.health == before_health, "visual alone cannot damage actor")
	fx_only.queue_free()
	settings.values["reduce_motion"] = true
	_check(fx.emit_on(cat,"claw",cat.get_battle_center()) == null, "reduced motion disables new effects")
	settings.values["reduce_motion"] = false
	cat.stats.health -= 100
	var heal_before = cat.stats.health
	var restored: int = cat.heal(20)
	_check(cat.stats.health-heal_before == restored and restored > 0, "healing keeps combat result")
	cat.heal(1)
	var rings := 0
	for child in cat.get_children():
		if child.get_script() == fx and child.kind == "heal":
			rings += 1
			if child.effect_key in ["heal_ring", "water_heal", "grass_heal"]:
				_check(child.layers.size() == 1 and child.layers[0].z_index < cat.skin.z_index, "catalog healing ring stays on ground behind animal")
			else:
				_check(child.layers.size() == 2 and child.layers[0].z_index < cat.skin.z_index and child.layers[1].z_index > cat.skin.z_index, "legacy healing overlay wraps behind and in front")
	_check(rings == 1, "repeated heal ticks do not stack rings")
	if animal == "rhino":
		# A nearby target is hit immediately, so deliberately provide real travel
		# room on the formal board before allowing normal AI to spend full mana.
		_check(_space_rhino_charge(cat), "formal board has a legal charge approach")
		cat.stats.mana = cat.stats.max_mana
	if animal == "golden_monkey":
		for partner in actors:
			if partner != cat and not partner.stats.is_melee(): partner.stats.health -= 100
	if animal in ["hippo", "elephant", "giraffe", "gorilla", "golden_monkey"]: cat.stats.mana = cat.stats.max_mana
	if animal=="zebra":
		_check(_space_zebra_approach(cat),"formal board has a legal80px chase approach")
		seen["zebra_last_position"]=cat.get_battle_center()
		seen["zebra_observed_travel"]=0.0
	if animal == "owl":
		_check(_space_owl_shot(cat), "formal board has legal spacing for visible native projectile travel")
		_prepare_owl_checks(cat, fx)
	if animal == "rooster":
		_check(_space_rooster_shot(cat), "formal board has legal rooster feather flight space")
		_prepare_rooster_checks(cat, fx)
	var seal_release_observer: Callable
	if animal=="seal":
		_check(cat.stats.uses_magic_attack() and not cat.stats.is_melee() and cat.stats.attack_range==4 and cat.stats.max_mana==70,"seal keeps native magic ranged4 and active70mana identity")
		for direction in cat.skin.DIRECTIONS:
			var clip: StringName=StringName("attack_"+String(direction))
			_check(cat.skin.sprite_frames.has_animation(clip) and cat.skin.sprite_frames.get_frame_count(clip)==8 and int(cat.skin.sprite_frames.get_meta("impact_frames",{}).get(String(clip),-1))==4,"seal eight-direction body metadata uses8frames/contact4")
		var row: Dictionary=fx.catalog_for(cat)
		var expected: Dictionary={"release":"water_release","projectile":"water_orb","impact":"water_hit","skill_release":"water_release","skill_projectile":"water_wave","skill_impact":"water_hit"}
		for slot in expected:
			_check(row.get(slot,"")==expected[slot],"seal assigned FX slot "+slot)
		# Connect after generic synthetic FX/health checks, so only real AI releases qualify.
		seal_release_observer=func(node: Node):
			if node.get_script()!=fx or node.source_id!=cat.get_instance_id() or node.kind!="release": return
			_check(cat.skin.current_action==&"attack" and cat.skin.frame==4,"seal real ordinary release is born at body frame4")
			seen["seal_normal_frame4"]=true
		node_added.connect(seal_release_observer)
	# Observe actual AI attacks, not manually triggered hit markers.
	var last_melee_hits := 0
	for i in 330:
		await create_timer(.025).timeout
		if visual: await RenderingServer.frame_post_draw
		if visual and not captured.has(animal + "_status") and seen.has(animal + "_status_target"):
			var recipient = instance_from_id(int(seen[animal + "_status_target"]))
			if is_instance_valid(recipient) and recipient.skin.combat_body_status != 0:
				captured[animal + "_status"] = true
				_capture_snapshot("/battle_" + animal + "_status.png")
		if animal=="zebra":
			var step: float=cat.get_battle_center().distance_to(seen["zebra_last_position"])
			seen["zebra_last_position"]=cat.get_battle_center()
			if step>0.01 and step<20.0 and cat.skin.current_action==&"walk":
				seen["zebra_observed_travel"]=float(seen["zebra_observed_travel"])+step
			if seen.has("zebra_charge_consumed") and not cat.get_animal_passives()._state(cat).used.get("run_ready",false):
				seen["zebra_ready_consumed"]=true
		if animal=="black_cat":
			if not ranged_contacts.is_empty() and Time.get_ticks_msec()-ranged_contacts[0].at>400 and not seen.has("black_skill_requested"):
				_check(_space_rhino_charge(cat),"formal board has native pursuit travel space")
				cat.stats.mana=cat.stats.max_mana
				seen["black_skill_requested"]=true
			if cat.skin.current_action==&"cast" and cat.skin._cast_pose_held:seen["black_travel_pose_held"]=true
			if seen.has("black_landing_target") and not seen.has("black_kill_fixture"):
				var victim=instance_from_id(int(seen["black_landing_target"]))
				if is_instance_valid(victim) and victim.stats.health>0:
					# Supply a low-health enemy; the next genuine AI attack owns the kill.
					victim.stats.health=1
					_space_snow_followup(cat,victim)
					seen["black_kill_fixture"]=true
		if animal=="snow_leopard" and not ranged_contacts.is_empty() and Time.get_ticks_msec()-ranged_contacts[0].at>400 and not seen.has("snow_leopard_skill_requested"):
			_check(_space_rhino_charge(cat),"formal board has legal pounce travel space")
			cat.stats.mana=cat.stats.max_mana
			seen["snow_leopard_skill_requested"]=true
		if animal=="snow_leopard" and cat.skin.current_action==&"cast" and cat.skin._cast_pose_held:
			seen["snow_travel_pose_held"]=true
		if animal == "beaver" and not ranged_contacts.is_empty() and not seen.has("beaver_skill_requested"):
			cat.stats.mana=cat.stats.max_mana
			seen["beaver_skill_requested"]=true
		if animal == "beaver" and seen.has("beaver_shield_bound") and not seen.has("beaver_anchor_consumed"):
			var partner=instance_from_id(int(seen["beaver_shield_bound"]))
			if is_instance_valid(partner) and partner.effects.shield_total()>=5:
				var service=cat.get_animal_passives()
				var shield_before: int=partner.effects.shield_total()
				var multiplier: float=service.pull_distance_multiplier(partner)
				_check(is_equal_approx(multiplier,.65) and partner.effects.shield_total()==shield_before-5,"native dam resists one pull at five shield cost")
				_check(is_equal_approx(service.pull_distance_multiplier(partner),1.0) and partner.effects.shield_total()==shield_before-5,"second pull does not consume shield again")
				seen["beaver_anchor_consumed"]=true
		if animal == "lop_rabbit" and not ranged_contacts.is_empty() and not seen.has("lop_rabbit_support_fixture"):
			var service = cat.get_animal_passives()
			var nearby: Array = service._friends(cat,91.0,false).filter(func(unit):return unit!=cat and unit.stats.is_melee() and service._within_eight(cat,unit))
			if not nearby.is_empty():
				nearby[0].stats.health=roundi(nearby[0].stats.get_max_health()*.4)
				seen["lop_rabbit_support_fixture"]=nearby[0].get_instance_id()
				# Only an injured legal patient is supplied. Actual AI hits own the charge.
		if animal == "rabbit" and not ranged_contacts.is_empty() and not seen.has("rabbit_support_fixture"):
			var nearby: Array = cat.get_animal_passives()._friends(cat,128.0,false).filter(func(unit):return unit!=cat)
			if not nearby.is_empty():
				nearby[0].stats.health=roundi(nearby[0].stats.get_max_health()*.4)
				seen["rabbit_support_fixture"]=true
				cat.stats.mana=cat.stats.max_mana
		if animal == "capybara" and not ranged_contacts.is_empty() and not seen.has("capybara_support_fixture"):
			var nearby: Array = cat.get_animal_passives()._friends(cat,144.0,false).filter(func(unit):return unit!=cat)
			if nearby.size()>=2:
				nearby[0].stats.health=roundi(nearby[0].stats.get_max_health()*.4)
				nearby[1].stats.health=roundi(nearby[1].stats.get_max_health()*.5)
				seen["capybara_support_fixture"]=true
				cat.stats.mana=cat.stats.max_mana
		if animal == "owl":
			if not ranged_contacts.is_empty() and not seen.has("owl_skill_requested") and cat.get_animal_passives().can_start_skill(cat):
				seen["owl_skill_requested"] = true
				cat.stats.mana = cat.stats.max_mana
			if cat.skin.current_action == &"attack" and cat.skin.frame == 4:
				_owl_sample(cat, null, "attack_contact4")
		if animal == "rooster" and not ranged_contacts.is_empty() and not seen.has("rooster_skill_requested") and cat.get_animal_passives().can_start_skill(cat):
			# Supply mana only after real ordinary contact; native AI owns the cast.
			seen["rooster_skill_requested"] = true
			cat.stats.mana = cat.stats.max_mana
		if animal=="seal" and not ranged_contacts.is_empty() and not seen.has("seal_skill_requested"):
			# Preserve the live room and its real target choice; only supply mana.
			# A normal accepted projectile contact establishes ordinary combat first.
			if cat.get_animal_passives().can_start_skill(cat):
				seen["seal_skill_requested"]=true
				cat.stats.mana=cat.stats.max_mana
		if animal=="dolphin" and not ranged_contacts.is_empty() and not seen.has("dolphin_support_fixture"):
			var nearby: Array=cat.get_animal_passives()._friends(cat,256.0,false).filter(func(unit):return unit!=cat)
			if nearby.size()>=2 and cat.get_battle_center().distance_to(nearby[0].get_battle_center())<=128.0 and cat.get_battle_center().distance_to(nearby[1].get_battle_center())<=128.0:
				nearby[0].stats.health=roundi(nearby[0].stats.get_max_health()*.35)
				nearby[1].stats.health=roundi(nearby[1].stats.get_max_health()*.55)
				# Supply real, long-lived enemy status payloads. The normal mana AI
				# and native ability own all removal, healing and visual events.
				nearby[0].effects.add_debuff("enemy_seal",{"enemy_seal":1.0,"disarmed":1.0,"silenced":1.0},30.0)
				nearby[0].effects.add_debuff("enemy_slow",{"attack_slow":.4},30.0)
				nearby[0].effects.add_debuff("enemy_sunder",{"armor_reduction":.4},30.0)
				nearby[0].effects.add_debuff("enemy_blight",{"healing_reduction":.4},30.0)
				nearby[0].unit_ai.enabled=false
				seen["dolphin_cleanse_patient"]=nearby[0].get_instance_id()
				seen["dolphin_fixture_patients"]=[nearby[0].get_instance_id(),nearby[1].get_instance_id()]
				seen["dolphin_support_fixture"]=true
				skill_trace.append({"event":"dolphin_support_fixture","first":nearby[0].get_instance_id(),"second":nearby[1].get_instance_id(),"first_distance":cat.get_battle_center().distance_to(nearby[0].get_battle_center()),"pair_distance":nearby[0].get_battle_center().distance_to(nearby[1].get_battle_center())})
				cat.stats.mana=cat.stats.max_mana
		if animal == "manatee" and not ranged_contacts.is_empty() and not seen.has("manatee_heal_fixture"):
			# Within the real battle, injure two nearby allies and deliver one actual
			# enemy skill packet; let normal AI decide and execute the support cast.
			var nearby: Array = cat.get_animal_passives()._friends(cat,144.0,false).filter(func(unit):return unit!=cat)
			if nearby.size()>=2 and not get_nodes_in_group("enemy_units").is_empty():
				nearby[0].stats.health = roundi(nearby[0].stats.get_max_health()*.45)
				nearby[1].stats.health = roundi(nearby[1].stats.get_max_health()*.55)
				var source: Dictionary = get_nodes_in_group("enemy_units")[0].combat_source()
				source.merge({"normal_attack":false,"damage_kind":"magic","no_mana":true},true)
				nearby[0]._on_hurt(20.0,source)
				seen["manatee_heal_fixture"] = true
				seen["manatee_actual_tide_mark"] = nearby[0].effects.strongest("animal_tide_mark")>0.0
				skill_trace.append({"event":"support_fixture","first":nearby[0].get_instance_id(),"second":nearby[1].get_instance_id(),"marked":seen["manatee_actual_tide_mark"]})
				cat.stats.mana = cat.stats.max_mana
		if animal == "hedgehog" and not ranged_contacts.is_empty() and not seen.has("hedgehog_incoming_fixture"):
			# A real enemy melee packet triggers the existing passive; do not emit
			# a substitute cosmetic reaction or create another gameplay projectile.
			var opponents := get_nodes_in_group("enemy_units").filter(func(foe):return foe.stats.is_melee() and not foe.is_dying)
			if not opponents.is_empty():
				var attacker = opponents[0]
				var packet: Dictionary = attacker.combat_source()
				packet.merge({"normal_attack":true,"damage_kind":"physical","no_mana":true},true)
				var prior: int = attacker.stats.health
				var prior_shield: int = attacker.effects.shield_total()
				cat._on_hurt(10.0,packet)
				seen["hedgehog_incoming_fixture"] = attacker.get_instance_id()
				var accepted: int = prior-attacker.stats.health+prior_shield-attacker.effects.shield_total()
				seen["hedgehog_actual_reflection"] = accepted>0
				skill_trace.append({"event":"incoming_melee_fixture","recipient":attacker.get_instance_id(),"damage":prior-attacker.stats.health,"shield_damage":prior_shield-attacker.effects.shield_total(),"accepted":accepted})
		if animal == "chinchilla" and not ranged_contacts.is_empty() and not seen.has("chinchilla_incoming_fixture"):
			# Deliver a real enemy magic packet, after an AI-owned ordinary bite.
			# Native accepted damage owns the passive, modifier and visual lifetime.
			var opponents := get_nodes_in_group("enemy_units").filter(func(foe):return not foe.is_dying)
			if not opponents.is_empty():
				var packet: Dictionary = opponents[0].combat_source()
				packet.merge({"normal_attack":false,"damage_kind":"magic","no_mana":true},true)
				var prior: int = cat.stats.health
				var prior_resist: float = cat.get_resistance(true)
				cat._on_hurt(100.0,packet)
				seen["chinchilla_incoming_fixture"] = true
				seen["chinchilla_actual_resist"] = cat.effects.timed_modifiers.has("animal_chinchilla") and cat.get_animal_passives()._state(cat).used.get("sand",false)
				skill_trace.append({"event":"incoming_magic_fixture","damage":prior-cat.stats.health,"resist_before":prior_resist,"resist_after":cat.get_resistance(true),"native_modifier":seen["chinchilla_actual_resist"]})
		if animal == "chinchilla" and seen.has("chinchilla_resist_bound") and not cat.effects.timed_modifiers.has("animal_chinchilla"):
			seen["chinchilla_resist_expired"] = true
		if animal == "meerkat" and not ranged_contacts.is_empty() and not seen.has("meerkat_skill_requested"):
			cat.stats.mana = cat.stats.max_mana
			seen["meerkat_skill_requested"] = true
		if animal == "blue_whale" and not ranged_contacts.is_empty() and not seen.has("blue_whale_skill_requested"):
			cat.stats.mana = cat.stats.max_mana
			seen["blue_whale_skill_requested"] = true
		if animal == "orca":
			if not ranged_contacts.is_empty() and not seen.has("orca_skill_requested"):
				cat.stats.mana = cat.stats.max_mana
				seen["orca_skill_requested"] = true
			for foe in get_nodes_in_group("enemy_units"):
				if foe.effects.debuffs.has("animal_orca") and is_equal_approx(foe.effects.strongest("magic_resist_reduction"),.18):
					seen["orca_actual_magic_break"] = true
		if animal == "frog":
			# Let actual AI land an ordinary attack before supplying one real skill.
			if not ranged_contacts.is_empty() and not seen.has("frog_skill_requested"):
				cat.stats.mana = cat.stats.max_mana
				seen["frog_skill_requested"] = true
			for projectile in get_nodes_in_group("battle_projectiles"):
				var line := projectile.get_node_or_null("TongueTether") as Line2D
				if not line or not projectile.hitbox: continue
				var source = projectile.hitbox.source.get("actor") as WeakRef
				if not source or source.get_ref() != cat: continue
				if line.get_point_count() == 2 and line.get_point_position(0).distance_to(line.get_point_position(1)) > 12.0:
					seen["frog_tongue_flight"] = true
					if visual and not captured.has("tongue_flight"):
						captured["tongue_flight"] = true
						_capture_snapshot("/battle_tongue_flight.png")
			for foe in get_nodes_in_group("enemy_units"):
				if foe.effects.debuffs.has("animal_frog") and foe.effects.strongest("attack_slow") > 0.0:
					seen["frog_actual_attack_slow"] = true
		if animal in ["black_cat", "snow_leopard", "turtle","gecko","crocodile","orca","red_panda","raccoon","sloth","koala","crab","kangaroo","chinchilla","lop_rabbit","goat","zebra"]:
			# Melee calls BattleUnit._on_hurt directly, bypassing HurtBox.hurt.
			# Read the production post-damage receipt instead of treating a
			# release flash or another actor's impact as accepted turtle contact.
			var hit_state: Dictionary = cat.get_animal_passives()._state(cat)
			var accepted_hits := int(hit_state.get("hits",0))
			if accepted_hits > last_melee_hits:
				ranged_contacts.append({"recipient":int(hit_state.last_target), "at":Time.get_ticks_msec(), "source":cat.get_instance_id(), "accepted_hits":accepted_hits, "via":"production_post_damage_passive"})
				last_melee_hits = accepted_hits
		if animal == "kangaroo" and not ranged_contacts.is_empty() and not seen.has("kangaroo_rescue_fixture"):
			# Injure an actual ally on the formal board; the native AI owns target
			# selection, approach, mana use, cast, healing and retreat navigation.
			var nearby: Array = cat.get_animal_passives()._friends(cat,256.0,true).filter(func(unit):return unit!=cat)
			if not nearby.is_empty():
				var partner = nearby[0]
				partner.stats.health = roundi(partner.stats.get_max_health()*.2)
				seen["kangaroo_rescue_fixture"] = partner.get_instance_id()
				skill_trace.append({"event":"rescue_fixture","recipient":partner.get_instance_id(),"origin":str(partner.get_battle_center()),"health":partner.stats.health})
				cat.stats.mana = cat.stats.max_mana
		if animal == "crab":
			if not ranged_contacts.is_empty() and not seen.has("crab_skill_requested"):
				cat.stats.mana = cat.stats.max_mana
				seen["crab_skill_requested"] = true
			for foe in get_nodes_in_group("enemy_units"):
				if foe.effects.debuffs.has("animal_crab") and foe.effects.strongest("disarmed")>0.0:
					seen["crab_actual_clamp"] = true
			if cat.effects.timed_modifiers.has("animal_crab"):
				seen["crab_actual_shell"] = true

		if animal == "koala":
			if not ranged_contacts.is_empty() and not seen.has("koala_skill_requested"):
				cat.stats.mana = cat.stats.max_mana
				seen["koala_skill_requested"] = true
			for foe in get_nodes_in_group("enemy_units"):
				if foe.effects.debuffs.has("animal_koala") and foe.effects.strongest("disarmed")>0.0:
					seen["koala_actual_hold"] = true
			if cat.effects.shields.has("animal_koala"):
				seen["koala_actual_guard"] = true
		if animal == "raccoon":
			# Supply mana only; a later accepted ordinary hit must reserve the
			# target before normal AI can enter the genuine CastState.
			if not ranged_contacts.is_empty() and not seen.has("raccoon_skill_requested"):
				cat.stats.mana = cat.stats.max_mana
				seen["raccoon_skill_requested"] = true
			for foe in get_nodes_in_group("enemy_units"):
				if foe.effects.debuffs.has("animal_one_attack") and is_equal_approx(foe.effects.strongest("one_attack_weakness"),.28):
					seen["raccoon_actual_weakness"] = true
		if animal == "red_panda":
			# Supply real incoming normal packets during the existing attack pose;
			# exercise the native probability and let AI spend the resulting charge.
			# Never set riposte or emit a substitute cosmetic dodge directly.
			var passive = cat.get_animal_passives()
			if not ranged_contacts.is_empty() and not seen.has("red_panda_incoming_fixture") and cat.skin.current_action == &"attack":
				var opponents := get_nodes_in_group("enemy_units")
				if not opponents.is_empty():
					passive._rng.seed = 202611051
					var packet: Dictionary = opponents[0].combat_source()
					packet.merge({"normal_attack":true, "damage_kind":"physical", "no_mana":true}, true)
					var attempts := 0
					var prior_evades: int = skill_trace.filter(func(r):return r.event == "evade").size()
					while attempts < 64 and skill_trace.filter(func(r):return r.event == "evade").size() == prior_evades:
						attempts += 1
						packet["attack_token"] = "formal_red_panda_" + str(attempts)
						cat._on_hurt(1.0, packet)
					seen["red_panda_incoming_fixture"] = true
					seen["red_panda_charge_reserved"] = passive._state(cat).used.get("riposte", false)
					skill_trace.append({"event":"incoming_normal_fixture", "attempts":attempts, "frame":cat.skin.frame, "clip":str(cat.skin.animation), "reserved":seen["red_panda_charge_reserved"]})
			if seen.has("red_panda_incoming_fixture") and not passive._state(cat).used.get("riposte", false) and skill_trace.any(func(r):return r.event == "passive_hit"):
				seen["red_panda_charge_consumed"] = true
		if animal == "crocodile":
			if not ranged_contacts.is_empty() and not seen.has("crocodile_skill_requested"):
				cat.stats.mana = cat.stats.max_mana
				seen["crocodile_skill_requested"] = true
			for foe in get_nodes_in_group("enemy_units"):
				if foe.effects.debuffs.has("animal_crocodile") and is_equal_approx(foe.effects.strongest("attack_slow"),.20):
					seen["crocodile_actual_attack_slow"] = true
		if animal == "gecko":
			# Trigger the real health passive after an accepted ordinary strike.
			# Never manually emit a cosmetic escape in place of the real event.
			if not ranged_contacts.is_empty() and not seen.has("gecko_health_fixture") and cat.skin.current_action==&"attack" and cat.skin.frame in [3,4]:
				cat.stats.health = roundi(cat.stats.get_max_health()*.35)
				seen["gecko_health_fixture"] = true
			if cat.effects.shields.has("animal_gecko_escape") and cat.effects.buffs.has("animal_gecko_escape"):
				seen["gecko_actual_defense"] = true
		if animal in ["rooster", "owl", "seal", "dolphin", "black_cat", "snow_leopard", "rhino", "hippo", "elephant", "giraffe", "gorilla", "golden_monkey", "turtle", "frog", "crocodile", "manatee", "orca", "blue_whale", "raccoon", "koala", "crab", "kangaroo", "meerkat", "capybara", "beaver", "rabbit", "lop_rabbit"] and cat.skin.current_action == &"cast":
			seen["native_cast"] = String(cat.skin.animation).begins_with("cast_")
			if animal in ["rooster", "owl", "seal", "dolphin", "elephant", "giraffe", "golden_monkey", "frog", "crocodile", "manatee", "orca", "blue_whale", "raccoon", "meerkat", "capybara", "rabbit"]: seen["attack_cast_fallback"] = String(cat.skin.animation).begins_with("attack_")
			if visual and animal in ["rooster", "owl", "seal", "dolphin", "black_cat", "snow_leopard", "hippo", "elephant", "giraffe", "gorilla", "golden_monkey", "frog", "crocodile", "manatee", "orca", "blue_whale", "raccoon", "koala", "crab", "kangaroo", "meerkat", "capybara", "beaver", "rabbit", "lop_rabbit"] and cat.skin.frame in [3,4,5] and not captured.has("native_cast"):
				captured["native_cast"] = true
				_capture_snapshot("/battle_native_cast.png")
			if animal == "rhino" and cat.skin.frame == 4 and not cat.skin.is_playing():
				seen["charge_pose_hold"] = true
				if visual and not captured.has("charge_pose_hold"):
					captured["charge_pose_hold"] = true
					_capture_snapshot("/battle_charge_pose_hold.png")
		if animal == "turtle" and cat.skin.current_action == &"cast" and cat.skin.frame == 4 and not cat.skin.is_playing():
			seen["shell_pose_hold"] = true
			if visual and not captured.has("shell_pose_hold"):
				captured["shell_pose_hold"] = true
				_capture_snapshot("/battle_shell_pose_hold.png")
		elif animal == "turtle" and seen.has("shell_pose_hold") and cat.skin.current_action in [&"idle", &"walk", &"attack"]:
			seen["shell_recovered"] = true
		for effect in get_nodes_in_group("pixelfx_trial"):
			if not is_instance_valid(effect) or effect.is_queued_for_deletion(): continue
			seen[effect.kind] = true
			if animal == "turtle" and effect.effect_key == "shell_guard" and effect.target_id == cat.get_instance_id():
				seen["own_shell_guard"] = true
				if visual and not captured.has("shell_guard") and not effect.layers.is_empty() and effect.layers[0].frame >= 2:
					captured["shell_guard"] = true
					_capture_snapshot("/battle_shell_guard.png")
			if animal in ["rooster", "owl", "seal", "dolphin", "black_cat", "snow_leopard", "giraffe", "gorilla", "macaque", "golden_monkey", "turtle", "frog", "gecko", "crocodile", "otter", "manatee", "orca", "blue_whale", "red_panda", "raccoon", "sloth", "koala", "crab", "kangaroo", "hedgehog", "meerkat", "chinchilla", "mouse", "capybara", "beaver", "rabbit", "lop_rabbit", "goat", "zebra", "squirrel"] and effect.source_id == cat.get_instance_id():
				seen[animal+"_"+effect.kind] = true
				if animal == "owl": _observe_owl_fx(cat, effect)
				if animal == "rooster": _observe_rooster_fx(cat, effect)
				if animal=="black_cat":
					if effect.kind in ["release","skill_hit"]:_check(effect.effect_key=="claw_swipe","ordinary and pursuit claws use assigned art")
					if effect.kind in ["cast_resolve","movement","status"]:_check(effect.effect_key=="speed_lines","native pursuit and haste use speed art")
					_check(effect.kind!="projectile","melee pursuit creates no projectile")
					var pose:=effect.get_node_or_null("PoseAfterimage") as Sprite2D
					if effect.kind=="movement" and pose and cat.effects.buffs.has("animal_black_cat"):
						_check(pose.texture is AtlasTexture and pose.texture.atlas.resource_path.begins_with("res://assets/animals/black_cat/"),"native haste snapshots actual black-cat body")
						seen["black_native_afterimage"]=true
						if visual and not captured.has("black_native_afterimage"):
							captured["black_native_afterimage"]=true
							_capture_snapshot("/battle_black_cat_afterimage.png")
				if animal=="snow_leopard":
					if effect.kind=="release":_check(effect.effect_key=="claw_swipe","snow leopard ordinary claw art")
					if effect.kind in ["cast_resolve","movement"]:_check(effect.effect_key=="speed_lines","native pounce speed trail")
					if effect.kind=="skill_hit":_check(effect.effect_key=="landing_dust","native landing dust")
					_check(effect.effect_key != "armor_break_sign", "armor break uses only the victim shader")
					_check(effect.kind!="projectile","melee pounce creates no projectile")
				if animal == "beaver":
					if effect.kind=="release": _check(effect.effect_key=="throw_release","beaver ordinary throw release")
					if effect.kind=="projectile": _check(effect.effect_key=="wood_chip","separate physical wood chip")
					if effect.kind=="cast_resolve": _check(effect.effect_key=="guard_arc","native dam cast release")
					if effect.kind=="shield" and effect.effect_key=="wood_shield":
						var recipient=instance_from_id(effect.target_id)
						var bound: WeakRef=cat.get_animal_passives()._state(cat).get("partner")
						if is_instance_valid(recipient) and bound and bound.get_ref()==recipient and recipient!=cat and recipient.effects.shields.has("animal_dam"):
							seen["beaver_shield_bound"]=recipient.get_instance_id()
						if visual and not captured.has("beaver_shield") and effect.layers[0].frame>=1:
							captured["beaver_shield"]=true
							_capture_snapshot("/battle_beaver_shield.png")
					if effect.kind=="guard" and effect.effect_key=="anchor_sign" and effect.target_id==int(seen.get("beaver_shield_bound",0)):
						seen["beaver_anchor_bound"]=true
						if visual and not captured.has("beaver_anchor") and effect.layers[0].frame>=1:
							captured["beaver_anchor"]=true
							_capture_snapshot("/battle_beaver_anchor.png")
				if animal=="zebra":
					if effect.kind=="release": _check(effect.effect_key=="short_thrust","zebra forehoof thrust release")
					if effect.kind=="passive_hit": _check(effect.effect_key=="landing_dust","zebra native additional physical contact dust")
					if effect.kind in ["movement","stack"]: _check(effect.effect_key=="charge_sign","zebra travel and reserve use catalog charge art")
					if effect.kind=="stack" and effect.target_id==cat.get_instance_id() and cat.get_animal_passives()._state(cat).used.get("run_ready",false): seen["zebra_ready_bound"]=true
					_check(effect.kind not in ["projectile","cast_start","cast_resolve","skill_link"],"zebra passive introduces no active cast")
				if animal == "goat":
					if effect.kind=="release": _check(effect.effect_key=="short_thrust","goat short horn thrust release")
					if effect.kind=="passive_hit": _check(effect.effect_key=="landing_dust","native extra horn contact dust")
					if effect.kind=="movement": _check(effect.effect_key=="speed_lines","native successful push speed lines")
					_check(effect.kind not in ["projectile","cast_start","cast_resolve","skill_link"],"passive horn charge invents no active spell")
					if effect.kind=="status" and effect.effect_key=="armor_sign" and effect.target_id==cat.get_instance_id() and cat.effects.timed_modifiers.has("animal_goat"):
						seen["goat_armor_bound"]=true
				if animal == "lop_rabbit":
					if effect.kind=="release": _check(effect.effect_key=="leaf_release","lop rabbit melee release")
					_check(effect.kind not in ["projectile","cast_start","cast_resolve","skill_link"],"native nursing has no cast or projectile")
					if effect.kind=="status" and effect.effect_key=="grass_aura":
						var recipient=instance_from_id(effect.target_id)
						var active_jobs: Array=cat.get_animal_passives()._jobs.filter(func(j):return j.kind=="hot" and j.key=="nurse" and j.target.get_ref()==recipient)
						if is_instance_valid(recipient) and recipient!=cat and not active_jobs.is_empty(): seen["lop_rabbit_aura_bound"]=true
						if visual and not captured.has("lop_rabbit_aura") and effect.layers[0].frame>=1:
							captured["lop_rabbit_aura"]=true
							_capture_snapshot("/battle_lop_rabbit_aura.png")
					if effect.kind=="heal" and effect.effect_key=="heal_ring" and effect.target_id!=cat.get_instance_id():
						seen["lop_rabbit_partner_heal"]=true
						if visual and not captured.has("lop_rabbit_partner_heal") and effect.layers[0].frame>=1:
							captured["lop_rabbit_partner_heal"]=true
							_capture_snapshot("/battle_lop_rabbit_partner_heal.png")
				if animal == "rabbit":
					if effect.kind=="release": _check(effect.effect_key=="leaf_release","ordinary leaf release")
					if effect.kind=="projectile": _check(effect.effect_key=="leaf_bolt","separate magic leaf flight")
					if effect.kind=="cast_resolve": _check(effect.effect_key=="leaf_release","native support cast release")
					if effect.kind=="status" and effect.effect_key=="grass_aura":
						var recipient=instance_from_id(effect.target_id)
						var active_jobs: Array=cat.get_animal_passives()._jobs.filter(func(j):return j.kind=="hot" and j.key=="rabbit" and j.target.get_ref()==recipient)
						if is_instance_valid(recipient) and not active_jobs.is_empty(): seen["rabbit_aura_bound"]=true
						if visual and not captured.has("rabbit_aura") and effect.layers[0].frame>=1:
							captured["rabbit_aura"]=true
							_capture_snapshot("/battle_rabbit_aura.png")
					if effect.kind=="heal" and effect.effect_key=="grass_heal" and effect.target_id!=cat.get_instance_id():
						seen["rabbit_partner_heal"]=true
						if visual and not captured.has("rabbit_partner_heal") and effect.layers[0].frame>=1:
							captured["rabbit_partner_heal"]=true
							_capture_snapshot("/battle_rabbit_partner_heal.png")
				if animal == "capybara":
					if effect.kind=="release": _check(effect.effect_key=="water_release","ordinary water release")
					if effect.kind=="projectile": _check(effect.effect_key=="leaf_water_orb","separate physical water orb")
					if effect.kind=="cast_resolve": _check(effect.effect_key=="heal_cast","native support cast release")
					if effect.kind=="status" and effect.effect_key=="water_aura":
						var recipient=instance_from_id(effect.target_id)
						var active_jobs: Array=cat.get_animal_passives()._jobs.filter(func(j):return j.kind=="hot" and j.key=="capybara" and j.target.get_ref()==recipient)
						if is_instance_valid(recipient) and not active_jobs.is_empty(): seen["capybara_aura_bound"]=true
						if visual and not captured.has("capybara_aura") and effect.layers[0].frame>=1:
							captured["capybara_aura"]=true
							_capture_snapshot("/battle_capybara_aura.png")
					if effect.kind=="heal" and effect.effect_key=="water_heal" and effect.target_id!=cat.get_instance_id():
						seen["capybara_partner_heal"]=true
						if visual and not captured.has("capybara_partner_heal") and effect.layers[0].frame>=1:
							captured["capybara_partner_heal"]=true
							_capture_snapshot("/battle_capybara_partner_heal.png")
				if animal=="squirrel":
					if effect.kind=="release":_check(effect.effect_key=="throw_release","native compact squirrel release")
					if effect.kind in ["projectile","skill_link"]:_check(effect.effect_key=="acorn","separate native acorn flight and bounce")
					if effect.kind=="passive_hit":_check(effect.effect_key=="wood_hit","accepted bounce wood impact")
					_check(effect.kind not in ["cast_start","cast_resolve"],"passive squirrel has no invented active cast")
					if visual and effect.kind=="projectile" and not captured.has("squirrel_projectile") and not effect.layers.is_empty() and effect.global_position.distance_to(cat.get_battle_center())>8.0:
						captured["squirrel_projectile"]=true
						_capture_snapshot("/battle_squirrel_projectile.png")
				if animal == "mouse":
					if effect.kind=="release": _check(effect.effect_key=="throw_release","mouse uses short throwing release")
					if effect.kind=="projectile": _check(effect.effect_key=="pebble","mouse uses separate physical stone chip")
					_check(effect.kind not in ["cast_start","cast_resolve","skill_link"],"mouse remains passive-only")
					_check(effect.effect_key != "armor_break_sign", "mouse armor break uses only the victim shader")
					if visual and effect.kind=="projectile" and not captured.has("mouse_projectile") and not effect.layers.is_empty() and effect.global_position.distance_to(cat.get_battle_center())>8.0:
						captured["mouse_projectile"]=true
						_capture_snapshot("/battle_mouse_projectile.png")
				if animal == "chinchilla":
					if effect.kind=="release": _check(effect.effect_key=="small_bite","native chinchilla short bite release")
					_check(effect.kind not in ["projectile","cast_start","cast_resolve"],"passive-only chinchilla invents no cast or projectile")
					if effect.kind=="status" and effect.effect_key=="sand_guard" and effect.target_id==cat.get_instance_id() and cat.effects.timed_modifiers.has("animal_chinchilla"):
						seen["chinchilla_resist_bound"]=true
				if animal == "meerkat":
					if effect.kind in ["release","cast_resolve"]: _check(effect.effect_key=="magic_release","meerkat native short-send magic release")
					if effect.kind in ["projectile","skill_link"]: _check(effect.effect_key=="sand_orb","meerkat actual separate sand flight")
					if effect.kind=="skill_hit": _check(effect.effect_key=="sand_hit","meerkat accepted sand skill contact")
					_check(effect.kind not in ["area_burst","reflect"],"single target sand skill invents no storm or reflection")
					if visual and effect.kind=="projectile" and not captured.has("meerkat_projectile") and not effect.layers.is_empty() and effect.global_position.distance_to(cat.get_battle_center())>8.0:
						captured["meerkat_projectile"]=true
						_capture_snapshot("/battle_meerkat_projectile.png")
				if animal == "hedgehog":
					if effect.kind=="release": _check(effect.effect_key=="throw_release","hedgehog ordinary quill release")
					if effect.kind in ["projectile","skill_link"]: _check(effect.effect_key=="quill","hedgehog separate quill art")
					_check(effect.kind not in ["cast_start","cast_resolve"],"passive-only hedgehog invents no active cast")
					if effect.kind=="reflect":
						_check(effect.effect_key=="thorn_retort","native physical retaliation contact")
						if effect.target_id==int(seen.get("hedgehog_incoming_fixture",0)):
							seen["hedgehog_reflection_bound"]=true
					if visual and effect.kind=="projectile" and not captured.has("hedgehog_projectile") and not effect.layers.is_empty() and effect.global_position.distance_to(cat.get_battle_center())>8.0:
						captured["hedgehog_projectile"]=true
						_capture_snapshot("/battle_hedgehog_projectile.png")
				if animal == "kangaroo":
					if effect.kind=="release": _check(effect.effect_key=="short_thrust","kangaroo ordinary toe thrust")
					if effect.kind=="cast_resolve": _check(effect.effect_key=="guard_arc","kangaroo native rescue release")
					_check(effect.kind!="projectile","kangaroo rescue has no invented projectile")
					var recipient = instance_from_id(effect.target_id)
					if is_instance_valid(recipient) and effect.target_id==int(seen.get("kangaroo_rescue_fixture",0)) and recipient.get_meta("animal_rescued",false):
						if effect.kind=="heal" and effect.effect_key=="heal_ring": seen["kangaroo_heal_bound"] = true
						if effect.kind=="status" and effect.effect_key=="guard_arc" and recipient.effects.strongest("one_attack_protection")>0.0: seen["kangaroo_guard_bound"] = true
						if effect.kind=="movement" and effect.effect_key=="speed_lines": seen["kangaroo_retreat_bound"] = true
						if visual and effect.kind in ["heal","status","movement"] and not captured.has("kangaroo_rescue_"+effect.kind) and effect.layers[0].frame>=1:
							captured["kangaroo_rescue_"+effect.kind] = true
							_capture_snapshot("/battle_kangaroo_rescue_"+effect.kind+".png")
				if animal == "crab":
					if effect.kind=="release": _check(effect.effect_key=="pincer","crab ordinary directional pincer")
					if effect.kind=="cast_resolve": _check(effect.effect_key=="double_pincer","crab native double clamp")
					if effect.kind=="skill_hit": _check(effect.effect_key=="hit_spark","crab native accepted skill contact")
					_check(effect.kind!="projectile","crab creates no invented projectile")
					if effect.kind=="status" and effect.effect_key=="disarm_sign":
						var recipient = instance_from_id(effect.target_id)
						if is_instance_valid(recipient) and recipient.effects.debuffs.has("animal_crab"):
							seen["crab_disarm_bound"] = true
							if visual and not captured.has("crab_disarm") and effect.layers[0].frame>=1:
								captured["crab_disarm"] = true
								_capture_snapshot("/battle_crab_disarm.png")
					if effect.kind=="status" and effect.effect_key=="armor_sign" and effect.target_id==cat.get_instance_id() and cat.effects.timed_modifiers.has("animal_crab"):
						seen["crab_armor_bound"] = true
						if visual and not captured.has("crab_armor") and effect.layers[0].frame>=1:
							captured["crab_armor"] = true
							_capture_snapshot("/battle_crab_armor.png")

				if animal == "koala":
					if effect.kind=="release": _check(effect.effect_key=="claw_swipe","koala ordinary directional claw")
					if effect.kind=="cast_resolve": _check(effect.effect_key=="embrace_arc","koala native control arc")
					_check(effect.kind!="projectile","koala has no invented projectile")
					if effect.kind=="status" and effect.effect_key=="disarm_sign":
						var recipient = instance_from_id(effect.target_id)
						if is_instance_valid(recipient) and recipient.effects.debuffs.has("animal_koala"):
							seen["koala_status_bound"] = true
							if visual and not captured.has("koala_hold") and effect.layers[0].frame>=1:
								captured["koala_hold"] = true
								_capture_snapshot("/battle_koala_hold.png")
					if effect.kind=="shield" and effect.effect_key=="leaf_shield" and effect.target_id==cat.get_instance_id() and cat.effects.shields.has("animal_koala"):
						seen["koala_guard_bound"] = true
						if visual and not captured.has("koala_guard") and effect.layers[0].frame>=1:
							captured["koala_guard"] = true
							_capture_snapshot("/battle_koala_guard.png")
				if animal == "sloth":
					if effect.kind == "release": _check(effect.effect_key=="claw_swipe", "sloth actual ordinary claw effect")
					_check(effect.kind not in ["projectile", "cast_start", "cast_resolve"], "sloth passive adds no active cast or projectile")
					# Earlier generic heal() is not evidence of the six-second passive.
					if effect.kind=="heal" and effect.effect_key=="heal_ring" and effect.target_id==cat.get_instance_id() and skill_trace.any(func(r):return r.event=="heal"):
						seen["sloth_native_rest"] = true
						_check(effect.layers.size()==1 and effect.layers[0].z_index<cat.skin.z_index, "native rest ring at ground anchor")
						if visual and not captured.has("sloth_native_rest") and effect.layers[0].frame>=2:
							captured["sloth_native_rest"] = true
							_capture_snapshot("/battle_sloth_native_rest.png")
				if animal == "raccoon":
					if effect.kind in ["release", "skill_hit"]: _check(effect.effect_key == "claw_swipe", "own ordinary and native claw effects")
					_check(effect.kind != "projectile", "raccoon creates no invented projectile")
					if effect.kind == "status" and effect.effect_key == "weakness_sign":
						var recipient = instance_from_id(effect.target_id)
						if is_instance_valid(recipient) and recipient.effects.debuffs.has("animal_one_attack"):
							seen["raccoon_weakness_art_bound"] = true
							if visual and not effect.layers.is_empty():
								var phase := "raccoon_weakness_%d" % effect.layers[0].frame
								if not captured.has(phase):
									captured[phase] = true
									skill_trace.append({"event":"weakness_visual_sample","phase":phase,"target":str(recipient.get_battle_center()),"effect":str(effect.global_position)})
									_capture_snapshot("/battle_"+phase+".png")
				if animal == "red_panda":
					if effect.kind in ["release", "passive_hit"]: _check(effect.effect_key == "claw_swipe", "own directional claw strike and real counter effect")
					_check(effect.kind not in ["projectile", "cast_start", "cast_resolve"], "passive-only red panda invents no projectile or active cast")
					# Native _mark_visual uses the stack event even for one Boolean charge.
					if effect.kind == "stack" and effect.effect_key == "charge_sign": seen["red_panda_charge_mark"] = true
					if effect.kind == "evade":
						_check(effect.effect_key == "speed_lines", "native dodge uses speed lines")
						var pose := effect.get_node_or_null("PoseAfterimage") as Sprite2D
						if pose and pose.texture is AtlasTexture and pose.material is ShaderMaterial:
							# Natural dodges can also happen during idle/walk. Only the
							# attack-pose fixture may satisfy the new-body snapshot gate.
							if baseline or pose.texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"):
								seen["red_panda_actual_pose_snapshot"] = true
								if visual and not captured.has("red_panda_evade_pose"):
									captured["red_panda_evade_pose"] = true
									_capture_snapshot("/battle_red_panda_evade_pose.png")
				if animal == "blue_whale":
					if effect.kind == "release": _check(effect.effect_key == "voice_release","own blue whale sound release")
					if effect.kind == "projectile": _check(effect.effect_key == "sonic_drop","own blue whale sound projectile")
					# At close range the physical hit can occur before this18fps art
					# advances to frame1. Frame0 is visible; capture the real rendered
					# projectile instead of requiring an arbitrary animation phase.
					if visual and effect.kind == "projectile" and not captured.has("blue_whale_projectile") and not effect.layers.is_empty() and effect.global_position.distance_to(cat.get_battle_center())>8.0:
						captured["blue_whale_projectile"] = true
						skill_trace.append({"event":"projectile_visual_sample","frame":effect.layers[0].frame,"position":str(effect.global_position),"actor":str(cat.get_battle_center()),"family":effect.effect_key})
						_capture_snapshot("/battle_blue_whale_projectile.png")
					if effect.kind == "cast_resolve": _check(effect.effect_key == "voice_release","own blue whale native resolve")
					if effect.kind in ["area_burst","skill_hit"]: _check(effect.effect_key == "tide_burst","own blue whale tide area and accepted skill hit")
					if visual and effect.kind == "area_burst" and not captured.has("blue_whale_area_peak") and not effect.layers.is_empty() and effect.layers[0].frame in range(7,15):
						captured["blue_whale_area_peak"] = true
						skill_trace.append({"event":"area_visual_sample","frame":effect.layers[0].frame,"position":str(effect.global_position),"scale":str(effect.scale),"depth":effect.layers[0].z_index})
						_capture_snapshot("/battle_blue_whale_area_peak.png")
				if animal == "orca":
					_check(effect.effect_key != "magic_break_sign", "orca magic resistance break uses only the victim shader")
					if effect.kind == "release": _check(effect.effect_key == "voice_release","own voice ordinary release")
					if effect.kind == "cast_resolve": _check(effect.effect_key == "voice_release","own voice native resolve")
					_check(effect.kind != "projectile","orca creates no gameplay projectile")
				if animal=="seal":
					if effect.kind in ["release","cast_resolve"]: _check(effect.effect_key=="water_release","seal own water release art")
					if effect.kind=="projectile":
						_check(effect.effect_key=="water_orb","seal ordinary gameplay projectile has water art, not venom/status")
						if effect.global_position.distance_to(cat.get_battle_center())>8.0:
							seen["seal_actual_flight"]=true
							if visual and not captured.has("seal_flight"):
								captured["seal_flight"]=true
								_capture_snapshot("/battle_seal_flight.png")
					if effect.kind=="skill_hit":
						_check(effect.effect_key=="water_hit" and effect.target_id in seen.get("seal_skill_recipients",[]),"seal skill impact belongs to an actually damaged recipient")
						seen["seal_skill_hit_bound"]=true
					if effect.kind=="skill_link":
						_check(effect.effect_key=="water_wave" and effect.target_id==cat.get_instance_id() and effect.path_points.size()==2,"seal wave is one caster-owned straight snapshot")
						if effect.path_points.size()==2:
							_check(seen.get("seal_wave_paths",[]).any(func(path):return Time.get_ticks_msec()-int(path.at)<500 and effect.path_points[0].distance_to(Vector2(path.from))<.1 and effect.path_points[1].distance_to(Vector2(path.to))<.1),"seal rendered wave matches accepted native path endpoints")
						_check(effect.lifetime>=.12 and effect.lifetime<=.20,"seal snapshot lifetime uses native .16s window, not infinite wave loop")
						seen["seal_wave_bound"]=true
				if animal=="dolphin":
					if effect.kind=="release": _check(effect.effect_key=="voice_release","dolphin own sonic release")
					if effect.kind=="projectile": _check(effect.effect_key=="sonic_drop","dolphin actual ranged projectile art")
					if effect.kind=="cast_resolve": _check(effect.effect_key=="water_release","native purification release art")
					if effect.kind=="skill_link":
						_check(effect.effect_key=="sonic_drop" and effect.target_id==cat.get_instance_id() and effect.path_points.size()>=2,"healing link is caster-owned position snapshot")
					if effect.kind=="heal" and effect.target_id in seen.get("dolphin_healed_recipients",[]):
						_check(effect.effect_key=="water_heal","actual healed patient owns catalog water ring")
						if effect.target_id!=cat.get_instance_id():
							seen["dolphin_partner_heal_bound"]=true
							if visual and not captured.has("dolphin_partner_heal") and not effect.layers.is_empty() and effect.layers[0].frame>=2:
								captured["dolphin_partner_heal"]=true
								_capture_snapshot("/battle_dolphin_partner_heal.png")
					if effect.kind=="cleanse":
						_check(effect.effect_key=="cleanse_sign" and effect.target_id in seen.get("dolphin_cleaned_recipients",[]),"cleanse sign belongs to an actually cleaned patient")
						if effect.target_id==int(seen.get("dolphin_cleanse_patient",0)): seen["dolphin_cleanse_bound"]=true
					if visual and effect.kind=="projectile" and not captured.has("dolphin_projectile") and effect.global_position.distance_to(cat.get_battle_center())>8.0:
						captured["dolphin_projectile"]=true
						_capture_snapshot("/battle_dolphin_projectile.png")
					if visual and effect.kind=="projectile" and not captured.has("dolphin_projectile_midflight"):
						var physical=effect.get_parent()
						if physical is Node2D and physical.get_script()==load("res://components/projectile.gd") and physical.global_position.distance_to(physical._flight_start)>16.0:
							captured["dolphin_projectile_midflight"]=true
							skill_trace.append({"event":"dolphin_projectile_visual_sample","flight_distance":physical.global_position.distance_to(physical._flight_start),"frame":effect.layers[0].frame,"family":effect.effect_key,"position":str(effect.global_position)})
							_capture_snapshot("/battle_dolphin_projectile_midflight.png")
				if animal == "manatee":
					if effect.kind == "projectile" and effect.effect_key == "leaf_water_orb": seen["manatee_water_flight"] = true
					if effect.kind == "heal" and effect.effect_key == "water_heal" and effect.target_id != cat.get_instance_id(): seen["manatee_partner_heal"] = true
					if visual and effect.kind == "heal" and effect.effect_key == "water_heal" and effect.target_id != cat.get_instance_id() and not captured.has("manatee_partner_heal") and not effect.layers.is_empty() and effect.layers[0].frame >= 2:
						captured["manatee_partner_heal"] = true
						_capture_snapshot("/battle_manatee_partner_heal.png")
					if effect.kind == "status" and effect.effect_key == "tide_mark": seen["manatee_tide_visual"] = true
				if animal == "otter":
					if effect.kind == "projectile" and effect.effect_key == "water_drop":
						seen["otter_water_flight"] = true
					if effect.kind == "shield" and effect.effect_key == "wood_shield" and effect.target_id != cat.get_instance_id():
						var partner = instance_from_id(effect.target_id)
						if is_instance_valid(partner) and partner.effects.shields.has("animal_otter_open"):
							seen["otter_actual_partner_shield"] = true
				if animal == "gecko" and effect.kind == "escape":
					var pose := effect.get_node_or_null("PoseAfterimage") as Sprite2D
					if pose and pose.texture is AtlasTexture and pose.texture.atlas.resource_path.ends_with("attack_combat_8dir_20261102.png"):
						seen["gecko_reviewed_pose_snapshot"] = true
						if visual and not captured.has("gecko_escape_pose"):
							captured["gecko_escape_pose"] = true
							_capture_snapshot("/battle_gecko_escape_pose.png")
				if animal == "golden_monkey" and effect.kind == "heal" and effect.target_id != cat.get_instance_id():
					seen["golden_monkey_partner_heal"] = true
					if visual and not captured.has("partner_heal") and not effect.layers.is_empty() and effect.layers[0].frame >= 3:
						captured["partner_heal"] = true
						_capture_snapshot("/battle_partner_heal.png")
				if animal == "golden_monkey" and effect.kind == "projectile" and effect.effect_key == "gold_leaf" and effect.global_position.distance_to(cat.get_battle_center()) > 24.0:
					if visual and not captured.has("gold_leaf_flight"):
						captured["gold_leaf_flight"] = true
						_capture_snapshot("/battle_gold_leaf_flight.png")
				if visual and not captured.has(animal+"_"+effect.kind) and not effect.layers.is_empty() and effect.layers[0].frame >= 1:
					captured[animal+"_"+effect.kind] = true
					_capture_snapshot("/battle_"+animal+"_"+effect.kind+".png")
			# Ordinary impact art is recipient-owned so it survives the shooter.
			# Attribute it using the actual hitbox packet, never its ownership ID.
			if animal in ["rooster", "owl", "seal", "dolphin", "black_cat", "snow_leopard", "giraffe", "gorilla", "macaque", "golden_monkey", "turtle", "frog", "gecko", "crocodile", "otter", "manatee", "orca", "blue_whale", "red_panda", "raccoon", "sloth", "koala", "crab", "kangaroo", "hedgehog", "meerkat", "chinchilla", "mouse", "capybara", "beaver", "rabbit", "lop_rabbit", "goat", "zebra", "squirrel"] and effect.kind == "impact" and effect.effect_key == ({"rooster":"feather_hit", "owl":"magic_hit", "seal":"water_hit", "giraffe":"wood_hit", "golden_monkey":"leaf_hit", "frog":"water_hit", "gecko":"hit_spark", "otter":"water_hit", "manatee":"water_hit", "dolphin":"water_hit", "orca":"voice_hit", "blue_whale":"voice_hit", "red_panda":"hit_spark", "raccoon":"hit_spark", "sloth":"hit_spark", "kangaroo":"leaf_hit", "hedgehog":"hit_spark", "meerkat":"sand_hit", "mouse":"hit_spark", "squirrel":"wood_hit", "capybara":"water_hit", "beaver":"wood_hit", "rabbit":"leaf_hit", "lop_rabbit":"leaf_hit", "goat":"blunt_hit", "zebra":"blunt_hit", "snow_leopard":"hit_spark", "black_cat":"hit_spark", "crab":"hit_spark"}.get(animal,"blunt_hit")):
				var contacts := ranged_contacts.filter(func(r):return r.recipient == effect.target_id and Time.get_ticks_msec()-r.at < 250)
				if not contacts.is_empty():
					seen[animal+"_impact"] = true
					if animal == "owl" and not effect.layers.is_empty() and effect.layers[0].frame >= mini(3, effect.layers[0].sprite_frames.get_frame_count(effect.layers[0].animation)-1):
						_check(effect.source_id == effect.target_id, "owl ordinary impact is recipient-owned after actual collision")
						_owl_sample(cat, effect, "impact_peak")
					if visual and animal=="dolphin" and not captured.has("dolphin_impact_peak") and not effect.layers.is_empty() and effect.layers[0].frame>=3:
						captured["dolphin_impact_peak"]=true
						skill_trace.append({"event":"dolphin_impact_visual_sample","frame":effect.layers[0].frame,"family":effect.effect_key,"recipient":effect.target_id,"position":str(effect.global_position)})
						_capture_snapshot("/battle_dolphin_impact_peak.png")
					if visual and not captured.has(animal+"_impact") and not effect.layers.is_empty() and effect.layers[0].frame >= 1:
						captured[animal+"_impact"] = true
						_capture_snapshot("/battle_"+animal+"_impact.png")
			if visual and animal in ["hippo", "elephant"] and effect.source_id == cat.get_instance_id() and effect.kind == "cast_resolve" and not effect.layers.is_empty():
				var phase := "wave_frame_%d" % effect.layers[0].frame
				if not captured.has(phase):
					captured[phase] = true
					_capture_snapshot("/battle_"+phase+".png")
			if visual and not captured.has(effect.kind) and not effect.layers.is_empty() and effect.layers[0].frame >= (3 if effect.kind == "heal" else 1):
				captured[effect.kind] = true
				_capture_snapshot("/battle_"+effect.kind+".png")
	_check(seen.has("release") and seen.has("impact"), "actual release and accepted contact trigger separate effects")
	_check(seen.has("heal"), "effective heal triggers ring")
	if animal == "rhino":
		_check(seen.get("native_cast",false), "formal AI starts reviewed rhino cast artwork")
		_check(seen.get("charge_pose_hold",false), "formal AI retains ready pose during real charge")
		_check(seen.has("movement") and seen.has("skill_hit"), "formal charge travels before accepted skill contact")
	if animal == "hippo":
		_check(seen.get("native_cast",false), "formal AI starts reviewed hippo cast artwork")
		_check(seen.has("cast_resolve") and seen.has("skill_hit"), "formal ground wave and accepted skill contact are connected")
	if animal == "elephant":
		_check(seen.get("attack_cast_fallback",false), "formal AI reuses reviewed elephant stamp for skill")
		_check(seen.has("cast_resolve") and seen.has("skill_hit") and seen.has("shield") and seen.has("status"), "formal skill connects wave, accepted hits, shield and debuff status")
	if animal == "giraffe":
		_check(seen.get("attack_cast_fallback",false), "formal AI reuses reviewed directional giraffe body for volley")
		_check(seen.has("giraffe_release") and seen.has("giraffe_impact"), "giraffe own ordinary ranged release and contact captured")
		_check(seen.has("giraffe_skill_link") and seen.has("giraffe_skill_hit"), "giraffe own accepted volley paths and contact captured")
	if animal == "gorilla":
		_check(seen.get("native_cast",false), "formal AI starts reviewed gorilla sweep artwork")
		_check(seen.has("gorilla_release") and seen.has("gorilla_impact"), "gorilla own ordinary punch and accepted contact captured")
		_check(seen.has("gorilla_cast_resolve") and seen.has("gorilla_skill_hit"), "gorilla own palm sweep and accepted skill contact captured")
	if animal == "macaque":
		_check(seen.has("macaque_release") and seen.has("macaque_impact"), "macaque own short punch and accepted contact captured")
		_check(seen.has("macaque_stack"), "macaque actual consecutive-hit passive appears on the normal board")
	if animal == "golden_monkey":
		_check(seen.get("attack_cast_fallback",false), "formal AI uses reviewed body for ally support")
		_check(seen.has("golden_monkey_release") and seen.has("golden_monkey_impact"), "own leaf projectile and accepted ordinary contact captured")
		_check(seen.has("golden_monkey_status") and seen.has("golden_monkey_passive_hit") and seen.has("golden_monkey_heal"), "real ally support, cofire contact and partner heal captured")
		_check(seen.has("golden_monkey_partner_heal"), "support heal belongs to an actual ally")
		if visual: _check(captured.has("partner_heal") and captured.has("gold_leaf_flight"), "actual ally-heal and leaf-flight visuals captured")
	if animal == "turtle":
		_check(seen.get("native_cast",false) and seen.has("shell_pose_hold"), "reactive shell holds reviewed native body in formal combat")
		_check(seen.has("own_shell_guard") and seen.has("shell_recovered"), "real guard effect and body release follow defensive status")
		_check(seen.has("turtle_release") and seen.has("turtle_impact"), "own bite and accepted contact resume outside shell protection")
	if animal == "frog":
		_check(seen.get("attack_cast_fallback",false), "real frog skill reuses reviewed directional body")
		_check(seen.has("frog_release") and seen.has("frog_tongue_flight") and seen.has("frog_impact"), "actual ordinary tongue release, tether flight and accepted water contact")
		_check(seen.has("frog_skill_link") and seen.has("frog_skill_hit") and seen.has("frog_status") and seen.has("frog_actual_attack_slow"), "accepted skill path, contact and recipient attack slow connected")
		if visual: _check(captured.has("tongue_flight") and captured.has("native_cast") and captured.has("frog_skill_hit"), "formal frog body, tongue and skill contact visually captured")
	if animal == "gecko":
		_check(seen.has("gecko_release") and seen.has("gecko_impact"),"formal own claw strike and accepted contact")
		_check(seen.has("gecko_actual_defense") and seen.has("gecko_shield") and seen.has("gecko_status") and seen.has("gecko_escape"),"real low-health shield, haste and escape effects")
		_check(seen.has("gecko_reviewed_pose_snapshot") and skill_trace.filter(func(r):return r.event=="escape").size()==1,"one real escape snapshots the newly reviewed body")
		if visual: _check(captured.has("gecko_escape_pose") and captured.has("gecko_impact"),"actual formal contact and escape visuals captured")
	if animal == "crocodile":
		_check(seen.has("crocodile_release") and seen.has("crocodile_impact"),"formal own bite and accepted physical contact")
		_check(seen.get("attack_cast_fallback",false),"actual lock-bite skill uses reviewed directional jaw artwork")
		_check(seen.has("crocodile_cast_resolve") and seen.has("crocodile_skill_hit") and seen.has("crocodile_status") and seen.has("crocodile_actual_attack_slow"),"real lock bite connects release, recipient bite and attack-speed slow")
		if visual: _check(captured.has("native_cast") and captured.has("crocodile_skill_hit") and captured.has("crocodile_impact"),"formal body and separate attack/skill effects captured")
	if animal == "otter":
		_check(seen.has("otter_release") and seen.has("otter_water_flight") and seen.has("otter_impact"),"formal water release, physical flight and accepted target contact")
		_check(seen.has("otter_opening_gesture") and seen.has("otter_opening_guard") and seen.has("otter_actual_partner_shield"),"actual opening forepaw gesture and ally wood shield")
		_check(cat.stats.max_mana==0,"opening remains passive, no invented active mana skill")
		if visual: _check(captured.has("otter_opening") and captured.has("otter_impact") and captured.has("otter_projectile"),"formal opening and ordinary combat visually captured")
	if animal=="seal":
		_check(seen.has("seal_normal_frame4") and seen.has("seal_release") and seen.has("seal_actual_flight") and seen.has("seal_impact") and not ranged_contacts.is_empty(),"seal actual AI frame4 release, projectile travel and accepted ordinary contact")
		_check(seen.has("seal_ai_cast") and seen.get("attack_cast_fallback",false) and seen.has("seal_cast_resolve"),"seal actual mana AI uses reviewed attack body for native wave cast")
		_check(seen.has("seal_skill_hit_bound") and seen.has("seal_wave_bound"),"seal accepted skill recipients and projected wave have their own correct art")
		var casts: Dictionary=seen.get("seal_cast_receipts",{})
		_check(not casts.is_empty() and casts.values().any(func(receipt):return not receipt.hits.is_empty() and receipt.links==1),"seal real native cast accepts1to3 victims and emits one wave")
		_check(not skill_trace.any(func(entry):return entry.event in ["heal","cleanse","shield","status","zone","movement"]),"seal native skill adds no invented healing, control, DOT zone or charge")
		if visual: _check(captured.has("native_cast") and captured.has("seal_release") and captured.has("seal_flight") and captured.has("seal_impact") and captured.has("seal_cast_resolve") and captured.has("seal_skill_hit") and captured.has("seal_skill_link"),"seal formal body, ordinary water flight/contact and native wave/contact captured for separate visual review")
	if animal=="dolphin":
		_check(seen.has("dolphin_release") and seen.has("dolphin_projectile") and seen.has("dolphin_impact") and not ranged_contacts.is_empty(),"actual sonic release, ranged travel and accepted enemy contact")
		_check(seen.get("attack_cast_fallback",false) and seen.has("dolphin_ai_cast") and seen.has("dolphin_cast_resolve"),"formal AI spends mana and casts through reviewed body")
		_check(seen.get("dolphin_healed_recipients",[]).filter(func(id):return id!=cat.get_instance_id()).size()>=2 and seen.has("dolphin_partner_heal_bound"),"native purification benefits real distinct injured partners")
		var required: Array=seen.get("dolphin_fixture_patients",[])
		_check(required.size()==2 and seen.get("dolphin_heal_casts",{}).values().any(func(group):return required.all(func(id):return id in group)),"one native cast benefits both supplied real partners")
		_check(seen.has("dolphin_actual_cleanse") and seen.has("dolphin_cleanse_bound") and seen.has("dolphin_actual_link") and seen.has("dolphin_skill_link"),"native cleanse and accepted-benefit path own their actual visuals")
		var patient=instance_from_id(int(seen.get("dolphin_cleanse_patient",0)))
		_check(is_instance_valid(patient) and patient.unit_ai.enabled and patient.can_act(),"native cleansing restores afflicted partner activity")
		_check(skill_trace.any(func(r):return r.event=="cast_resolve" and r.frame==4 and r.action=="cast"),"actual purification release synchronizes with contact4")
		if visual: _check(captured.has("native_cast") and captured.has("dolphin_release") and captured.has("dolphin_projectile") and captured.has("dolphin_impact") and captured.has("dolphin_cast_resolve") and captured.has("dolphin_partner_heal") and captured.has("dolphin_cleanse") and captured.has("dolphin_skill_link"),"formal reviewed body, all sonic attack and native purification effects captured")
		if visual: _check(captured.has("dolphin_projectile_midflight") and captured.has("dolphin_impact_peak"),"actual traveled projectile and later contact-art phase captured for visual inspection")

	if animal == "manatee":
		_check(seen.has("manatee_release") and seen.has("manatee_water_flight") and seen.has("manatee_impact"),"formal ordinary water orb release, flight and accepted contact")
		_check(seen.get("attack_cast_fallback",false) and seen.has("manatee_cast_resolve"),"real support AI uses reviewed body and native release")
		_check(seen.get("manatee_actual_tide_mark",false) and seen.has("manatee_tide_visual") and seen.has("manatee_partner_heal"),"real hurt mark and recipient water heal connected")
		_check(skill_trace.filter(func(r):return r.event=="heal").size()>=2,"native support heals actual recipients")
		if visual: _check(captured.has("native_cast") and captured.has("manatee_impact") and captured.has("manatee_projectile") and captured.has("manatee_partner_heal"),"formal body and water combat/support visuals captured")
	if animal == "orca":
		_check(seen.has("orca_release") and seen.has("orca_impact"),"formal magic melee voice release and accepted contact")
		_check(seen.get("attack_cast_fallback",false) and seen.has("orca_cast_resolve") and seen.has("orca_skill_hit"),"native voice skill uses reviewed directional body with release and accepted hit")
		_check(seen.has("orca_actual_magic_break") and seen.has("orca_break_visual"),"actual MR reduction and owned status art connected")
		_check(not seen.has("orca_projectile"),"no invented orca projectile")
		if visual: _check(captured.has("native_cast") and captured.has("orca_impact") and captured.has("orca_cast_resolve") and captured.has("orca_status"),"formal body, sound hit/release and resistance break shader captured")
	if animal == "blue_whale":
		_check(seen.has("blue_whale_release") and seen.has("blue_whale_projectile") and seen.has("blue_whale_impact"),"formal sound release, physical projectile and accepted ordinary hit")
		_check(seen.get("attack_cast_fallback",false) and seen.has("blue_whale_cast_resolve"),"native area cast holds reviewed directional body and releases sound")
		_check(seen.has("blue_whale_area_burst") and seen.has("blue_whale_skill_hit"),"native locked-area tide and actual recipient contact connected")
		if visual: _check(captured.has("native_cast") and captured.has("blue_whale_impact") and captured.has("blue_whale_projectile") and captured.has("blue_whale_area_burst") and captured.has("blue_whale_area_peak") and captured.has("blue_whale_skill_hit"),"actual formal body, sound flight, full area wave and hit visuals captured")
	if animal == "red_panda":
		_check(seen.has("red_panda_release") and seen.has("red_panda_impact"), "formal own claw release and accepted melee contact")
		_check(seen.get("red_panda_charge_reserved", false) and seen.has("red_panda_charge_mark") and seen.has("red_panda_charge_consumed"), "real dodge reserves one visible charge then AI consumes it")
		_check(seen.has("red_panda_evade") and seen.has("red_panda_actual_pose_snapshot") and seen.has("red_panda_passive_hit"), "native dodge outline and real counter contact connected")
		_check(cat.stats.max_mana == 0, "red panda remains a passive-only animal")
		if not baseline:
			_check(skill_trace.any(func(r):return r.event == "passive_hit" and r.frame == 4 and r.action == "attack"), "formal counter contact shares reviewed attack frame4")
		if visual: _check(captured.has("red_panda_evade_pose") and captured.has("red_panda_impact") and captured.has("red_panda_passive_hit") and captured.has("red_panda_stack"), "real formal dodge, charge, ordinary contact and counter visually captured")
	if animal == "raccoon":
		_check(seen.has("raccoon_release") and seen.has("raccoon_impact"), "own actual claw release and accepted ordinary contact")
		_check(seen.get("attack_cast_fallback",false) and seen.has("raccoon_skill_hit"), "real reserved native cast reuses reviewed body")
		_check(seen.has("raccoon_actual_weakness") and seen.has("raccoon_weakness_art_bound"), "real28percent weakness owns target sign")
		_check(skill_trace.any(func(r):return r.event == "skill_hit" and r.frame == 4 and r.action == "cast"), "formal native skill connects to current contact4")
		_check(skill_trace.any(func(r):return r.event == "stack"), "accepted full-mana hit creates native reserve marker")
		if visual: _check(captured.has("native_cast") and captured.has("raccoon_skill_hit") and captured.has("raccoon_impact") and captured.has("raccoon_status"), "formal new body, ordinary contact, native claw and weakness visually captured")
	if animal == "sloth":
		_check(seen.has("sloth_release") and seen.has("sloth_impact"), "formal sloth claw and accepted ordinary contact")
		_check(seen.has("sloth_native_rest") and skill_trace.any(func(r):return r.event=="heal" and r.target==r.actor), "real six-second self-rest owns its heal ring")
		_check(cat.stats.max_mana==0 and not cat.get_animal_passives().can_start_skill(cat), "sloth remains native passive-only")
		if visual: _check(captured.has("sloth_release") and captured.has("sloth_impact") and captured.has("sloth_native_rest"), "formal current body, contact and native rest visually captured")
	if animal == "crab":
		_check(seen.has("crab_release") and seen.has("crab_impact"),"formal own ordinary pincer and accepted hit")
		_check(seen.get("native_cast",false) and seen.has("crab_cast_resolve") and seen.has("crab_skill_hit"),"formal clamp uses reviewed native cast body")
		_check(seen.has("crab_actual_clamp") and seen.has("crab_disarm_bound"),"actual disarmed opponent owns control sign")
		_check(seen.has("crab_actual_shell") and seen.has("crab_armor_bound"),"actual first incoming hit owns armor sign")
		_check(skill_trace.any(func(r):return r.event=="cast_resolve" and r.frame==4 and r.action=="cast"),"native clamp ties to current contact4")
		if visual: _check(captured.has("native_cast") and captured.has("crab_release") and captured.has("crab_impact") and captured.has("crab_skill_hit") and captured.has("crab_disarm") and captured.has("crab_armor"),"formal body, ordinary contact, skill hit, disarm and armor captured")
	if animal == "koala":
		_check(seen.has("koala_release") and seen.has("koala_impact"),"formal koala ordinary release and accepted contact")
		_check(seen.get("native_cast",false) and seen.has("koala_cast_resolve"),"formal native hold uses reviewed cast body")
		_check(seen.has("koala_actual_hold") and seen.has("koala_status_bound"),"formal disarm sign belongs to actual hold target")
		_check(seen.has("koala_actual_guard") and seen.has("koala_guard_bound"),"formal first accepted hit grants owned guard")
		_check(skill_trace.any(func(r):return r.event=="cast_resolve" and r.frame==4 and r.action=="cast"),"formal skill release tied to current contact4")
		_check(skill_trace.any(func(r):return r.event=="shield" and r.frame==4 and r.action=="attack"),"formal first-hit shield tied to current attack contact4")
		if visual: _check(captured.has("native_cast") and captured.has("koala_impact") and captured.has("koala_hold") and captured.has("koala_guard"),"formal new cast, accepted contact, disarm and shield captured")
	if animal == "kangaroo":
		_check(seen.has("kangaroo_release") and seen.has("kangaroo_impact"),"formal magic melee release and actual accepted contact")
		_check(seen.get("native_cast",false) and seen.has("kangaroo_cast_resolve"),"formal native rescue uses reviewed cast body")
		_check(seen.has("kangaroo_heal_bound") and seen.has("kangaroo_guard_bound") and seen.has("kangaroo_retreat_bound"),"actual rescued ally owns healing, one-hit guard and retreat effects")
		_check(skill_trace.any(func(r):return r.event=="cast_resolve" and r.frame==4 and r.action=="cast"),"native rescue release tied to reviewed cast contact4")
		_check(skill_trace.any(func(r):return r.event=="heal") and skill_trace.any(func(r):return r.event=="movement"),"real native rescue events executed")
		if visual: _check(captured.has("native_cast") and captured.has("kangaroo_impact") and captured.has("kangaroo_rescue_heal") and captured.has("kangaroo_rescue_status") and captured.has("kangaroo_rescue_movement"),"formal cast, contact, ally heal/guard/retreat captured")
	if animal == "hedgehog":
		_check(seen.has("hedgehog_release") and seen.has("hedgehog_projectile") and seen.has("hedgehog_impact"),"formal own sending, quill flight and accepted physical hit")
		_check(seen.get("hedgehog_actual_reflection",false) and seen.has("hedgehog_reflection_bound"),"native accepted melee hit retaliates against actual attacker")
		_check(skill_trace.any(func(r):return r.event=="reflect") and skill_trace.any(func(r):return r.event=="skill_link"),"native reflection contact and cosmetic path connected")
		_check(cat.stats.max_mana==0 and not cat.get_animal_passives().can_start_skill(cat),"hedgehog retains native passive-only semantics")
		if visual: _check(captured.has("hedgehog_release") and captured.has("hedgehog_projectile") and captured.has("hedgehog_impact") and captured.has("hedgehog_reflect") and captured.has("hedgehog_skill_link"),"formal new body, ordinary quill and recipient retaliation captured")
	if animal == "meerkat":
		_check(seen.get("attack_cast_fallback",false),"formal AI uses reviewed body for native sand skill")
		_check(seen.has("meerkat_release") and seen.has("meerkat_projectile") and seen.has("meerkat_impact"),"own ordinary sand release, flight and accepted hit")
		_check(seen.has("meerkat_cast_resolve") and seen.has("meerkat_skill_link") and seen.has("meerkat_skill_hit"),"owned native skill release, target path and contact")
		var sand_contacts := skill_trace.filter(func(r):return r.event in ["cast_resolve","skill_hit","skill_link"])
		_check(not sand_contacts.is_empty() and sand_contacts.all(func(r):return r.frame==4 and r.action=="cast"),"every native sand release, link and hit connects actual contact4")
		if visual: _check(captured.has("meerkat_release") and captured.has("meerkat_projectile") and captured.has("meerkat_impact") and captured.has("meerkat_skill_hit") and captured.has("meerkat_skill_link"),"formal new body and actual recipient sand effects captured")
	if animal == "chinchilla":
		_check(seen.has("chinchilla_release") and seen.has("chinchilla_impact"),"own ordinary bite and accepted recipient contact")
		_check(seen.get("chinchilla_actual_resist",false) and seen.has("chinchilla_resist_bound"),"native magic life damage owns resistance and sand guard")
		_check(seen.has("chinchilla_resist_expired") and skill_trace.any(func(r):return r.event=="status_end"),"native four-second expiration ends defensive visual")
		_check(skill_trace.filter(func(r):return r.event=="status" and r.key=="resist").size()==1,"resistance visual triggers once per battle")
		_check(cat.stats.max_mana==0 and not cat.get_animal_passives().can_start_skill(cat),"chinchilla remains passive-only")
		_check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==cat.get_instance_id() and e.effect_key=="sand_guard" and not e.is_queued_for_deletion()).is_empty(),"expired sand guard leaves no attached effect")
		if visual: _check(captured.has("chinchilla_release") and captured.has("chinchilla_impact") and captured.has("chinchilla_status"),"formal new body, bite contact and native guard captured")
	if animal=="squirrel":
		_check(seen.has("squirrel_release") and seen.has("squirrel_projectile") and seen.has("squirrel_impact"),"formal AI throw, separate flight and first accepted contact")
		_check(ranged_contacts.size()>=4 and seen.has("squirrel_bounce_origin") and seen.has("squirrel_passive_hit") and seen.has("squirrel_skill_link"),"four real AI contacts own native bounce and target effect")
		_check(cat.stats.max_mana==0 and not cat.get_animal_passives().can_start_skill(cat),"squirrel remains passive-only")
		if visual:_check(captured.has("squirrel_release") and captured.has("squirrel_projectile") and captured.has("squirrel_impact") and captured.has("squirrel_passive_hit") and captured.has("squirrel_skill_link"),"formal current body and both real recipient effects captured")
	if animal == "mouse":
		_check(seen.has("mouse_release") and seen.has("mouse_projectile") and seen.has("mouse_impact"),"own physical throw, flight and accepted recipient contact")
		_check(seen.get("mouse_armor_bound", false),"armor break shader is bound to the actual debuff recipient")
		var armor_events := skill_trace.filter(func(r):return r.event=="status" and r.key=="armor_break")
		_check(not armor_events.is_empty() and armor_events.all(func(r):return r.stacks>=1 and r.stacks<=3) and armor_events.any(func(r):return r.stacks==3),"real repeated AI hits grow armor marks up to three")
		_check(cat.stats.max_mana==0 and not cat.get_animal_passives().can_start_skill(cat),"no invented active skill")
		if visual: _check(captured.has("mouse_release") and captured.has("mouse_projectile") and captured.has("mouse_impact") and captured.has("mouse_status"),"formal current body and all native attack/passive effect phases captured")
	if animal == "capybara":
		_check(seen.has("capybara_release") and seen.has("capybara_projectile") and seen.has("capybara_impact"),"own water release, physical flight and accepted contact")
		_check(seen.get("attack_cast_fallback",false) and seen.has("capybara_cast_resolve"),"native support uses current reviewed body")
		_check(seen.has("capybara_aura_bound") and seen.has("capybara_partner_heal"),"native recipient HOT and separate water ring connected")
		_check(skill_trace.any(func(r):return r.event=="cast_resolve" and r.frame==4 and r.action=="cast"),"native healing release on reviewed contact4")
		if visual: _check(captured.has("native_cast") and captured.has("capybara_impact") and captured.has("capybara_projectile") and captured.has("capybara_aura") and captured.has("capybara_partner_heal"),"formal water flight, body, recipient aura and healing captured")
	if animal == "beaver":
		_check(seen.has("beaver_release") and seen.has("beaver_projectile") and seen.has("beaver_impact"),"own wood release, physical flight and accepted contact")
		_check(seen.get("native_cast",false) and seen.has("beaver_cast_resolve"),"native dam uses dedicated reviewed cast body")
		_check(seen.has("beaver_shield_bound") and seen.has("beaver_anchor_bound") and seen.has("beaver_anchor_consumed"),"native partner shield and single-use pull guard connected")
		_check(skill_trace.any(func(r):return r.event=="cast_resolve" and r.frame==4 and r.action=="cast"),"dam release at reviewed contact4")
		_check(skill_trace.filter(func(r):return r.event=="guard" and r.key=="guard").size()==1,"one anchor visual for one consumed pull resistance")
		if visual: _check(captured.has("native_cast") and captured.has("beaver_impact") and captured.has("beaver_projectile") and captured.has("beaver_shield") and captured.has("beaver_anchor"),"formal body, wood flight, shield and anchor captured")
	if animal == "rabbit":
		_check(seen.has("rabbit_release") and seen.has("rabbit_projectile") and seen.has("rabbit_impact"),"own magic leaf release, flight and accepted contact")
		_check(seen.get("attack_cast_fallback",false) and seen.has("rabbit_cast_resolve"),"native support uses current reviewed body")
		_check(seen.has("rabbit_aura_bound") and seen.has("rabbit_partner_heal"),"native recipient HOT and separate grass ring connected")
		_check(skill_trace.any(func(r):return r.event=="cast_resolve" and r.frame==4 and r.action=="cast"),"native healing release on reviewed contact4")
		if visual: _check(captured.has("native_cast") and captured.has("rabbit_impact") and captured.has("rabbit_projectile") and captured.has("rabbit_aura") and captured.has("rabbit_partner_heal"),"formal leaf flight, body, recipient aura and healing captured")
	if animal == "lop_rabbit":
		_check(seen.has("lop_rabbit_release") and seen.has("lop_rabbit_impact") and ranged_contacts.size()>=3,"AI melee hits own release, accepted contact and nursing charge")
		_check(seen.has("lop_rabbit_aura_bound") and seen.has("lop_rabbit_partner_heal"),"native nursing jobs own recipient aura and direct/tick heal")
		_check(cat.stats.max_mana==0 and not cat.get_animal_passives().can_start_skill(cat),"lop rabbit remains passive-only")
		_check(not skill_trace.any(func(r):return r.event in ["cast_start","cast_resolve","skill_link"]),"no invented active cast")
		if visual: _check(captured.has("lop_rabbit_release") and captured.has("lop_rabbit_impact") and captured.has("lop_rabbit_aura") and captured.has("lop_rabbit_partner_heal"),"formal current body, accepted hit and native nursing captured")
	if animal == "goat":
		_check(seen.has("goat_release") and seen.has("goat_impact") and not ranged_contacts.is_empty(),"AI melee horn release and accepted ordinary contact")
		_check(seen.has("goat_passive_hit") and seen.has("goat_actual_push") and seen.has("goat_movement") and seen.has("goat_armor_bound"),"native strengthened hit, real knockback and self armor connected")
		_check(cat.stats.max_mana==0 and not cat.get_animal_passives().can_start_skill(cat),"goat remains passive-only")
		_check(not skill_trace.any(func(r):return r.event in ["cast_start","cast_resolve","skill_link"]),"no invented active cast")
		if visual: _check(captured.has("goat_release") and captured.has("goat_impact") and captured.has("goat_passive_hit") and captured.has("goat_movement") and captured.has("goat_status"),"formal body, accepted hits, knockback and armor captured")
	if animal=="zebra":
		_check(seen.has("zebra_release") and seen.has("zebra_impact") and not ranged_contacts.is_empty(),"AI owns ordinary forehoof attacks")
		_check(float(seen.get("zebra_observed_travel",0))>=80.0 and seen.has("zebra_movement"),"real navigation-driven pursuit travels before charge")
		_check(seen.has("zebra_ready_bound") and seen.has("zebra_passive_hit") and seen.has("zebra_ready_consumed"),"actual reserve, accepted empowered contact and consumption observed")
		_check(cat.stats.max_mana==0 and not cat.get_animal_passives().can_start_skill(cat),"zebra remains passive-only")
		_check(not skill_trace.any(func(r):return r.event in ["cast_start","cast_resolve","skill_link"]),"no fabricated active skill")
		if visual: _check(captured.has("zebra_release") and captured.has("zebra_impact") and captured.has("zebra_passive_hit") and captured.has("zebra_movement") and captured.has("zebra_stack"),"formal current body and all native effects captured")
	if animal=="black_cat":
		_check(seen.has("black_cat_release") and seen.has("black_cat_impact") and not ranged_contacts.is_empty(),"actual AI ordinary claw release and accepted contact")
		_check(seen.get("native_cast",false) and seen.has("black_travel_pose_held") and float(seen.get("black_landing_travel",0))>1.0,"actual pursuit travels with new cast body")
		_check(seen.has("black_cat_cast_resolve") and seen.has("black_cat_movement") and seen.has("black_cat_skill_hit"),"native pursuit release, travel and victim claw connected")
		_check(seen.has("black_kill_haste") and seen.has("black_native_afterimage"),"real accepted kill owns haste and current-body shadow trail")
		_check(skill_trace.any(func(r):return r.event=="cast_resolve" and r.frame==4 and r.action=="cast"),"pursuit release matches frame4")
		if visual:_check(captured.has("native_cast") and captured.has("black_cat_release") and captured.has("black_cat_impact") and captured.has("black_cat_cast_resolve") and captured.has("black_cat_movement") and captured.has("black_cat_skill_hit") and captured.has("black_cat_status") and captured.has("black_native_afterimage"),"formal current body and all native pursuit/kill effects captured")
	if animal=="snow_leopard":
		_check(seen.has("snow_leopard_release") and seen.has("snow_leopard_impact"),"own ordinary claw release and accepted hit")
		# Enemies approach during windup; valid travel can be shorter than25px.
		# Fixed-distance80px behavior is covered separately in all24 native cases.
		_check(seen.get("native_cast",false) and seen.has("snow_travel_pose_held") and float(seen.get("snow_landing_travel",0))>1.0,"actual AI pounce travels with new cast body")
		_check(seen.has("snow_leopard_cast_resolve") and seen.has("snow_leopard_movement") and seen.has("snow_leopard_skill_hit") and seen.has("snow_actual_break"),"native release, movement, landing and first-hit break connected")
		_check(skill_trace.any(func(r):return r.event=="cast_resolve" and r.frame==4 and r.action=="cast"),"pounce release ties to frame4")
		_check(not cat.get_animal_passives()._state(cat).has("snow_target"),"one-use landing mark consumed by ordinary attack")
		if visual:_check(captured.has("native_cast") and captured.has("snow_leopard_release") and captured.has("snow_leopard_impact") and captured.has("snow_leopard_cast_resolve") and captured.has("snow_leopard_movement") and captured.has("snow_leopard_skill_hit") and captured.has("snow_leopard_status"),"formal body and all native pounce/contact effects captured")
	if animal == "owl":
		_check(seen.has("owl_normal_frame4") and seen.has("owl_actual_flight") and seen.has("owl_impact") and not ranged_contacts.is_empty(), "owl formal AI releases at4, flies and really contacts an enemy")
		_check(seen.has("owl_ai_cast") and (seen.get("native_cast",false) or seen.get("attack_cast_fallback",false)), "owl native80mana AI casts with the installed directional body")
		_check(owl_casts.values().any(func(r):return r.get("releases",0)==1 and r.get("hits",0)==1 and r.get("links",0)==1 and r.get("ended",false)), "owl actual1.1s charge accepts one magic hit and one result snapshot")
		_check(seen.has("owl_skill_hit_bound") and seen.has("owl_skill_link_bound"), "owl skill art belongs to accepted victim and path")
		if visual:
			for key in ["attack_contact4","release_peak","projectile_midflight","impact_peak","charge_peak","cast_resolve_peak","skill_hit_peak","skill_link_peak"]:
				_check(owl_samples.has(key), "owl tier%d actual screenshot: %s" % [requested_tier,key])
			_check(captured.has("native_cast"), "owl native cast body screenshot")
	if animal == "rooster": _finish_rooster_checks()
	# Check finite lifetime in the real arena without combat creating new instances.
	for actor in get_nodes_in_group("player_units") + get_nodes_in_group("enemy_units"):
		actor.unit_ai.enabled = false
		actor.attack_timer.stop()
		actor.skin.stop()
	if animal == "owl":
		if node_added.is_connected(_observe_owl_release): node_added.disconnect(_observe_owl_release)
		await create_timer(2.0).timeout
		_check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==cat.get_instance_id() and e.kind in ["cast_start","cast_resolve","skill_hit","skill_link"] and not e.is_queued_for_deletion()).is_empty(), "owl completed charge and finite native result art clear")
		_check(cat.get_animal_passives()._visual_casts.values().all(func(c):return cat.get_animal_passives()._ref(c.actor)!=cat), "owl has no stale tracked charge")
	if animal=="seal":
		if seal_release_observer.is_valid() and node_added.is_connected(seal_release_observer): node_added.disconnect(seal_release_observer)
		await create_timer(1.0).timeout
		_check(get_nodes_in_group("animal_combat_fx").filter(func(effect):return effect.source_id==cat.get_instance_id() and effect.kind in ["cast_resolve","skill_hit","skill_link"] and not effect.is_queued_for_deletion()).is_empty(),"seal finite native release, impacts and wave leave no stale art")
		seen["seal_native_fx_expired"]=true
	if animal == "crab":
		await create_timer(3.2).timeout
		_check(not cat.effects.timed_modifiers.has("animal_crab"),"native first-hit armor expires")
		_check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==cat.get_instance_id() and e.effect_key in ["armor_sign","disarm_sign"] and not e.is_queued_for_deletion()).is_empty(),"native finite statuses leave no stale armor or control art")
		seen["crab_status_expired"]=true
	if animal == "mouse":
		# Let in-flight shots resolve and their real four-second debuffs expire.
		await create_timer(5.0).timeout
		_check(_armor_shader_cleared("animal_mouse"),"native expiration removes the target armor break shader")
		_check(skill_trace.any(func(r):return r.event=="status_end"),"formal native expiry observed")
		seen["mouse_armor_expired"]=true
	if animal == "capybara":
		await create_timer(5.0).timeout
		_check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==cat.get_instance_id() and e.effect_key=="water_aura" and not e.is_queued_for_deletion()).is_empty(),"native four-tick duration leaves no water aura")
		_check(skill_trace.any(func(r):return r.event=="status_end"),"formal HOT expiry observed")
		seen["capybara_aura_expired"]=true
	if animal == "beaver":
		await create_timer(5.5).timeout
		_check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==cat.get_instance_id() and e.effect_key=="wood_shield" and not e.is_queued_for_deletion()).is_empty(),"native dam duration leaves no shield art")
		_check(skill_trace.any(func(r):return r.event=="status_end"),"formal dam expiry observed")
		seen["beaver_shield_expired"]=true
	if animal == "rabbit":
		await create_timer(5.0).timeout
		_check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==cat.get_instance_id() and e.effect_key=="grass_aura" and not e.is_queued_for_deletion()).is_empty(),"native four-tick duration leaves no grass aura")
		_check(skill_trace.any(func(r):return r.event=="status_end"),"formal HOT expiry observed")
		seen["rabbit_aura_expired"]=true
	if animal == "lop_rabbit":
		# A banked charge may fire once after its four-second cooldown.
		# Allow that genuine final three-tick nursing job to expire too.
		await create_timer(8.1).timeout
		_check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==cat.get_instance_id() and e.effect_key=="grass_aura" and not e.is_queued_for_deletion()).is_empty(),"native nursing duration leaves no recipient aura")
		_check(skill_trace.any(func(r):return r.event=="status_end"),"formal nursing expiry observed")
		seen["lop_rabbit_aura_expired"]=true
	if animal == "goat":
		await create_timer(4.5).timeout
		_check(not cat.effects.timed_modifiers.has("animal_goat"),"native four-second armor expired")
		_check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==cat.get_instance_id() and e.effect_key=="armor_sign" and not e.is_queued_for_deletion()).is_empty(),"native expiration removes self armor marker")
		_check(skill_trace.any(func(r):return r.event=="status_end"),"formal armor expiry observed")
		seen["goat_armor_expired"]=true
	if animal=="black_cat":
		await create_timer(3.5).timeout
		_check(not cat.effects.buffs.has("animal_black_cat"),"native3second kill haste expires")
		_check(get_nodes_in_group("animal_combat_fx").filter(func(e):return e.source_id==cat.get_instance_id() and e.effect_key=="speed_lines" and not e.is_queued_for_deletion()).is_empty(),"no stale speed or shadow trail after expiry")
		seen["black_haste_expired"]=true
	if animal=="snow_leopard":
		await create_timer(4.5).timeout
		_check(_armor_shader_cleared("animal_snow"),"native armor break expires without stale shader marks")
		_check(skill_trace.any(func(r):return r.event=="status_end"),"real debuff expiration observed")
		seen["snow_break_expired"]=true
	var temporary: Node2D = fx.emit_on(cat,"hit",cat.get_battle_center())
	await create_timer(float(temporary.lifetime) + .1).timeout
	_check(not is_instance_valid(temporary), "one-shot removes itself")
	var ring: Node2D = fx.emit_on(cat,"heal",cat.get_battle_center())
	cat.freeze_after_battle()
	await process_frame
	await process_frame
	_check(not is_instance_valid(ring), "combat end clears attached effect")
	change_scene_to_file("res://scenes/main/main.tscn")
	await scene_changed
	await process_frame
	_check(get_nodes_in_group("pixelfx_trial").is_empty(), "scene exit leaves no effects")
	_finish()

func _space_snow_followup(actor: Node, target: Node) -> void:
	# The native pounce can select support behind other enemies. Move unrelated
	# enemies aside in this QA room so the next real AI attack reaches the mark.
	# Do not set snow_target, force an attack, or change production targeting.
	var navigation=root.get_node("UnitNavigation")
	var bounds: Rect2=navigation.walkable_bounds.grow(-32.0)
	for other in get_nodes_in_group("enemy_units"):
		if other==target:continue
		other.unit_ai.enabled=false;other.attack_timer.stop()
		var best: Vector2=other.get_battle_center()
		var clearance:=0.0
		for x in range(ceili(bounds.position.x),floori(bounds.end.x),16):
			for y in range(ceili(bounds.position.y),floori(bounds.end.y),16):
				var point:=Vector2(x,y)
				if not navigation.can_occupy_position(other,point):continue
				var distance:=minf(point.distance_to(actor.get_battle_center()),point.distance_to(target.get_battle_center()))
				if distance>clearance:clearance=distance;best=point
		_check(clearance>180.0 and navigation.teleport_unit(other,best,false),"QA board can separate unrelated enemy from native landing target")
		skill_trace.append({"event":"fixture_other_enemy_spacing","recipient":other.get_instance_id(),"point":str(best),"clearance":clearance})

func _space_zebra_approach(actor: Node) -> bool:
	var navigation=root.get_node("UnitNavigation")
	var original: Vector2=actor.get_battle_center()
	var opponents:=get_nodes_in_group("enemy_units")
	actor.unit_ai.enabled=false;actor.attack_timer.stop()
	# Choose actual legal board space rather than assuming a 300px circle fits
	# around every enemy in the generated room. Real travel remains asserted80px.
	var bounds: Rect2=navigation.walkable_bounds.grow(-32.0)
	var best:=original
	var clearance:=0.0
	for x in range(ceili(bounds.position.x),floori(bounds.end.x),16):
		for y in range(ceili(bounds.position.y),floori(bounds.end.y),16):
			var point:=Vector2(x,y)
			if not navigation.can_occupy_position(actor,point):continue
			var nearest:=INF
			for other in opponents:nearest=minf(nearest,point.distance_to(other.get_battle_center()))
			if nearest>clearance:clearance=nearest;best=point
	skill_trace.append({"event":"fixture_chase_spacing","actor":str(best),"bounds":str(bounds),"clearance":clearance})
	if clearance>=180.0 and navigation.teleport_unit(actor,best,false):
		actor.unit_ai.enabled=true
		return true
	navigation.teleport_unit(actor,original,false);actor.unit_ai.enabled=true
	return false

func _space_rhino_charge(actor: Node) -> bool:
	var navigation = root.get_node("UnitNavigation")
	var service = actor.get_animal_passives()
	var original: Vector2 = actor.get_battle_center()
	var opponents := get_nodes_in_group("enemy_units")
	actor.unit_ai.enabled = false
	actor.attack_timer.stop()
	for foe in opponents:
		for distance in [180.0, 160.0, 200.0]:
			for direction in 24:
				var point: Vector2 = foe.get_battle_center() + Vector2.from_angle(direction * TAU / 24.0) * distance
				var separated := true
				for other in opponents:
					if point.distance_to(other.get_battle_center()) < 145.0:
						separated = false
						break
				if not separated or not navigation.can_occupy_position(actor, point): continue
				if not navigation.teleport_unit(actor, point, false): continue
				if not service._straight_charge_reachable(actor, foe, 140.0, 70.0): continue
				skill_trace.append({"event":"fixture_charge_spacing", "actor":str(point), "target":str(foe.get_battle_center()), "distance":point.distance_to(foe.get_battle_center())})
				actor.unit_ai.enabled = true
				return true
	navigation.teleport_unit(actor, original, false)
	actor.unit_ai.enabled = true
	return false

func _observe_otter_opening(node: Node) -> void:
	if node.get_script() != load("res://components/pixel_combat_fx.gd"): return
	var owner = instance_from_id(node.source_id)
	if not is_instance_valid(owner) or not owner.has_method("get_battle_center") or owner.stats.get_unit_id() != "otter": return
	if node.kind == "guard" and node.effect_key == "guard_arc":
		seen["otter_opening_guard"] = true
		if owner.skin.current_action == &"attack_visual" and owner.skin.frame == 4:
			seen["otter_opening_gesture"] = true
		skill_trace.append({"event":"opening_guard","frame":owner.skin.frame,"action":str(owner.skin.current_action),"clip":str(owner.skin.animation),"source":node.source_id,"target":node.target_id})
		if visual: _capture_otter_opening.call_deferred(owner)
	elif node.kind == "shield":
		skill_trace.append({"event":"opening_shield","family":node.effect_key,"source":node.source_id,"target":node.target_id})

func _capture_otter_opening(owner: Node) -> void:
	await RenderingServer.frame_post_draw
	if is_instance_valid(owner) and owner.skin.current_action == &"attack_visual":
		captured["otter_opening"] = true
		_capture_snapshot("/battle_otter_opening.png")

func _owl_body_record(cat: Node) -> Dictionary:
	var texture = cat.skin.sprite_frames.get_frame_texture(cat.skin.animation, cat.skin.frame)
	return {"tier":cat.stats.tier,"sprite_frames":cat.skin.sprite_frames.resource_path,"clip":str(cat.skin.animation),"action":str(cat.skin.current_action),"frame":cat.skin.frame,"atlas":texture.atlas.resource_path if texture is AtlasTexture else texture.resource_path,"region":str(texture.region) if texture is AtlasTexture else "","skin_scale":str(cat.skin.scale),"skin_offset":str(cat.skin.offset),"rest_body_rect":str(cat.skin.rest_body_rect)}

func _space_owl_shot(actor: Node) -> bool:
	# Earlier generic probes let melee enemies close before observation starts.
	# Arrange one legal firing position in this real room; keep native AI, attack
	# cooldown, projectile speed, damage, hitboxes and enemy movement unchanged.
	var navigation = root.get_node("UnitNavigation")
	var opponents := get_nodes_in_group("enemy_units")
	var bounds: Rect2 = navigation.walkable_bounds.grow(-32.0)
	var best: Vector2 = actor.get_battle_center()
	var clearance := 0.0
	for x in range(ceili(bounds.position.x), floori(bounds.end.x), 16):
		for y in range(ceili(bounds.position.y), floori(bounds.end.y), 16):
			var point := Vector2(x,y)
			if not navigation.can_occupy_position(actor,point): continue
			var nearest := INF
			for foe in opponents: nearest = minf(nearest,point.distance_to(foe.get_battle_center()))
			if nearest>=180.0 and nearest<=240.0 and nearest>clearance:
				clearance=nearest;best=point
	if clearance<180.0 or not navigation.teleport_unit(actor,best,false): return false
	skill_trace.append({"event":"fixture_owl_firing_spacing","actor":str(best),"clearance":clearance,"native_ai_and_cooldown_preserved":true})
	return true

func _observe_owl_release(node: Node) -> void:
	var cat: Node = owl_actor_ref.get_ref() if owl_actor_ref else null
	if not is_instance_valid(cat) or node.get_script()!=owl_fx_script: return
	if node.source_id!=cat.get_instance_id() or node.kind!="release": return
	_check(cat.skin.current_action==&"attack" and cat.skin.frame==4, "owl real projectile release is born at contact4")
	seen["owl_normal_frame4"]=true
	var record: Dictionary=_owl_body_record(cat)
	record["event"]="normal_release"
	owl_body_events.append(record)

func _prepare_owl_checks(cat: Node, fx: Script) -> void:
	_check(cat.stats.tier==requested_tier and cat.skin.sprite_frames==cat.stats.get_sprite_frames(), "owl actual UnitSprite uses requested tier resource")
	_check(cat.stats.uses_magic_attack() and not cat.stats.is_melee() and cat.stats.attack_range==5 and cat.stats.max_mana==80 and cat.stats.starting_mana==0, "owl retains native magic ranged5 and active80mana identity")
	_check(cat.stats.ranged_attack.resource_path=="res://scenes/_projectiles/animal_magic.tscn" and cat.stats.ability.resource_path=="res://scenes/_abilities/animal_skill.tscn", "owl uses real projectile and active ability scenes")
	var resources: Array[Dictionary] = []
	for direction in cat.skin.DIRECTIONS:
		var attack := StringName("attack_"+String(direction))
		var cast := StringName("cast_"+String(direction))
		if not cat.skin.sprite_frames.has_animation(cast): cast=attack
		for clip in [attack,cast]:
			_check(cat.skin.sprite_frames.has_animation(clip), "owl directional clip exists: "+String(clip))
			if not cat.skin.sprite_frames.has_animation(clip): continue
			var frames: int=cat.skin.sprite_frames.get_frame_count(clip)
			_check(frames==8 and not cat.skin.sprite_frames.get_animation_loop(clip) and int(cat.skin.sprite_frames.get_meta("impact_frames",{}).get(String(clip),-1))==4, "owl installed clip has8frames/contact4: "+String(clip))
			if frames<=4: continue
			var texture=cat.skin.sprite_frames.get_frame_texture(clip,4)
			var atlas: String=texture.atlas.resource_path if texture is AtlasTexture else ""
			_check(atlas.begins_with("res://assets/animals/owl/") and atlas.ends_with(("cast_" if String(clip).begins_with("cast_") else "attack_")+"combat_8dir_20261102.png"), "owl installed clip binds reviewed own atlas")
			resources.append({"tier":cat.stats.tier,"sprite_frames":cat.skin.sprite_frames.resource_path,"clip":str(clip),"atlas":atlas,"frame4_region":str(texture.region) if texture is AtlasTexture else ""})
	seen["owl_installed_body_resources"]=resources
	var row: Dictionary=fx.catalog_for(cat)
	var expected: Dictionary={"release":"magic_release","projectile":"moon_feather","impact":"magic_hit","cast_windup":"moon_charge","skill_release":"magic_release","skill_projectile":"moon_feather","skill_impact":"magic_hit"}
	for slot in expected: _check(row.get(slot,"")==expected[slot], "owl native FX slot "+slot)
	# All eager probes have finished. This observer sees only real AI releases.
	owl_actor_ref=weakref(cat)
	owl_fx_script=fx
	node_added.connect(_observe_owl_release)

func _observe_owl_service(cat: Node, event: String, context: Dictionary) -> void:
	var key: String=str(context.get("cast_id",0))
	if event=="cast_start":
		if key=="0":
			# Melee disturbance refreshes the same token and omits cast_id.
			_check(is_equal_approx(float(context.get("opacity",1)),.55) and owl_casts.values().any(func(r):return r.token==context.get("token","") and not r.get("ended",false)), "owl dim refresh belongs to an existing native charge")
			return
		_check(not owl_casts.has(key) and cat.stats.mana==0 and cat.effects.cast_locked and context.get("target")==cat, "owl native AI spends80mana and starts one caster-owned charge")
		_check(is_equal_approx(float(context.get("duration",0)),1.1), "owl actual active windup remains1.1seconds")
		owl_casts[key]={"token":context.get("token",""),"started":cat.get_animal_passives().elapsed,"releases":0,"hits":0,"links":0,"ended":false}
		seen["owl_ai_cast"]=true
		return
	if event not in ["cast_resolve","skill_hit","skill_link","skill_end"]: return
	_check(owl_casts.has(key), "owl event belongs to an observed native cast: "+event)
	if not owl_casts.has(key): return
	var receipt: Dictionary=owl_casts[key]
	var target=context.get("target")
	if event=="cast_resolve":
		receipt.releases+=1
		receipt["opacity"]=context.get("opacity",1.0)
		receipt["resolve_elapsed"]=cat.get_animal_passives().elapsed-float(receipt.started)
		receipt["resolve_recipient"]=target.get_instance_id() if is_instance_valid(target) else 0
		_check(receipt.releases==1 and cat.skin.current_action==&"cast" and cat.skin.frame in [4,5], "owl native timer releases once on the reviewed cast/fallback contact pose")
		_check(is_instance_valid(target) and target.stats.team!=cat.stats.team and float(receipt.resolve_elapsed)>=1.05, "owl real charge completes before release at an enemy")
		var body: Dictionary=_owl_body_record(cat)
		body["event"]="cast_resolve"
		body["cast_id"]=key
		owl_body_events.append(body)
	elif event=="skill_hit":
		receipt.hits+=1
		_check(receipt.releases==1 and receipt.hits==1 and is_instance_valid(target) and target.get_instance_id()==int(receipt.get("resolve_recipient",0)) and context.get("damage_kind","")=="magic" and int(context.get("effective",0))+int(context.get("shield_damage",0))>0, "owl real accepted magic packet follows one native release at its selected recipient")
		_check(cat.skin.current_action==&"cast" and cat.skin.frame in [4,5], "owl immediate skill packet lands at the native release pose")
		if is_instance_valid(target):
			receipt["recipient"]=target.get_instance_id()
			receipt["to"]=target.get_battle_center()
			receipt["from"]=cat.get_battle_center()
			receipt["effective"]=context.get("effective",0)
			receipt["shield_damage"]=context.get("shield_damage",0)
			receipt["at"]=Time.get_ticks_msec()
	elif event=="skill_link":
		receipt.links+=1
		_check(receipt.hits==1 and receipt.links==1 and is_instance_valid(target) and target.get_instance_id()==int(receipt.get("recipient",0)), "owl one cosmetic link follows its already accepted recipient")
		_check(Vector2(context.from).distance_to(receipt.get("from",Vector2.INF))<.1 and Vector2(context.to).distance_to(receipt.get("to",Vector2.INF))<.1 and is_equal_approx(float(context.get("duration",0)),.16) and not context.get("follow",true), "owl result link is the native fixed0.16s endpoint snapshot")
	elif event=="skill_end":
		receipt.ended=true

func _observe_owl_fx(cat: Node, effect: Node) -> void:
	var expected: Dictionary={"release":"magic_release","projectile":"moon_feather","cast_start":"moon_charge","cast_resolve":"magic_release","skill_hit":"magic_hit","skill_link":"moon_feather"}
	if not expected.has(effect.kind): return
	_check(effect.effect_key==expected[effect.kind], "owl actual "+effect.kind+" family")
	if effect.kind in ["release","cast_start","cast_resolve","skill_link"]:
		_check(effect.target_id==cat.get_instance_id(), "owl caster owns "+effect.kind)
	if effect.kind=="projectile":
		var physical=effect.get_parent()
		_check(physical.get_script()==load("res://components/projectile.gd") and physical.scene_file_path=="res://scenes/_projectiles/animal_magic.tscn", "owl normal art follows its native collision projectile")
		if physical.get_script()==load("res://components/projectile.gd") and physical.global_position.distance_to(physical._flight_start)>16.0:
			seen["owl_actual_flight"]=true
			_owl_sample(cat,effect,"projectile_midflight")
		return
	if effect.kind=="skill_hit":
		_check(owl_casts.values().any(func(r):return int(r.get("recipient",0))==effect.target_id and Time.get_ticks_msec()-int(r.get("at",0))<800), "owl skill impact belongs to a real accepted recipient")
		seen["owl_skill_hit_bound"]=true
	if effect.kind=="skill_link":
		_check(effect.path_points.size()==2 and is_equal_approx(effect.lifetime,.16), "owl feather connector is finite snapshot art")
		if effect.path_points.size()==2:
			_check(owl_casts.values().any(func(r):return r.get("links",0)==1 and Time.get_ticks_msec()-int(r.get("at",0))<800 and effect.path_points[0].distance_to(r.get("from",Vector2.INF))<.1 and effect.path_points[1].distance_to(r.get("to",Vector2.INF))<.1), "owl rendered path matches accepted packet positions")
		seen["owl_skill_link_bound"]=true
		# This fixed path fades immediately; its strongest visible phase is early.
		if effect.elapsed<=.08: _owl_sample(cat,effect,"skill_link_peak")
		return
	if effect.layers.is_empty(): return
	var layer=effect.layers[0]
	if effect.kind=="cast_start":
		if effect.elapsed>=.25 and effect.elapsed<=.9 and layer.frame>=1: _owl_sample(cat,effect,"charge_peak")
	elif layer.frame>=mini(3,layer.sprite_frames.get_frame_count(layer.animation)-1):
		_owl_sample(cat,effect,effect.kind+"_peak")

func _owl_sample(cat: Node, effect: Node, key: String) -> void:
	if not visual or owl_samples.has(key): return
	var receipt: Dictionary={"body":_owl_body_record(cat),"at":Time.get_ticks_msec(),"filename":"battle_owl_"+key+".png"}
	if is_instance_valid(effect):
		receipt.merge({"family":effect.effect_key,"kind":effect.kind,"source":effect.source_id,"target":effect.target_id,"position":str(effect.global_position),"opacity":effect.modulate.a,"elapsed":effect.elapsed,"lifetime":effect.lifetime,"layer_frame":effect.layers[0].frame if not effect.layers.is_empty() else -1})
		if effect.kind=="projectile": receipt["flight_distance"]=effect.get_parent().global_position.distance_to(effect.get_parent()._flight_start)
	owl_samples[key]=receipt
	captured["owl_"+key]=true
	_capture_snapshot("/"+str(receipt.filename))

func _space_rooster_shot(actor: Node) -> bool:
	# Earlier generic probes let melee enemies close before observation starts.
	# Arrange one legal firing position in this real room; keep native AI, attack
	# cooldown, projectile speed, damage, hitboxes and enemy movement unchanged.
	var navigation = root.get_node("UnitNavigation")
	var opponents := get_nodes_in_group("enemy_units")
	var bounds: Rect2 = navigation.walkable_bounds.grow(-32.0)
	var best: Vector2 = actor.get_battle_center()
	var clearance := 0.0
	for x in range(ceili(bounds.position.x), floori(bounds.end.x), 16):
		for y in range(ceili(bounds.position.y), floori(bounds.end.y), 16):
			var point := Vector2(x,y)
			if not navigation.can_occupy_position(actor,point): continue
			var nearest := INF
			for foe in opponents: nearest = minf(nearest,point.distance_to(foe.get_battle_center()))
			if nearest>=130.0 and nearest<=180.0 and nearest>clearance:
				clearance=nearest;best=point
	if clearance<130.0 or not navigation.teleport_unit(actor,best,false): return false
	skill_trace.append({"event":"fixture_rooster_firing_spacing","actor":str(best),"clearance":clearance,"native_ai_and_cooldown_preserved":true})
	return true


func _prepare_rooster_checks(cat: Node, fx: Script) -> void:
	_check(cat.stats.tier == requested_tier and cat.skin.sprite_frames == cat.stats.get_sprite_frames() and not cat.skin.has_node("StarAppearance"), "rooster real requested-tier body without a star outline")
	_check(not cat.stats.uses_magic_attack() and not cat.stats.is_melee() and cat.stats.attack_range == 3 and cat.stats.max_mana == 70, "rooster retains physical range3 and70mana")
	_check(cat.stats.attack_damage == [6,10,18] and is_equal_approx(cat.stats.attack_speed,1.05), "rooster native AD and attack speed retained")
	_check(cat.stats.ranged_attack.resource_path == "res://scenes/_projectiles/rooster_feather.tscn" and cat.stats.ability.resource_path == "res://scenes/_abilities/animal_skill.tscn", "rooster real projectile and active ability scenes")
	var resources: Array[Dictionary] = []
	for direction in cat.skin.DIRECTIONS:
		var clip := StringName("attack_"+String(direction))
		var frames: SpriteFrames = cat.skin.sprite_frames
		_check(frames.has_animation(clip) and frames.get_frame_count(clip) == 8 and is_equal_approx(frames.get_animation_speed(clip),16.0) and not frames.get_animation_loop(clip) and int(frames.get_meta("impact_frames",{}).get(String(clip),-1)) == 4, "rooster installed8/16/contact4 "+String(clip))
		_check(not frames.has_animation(StringName("cast_"+String(direction))), "rooster uses existing cast fallback")
		if not frames.has_animation(clip) or frames.get_frame_count(clip) < 5: continue
		var texture = frames.get_frame_texture(clip,4)
		_check(texture is AtlasTexture and texture.atlas.resource_path == "res://assets/animals/rooster/attack_combat_8dir_20261102.png", "rooster actual reviewed atlas")
		resources.append({"tier":requested_tier,"clip":str(clip),"atlas":texture.atlas.resource_path if texture is AtlasTexture else "","region":str(texture.region) if texture is AtlasTexture else ""})
	seen["rooster_installed_body_resources"] = resources
	var expected := {"release":"throw_release","projectile":"rooster_feather","impact":"feather_hit","cast_windup":"","skill_release":"feather_fan","skill_projectile":"rooster_feather","skill_impact":"feather_hit"}
	var catalog: Dictionary = fx.catalog_for(cat)
	for slot in expected: _check(catalog.get(slot,"") == expected[slot], "rooster native FX slot "+slot)
	rooster_actor_ref = weakref(cat)
	rooster_fx_script = fx
	rooster_monitoring = true
	rooster_impact_observer = func():
		_check(cat.skin.current_action == &"attack" and cat.skin.frame == 4, "rooster ordinary impact only at attack frame4; cast emits none")
		rooster_body_events.append({"event":"impact_signal","at":Time.get_ticks_msec(),"body":_owl_body_record(cat)})
	cat.skin.impact.connect(rooster_impact_observer)
	node_added.connect(_observe_rooster_node)

func _observe_rooster_node(node: Node) -> void:
	var cat: Node = rooster_actor_ref.get_ref() if rooster_actor_ref else null
	if not rooster_monitoring or not is_instance_valid(cat) or node.get_script() != rooster_fx_script or node.source_id != cat.get_instance_id(): return
	if node.kind == "release":
		_check(cat.skin.current_action == &"attack" and cat.skin.frame == 4 and node.effect_key == "throw_release", "rooster actual ordinary release belongs to frame4")
		seen["rooster_normal_frame4"] = true
		rooster_body_events.append({"event":"release","at":Time.get_ticks_msec(),"body":_owl_body_record(cat)})
	elif node.kind == "projectile":
		var projectile = instance_from_id(node.target_id)
		_check(is_instance_valid(projectile) and projectile.scene_file_path == "res://scenes/_projectiles/rooster_feather.tscn" and projectile.speed == 340, "rooster art belongs to native physical feather")
		if is_instance_valid(projectile): rooster_projectiles[str(node.target_id)] = {"origin":projectile.global_position,"physics":Engine.get_physics_frames()}

func _observe_rooster_service(cat: Node, event: String, context: Dictionary) -> void:
	if not rooster_monitoring: return
	var key := str(context.get("cast_id",0))
	if event == "cast_start":
		_check(not rooster_casts.has(key) and cat.stats.mana == 0 and cat.effects.cast_locked and is_equal_approx(float(context.get("duration",0)),.28), "rooster native AI consumes70mana and begins0.28s cast")
		rooster_casts[key] = {"started":Time.get_ticks_msec(),"started_simulation":cat.get_animal_passives().elapsed,"releases":0,"targets":[],"links":[],"ended":false,"packets":[]}
		seen["rooster_ai_cast"] = true
		return
	if event not in ["cast_resolve","skill_hit","skill_link","skill_end"]: return
	_check(rooster_casts.has(key), "rooster event belongs to observed real cast")
	if not rooster_casts.has(key): return
	var cast: Dictionary = rooster_casts[key]
	var target = context.get("target")
	if event == "cast_resolve":
		cast.releases += 1
		cast["resolved"] = Time.get_ticks_msec()
		# Native battle pace scales the simulation clock, including the skill timer.
		cast["resolve_elapsed_simulation"] = cat.get_animal_passives().elapsed-float(cast.started_simulation)
		_check(cast.releases == 1 and float(cast.resolve_elapsed_simulation) >= .26 and cat.skin.current_action == &"cast" and cat.skin.frame in [4,5], "rooster native timer releases once at fallback contact pose")
		_check(String(cat.skin.animation).begins_with("attack_"), "rooster true cast action uses reviewed attack fallback")
		rooster_body_events.append({"event":event,"cast_id":key,"at":cast.resolved,"body":_owl_body_record(cat)})
	elif event == "skill_hit":
		_check(cast.releases == 1 and is_instance_valid(target) and target.stats.team != cat.stats.team and context.get("damage_kind","") == "physical" and int(context.get("effective",0))+int(context.get("shield_damage",0)) > 0, "rooster skill FX follows an actually accepted physical packet")
		if not is_instance_valid(target): return
		var id: int = target.get_instance_id()
		_check(not cast.targets.has(id), "rooster cast accepts each victim once")
		cast.targets.append(id)
		_check(cast.targets.size() <= 3, "rooster native cast accepts at most3 targets")
		var packet: Dictionary = target.get_meta("lethal_source",{})
		if int(context.get("effective",0)) > 0:
			var owner = packet.get("actor") as WeakRef
			_check(owner != null and owner.get_ref() == cat and packet.get("animal_skill",false) and packet.get("skill_fx_owned",false) and not packet.get("normal_attack",false) and int(packet.get("cast_id",-1)) == int(context.cast_id), "rooster real accepted packet attributes caster and cast id")
		cast.packets.append({"target":id,"effective":context.get("effective",0),"shield_damage":context.get("shield_damage",0),"at":Time.get_ticks_msec(),"point":target.get_battle_center()})
	elif event == "skill_link":
		_check(is_instance_valid(target) and cast.targets.has(target.get_instance_id()) and not cast.links.has(target.get_instance_id()), "rooster link follows one accepted recipient")
		if not is_instance_valid(target): return
		cast.links.append(target.get_instance_id())
		_check(Vector2(context.from).distance_to(cat.get_battle_center()) < .1 and Vector2(context.to).distance_to(target.get_battle_center()) < .1 and is_equal_approx(float(context.get("duration",0)),.16) and not context.get("follow",true), "rooster fixed0.16s feather link uses real accepted endpoints")
		cast.get_or_add("paths",[]).append({"target":target.get_instance_id(),"from":context.from,"to":context.to,"at":Time.get_ticks_msec()})
	elif event == "skill_end":
		cast.ended = true
		_check(cast.targets == cast.links, "rooster each accepted packet owns exactly one link")
		# Interrupted/empty casts may end without release; completed casts are required below.

func _observe_rooster_fx(cat: Node, effect: Node) -> void:
	var expected := {"release":"throw_release","projectile":"rooster_feather","cast_resolve":"feather_fan","skill_hit":"feather_hit","skill_link":"rooster_feather"}
	if expected.has(effect.kind): _check(effect.effect_key == expected[effect.kind], "rooster assigned actual "+effect.kind+" art")
	_check(effect.kind != "cast_start", "rooster empty windup slot stays empty")
	if effect.kind == "projectile":
		var projectile = instance_from_id(effect.target_id)
		var record: Dictionary = rooster_projectiles.get(str(effect.target_id),{})
		if is_instance_valid(projectile) and not record.is_empty() and Engine.get_physics_frames()-int(record.physics) >= 2 and projectile.global_position.distance_to(record.origin) > 1.0: seen["rooster_actual_flight"] = true
	elif effect.kind == "skill_hit":
		_check(rooster_casts.values().any(func(c):return c.get("packets",[]).any(func(p):return p.target == effect.target_id and Time.get_ticks_msec()-int(p.at) < 800)), "rooster hit art belongs to a recent accepted recipient")
		seen["rooster_skill_hit_bound"] = true
	elif effect.kind == "skill_link":
		_check(effect.path_points.size() == 2 and is_equal_approx(effect.lifetime,.16), "rooster cosmetic link is a finite endpoint snapshot")
		if effect.path_points.size() == 2:
			_check(rooster_casts.values().any(func(c):return c.get("paths",[]).any(func(p):return Time.get_ticks_msec()-int(p.at) < 800 and effect.path_points[0].distance_to(p.from) < .1 and effect.path_points[1].distance_to(p.to) < .1)), "rooster rendered feather path matches an accepted packet")
		seen["rooster_skill_link_bound"] = true
		# A .16s fading path is visible at frame0; do not wait for the next atlas frame.
		if visual and not captured.has("rooster_skill_link") and not effect.layers.is_empty() and effect.elapsed > 0.0 and effect.elapsed <= .08:
			seen["rooster_link_capture"] = {"elapsed":effect.elapsed,"lifetime":effect.lifetime,"layer_frame":effect.layers[0].frame,"opacity":effect.modulate.a,"points":effect.path_points}
			captured["rooster_skill_link"] = true
			_capture_snapshot("/battle_rooster_skill_link.png")

func _finish_rooster_checks() -> void:
	_check(seen.has("rooster_normal_frame4") and seen.has("rooster_actual_flight") and seen.has("rooster_impact") and not ranged_contacts.is_empty(), "rooster real AI release, flight and physical victim contact observed")
	_check(seen.has("rooster_ai_cast") and seen.get("attack_cast_fallback",false), "rooster actual mana AI uses cast fallback")
	_check(rooster_casts.values().any(func(c):return c.releases == 1 and c.targets.size() in [1,2,3] and c.targets == c.links and c.ended), "rooster completed0.28s cast owns1-3 accepted hits and matching links")
	_check(seen.has("rooster_skill_hit_bound") and seen.has("rooster_skill_link_bound"), "rooster result art is bound to real accepted packets")
	if visual:
		for key in ["native_cast","rooster_release","rooster_projectile","rooster_impact","rooster_cast_resolve","rooster_skill_hit","rooster_skill_link"]:
			_check(captured.has(key), "rooster actual formal capture: "+key)

func _armor_shader_cleared(debuff: String) -> bool:
	for entry: Dictionary in skill_trace:
		if entry.event != "body_shader" or entry.key != "armor_break": continue
		var recipient = instance_from_id(entry.recipient)
		if is_instance_valid(recipient) and (recipient.effects.debuffs.has(debuff) or (recipient.skin.combat_body_status & BODY_STATUS.ARMOR) != 0):
			return false
	return true

func _capture_snapshot(filename: String) -> void:
	# Buffer images; PNG compression during combat would stall the observed timing.
	capture_images[filename] = root.get_texture().get_image()

func _finish() -> void:
	if node_added.is_connected(_observe_rooster_node): node_added.disconnect(_observe_rooster_node)
	var rooster: Node = rooster_actor_ref.get_ref() if rooster_actor_ref else null
	if is_instance_valid(rooster) and rooster_impact_observer.is_valid() and rooster.skin.impact.is_connected(rooster_impact_observer): rooster.skin.impact.disconnect(rooster_impact_observer)
	rooster_monitoring = false
	if node_added.is_connected(_observe_owl_release): node_added.disconnect(_observe_owl_release)
	for filename in capture_images:
		capture_images[filename].save_png(capture_dir+filename)
	var report := {"passed":failures.is_empty(),"formal_flow":true,"animal":animal,"visual":visual,"baseline_only":baseline,"body_verified":not baseline and failures.is_empty(),"seen":seen.keys(),"captures":captured.keys(),"capture_dir":capture_dir,"failures":failures,"skill_trace":skill_trace,"ranged_contacts":ranged_contacts}
	if animal == "owl":
		report["tier"] = requested_tier
		report["owl_cast_receipts"] = owl_casts
		report["owl_capture_metadata"] = owl_samples
		report["owl_body_event_resources"] = owl_body_events
		report["owl_installed_body_resources"] = seen.get("owl_installed_body_resources", [])
		report["proof_scope"] = "formal_runtime_events_and_capture_only"
		report["body_verified"] = false
		report["runtime_body_binding_verified"] = not baseline and failures.is_empty()
		report["actual_visual_review"] = false
	if animal == "rooster":
		report["tier"] = requested_tier
		report["rooster_cast_receipts"] = rooster_casts
		report["rooster_body_event_resources"] = rooster_body_events
		report["rooster_installed_body_resources"] = seen.get("rooster_installed_body_resources", [])
		report["proof_scope"] = "formal_runtime_events_and_capture_only"
		report["body_verified"] = false
		report["runtime_body_binding_verified"] = not baseline and failures.is_empty()
		report["actual_visual_review"] = false
	if animal=="seal":
		report["seal_cast_receipts"]=seen.get("seal_cast_receipts",{})
		report["seal_wave_paths"]=seen.get("seal_wave_paths",[])
		report["proof_scope"]="runtime_events_and_capture_only"
		report["actual_visual_review"]=false
	if animal=="zebra":report["observed_travel"]=float(seen.get("zebra_observed_travel",0.0))
	if animal=="black_cat":report["landing_travel"]=float(seen.get("black_landing_travel",0.0))
	if animal=="snow_leopard":report["landing_travel"]=float(seen.get("snow_landing_travel",0.0))
	var suffix := "" if animal == "calico_cat" else "_" + animal
	if animal in ["owl", "rooster"]: suffix += "_tier%d" % requested_tier
	if baseline: suffix += "_baseline"
	FileAccess.open(OUT+("/visual_check" if visual else "/checks")+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)
