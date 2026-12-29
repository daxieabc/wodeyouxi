class_name Run
extends Node

const BATTLE_SCENE := preload("res://scenes/arena/arena.tscn")
const MAIN_SCENE := "res://scenes/main/main.tscn"
const ROOM_SCENE := preload("res://scenes/run/room_scene_cache.gd")
const CHAPTER_DATA := preload("res://data/campaign/chapter_data.gd")
const RECRUIT := preload("res://custom_nodes/recruit_service.gd")
const BLESSINGS := preload("res://data/campaign/blessing_service.gd")
const ECONOMY := preload("res://custom_nodes/expedition_economy.gd")
const DIFFICULTY := preload("res://custom_nodes/difficulty_rules.gd")
const PROGRESS := preload("res://custom_nodes/difficulty_progress.gd")
const GEAR := preload("res://custom_nodes/equipment_catalog.gd")
const HERO_PROGRESS := preload("res://custom_nodes/hero_progression.gd")
const LOOT := preload("res://custom_nodes/combat_loot.gd")
const SLOTS := preload("res://custom_nodes/save_slots.gd")
const BATTLE_HISTORY := preload("res://custom_nodes/map_battle_history.gd")
const RECAP := preload("res://custom_nodes/run_recap.gd")
const EVENT_RUNTIME := preload("res://custom_nodes/adventure_event_runtime.gd")
const ATTEMPTS := preload("res://custom_nodes/battle_attempt_rules.gd")
const BATTLE_TUTORIAL_PATH := "res://scenes/arena/battle_tutorial.gd"
const TUTORIAL_COURSE := preload("res://custom_nodes/tutorial_course_progress.gd")
const WARMUP := preload("res://scenes/ui/transition_assets.gd")

@onready var map: Map = $Map
@onready var current_view: Node = $CurrentView
@onready var pause_menu: PauseMenu = $PauseMenu

var save_data: SaveGame
var save_path := ""
var _finished := false
var _battle_complete := false
var _retry_in_progress := false
var _event_return_pending := false
var _pending_rewards_active := false
var _ending_rewards_reviewed := false
var _pending_rewards_layer: CanvasLayer
var _pending_rewards_arena: Arena
var chapter_index := 0
var _chapter_complete_pending := false
var _changing_chapter := false
var _blessing_layer: CanvasLayer
var _checkpoint_queued := false
var _checkpoint_generation := 0
var _restoring := true
var _saving := false
var _previous_auto_quit := true
var last_save_error: Error = OK
var _map_preview_active := false
var _preview_arena_process_mode := Node.PROCESS_MODE_INHERIT
var _preview_canvas_layers: Array[CanvasLayer] = []
var _tutorial_active := false
var _tutorial_transition := false
var _tutorial_stage := 0
var _tutorial_profile := ""


func _ready() -> void:
	MusicPlayer.play_expedition()
	WorldSounds.begin_run(self, chapter_index)
	if save_path.is_empty(): save_path = SLOTS.current_path()
	_previous_auto_quit = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	pause_menu.save_and_quit.connect(_save_and_quit)
	map.event_rewards_requested.connect(_show_pending_rewards)
	map.hud.return_to_battle_requested.connect(_return_to_battle)
	var course_entry := bool(get_tree().get_meta("tutorial_course_entry", false))
	get_tree().remove_meta("tutorial_course_entry")
	if course_entry:
		await _start_tutorial_course()
	else:
		match PlayerStats.current_type:
			PlayerStats.Type.NEW_RUN:
				await _start_run()
			PlayerStats.Type.CONTINUED_RUN:
				await _load_run()
	_restoring = false
	# Warm the shared room scene once, without instantiating a room or rolling offers.
	if not _tutorial_active and not _finished:
		ROOM_SCENE.resolve()
	for changed_signal in [PlayerStats.player_gold_changed, PlayerStats.player_xp_changed, PlayerStats.player_population_changed, PlayerStats.recruit_changed, PlayerStats.relics_changed, PlayerStats.evolutions_changed]:
		changed_signal.connect(_queue_checkpoint)
	if save_data: pause_menu.set_save_status(_saved_status() if last_save_error == OK else "保存失败，请重试")

func _exit_tree() -> void:
	if _tutorial_active and save_data:
		# Autoload state outlives the scene. Returning to the menu must not leave
		# lesson restrictions, practice gold, or borrowed equipment in other flows.
		_restoring = true
		var player_signals_blocked := PlayerStats.is_blocking_signals()
		PlayerStats.set_block_signals(true)
		save_data.restore_player()
		PlayerStats.set_block_signals(player_signals_blocked)
		_tutorial_active = false
		var state := load("res://data/game_state/game_state.tres") as GameState
		# Child UI has exited the tree but is not freed yet. It must not receive
		# the shared phase signal while the old Arena is being torn down.
		var state_signals_blocked := state.is_blocking_signals()
		state.set_block_signals(true)
		state.current_phase = GameState.Phase.PREPARATION
		state.set_block_signals(state_signals_blocked)
	WorldSounds.end_run(get_instance_id())
	MusicPlayer.play_menu()
	get_tree().auto_accept_quit = _previous_auto_quit

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		if _finished or _checkpoint_now() == OK:
			get_tree().quit()
		else:
			pause_menu._pause()

func _queue_checkpoint() -> void:
	if _restoring or _saving or _finished or _checkpoint_queued or not is_inside_tree(): return
	_checkpoint_queued = true
	_checkpoint_generation += 1
	var generation := _checkpoint_generation
	get_tree().create_timer(0.2, true, false, true).timeout.connect(func():
		if generation != _checkpoint_generation: return
		_checkpoint_queued = false
		if is_inside_tree() and not is_queued_for_deletion() and not _restoring and not _finished:
			_checkpoint_now())

