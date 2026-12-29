extends Node

# Persistent profile edits can happen while the menu/collection is open.
signal profile_changed

# Map-related events
signal map_exited(room: Room)

# Battle Reward-related events
signal battle_reward_exited
