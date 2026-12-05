extends SceneTree
## Renders a scene and saves screenshots, to check the art without playing. Run (not headless) with:
##   godot --path . --script res://scripts/debug/screenshot.gd -- <scene> <out_prefix> [seconds] [mode]
## scene: "arena" or "select" (or a res:// path). Saves <out_prefix>.png after `seconds`.
## mode "four": a 4-player match. mode "fight": P1 walks up to P2 and attacks; saves a burst of frames.
## mode "ko": the same with a frying pan, which launches P2 out of the arena.
## mode "towel": the same with a towel, which snaps P2 in the groin. "towel_butt": P2 turns away first.

var _scene: Node
var _t := 0.0
var _out := "user://shot"
var _wait := 2.0
var _mode := ""
var _next_frame := 0.0
var _frame := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := "res://scenes/levels/test_arena.tscn"
	if args.size() > 0:
		path = {"arena": path, "select": "res://scenes/menus/character_select.tscn"}.get(args[0], args[0])
	if args.size() > 1:
		_out = args[1]
	if args.size() > 2:
		_wait = float(args[2])
	if args.size() > 3:
		_mode = args[3]
	if _mode == "four":
		var game: Node = root.get_node("Game")
		game.picks = {0: load("res://data/fighters/kai.tres"), 1: load("res://data/fighters/chris.tres"),
				2: load("res://data/fighters/philas.tres"), 3: load("res://data/fighters/kai.tres")}
	_scene = load(path).instantiate()
	root.add_child.call_deferred(_scene)


func _process(delta: float) -> bool:
	_t += delta
	if _mode in ["fight", "ko", "towel", "towel_butt"]:
		var armed := _mode != "fight"
		if armed and _frame == 0 and _t > 0.5 and _scene.get("spawn_weapons"):
			_scene.spawn_weapons = false
			var file := "towel" if _mode.begins_with("towel") else "frying_pan"
			_scene.spawn_weapon(load("res://scripts/weapons/%s.gd" % file), Vector2(-105, 85))
			_frame = -1
		_hold("p1_pickup", armed and _t > 1.0 and _t < 1.05)
		_hold("p2_right", _mode == "towel_butt" and _t > 2.0 and _t < 2.08)
		_hold("p1_right", _t > 1.2 and _t < 2.9)
		_hold("p1_attack", _t > 3.0 and fmod(_t, 0.3) < 0.05)
		if _t > 3.0 and _t >= _next_frame and _frame < 30:
			_frame = maxi(_frame, 0)
			_next_frame = _t + 0.05
			_save("%s_%02d.png" % [_out, _frame])
			_frame += 1
	if _t < _wait:
		return false
	_save(_out + ".png")
	return true


var _pressed := {}
func _hold(action: String, on: bool) -> void:
	if on and not _pressed.get(action, false):
		Input.action_press(action)
	elif not on and _pressed.get(action, false):
		Input.action_release(action)
	_pressed[action] = on


func _save(file: String) -> void:
	var image := root.get_viewport().get_texture().get_image()
	image.save_png(file)