func _checkpoint_now() -> Error:
	if _finished: return OK
	if _restoring or _changing_chapter or _retry_in_progress: return ERR_BUSY
	return _save_captured_run((map.visible and not _map_preview_active) or (_battle_complete and not _chapter_complete_pending and not _event_return_pending))


func _save_captured_run(was_on_map: bool) -> Error:
	_capture_party()
	return _save_snapshot(was_on_map)


func _save_snapshot(was_on_map: bool) -> Error:
	var error := _save_run(was_on_map)
	if error == OK:
		# This snapshot includes the latest live party and player resources. Retire
		# only older queued work; a later edit obtains its own timer generation.
		_checkpoint_generation += 1
		_checkpoint_queued = false
	return error

func complete_console_health_change() -> Error:
	if _tutorial_active: return _checkpoint_now()
	# HP edits must use the real combat settlement when a fight is in progress.
	# Preparation/map/room edits end the expedition without inventing a battle.
	if _finished or PlayerStats.run_finished or _restoring or _changing_chapter:
		return ERR_BUSY
	if PlayerStats.hp > 0:
		return _checkpoint_now()
	var arena := _current_arena()
	if arena and arena.unit_spawner.game_state.current_phase == GameState.Phase.BATTLE:
		arena.get_node("BattleHandler")._check_battle_result(false, true)
	else:
		_capture_party()
		_finish_run(false)
	return last_save_error if _finished else ERR_BUSY


func _save_and_quit() -> void:
	if not _finished:
		if _battle_complete: _collect_room_equipment()
		if _checkpoint_now() != OK:
			UISounds.play(&"error")
			pause_menu._pause()
			return
	UISounds.play(&"save")
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_SCENE)


func _start_run() -> void:
	_setup_event_connections()
	chapter_index = 0
	map.set_chapter(chapter_index)
	map.generate_new_map()
	map.unlock_floor(0)
	save_data = SaveGame.new()
	_show_chapter_blessing()
	_save_snapshot(true)


func _load_run() -> void:
	save_data = SaveGame.load_data(save_path)
	if not save_data:
		# Corrupt/absent data is not a lost run and must not award profile XP.
		get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)
		return
	var recovered := SaveGame.last_load_status == "recovered"
	save_data.restore_player()
	if recovered:
		TooltipHandler.show_timed_popup("存档已从备份恢复。", 3.0)
	var legacy_reward := LOOT.migrate_legacy(save_data.last_room)
	if legacy_reward:
		save_data.was_on_map = true
	if save_data.was_on_map or save_data.chapter_complete_pending:
		LOOT.collect_saved(save_data.last_room)
	chapter_index = clampi(save_data.chapter_index, 0, CHAPTER_DATA.COUNT - 1)
	WorldSounds.show_map(chapter_index)
	_chapter_complete_pending = save_data.chapter_complete_pending
	_setup_event_connections()
	map.set_chapter(chapter_index)
	if not save_data.pending_run_end.is_empty():
		map.load_map(save_data.map_data, save_data.floors_climbed, save_data.last_room)
		_finish_run(bool(save_data.pending_run_end.get("victory", false)), str(save_data.pending_run_end.get("reason", "远征结束。")))
		return
	# Rewards were already granted at the result screen. Never replay that boss.
	if _chapter_complete_pending:
		_advance_chapter()
		return
	map.load_map(save_data.map_data, save_data.floors_climbed, save_data.last_room)
	map.import_annotations(save_data.map_annotations)
	if save_data.last_room and not save_data.was_on_map:
		await _on_map_exited(save_data.last_room)
	else:
		_show_chapter_blessing()
		_save_snapshot(true)


func _save_run(was_on_map: bool) -> Error:
	if _tutorial_active:
		return _save_tutorial_checkpoint()
	if _finished or PlayerStats.run_finished or PlayerStats.hp <= 0:
		return OK
	_saving = true
	if not save_data:
		save_data = SaveGame.new()
	save_data.capture_player()
	save_data.last_room = map.last_room
	save_data.map_data = map.map_data.duplicate()
	save_data.map_annotations = map.export_annotations()
	save_data.floors_climbed = map.floors_climbed
	save_data.was_on_map = was_on_map
	save_data.chapter_index = chapter_index
	save_data.chapter_complete_pending = _chapter_complete_pending
	var error := save_data.save_data(save_path)
	last_save_error = error
	_saving = false
	pause_menu.set_save_status(_saved_status() if error == OK else "保存失败，请重试")
	if error != OK:
		TooltipHandler.show_timed_popup("保存失败，请重试", 3.0)
		push_warning("无法保存远征进度：%s" % error_string(error))
	return error


func _saved_status() -> String:
	return "已自动保存"


func _save_tutorial_checkpoint() -> Error:
	if not _tutorial_active or _tutorial_profile != HERO_PROGRESS.profile_path: return ERR_UNAUTHORIZED
	_saving = true
	# Only the profile's course marker is persisted. The ordinary expedition and
	# its backups must remain untouched, even while a separate run is resumable.
	var error := TUTORIAL_COURSE.checkpoint()
	last_save_error = error
	_saving = false
	pause_menu.set_save_status(_saved_status() if error == OK else "保存失败，请重试")
	if error != OK:
		TooltipHandler.show_timed_popup("保存失败，请重试", 3.0)
	return error


