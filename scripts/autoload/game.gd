extends Node
## Match-wide state shared between scenes: the roster and who picked which fighter.

const PLAYER_COLORS := [Color("e04040"), Color("3f7fe0"), Color("3fbf5f"), Color("e8c23a")]

## Every fighter on the select screen, in display order. A locked fighter is shown but can't be picked yet.
const ROSTER := [
	{"id": "kai", "stats": preload("res://data/fighters/kai.tres"),
	 "role": "All-rounder", "special": "Dash Kick"},
	{"id": "chris", "stats": preload("res://data/fighters/chris.tres"),
	 "role": "Power hitter", "special": "Dad Headbutt"},
	{"id": "philas", "stats": preload("res://data/fighters/philas.tres"),
	 "role": "Technical", "special": "Muay Thai Combo"},
	{"id": "snowball", "stats": null, "name": "Snowball",
	 "role": "Tiny trickster", "special": "Pounce", "locked": true},
]

const SELECT_SCENE := "res://scenes/menus/character_select.tscn"
const ARENA_SCENE := "res://scenes/levels/test_arena.tscn"

## player_index -> FighterStats, filled in by the character select screen.
var picks: Dictionary = {}


func go_to_select() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(SELECT_SCENE)


func start_match(new_picks: Dictionary) -> void:
	picks = new_picks
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(ARENA_SCENE)

