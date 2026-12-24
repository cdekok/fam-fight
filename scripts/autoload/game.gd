extends Node
## Match-wide state shared between scenes: the roster and who picked which fighter.

const PLAYER_COLORS := [Color("e04040"), Color("3f7fe0"), Color("3fbf5f"), Color("e8c23a")]
## In a team match the players wear their team's colour instead: a shade of it for each of the two.
const TEAM_COLORS := [[Color("e04040"), Color("ff9440")], [Color("3f6fe0"), Color("3fc4e0")]]
const TEAM_NAMES := ["Red Team", "Blue Team"]
const TEAM_PLAYERS := 4

## Every fighter on the select screen, in display order. A locked fighter is shown but can't be picked yet.
const ROSTER := [
	{"id": "kai", "stats": preload("res://data/fighters/kai.tres"),
	 "role": "All-rounder", "special": "BOOM!"},
	{"id": "chris", "stats": preload("res://data/fighters/chris.tres"),
	 "role": "Power hitter", "special": "Dad Sneeze"},
	{"id": "philas", "stats": preload("res://data/fighters/philas.tres"),
	 "role": "Technical", "special": "Lightning Slipper"},
	{"id": "snowball", "stats": preload("res://data/fighters/snowball.tres"),
	 "role": "Tiny trickster", "special": "Close Relative"},
	{"id": "grandma", "stats": preload("res://data/fighters/grandma.tres"),
	 "role": "Artist", "special": "Masterpiece"},
	{"id": "jan", "stats": preload("res://data/fighters/jan.tres"),
	 "role": "Road hog", "special": "Sidecar Sunday"},
	{"id": "ivar", "stats": preload("res://data/fighters/ivar.tres"),
	 "role": "Striker", "special": "Screamer"},
	{"id": "janna", "stats": preload("res://data/fighters/janna.tres"),
	 "role": "Summoner", "special": "Kitty Attack"},
	{"id": "johan", "stats": preload("res://data/fighters/johan.tres"),
	 "role": "Magician", "special": "Grand Finale"},
]

## The stages, in the order the select screen cycles through them. "random" picks one per match.
const LEVELS := [
	{"id": "mizo", "name": "Restaurant Mizo", "blurb": "Sushi belt and a flambé wok",
	 "script": preload("res://scripts/levels/restaurant_mizo.gd")},
	{"id": "padland", "name": "'t Padland", "blurb": "Schoolyard ruins and a recess football",
	 "script": preload("res://scripts/levels/padland_schoolyard.gd")},
	{"id": "klas", "name": "Padland Classroom", "blurb": "Desks, lockers and loose TL lamps",
	 "script": preload("res://scripts/levels/padland_classroom.gd")},
	{"id": "ijsbaan", "name": "IJsbaan Venhuizen", "blurb": "Slippery ice, snowballs and a Christmas tree",
	 "script": preload("res://scripts/levels/ijsbaan_venhuizen.gd")},
	{"id": "oma", "name": "Grandma's House", "blurb": "A frozen ditch, a snow heap and a sled to ride",
	 "script": preload("res://scripts/levels/grandma_house.gd")},
	{"id": "speeltuin", "name": "De Speeltuin", "blurb": "Zipline, swings and a spinning disc",
	 "script": preload("res://scripts/levels/playground.gd")},
	{"id": "thuis", "name": "Thuis", "blurb": "The pond, a kliko to ride and the car backing out",
	 "script": preload("res://scripts/levels/thuis.gd")},
]

const TITLE_SCENE := "res://scenes/menus/title_screen.tscn"
const SELECT_SCENE := "res://scenes/menus/character_select.tscn"
const ARENA_SCENE := "res://scenes/levels/test_arena.tscn"