func _start_tutorial_course() -> void:
	var course := TUTORIAL_COURSE.state()
	if course.get("storage_error", OK) != OK or not TUTORIAL_COURSE.needs_course() or course.get("choice", "") != "started":
		get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)
		return
	_tutorial_profile = HERO_PROGRESS.profile_path
	_tutorial_stage = TUTORIAL_COURSE.stage_index()
	_tutorial_active = true
	# Create only a clean in-memory baseline; never register this as a campaign.
	PlayerStats.start_new_run(load("res://data/character/warrior.tres"), [], 0, false)
	save_data = SaveGame.new()
	save_data.capture_player()
	chapter_index = 0
	map.can_enter_rooms = false
	map.hide_map()
	await _enter_battle_tutorial()


func _enter_battle_tutorial() -> void:
	if not _tutorial_active or not save_data: return
	_battle_complete = false
	map.hide_map()
	pause_menu.resume_hint.text = "教学共3层，金币和伙伴仅教学有效。退出后从本层开头继续。"
	var tutorial_script = load(BATTLE_TUTORIAL_PATH)
	tutorial_script.prepare_player(_tutorial_stage)
	var arena := BATTLE_SCENE.instantiate() as Arena
	arena.set_meta("battle_tutorial", true)
	arena.set_meta("encounter_kind", "tutorial")
	arena.battle_stats = tutorial_script.create_battle_stats(_tutorial_stage)
	current_view.add_child(arena)
	if not arena.is_node_ready(): await arena.ready
	arena.apply_chapter(0)
	arena.set_floor(_tutorial_stage + 1, TUTORIAL_COURSE.STAGE_COUNT)
	arena.get_node("BattleHandler").apply_player_damage = false
	arena.get_node("BattleHandler").allow_retry_choice = false
	arena.back_button.pressed.disconnect(arena._on_back_button_pressed)
	arena.back_button.pressed.connect(pause_menu._pause)
	arena.battle_header.map_requested.connect(_on_battle_map_requested)
	arena.prepare_arena()
	var tutorial = tutorial_script.new()
	tutorial.name = "BattleTutorial"
	tutorial.stage_index = _tutorial_stage
	tutorial.finished.connect(_finish_battle_tutorial.bind(_tutorial_stage))
	arena.get_node("UI").add_child(tutorial)
	tutorial.setup(arena)
	pause_menu.set_save_status(_saved_status())


func _finish_battle_tutorial(skipped: bool, completed_stage := -1) -> void:
	if not _tutorial_active or _tutorial_transition: return
	if completed_stage != _tutorial_stage or _tutorial_profile != HERO_PROGRESS.profile_path: return
	var tutorial := _current_arena().get_node_or_null("UI/BattleTutorial") if _current_arena() else null
	if not skipped and (not tutorial or tutorial.step_key() != "result"): return
	_tutorial_transition = true
	var error := TUTORIAL_COURSE.checkpoint() if skipped else TUTORIAL_COURSE.complete_stage(completed_stage)
	last_save_error = error
	if error != OK:
		_tutorial_transition = false
		TooltipHandler.show_timed_popup("教学进度保存失败，请再试一次。", 3.0)
		if tutorial and tutorial.has_method("completion_failed"): tutorial.completion_failed()
		return
	_restoring = true
	_checkpoint_generation += 1
	_checkpoint_queued = false
	TooltipHandler.popup.hide_popup()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.hide_equipment()
	# Stop the live lesson before restoring the untouched player snapshot. Its
	# pending purchases, battle callbacks and equipment nodes must not write back.
	for child in current_view.get_children():
		child.process_mode = Node.PROCESS_MODE_DISABLED
		current_view.remove_child(child)
		child.queue_free()
	await get_tree().process_frame
	save_data.restore_player()
	_battle_complete = false
	var state := load("res://data/game_state/game_state.tres") as GameState
	state.current_phase = GameState.Phase.PREPARATION
	if skipped or completed_stage == TUTORIAL_COURSE.STAGE_COUNT - 1:
		# No campaign victory, rewards, map, or chapter blessing follows a course.
		_finished = true
		get_tree().paused = false
		get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)
		return
	_tutorial_stage = TUTORIAL_COURSE.stage_index()
	await _enter_battle_tutorial()
	_tutorial_transition = false
	_restoring = false


func _current_arena() -> Arena:
	if current_view.get_child_count() > 0:
		return current_view.get_child(0) as Arena
	return null


func _capture_party() -> void:
	if _pending_rewards_active or _tutorial_active: return
	var arena := _current_arena()
	if arena:
		arena.capture_party()


func _on_battle_map_requested() -> void:
	if _tutorial_active: return
	var arena := _current_arena()
	if _map_preview_active or _finished or _changing_chapter or _retry_in_progress or _pending_rewards_active: return
	if not arena or not arena.battle_header.can_open_map(): return
	if _battle_complete:
		# Use the existing settlement exit so rewards, event follow-ups and chapter
		# transitions remain identical to the bottom-right Continue action.
		arena.battle_reward.continue_forward()
		return
	if not map.last_room or not map.last_room.pending_defeat.is_empty(): return
	TooltipHandler.popup.hide_popup()
	TooltipHandler.popup_2.hide_popup()
	TooltipHandler.hide_equipment()
	_map_preview_active = true
	_preview_arena_process_mode = arena.process_mode
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	arena.hide()
	_preview_canvas_layers.clear()
	for layer: CanvasLayer in arena.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			_preview_canvas_layers.append(layer)
			layer.hide()
	map.can_enter_rooms = false
	map.unlock_next_rooms()
	map.hud.battle_preview = true
	map.show_map()
	UISounds.play(&"confirm")


