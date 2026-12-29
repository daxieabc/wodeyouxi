extends RefCounted
## Stage only the backgrounds and combatants on the selectable branches.
## Previewing the map mid-battle must never roll shops, events or encounters.

const WARMUP := preload("res://scenes/ui/transition_assets.gd")
const CAMP := preload("res://scenes/expedition_room/camp_hall_art.gd")
const TAVERN := preload("res://scenes/expedition_room/tavern_hall_art.gd")
const BOARD := preload("res://scenes/arena/battle_stone_refinement_art.gd")
const GROUNDS := [
	"res://assets/environments/battle/forest_ground.png",
	"res://assets/environments/battle/desert_pass_ground.png",
	"res://assets/environments/battle/graveyard_twilight_headstones.png",
]

static func request(room: Room) -> void:
	var chapter := clampi(room.chapter_index, 0, GROUNDS.size() - 1)
	match room.type:
		Room.Type.MONSTER, Room.Type.ELITE, Room.Type.BOSS:
			WARMUP.request(GROUNDS[chapter])
			WARMUP.request(BOARD.board_path(chapter))
			if room.battle_stats:
				for enemy: UnitStats in room.battle_stats.enemies:
					if enemy: WARMUP.request(enemy.sprite_frames_path)
		Room.Type.SHOP:
			WARMUP.request(TAVERN.background(chapter))
		Room.Type.TREASURE, Room.Type.CAMPFIRE:
			WARMUP.request(CAMP.background(chapter))