## player_index -> FighterStats, filled in by the character select screen.
var picks: Dictionary = {}
## The player indexes the computer plays (see Bot).
var bots: Array[int] = []
## The ones among them who only came along to fill up a 2 vs 2. They leave again when it goes back to free for all.
var fillers: Array[int] = []
## Two against two (the character select takes it from Settings.teams).
var team_match := false
## player_index -> team (0 or 1) in a team match. There are always two on each side.
var teams: Array[int] = [0, 0, 1, 1]
## Play the match intro (the select screen turns this on; debug runs go straight to the fight).
var show_intro := false
## The stage for the next match: an id from LEVELS, or "random".
var level_id := "random"
## The stage for the next match only, over `level_id` (a rematch on the same stage, or "Next stage"). "" = none.
var _next_stage := ""


func _ready() -> void:
	# Debug: `-- --level thuis` (after the scene args) forces a stage.
	var args := OS.get_cmdline_user_args()
	var at := args.find("--level")
	if at >= 0 and at + 1 < args.size():
		level_id = args[at + 1]


## The side a player fights on: their team, or without teams a side of their own.
func side_of(p: int) -> int:
	return teams[p] if team_match else p


func player_color(p: int) -> Color:
	if not team_match:
		return PLAYER_COLORS[p]
	return TEAM_COLORS[teams[p]][mini(teams.slice(0, p).count(teams[p]), 1)]


## The colour of a whole side (see side_of).
func side_color(side: int) -> Color:
	return TEAM_COLORS[side][0] if team_match else PLAYER_COLORS[side]


## The players from left to right on the screen: in their own order, or team by team.
func seat_order() -> Array:
	var seats := range(TEAM_PLAYERS)
	if team_match:
		seats.sort_custom(func(a: int, b: int) -> bool: return teams[a] * 10 + a < teams[b] * 10 + b)
	return seats


## The Level script for the match that starts now (a random one for "random").
func level_script() -> GDScript:
	var id := _next_stage if _next_stage != "" else level_id
	_next_stage = ""
	for entry: Dictionary in LEVELS:
		if entry.id == id:
			return entry.script
	return LEVELS.pick_random().script


## Every stage id, in menu order, then "random".
func stage_ids() -> Array:
	var ids := LEVELS.map(func(e: Dictionary) -> String: return e.id)
	ids.append("random")
	return ids


func name_of_script(script: Script) -> String:
	for entry: Dictionary in LEVELS:
		if entry.script == script:
			return entry.name
	return ""


func id_of_script(script: Script) -> String:
	for entry: Dictionary in LEVELS:
		if entry.script == script:
			return entry.id
	return ""


## The stage after `id` in menu order.
func stage_after(id: String) -> String:
	var ids := LEVELS.map(func(e: Dictionary) -> String: return e.id)
	return ids[wrapi(ids.find(id) + 1, 0, ids.size())]


func level_name(id: String) -> String:
	for entry: Dictionary in LEVELS:
		if entry.id == id:
			return entry.name
	return "Random"


func go_to_title() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(TITLE_SCENE)


func go_to_select() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(SELECT_SCENE)


func start_match(new_picks: Dictionary, computer: Array[int] = [], extra: Array[int] = []) -> void:
	picks = new_picks
	bots = computer
	fillers = extra
	show_intro = true
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(ARENA_SCENE)


## Before a rematch: take over the mode if it was changed in the pause menu. A 2 vs 2 gets computer players in the empty
## seats, who leave again after it (one stays if there would be nobody left to fight). Returns whether it changed.
func _update_mode() -> bool:
	if team_match == Settings.teams:
		return false
	team_match = Settings.teams
	if team_match:
		var free := ROSTER.map(func(e: Dictionary) -> FighterStats: return e.stats).filter(
				func(stats: FighterStats) -> bool: return stats not in picks.values())
		free.shuffle()
		for p in TEAM_PLAYERS:
			if not picks.has(p):
				picks[p] = free.pop_back()
				bots.append(p)
				fillers.append(p)
	else:
		for p: int in fillers:
			if picks.size() > 2:
				picks.erase(p)
				bots.erase(p)
		fillers = fillers.filter(func(p: int) -> bool: return picks.has(p))
	return true


## Fight again with the same fighters on stage `id` ("" = whatever stage is picked). The intro only plays when the
## stage is new.
func rematch(id: String, new_stage: bool) -> void:
	_next_stage = id
	show_intro = _update_mode() or new_stage
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(ARENA_SCENE)