func _return_to_battle() -> void:
	if not _map_preview_active: return
	map.hide_map()
	map.hud.battle_preview = false
	map.can_enter_rooms = true
	_map_preview_active = false
	var arena := _current_arena()
	if arena:
		arena.show()
		arena.process_mode = _preview_arena_process_mode
	for layer in _preview_canvas_layers:
		if is_instance_valid(layer): layer.show()
	_preview_canvas_layers.clear()
	UISounds.play(&"back")


func _show_map() -> void:
	if _tutorial_active: return
	if _finished or PlayerStats.run_finished or PlayerStats.hp <= 0 or _changing_chapter:
		return
	if _retry_in_progress or (map.last_room and not map.last_room.pending_defeat.is_empty()): return
	_collect_room_equipment()
	_capture_party()
	if _event_return_pending and map.last_room:
		_event_return_pending = false
		_battle_complete = false
		await _on_expedition_room_entered(map.last_room)
		return
	if _chapter_complete_pending:
		await _advance_chapter()
		return
	if current_view.get_child_count() > 0:
		current_view.get_child(0).queue_free()
	map.show_map()
	WorldSounds.show_map(chapter_index)
	if map.last_room:
		map.unlock_next_rooms()
	_battle_complete = false
	_save_snapshot(true)


func _advance_chapter() -> void:
	if _changing_chapter or not _chapter_complete_pending:
		return
	if chapter_index >= CHAPTER_DATA.COUNT - 1:
		_finish_run(true)
		return
	_changing_chapter = true
	_chapter_complete_pending = false
	_battle_complete = false
	_retry_in_progress = false
	chapter_index += 1
	WorldSounds.show_map(chapter_index)
	for child in current_view.get_children():
		child.queue_free()
	# Generate and checkpoint the next chapter in the same frame. A pause-save
	# must never pair the old boss map with the new chapter index.
	map.set_chapter(chapter_index)
	map.generate_new_map()
	map.unlock_floor(0)
	map.show_map()
	_changing_chapter = false
	_show_chapter_blessing()
	_save_snapshot(true)


func _show_chapter_blessing() -> void:
	if _tutorial_active: return
	if PlayerStats.design_version != "expedition_v0.3" or BLESSINGS.is_chapter_ready(chapter_index):
		return
	if is_instance_valid(_blessing_layer):
		return
	map.can_enter_rooms = false
	map.unlock_floor()
	_blessing_layer = CanvasLayer.new()
	_blessing_layer.name = "ChapterBlessing"
	_blessing_layer.layer = 12
	add_child(_blessing_layer)
	var picker = load("res://scenes/blessing_picker/blessing_picker.tscn").instantiate()
	var chapter_seed: int = map.map_data[0][3].room_seed
	picker.configure(chapter_index,chapter_seed)
	picker.chosen.connect(func(_id):
		map.can_enter_rooms = true
		map.unlock_next_rooms() if map.last_room else map.unlock_floor()
		_save_snapshot(true)
		_blessing_layer.hide()
		_blessing_layer.queue_free()
		map.refresh_guidance())
	_blessing_layer.add_child(picker)


func _setup_event_connections() -> void:
	Events.map_exited.connect(_on_map_exited)
	Events.battle_reward_exited.connect(_show_map)
	map.annotations_changed.connect(_save_map_annotations)

func _save_map_annotations() -> void:
	if _restoring: return
	_save_run(map.visible and not _map_preview_active)


func _change_view(scene: PackedScene) -> Node:
	if current_view.get_child_count() > 0:
		current_view.get_child(0).queue_free()
		await get_tree().process_frame
	var new_view := scene.instantiate()
	if new_view is Arena:
		# Build the painted board for the actual act on its first _ready.
		new_view.chapter_index = chapter_index
	current_view.add_child(new_view)
	if not new_view.is_node_ready():
		await new_view.ready
	map.hide_map()
	return new_view


func _on_battle_room_entered(room: Room) -> void:
	ATTEMPTS.prepare(room)
	# A fresh offer belongs to an actual combat visit, including event encounters.
	# Camps, taverns, and map traversal must not consume locks or reroll RNG.
	RECRUIT.enter_floor("%d:%d" % [chapter_index,room.row], "%d:%d:%d" % [chapter_index, room.row, room.column])
	var battle_scene: Arena = await _change_view(BATTLE_SCENE) as Arena
	battle_scene.apply_chapter(chapter_index)
	WorldSounds.show_map(chapter_index)
	battle_scene.set_floor(CHAPTER_DATA.display_floor(room), map.map_data.size() + int(room.rules_version >= 5))
	battle_scene.set_meta("encounter_kind","boss" if room.type==Room.Type.BOSS else "elite" if room.type==Room.Type.ELITE else "event" if room.type==Room.Type.EVENT else "normal")
	battle_scene.set_meta("settlement_id", EVENT_RUNTIME.settlement_id(room))
	battle_scene.set_meta("restored_casualties",room.battle_casualties.duplicate(true))
	battle_scene.loot_room = room
	battle_scene.battle_header.event_rewards_requested.connect(_show_pending_rewards)
	battle_scene.battle_header.map_requested.connect(_on_battle_map_requested)
	if room.type in [Room.Type.ELITE, Room.Type.BOSS] and not room.elite_reward_claimed:
		battle_scene.get_node("BattleHandler").elite_loot = _elite_equipment(room)
	battle_scene.loot_changed.connect(func():
		_save_captured_run(_battle_complete and not _chapter_complete_pending and not _event_return_pending))
	CHAPTER_DATA.prepare_room_encounter(room)
	battle_scene.battle_stats = CHAPTER_DATA.create_encounter(room.battle_stats, chapter_index, room)
	if room.type == Room.Type.EVENT and not room.event_state.get("battle_normal_loot", false):
		battle_scene.battle_stats.gold_reward_min = 0
		battle_scene.battle_stats.gold_reward_max = 0
		battle_scene.battle_stats.enemy_bounty_enabled = false
		battle_scene.battle_stats.xp_reward = 0
	elif room.type == Room.Type.EVENT:
		battle_scene.set_meta("encounter_kind", "normal")
		battle_scene.battle_stats.xp_reward = CHAPTER_DATA.experience_reward(chapter_index, battle_scene.battle_stats.encounter_band)
	battle_scene.get_node("BattleHandler").apply_player_damage = not EVENT_RUNTIME.is_dummy(room)
	battle_scene.get_node("BattleHandler").allow_retry_choice = room.type == Room.Type.BOSS
	battle_scene.get_node("BattleHandler").defeat_choice_requested.connect(func():
		RECAP.record(PlayerStats.run_records, battle_scene, room, false)
		_save_captured_run(false))
	battle_scene.battle_reward.retry_requested.connect(_retry_battle)
	battle_scene.get_node("BattleHandler").battle_resolved.connect(_on_battle_resolved)
	battle_scene.get_node("BattleHandler").party_progressed.connect(func():
		_save_captured_run(false))
	battle_scene.get_node("BattleHandler").casualty_charged.connect(func(records: Dictionary):
		room.battle_casualties = records.duplicate(true)
		_save_captured_run(false))
	# Header Menu opens the same pause panel as Escape; exiting remains explicit.
	battle_scene.back_button.pressed.disconnect(battle_scene._on_back_button_pressed)
	battle_scene.back_button.pressed.connect(pause_menu._pause)
	battle_scene.prepare_arena()
	# Save the prepared shop, encounter and board together. This also retires
	# the 200 ms checkpoint enqueued by enter_floor before the arena existed.
	_save_snapshot(false)
	# This initial roster is separate from living actors, so deaths, summons and
	# enemy conversions cannot rewrite what was actually encountered.
	battle_scene.set_meta("initial_enemy_history", BATTLE_HISTORY.snapshot(battle_scene.get_node("GameArea/EnemyUnitGrid").get_all_units()))
	# This is the shared real-room entrance, including event battles. Discover
	# enemies only after they are deployed and visible, without requiring a win.
	var encountered_ids: Array = []
	for enemy: Dictionary in battle_scene.get_meta("initial_enemy_history", []):
		encountered_ids.append(str(enemy.get("id", "")))
	var discovery_error := preload("res://custom_nodes/enemy_discovery.gd").record_ids(encountered_ids)
	if discovery_error != OK:
		push_warning("Enemy discovery could not be saved: %s" % error_string(discovery_error))
	for grid: UnitGrid in [battle_scene.arena_unit_grid, battle_scene.bench_unit_grid, battle_scene.item_bench.unit_grid]:
		grid.unit_grid_changed.connect(_queue_checkpoint)
	for unit in battle_scene.arena_unit_grid.get_all_units() + battle_scene.bench_unit_grid.get_all_units():
		_watch_unit_items(unit)
	battle_scene.unit_spawner.unit_spawned.connect(_watch_unit_items)
	battle_scene.traits.targets_changed.connect(_queue_checkpoint)
	if not room.pending_defeat.is_empty():
		battle_scene.get_node("BattleHandler").restore_pending_defeat()

func _retry_battle() -> void:
	var room := map.last_room
	if _finished or _retry_in_progress or not room or room.pending_defeat.is_empty() or not ATTEMPTS.can_retry(room): return
	_retry_in_progress = true
	var previous_history := room.battle_history.duplicate(true)
	var previous_records := PlayerStats.run_records.duplicate(true)
	var previous_receipt := room.pending_defeat.duplicate(true)
	var previous_casualties := room.battle_casualties.duplicate(true)
	var previous_attempt := room.battle_retry_count
	var arena := _current_arena()
	if arena:
		BATTLE_HISTORY.record(room, str(arena.get_meta("settlement_id", "")), arena.get_meta("initial_enemy_history", []), false, int(room.pending_defeat.paid_loss))
	_record_run_battle(room, false)
	_collect_room_equipment()
	_capture_party()
	if room.battle_history.size() > previous_history.size():
		# Before spending during the next preparation, persisted in the same
		# checkpoint as the retry. A failed save restores the previous history.
		room.battle_history.back()["retry_gold"] = PlayerStats.gold
	room.battle_retry_count += 1
	room.pending_defeat.clear()
	room.battle_casualties.clear()
	_battle_complete = false
	# Persist the attempt before rebuilding; loading this preparation must
	# not charge the previous morale loss again. Retrying itself is free.
	if _save_run(false) != OK:
		# Keep the settled defeat and retry choice intact if saving fails.
		PlayerStats.run_records = previous_records
		room.battle_history = previous_history
		room.pending_defeat = previous_receipt
		room.battle_casualties = previous_casualties
		room.battle_retry_count = previous_attempt
		_retry_in_progress = false
		return
	await _on_battle_room_entered(room)
	_retry_in_progress = false

func _watch_unit_items(unit: Unit) -> void:
	if not unit.item_handler.items_changed.is_connected(_queue_checkpoint):
		unit.item_handler.items_changed.connect(_queue_checkpoint)


func _on_expedition_room_entered(room: Room) -> void:
	EVENT_RUNTIME.prepare_event_room(room)
	var expedition := await _change_view(ROOM_SCENE.resolve())
	expedition.completed.connect(func():
		_record_run_room(room)
		_show_map())
	expedition.encounter_requested.connect(func():
		_battle_complete = false
		_event_return_pending = false
		_save_run(false)
		_on_battle_room_entered(room))
	if expedition.has_signal("portal_requested"):
		expedition.portal_requested.connect(func(): _enter_event_portal(room))
	expedition.setup(room)
	# setup() rolls the stock/event and emits progress. Commit once after
	# it settles. Leaving is checkpointed by the completed handler.
	_save_snapshot(false)
	expedition.progress_saved.connect(func():
		if not room.expedition_completed: _save_snapshot(false))
	WorldSounds.show_room(room.type, chapter_index)

func _enter_event_portal(source: Room) -> void:
	if _finished or source != map.last_room: return
	_record_run_room(source)
	var boss := map.enter_boss_portal()
	if not boss: return
	_event_return_pending = false
	_battle_complete = false
	_save_run(false)
	await _on_battle_room_entered(boss)


func _on_map_exited(room: Room) -> void:
	if _tutorial_active: return
	if _finished or PlayerStats.run_finished or _map_preview_active:
		return
	_battle_complete = false
	_retry_in_progress = false
	_event_return_pending = false
	PlayerStats.gambling_active = room.type == Room.Type.SHOP and not room.expedition_completed and room.blackjack.get("phase", "") == "playing"
	var interest := ECONOMY.enter_floor(chapter_index, room.row)
	# A normal map handoff runs synchronously to the destination's checkpoint.
	# Keep the intermediate checkpoint when replacing a live view would yield.
	if current_view.get_child_count() > 0:
		_save_run(false)
	match room.type:
		Room.Type.MONSTER, Room.Type.BOSS, Room.Type.ELITE:
			await _on_battle_room_entered(room)
		Room.Type.TREASURE, Room.Type.SHOP, Room.Type.CAMPFIRE:
			await _on_expedition_room_entered(room)
		Room.Type.EVENT:
			if room.rules_version>=3:
				if room.event_state.get("battle_pending", false):
					await _on_battle_room_entered(room)
				else:
					await _on_expedition_room_entered(room)
			else: _show_map()
		_:
			_show_map()
	if interest > 0 and not _finished:
		var arena := _current_arena()
		var message := GameLocale.format("前进收益 +%d 金币", [interest])
		if arena:
			TooltipHandler.show_status_toast(message, 1.8, arena.card_shop)
		elif current_view.get_child_count() > 0:
			# Keep the tip in the wallet column, outside the tavern's central tabs.
			# Bind its lifetime to the room so it never follows the party to the map.
			var owner_view := current_view.get_child(0) as Control
			var top := 72 if room.type == Room.Type.EVENT else 104
			var above_wallet := false
			if room.type == Room.Type.SHOP:
				var wallet := owner_view.find_child("HallWallet", true, false) as Control
				if wallet:
					owner_view = wallet
					above_wallet = true
				else:
					top = 4
			TooltipHandler.show_status_toast(message, 1.8, owner_view, top, above_wallet)


func _on_battle_resolved(won: bool, hp_lost: int) -> void:
	if _tutorial_active: return
	if _finished or _battle_complete:
		return
	_battle_complete = true
	_capture_party()
	var arena := _current_arena()
	if arena:
		arena.battle_reward.claim_rewards()
	var room := map.last_room
	if arena and room:
		BATTLE_HISTORY.record(room, str(arena.get_meta("settlement_id", "")), arena.get_meta("initial_enemy_history", []), won, hp_lost)
		if not EVENT_RUNTIME.is_dummy(room):
			RECAP.record(PlayerStats.run_records, arena, room, won)
	if not EVENT_RUNTIME.is_dummy(room): _record_run_battle(room, won)
	if room and not EVENT_RUNTIME.is_dummy(room):
		var blessing_room_key := "%d:%d:%d" % [chapter_index, room.row, room.column]
		var cache_gold := BLESSINGS.complete_battle(blessing_room_key, won)
		preload("res://custom_nodes/blessing_cultivation.gd").complete_room(blessing_room_key)
		if cache_gold > 0: TooltipHandler.show_timed_popup(GameLocale.format("林间秘藏 · 获得%d金币", [cache_gold]), 2.5)
	# A surviving non-boss defeat still opens the next floor. Record that
	# exploration before its checkpoint, without granting any victory bonus.
	if not won and room and room.type != Room.Type.BOSS and PlayerStats.hp > 0:
		_record_run_room(room)
	if room:
		room.battle_casualties.clear()
	if room and room.rules_version>=3:
		if room.type==Room.Type.EVENT:
			var continuation: Dictionary = load("res://custom_nodes/adventure_event_service.gd").battle_complete(room, won)
			_event_return_pending = bool(continuation.get("return_to_event", false))
		if room.type==Room.Type.ELITE and won:
			PlayerStats.gold += BLESSINGS.elite_victory_bonus(chapter_index,"%d:%d:%d" % [chapter_index,room.row,room.column])
		if room.type in [Room.Type.ELITE, Room.Type.BOSS] and won:
			# Compatibility for settlements from an older already-running encounter.
			if not room.elite_reward_claimed:
				if arena:
					arena.drop_equipment(_elite_equipment(room), arena.get_node("BattleHandler").last_enemy_death_position, "elite")
				else:
					LOOT.register_drop(room, "elite", _elite_equipment(room), Vector2(640, 320))
					LOOT.collect_saved(room)
				room.elite_reward_claimed = true
		if room.type==Room.Type.BOSS and not won:
			_finish_run(false, "士气耗尽" if PlayerStats.hp <= 0 else "已放弃首领挑战")
			return
	if PlayerStats.hp <= 0:
		_finish_run(false)
	elif won and map.last_room and map.last_room.type == Room.Type.BOSS:
		if chapter_index == CHAPTER_DATA.COUNT - 1:
			_finish_run(true)
		else:
			_chapter_complete_pending = true
			var guides: Array = preload("res://scenes/blessing_picker/blessing_picker.gd").GUIDES
			if chapter_index + 1 < guides.size():
				WARMUP.request(guides[chapter_index + 1].background)
			if arena:
				arena.battle_reward.append_hint("本幕完成")
			_save_captured_run(false)
	elif not won and map.last_room and map.last_room.type == Room.Type.BOSS:
		_finish_run(false, "已放弃首领挑战")
	else:
		# Rewards and defeat damage are committed before the continue button.
		_save_captured_run(not _event_return_pending)


func _elite_equipment(room: Room) -> Item:
	var rng := RandomNumberGenerator.new()
	rng.seed = room.room_seed + 3719
	return GEAR.from_offer(GEAR.loot_offer(chapter_index, rng, room.type == Room.Type.BOSS))


func _collect_room_equipment() -> void:
	var arena := _current_arena()
	if arena:
		arena.collect_ground_equipment()
	else:
		LOOT.collect_saved(map.last_room)

func _record_run_room(room: Room) -> void:
	if not room: return
	var key := "%d:%d:%d" % [chapter_index, room.row, room.column]
	var record: Dictionary = PlayerStats.run_records.get(key, {"kind":room.type})
	record["passed"] = true
	PlayerStats.run_records[key] = record

func _show_pending_rewards(after_close: Callable = Callable(), message := "奖励可留到下次备战领取。") -> void:
	if is_instance_valid(_pending_rewards_layer): return
	var arena := _current_arena()
	if not _pending_rewards_active and arena and not map.visible and not after_close.is_valid():
		if arena.unit_spawner.game_state.current_phase != GameState.Phase.PREPARATION or get_tree().get_first_node_in_group("dragging") != null: return
	_capture_party()
	if not _pending_rewards_active and arena and arena.unit_spawner.game_state.current_phase == GameState.Phase.PREPARATION:
		_pending_rewards_arena = arena
		arena.set_meta("event_reward_review",true)
		arena.get_node("UI/StartBattleButton")._update()
		arena.unit_combiner.cancel_pending_combinations()
		arena.unit_combiner.enabled = false
		arena.process_mode = Node.PROCESS_MODE_DISABLED
	_pending_rewards_active = true
	_pending_rewards_layer = CanvasLayer.new()
	_pending_rewards_layer.layer = 24
	_pending_rewards_layer.name = "PendingJourneyRewards"
	add_child(_pending_rewards_layer)
	var service = load("res://custom_nodes/adventure_event_service.gd")
	var options: Array = service.pending_options()
	var choices: Array = []
	for option: Dictionary in options:
		choices.append({"id": option.id, "text": str(option.get("label", "领取奖励"))})
	var panel = preload("res://scenes/ui/decision_panel.gd").new()
	_pending_rewards_layer.add_child(panel)
	panel.present("旅途约定", message, choices, "稍后领取" if not after_close.is_valid() else "结束远征")
	for option: Dictionary in options:
		var button: Button = panel.buttons.get(str(option.id))
		if button:
			button.disabled = not bool(option.get("enabled", true))
			button.tooltip_text = str(option.get("reason", option.get("detail", "")))
	panel.chosen.connect(func(id: String):
		var feedback := message
		if id != "cancel":
			var response: Dictionary = service.claim_pending(id)
			feedback = str(response.get("message", "约定已领取。"))
			_save_run(map.visible)
		map.hud.update_stats()
		_pending_rewards_layer.queue_free()
		_pending_rewards_layer = null
		if id == "cancel" or service.pending_options().is_empty():
			if is_instance_valid(_pending_rewards_arena):
				# Claims update the saved party while the old preparation is frozen.
				# Reload this same locked encounter before live capture can resume.
				var room := _pending_rewards_arena.loot_room
				_pending_rewards_arena = null
				await _on_battle_room_entered(room)
				_pending_rewards_active = false
				_save_run(false)
			else:
				_pending_rewards_active = false
			if after_close.is_valid(): after_close.call()
		else:
			# Do not recapture the old review arena after a reward transaction.
			_pending_rewards_active = true
			_show_pending_rewards(after_close, feedback))


func _record_run_battle(room: Room, won: bool) -> void:
	if not room: return
	var key := "%d:%d:%d" % [chapter_index, room.row, room.column]
	var record: Dictionary = PlayerStats.run_records.get(key, {"kind":room.type})
	record["fought"] = true
	if room.battle_stats:
		record["encounter_id"] = room.battle_stats.encounter_id
	var arena := _current_arena()
	if arena:
		# Preserve the opening roster's power, not the survivors after combat.
		var opening: Dictionary = arena.get_meta("opening_power", {})
		record["enemy_power"] = int(opening.get("enemies", preload("res://data/campaign/encounter_power_curve.gd").total(arena.battle_stats)))
	PlayerStats.run_records[key] = record
	if not won: return
	_record_run_room(room)
	PlayerStats.run_records[key]["won"] = true


func _run_summary(victory: bool) -> Dictionary:
	var summary := {"rooms_cleared":0,"battle_wins":0,"elite_wins":0,"boss_wins":0,"completed":victory and PlayerStats.hp > 0,"hp":PlayerStats.hp,"difficulty_level":PlayerStats.difficulty_level}
	for record: Dictionary in PlayerStats.run_records.values():
		if record.get("passed", false): summary.rooms_cleared += 1
		if record.get("won", false):
			summary.battle_wins += 1
			if record.get("kind") == Room.Type.ELITE: summary.elite_wins += 1
			if record.get("kind") == Room.Type.BOSS: summary.boss_wins += 1
	return summary


func _finish_run(victory: bool, reason := "士气耗尽") -> void:
	if _finished:
		return
	if victory and not _ending_rewards_reviewed and not EVENT_RUNTIME.pending_options().is_empty():
		_collect_room_equipment()
		_capture_party()
		if not save_data: save_data = SaveGame.new()
		save_data.pending_run_end = {"victory": victory, "reason": reason}
		_save_run(false)
		_show_pending_rewards(func():
			_ending_rewards_reviewed = true
			_finish_run(victory, reason), "远征结束后无法再领取奖励。")
		return
	_finished = true
	if not _ending_rewards_reviewed: _collect_room_equipment()
	var expedition_summary := _run_summary(victory)
	# Keep a recoverable terminal receipt until both independent profile writes succeed.
	if PlayerStats.hero_id in HERO_PROGRESS.HERO_IDS and not PlayerStats.run_id.is_empty():
		if not save_data: save_data = SaveGame.new()
		save_data.capture_player()
		save_data.map_data = map.map_data.duplicate()
		save_data.last_room = map.last_room
		save_data.floors_climbed = map.floors_climbed
		save_data.chapter_index = chapter_index
		save_data.pending_run_end = {"victory": victory, "reason": reason}
		var checkpoint_error := save_data.save_data(save_path)
		if checkpoint_error != OK: push_error("结算记录保存失败：%s" % error_string(checkpoint_error))
	var hero_result := HERO_PROGRESS.record_run(PlayerStats.hero_id, PlayerStats.run_id, expedition_summary)
	var settlement_saved: bool = hero_result.get("ok", false)
	var unlock_text := ""
	if victory and PlayerStats.hp > 0:
		var progress := PROGRESS.record_victory(PlayerStats.difficulty_level,PlayerStats.run_id)
		if progress.ok:
			if progress.new_unlock >= 0:
				unlock_text = GameLocale.format("已解锁 N%d 难度。", [progress.new_unlock])
		else:
			settlement_saved = false
			unlock_text = "\n通关成功，但难度记录保存失败。"
			push_error("难度解锁保存失败：%s" % progress.error)
	for unlocked_hero: String in hero_result.get("new_hero_unlocks", []):
		unlock_text += "\n" + GameLocale.format("已解锁领队：%s", [GameLocale.text(HERO_PROGRESS.HERO_NAMES[unlocked_hero])])
	PlayerStats.run_finished = true
	WorldSounds.end_run(get_instance_id())
	if victory and PlayerStats.hp > 0 and not _restoring: UISounds.play(&"expedition_victory")
	MusicPlayer.play_menu()
	last_save_error = OK if settlement_saved else ERR_FILE_CANT_WRITE
	if settlement_saved: SaveGame.delete_data(save_path)
	map.hide_map()
	pause_menu.hide()
	pause_menu.set_process_unhandled_input(false)
	get_tree().paused = false
	var review_arena := _current_arena()
	if review_arena and review_arena.unit_spawner.game_state.current_phase != GameState.Phase.BATTLE_FINISH:
		review_arena = null
	for child in current_view.get_children():
		if child != review_arena: child.queue_free()
	var layer := CanvasLayer.new()
	layer.name = "RunEnd"
	layer.layer = 30
	add_child(layer)
	var screen := preload("res://scenes/run/run_result_screen.gd").new()
	screen.configure({
		"victory": victory,
		"description": (("" if victory else reason) + unlock_text).strip_edges(),
		"chapter": chapter_index, "floor": CHAPTER_DATA.display_floor(map.last_room) if map.last_room else map.floors_climbed,
		"character_name": PlayerStats.character_name, "difficulty": PlayerStats.difficulty_level,
		"hp": PlayerStats.hp, "max_hp": PlayerStats.max_hp,
		"saved": settlement_saved,
		"recap": RECAP.summary(PlayerStats.run_records, PlayerStats.blessings),
	}, hero_result)
	screen.restart_requested.connect(func():
		get_tree().change_scene_to_file("res://scenes/character_selector/character_selector.tscn"))
	screen.menu_requested.connect(func():
		get_tree().change_scene_to_file(MAIN_SCENE))
	screen.retry_requested.connect(func():
		remove_child(layer)
		layer.queue_free()
		_finished = false
		_finish_run(victory, reason))
	layer.add_child(screen)
	if review_arena:
		# Keep the completed battle inspectable even after a terminal defeat or
		# final boss. Coins/unlocks/save cleanup above are committed immediately.
		layer.hide()
		review_arena.battle_reward.allow_run_summary_review(func():
			TooltipHandler.popup.hide_popup()
			TooltipHandler.popup_2.hide_popup()
			TooltipHandler.hide_equipment()
			for child in current_view.get_children(): child.queue_free()
			layer.show())
