extends SceneTree
## Renders a scene and saves screenshots, to check the art without playing. Run (not headless) with:
##   godot --path . --script res://scripts/debug/screenshot.gd -- <scene> <out_prefix> [seconds] [mode]
## scene: "arena", "select" or "title" (or a res:// path). Add `--level <id>` (mizo, padland, klas, ijsbaan, oma, speeltuin, thuis) for the stage. Saves <out_prefix>.png after `seconds`.
## mode "four": a 4-player match. mode "fight": P1 walks up to P2 and attacks; saves a burst of frames.
## mode "ko": the same with a frying pan, which launches P2 out of the arena.
## mode "flyout": P2 is thrown off the right side of the screen, which ends the round; saves a burst of frames.
## mode "replay": P1 punches P2 out and the replay of it follows (`--flew`: off the screen instead); saves a burst of frames.
## mode "towel": the same with a towel, which snaps P2 in the groin. "towel_butt": P2 turns away first.
## mode "nerf": P1 picks up a nerf blaster and shoots P2 from a distance (the stage's props are smashed first).
## mode "soaker": P1 sprays P2 with the water gun from a few steps away until P2 (`--soaked <id>`,
## default chris) is soaked; P2 walks into it, or with `--still` stands there. `--low`: P1 aims low (for the cat). On the rink they freeze.
## mode "spread": P1 walks left and P2 walks right (for 2.5 s, or `--walk <seconds>`), to check the camera zoom-out.
## mode "kick" / "kick_high" / "kick_low" / "kick_duck" / "kick_air": P1 walks up to P2 and throws one kick
## (holding up, down, ducking first, or jumping first); saves a burst of frames through the whole kick.
## mode "menu" (title or select): presses Esc at 1.5 s to open the menu, then Down to the Quit row
## and Punch once (the "press again" state).
## mode "join" (select): P1 and P2 join, P2 moves right twice, P1 locks in (shot at 1.5 s or later).
## mode "silly" (select): P1 joins, goes down to the Silly Rounds button and changes it twice (this saves the setting).
## mode "overview": the whole stage, zoomed all the way out (the camera stops following the fighters).
## mode "props": a close-up of one smashable prop (`prop=<index>` into level.props, default 0): intact, a third
## and two thirds worn down, then smashed (a burst of frames of the debris), e.g. `-- arena out 3 props --level thuis`.
## `zoom=<z>` changes the close-up's zoom (default 3; the ice rink's Christmas tree, prop=0, needs about 1.4).
## mode "sled" (`--level oma`): P1 is put next to the sled on the snow heap, climbs on and rides it down toward
## P2; saves a burst of frames through the ride.
## mode "droppie" (`--level oma`): a close-up of Droppie the cat in the garden: P1 walks up and pets her, then jumps
## next to her so she hisses and runs off; saves a burst of frames.
## mode "droppie_scared" (`--level oma`): only the scare, frame by frame: she arches her back and flees.
## modes "zip_kick", "zip_super", "swing", "wall" (`--level speeltuin`): a close-up following P1 on a playground ride.
## modes "kliko", "car", "awning", "rope" (`--level thuis`): P1 rides the kliko down the street onto the bridge at
## P2; rides the red car's roof as it backs out (it runs P2 over); bounces off the awning onto the roof; swings out
## over the pond on the rope swing and jumps off. A close-up following P1.
## mode "rules" (select): opens the match rules. mode "sudden": sudden death after 12 s (shoot at 5 s for the clock, 12.7 s for
## the banner). mode "won": P2 is knocked out at match point, and the finale and its menu follow (shoot at 7.5 s for
## the awards, 13 s for the menu). `--wins 3,1,0`: the rounds P2, P3 and P4 won, for their places on the podium. `--four`: with four players; `--awards <n>`: they get the silly awards from the nth on.
## `--teams` (with "four", "won --four", an ultimate, or the select): a 2 vs 2, P1 and P3 against P2 and P4.
## mode "comeback": P2 gets Grandma's present, opens it and uses what's in it (`--gift <golden_pan|golden_slipper|mega_soaker>`)
## on P1; saves a burst of frames.
## mode "throw" (`--who kai,chris`): P1 picks up a dazed P2, who wriggles, and throws them (`--ko`: P2 is knocked out); saves a burst of frames.
## mode "soup": P1 picks up Grandma's soup, drinks it and runs at P2; saves a burst of frames. `--moms`: it's Mom's UNOX soup. `--coffee`: Oma's Irish coffee. `--close`: zoomed in on P1.
## mode "cat": P1 is Snowball, who walks up to P2 and scratches, scratches and bites.
## mode "ult_<id>" (ult_kai, ult_chris, ult_philas, ult_snowball, ult_grandma, ult_jan, ult_ivar, ult_janna, ult_johan): a 4-player match where P1 fires their
## ultimate at 1.5 s; saves a burst of frames. Add --full-meter after the mode so the meters start full:
##   godot --path . --script res://scripts/debug/screenshot.gd -- arena out 5 ult_chris --full-meter

var _scene: Node
var _t := 0.0
var _out := "user://shot"
var _wait := 2.0
var _mode := ""
var _next_frame := 0.0
var _frame := 0
var _spread_time := 2.5


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := "res://scenes/levels/test_arena.tscn"
	if args.size() > 0:
		path = {"arena": path, "select": "res://scenes/menus/character_select.tscn",
				"title": "res://scenes/menus/title_screen.tscn"}.get(args[0], args[0])
	if args.size() > 1:
		_out = args[1]
	if args.size() > 2:
		_wait = float(args[2])
	if args.size() > 3:
		_mode = args[3]
	var walk_at := args.find("--walk")
	if walk_at != -1 and walk_at + 1 < args.size():
		_spread_time = float(args[walk_at + 1])
	if "--soaked" in args:
		root.get_node("Game").picks = {0: load("res://data/fighters/kai.tres"),
				1: load("res://data/fighters/%s.tres" % args[args.find("--soaked") + 1])}
	if _mode == "four" or (_mode == "won" and "--four" in args):
		var game: Node = root.get_node("Game")
		game.picks = {0: load("res://data/fighters/kai.tres"), 1: load("res://data/fighters/chris.tres"),
				2: load("res://data/fighters/philas.tres"), 3: load("res://data/fighters/snowball.tres")}
	if _mode.begins_with("ult_"):
		var ids := ["kai", "chris", "philas", "snowball", "grandma", "jan", "ivar", "janna", "johan"]
		var caster := _mode.trim_prefix("ult_")
		var order: Array = ([caster] + ids.filter(func(id: String) -> bool: return id != caster)).slice(0, 4)
		var picks := {}
		for i in order.size():
			picks[i] = load("res://data/fighters/%s.tres" % order[i])
		root.get_node("Game").picks = picks
	root.get_node("Settings").ultimates = true   # whatever rules were saved
	root.get_node("Settings").teams = "--teams" in args
	root.get_node("Settings").friendly_fire = false
	if "--teams" in args:
		root.get_node("Game").team_match = true
		root.get_node("Game").teams.assign([0, 1, 0, 1])
	if _mode == "sudden":
		root.get_node("Settings").sudden_death = 12
	if _mode == "throw" and "--who" in args:
		var who := args[args.find("--who") + 1].split(",")
		root.get_node("Game").picks = {0: load("res://data/fighters/%s.tres" % who[0]), 1: load("res://data/fighters/%s.tres" % who[1])}
		if who.size() > 2:
			root.get_node("Game").picks[2] = load("res://data/fighters/%s.tres" % who[2])
	if _mode == "cat":
		root.get_node("Game").picks = {0: load("res://data/fighters/snowball.tres"),
				1: load("res://data/fighters/chris.tres")}
	_scene = load(path).instantiate()
	root.add_child.call_deferred(_scene)


func _process(delta: float) -> bool:
	_t += delta
	if _mode == "menu":
		if _t > 1.5 and _frame == 0:
			var esc := InputEventKey.new()
			esc.physical_keycode = KEY_ESCAPE
			esc.pressed = true
			Input.parse_input_event(esc)
			_frame = 1
		_hold("p1_down", fmod(_t, 0.2) < 0.05 and _t > 1.7 and _t < 2.5)
		_hold("p1_attack", _t > 2.7 and _t < 2.75)
	if _mode == "rules":
		_hold("p1_taunt", _t > 1.0 and _t < 1.05)
	if _mode == "won" and _t > 1.5 and _frame == 0:
		_frame = 1
		for f in _scene.fighters:
			if f == _scene.fighters[0] or _scene.fighters[0].is_ally(f):
				_scene.wins[f.player_index] = root.get_node("Settings").wins_to_win - 1
		var wins_at := OS.get_cmdline_user_args().find("--wins")
		if wins_at != -1:
			var others := OS.get_cmdline_user_args()[wins_at + 1].split_floats(",")
			for i in mini(others.size(), _scene.fighters.size() - 1):
				if not _scene.fighters[0].is_ally(_scene.fighters[i + 1]):
					_scene.wins[i + 1] = int(others[i])
		var ids: Array = _scene._silly.LIST.keys()
		var from := maxi(OS.get_cmdline_user_args().find("--awards"), 0)   # `--awards <n>`: show the silly awards from the nth on
		from = int(OS.get_cmdline_user_args()[from + 1]) if from > 0 else 0
		for i in _scene.fighters.size():
			_scene._silly.count(_scene.fighters[i], ids[(from + i) % ids.size()], 200.0)
		for i in range(1, _scene.fighters.size()):
			if not _scene.fighters[0].is_ally(_scene.fighters[i]):
				_scene.fighters[i].kill()
	if _mode == "silly":
		_hold("p1_down", _t > 0.5 and _t < 0.6)
		_hold("p1_right", _t > 0.7 and _t < 1.3 and fmod(_t, 0.2) > 0.1)
		_hold("p1_attack", (_t > 0.3 and _t < 0.35) or (_t > 1.7 and _t < 2.1 and fmod(_t, 0.2) > 0.1))
	if _mode == "join":
		_hold("p1_attack", (_t > 0.3 and _t < 0.35) or (_t > 1.0 and _t < 1.05))
		_hold("p2_attack", _t > 0.4 and _t < 0.45)
		_hold("p2_right", (_t > 0.6 and _t < 0.65) or (_t > 0.8 and _t < 0.85))
	if _mode in ["fight", "ko", "towel", "towel_butt", "cat", "nerf", "guitar"]:
		var armed := _mode not in ["fight", "cat"]
		if armed and _frame == 0 and _t > 0.5 and _scene.get("spawn_weapons"):
			_scene.spawn_weapons = false
			var file := "towel" if _mode.begins_with("towel") else ("nerf_gun" if _mode == "nerf" else ("guitar" if _mode == "guitar" else "frying_pan"))
			if _mode == "nerf":
				for prop in _scene.level.props:
					prop.damage(999.0, Vector2.RIGHT)   # a clear line of fire
			_scene.spawn_weapon(load("res://scripts/weapons/%s.gd" % file), Vector2(-105, 85))
			_frame = -1
		_hold("p1_pickup", armed and _t > 1.0 and _t < 1.05)
		_hold("p2_right", _mode == "towel_butt" and _t > 2.0 and _t < 2.08)
		_hold("p1_right", _t > 1.2 and _t < (1.5 if _mode == "nerf" else 2.9))
		var bite := _mode == "cat" and fmod(_t, 0.9) >= 0.6
		_hold("p1_attack", _t > 3.0 and fmod(_t, 0.3) < 0.05 and not bite)
		_hold("p1_kick", _t > 3.0 and fmod(_t, 0.3) < 0.05 and bite)
		if _t > 3.0 and _t >= _next_frame and _frame < 30:
			_frame = maxi(_frame, 0)
			_next_frame = _t + 0.05
			_save("%s_%02d.png" % [_out, _frame])
			_frame += 1
	if _mode == "soaker":
		_scene.spawn_weapons = false
		var p1 = _scene.fighters[0]
		var p2 = _scene.fighters[1]
		if _frame == 0 and _t > 1.0:
			_frame = 1
			if _scene.level.get("ICE"):   # the rink: both onto the ice
				var ice_by: Vector2 = Vector2(-250, 80) - p1.torso.global_position
				for part in p1.parts.values():
					part.global_position += ice_by
			for prop in _scene.level.props:
				prop.damage(999.0, Vector2.RIGHT)
			var gun = load("res://scripts/weapons/super_soaker.gd").new()
			_scene.add_child(gun)
			p1.weapon = gun
			gun.pick_up(p1)
			p1.facing = 1
			var by: Vector2 = p1.torso.global_position + Vector2(110, 0) - p2.torso.global_position
			for part in p2.parts.values():
				part.global_position += by
		_hold("p2_left", _t > 2.0 and "--still" not in OS.get_cmdline_user_args())
		_hold("p1_attack", _t > 2.0)
		_hold("p1_down", _t > 1.9 and "--low" in OS.get_cmdline_user_args())
		if _t > 2.2 and _t >= _next_frame and _frame < 13:
			_next_frame = _t + (0.08 if "--still" in OS.get_cmdline_user_args() else 0.25)
			_save("%s_%02d.png" % [_out, _frame])
			_frame += 1
	if _mode == "throw":
		_throw_shots()
	if _mode == "soup":
		_scene.spawn_weapons = false
		if _frame == 0 and _t > 0.5:
			_frame = 1
			var p1 = _scene.fighters[0]
			load("res://scripts/weapons/soup.gd").moms_chance = 1.0 if "--moms" in OS.get_cmdline_user_args() else 0.0
			_scene.spawn_weapon(load("res://scripts/weapons/%s.gd" % ("irish_coffee" if "--coffee" in OS.get_cmdline_user_args() else "soup")), p1.torso.global_position + Vector2(18, -10))
			var by: Vector2 = p1.torso.global_position + Vector2(150, -6) - _scene.fighters[1].torso.global_position
			for part in _scene.fighters[1].parts.values():
				part.global_position += by
		if "--close" in OS.get_cmdline_user_args():
			_scene.set_process(false)
			_scene._camera.zoom = Vector2.ONE * 4.0
			_scene._camera.position = _scene.fighters[0].torso.global_position
		_hold("p1_pickup", _t > 1.2 and _t < 1.5)   # (long presses: saving the frames makes it stutter)
		_hold("p1_attack", (_t > 1.8 and _t < 2.1) or (_t > 3.7 and fmod(_t, 0.4) < 0.2))
		_hold("p1_right", _t > 3.2 and _t < 3.7)
		if _t > 1.0 and _t >= _next_frame and _frame < 30:
			_next_frame = _t + 0.12
			_save("%s_%02d.png" % [_out, _frame])
			_frame += 1
	if _mode == "flyout" and _t > 4.5:
		_scene.spawn_weapons = false
		if _frame == 0:
			_frame = 1
			_scene.fighters[1].take_hit(5.0, Vector2(2600, -700), _scene.fighters[1].torso, true, _scene.fighters[0])
		if _t >= _next_frame and _frame < 30:
			_next_frame = _t + 0.03
			_save("%s_%02d.png" % [_out, _frame])
			_frame += 1
	if _mode == "replay" and _t > 1.0:
		_scene.spawn_weapons = false
		var p2 = _scene.fighters[1]
		if _frame == 0 and _t > 4.5:
			_frame = 1
			root.get_node("Settings").set_effects("high")   # saving the frames is slow, which would step "auto" down
			var by: Vector2 = _scene.fighters[0].torso.global_position + Vector2(20, -2) - p2.torso.global_position
			for part in p2.parts.values():
				part.global_position += by
			if "--flew" in OS.get_cmdline_user_args():
				p2.take_hit(5.0, Vector2(2600, -700), p2.torso, true, _scene.fighters[0])
			else:
				p2.hp = 1.0
		_hold("p1_attack", _t > 4.8 and _t < 6.0 and fmod(_t, 0.3) < 0.1)
		if _frame > 0 and _t >= _next_frame and _frame < 40:
			_next_frame = _t + 0.1
			_save("%s_%02d.png" % [_out, _frame])
			_frame += 1
	if _mode == "comeback":
		_comeback_shots()
	if _mode.begins_with("kick"):
		_scene.spawn_weapons = false
		var start := 3.0
		_hold("p1_right", _t > 1.2 and _t < 2.6)
		_hold("p1_up", _mode == "kick_high" and _t > start - 0.05 and _t < start + 0.1)
		_hold("p1_down", (_mode == "kick_low" and _t > start - 0.05 and _t < start + 0.1)
				or (_mode == "kick_duck" and _t > start - 0.3 and _t < start + 0.5))
		_hold("p1_jump", _mode == "kick_air" and _t > start - 0.25 and _t < start)
		_hold("p1_kick", _t > start and _t < start + 0.05)
		if _t > start - 0.05 and _t >= _next_frame and _frame < 18:
			_next_frame = _t + 0.03
			_save("%s_%02d.png" % [_out, _frame])
			_frame += 1
	if _mode == "spread":
		# P1 and P2 walk away from each other, so the camera has to zoom out to keep both in view.
		var walk := _t > 1.0 and _t < 1.0 + _spread_time
		_hold("p1_left", walk)
		_hold("p2_right", walk)
	if _mode == "props" and _t > 0.3:
		_props_shots()
	if _mode == "sled":
		_sled_shots()
	if _mode == "droppie":
		_droppie_shots()
	if _mode == "droppie_scared":
		_droppie_scared_shots()
	if _mode in ["zip_kick", "zip_super", "swing", "wall"]:
		_playground_shots()
	if _mode in ["kliko", "car", "awning", "rope"]:
		_thuis_shots()
	if _mode == "overview" and _t > 0.3:
		# The whole stage, as fully zoomed out as the camera goes (no HUD, no camera follow).
		_scene.spawn_weapons = false
		_scene.set_process(false)
		var cam: Camera2D = _scene._camera
		var limits: Rect2 = _scene.level.view_rect
		cam.zoom = Vector2.ONE * maxf(640.0 / limits.size.x, 360.0 / limits.size.y)
		cam.position = limits.get_center()
		cam.offset = Vector2.ZERO
	if _mode.begins_with("ult_"):
		_scene.spawn_weapons = false
		_hold("p1_special", _t > 1.5 and _t < 1.7)
		_hold("p1_right", (_mode == "ult_chris" and _t > 2.2 and _t < 2.4)
				or (_mode == "ult_kai" and _t > 2.3 and _t < 4.0)
				or (_mode == "ult_snowball" and _t > 2.2 and _t < 3.4))
		_hold("p1_attack", (_mode == "ult_snowball" and _t > 2.2 and fmod(_t, 0.3) < 0.05)
				or (_mode == "ult_jan" and _t > 3.0 and _t < 3.05))   # a honk
		_hold("p1_jump", _mode == "ult_jan" and _t > 4.2 and _t < 4.25)   # a hop
		var frames: int = {"ult_kai": 60, "ult_snowball": 60, "ult_jan": 80, "ult_janna": 80, "ult_johan": 50}.get(_mode, 40)
		if _t > 1.5 and _t >= _next_frame and _frame < frames:
			_next_frame = _t + 0.07
			_save("%s_%02d.png" % [_out, _frame])
			_frame += 1
	if _t < _wait:
		return false
	_save(_out + ".png")
	return true


var _pressed := {}
var _sled_placed := false
var _gift_opened := 0.0


## P2 is dazed next to P1, who picks them up and throws them.
func _throw_shots() -> void:
	var p1 = _scene.fighters[0]
	var p2 = _scene.fighters[1]
	if _frame == 0 and _t > 3.50:
		_frame = 1
		_scene.spawn_weapons = false
		for prop in _scene.level.props:
			prop.damage(999.0, Vector2.RIGHT)
		var by: Vector2 = p1.torso.global_position + Vector2(24, p1._ride_height - p2._ride_height - 2.0) - p2.torso.global_position
		for part: RigidBody2D in p2.parts.values():
			part.global_position += by
			PhysicsServer2D.body_set_state(part.get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, part.global_transform)
		p2.stagger(1.0, Vector2.ZERO)
		if "--ko" in OS.get_cmdline_user_args():
			p2.kill()
	_hold("p1_pickup", _t > 3.80 and _t < 3.90)
	_hold("p1_right", _t > 4.20 and _t < 4.60)
	_hold("p2_jump", _t > 4.30 and _t < 4.70 and fmod(_t, 0.15) < 0.07)
	_hold("p1_attack", _t > 4.80 and _t < 4.90)
	if _t > 3.80 and _t >= _next_frame and _frame < 25:
		_next_frame = _t + 0.08
		_save("%s_%02d.png" % [_out, _frame])
		_frame += 1


func _comeback_shots() -> void:
	_scene.spawn_weapons = false
	var p1 = _scene.fighters[0]
	var p2 = _scene.fighters[1]
	var args := OS.get_cmdline_user_args()
	if _frame == 0 and _t > 2.2:
		_frame = 1
		if "--gift" in args:
			_scene.gift_type = load("res://scripts/weapons/%s.gd" % args[args.find("--gift") + 1])
		_scene._send_gift(1)
	if _frame == 0:
		return
	if p2.weapon and _gift_opened == 0.0:
		_gift_opened = _t
		var by: Vector2 = p2.torso.global_position + Vector2(p2.facing * (24 if p2.weapon.weapon_name == "Golden Frying Pan" else 80), -6) - p1.torso.global_position
		for part in p1.parts.values():
			part.global_position += by
	var gift = _scene._gift if is_instance_valid(_scene._gift) else null
	var dx: float = gift.global_position.x - p2.torso.global_position.x if gift else 0.0
	_hold("p2_left", _t > 3.6 and dx < -8.0)
	_hold("p2_right", _t > 3.6 and dx > 8.0)
	_hold("p2_attack", _gift_opened > 0.0 and _t > _gift_opened + 0.6 and _t < _gift_opened + 1.8)
	if _t >= _next_frame and _frame < 30:
		_next_frame = _t + 0.15
		_save("%s_%02d.png" % [_out, _frame])
		_frame += 1


func _sled_shots() -> void:
	_scene.spawn_weapons = false
	var p1 = _scene.fighters[0]
	var sled = _scene.level.get("_sled")
	if not _sled_placed and _t > 0.6:
		_sled_placed = true
		var to: Vector2 = sled.global_position + Vector2(10, -30) - p1.torso.global_position
		for part in p1.parts.values():
			part.global_position += to
		p1.set_velocity(Vector2.ZERO)
		p1.facing = -1
	_hold("p1_pickup", _t > 1.2 and _t < 1.25)
	_hold("p1_left", _t > 1.4 and _t < 2.0)
	if _t > 1.3 and _t >= _next_frame and _frame < 60:
		_next_frame = _t + 0.08
		_save("%s_%02d.png" % [_out, _frame])
		_frame += 1


var _pg_placed := false


## De Speeltuin (`--level speeltuin`): a close-up following P1 on a ride. "zip_kick" / "zip_super": from the
## zipline tower down the cable at P2, kicking (or letting go into a Superman punch) as they come close. "swing":
## sitting on a swing, pumping it up and jumping off. "wall": climbing the climbing wall onto its top bar.
func _playground_shots() -> void:
	_scene.spawn_weapons = false
	var p1 = _scene.fighters[0]
	var p2 = _scene.fighters[1]
	var level = _scene.level
	var place := func(f, at: Vector2) -> void:
		var to: Vector2 = at - f.torso.global_position
		for part in f.parts.values():
			part.global_position += to
		f.set_velocity(Vector2.ZERO)
	if not _pg_placed and _t > 0.6:
		_pg_placed = true
		match _mode:
			"zip_kick", "zip_super":
				place.call(p1, Vector2(-440, -4))
				place.call(p2, Vector2(200, 80))
			"swing":
				place.call(p1, level._swings[0].seat() + Vector2(0, 12))
			"wall":
				place.call(p1, Vector2(384, 80))
				p1.facing = 1
	var v1: Vector2 = p1.torso.global_position
	match _mode:
		"zip_kick", "zip_super":
			_hold("p1_pickup", _t > 1.2 and _t < 1.45)
			var dx: float = p2.torso.global_position.x - v1.x
			var riding: bool = level._zip.rider == p1
			_hold("p1_kick", _mode == "zip_kick" and riding and dx > 0.0 and dx < 80.0)
			_hold("p1_attack", _mode == "zip_super" and riding and dx > 0.0 and dx < 120.0)
		"swing":
			var sw = level._swings[0]
			_hold("p1_pickup", _t > 1.0 and _t < 1.25)
			var pump: bool = _t > 1.2 and _t < 5.0
			_hold("p1_right", pump and sw.angular > 0.0)
			_hold("p1_left", pump and sw.angular <= 0.0)
			_hold("p1_kick", _t > 3.0 and _t < 3.2)
			_hold("p1_jump", _t > 5.0 and sw.rider == p1 and sw.angular > 0.5 and sw.angle > 0.2 and sw.angle < 0.6)
		"wall":
			_hold("p1_pickup", _t > 1.0 and _t < 1.25)
			_hold("p1_up", _t > 1.1 and _t < 4.0)
	var cam: Camera2D = _scene._camera
	_scene.set_process(false)
	cam.zoom = Vector2.ONE * 2.5
	cam.position = v1 + Vector2(0, -10)
	cam.offset = Vector2.ZERO
	if _t > 1.0 and _t >= _next_frame and _frame < 60:
		_next_frame = _t + 0.08
		_save("%s_%02d.png" % [_out, _frame])
		_frame += 1


var _th_placed := false


func _thuis_shots() -> void:
	_scene.spawn_weapons = false
	var p1 = _scene.fighters[0]
	var p2 = _scene.fighters[1]
	var level = _scene.level
	var place := func(f, at: Vector2) -> void:
		var to: Vector2 = at - f.torso.global_position
		for part in f.parts.values():
			part.global_position += to
		f.set_velocity(Vector2.ZERO)
	if not _th_placed and _t > 0.6:
		_th_placed = true
		match _mode:
			"kliko":
				place.call(p1, level._kliko.global_position + Vector2(12, -30))
				place.call(p2, Vector2(-60, 80))
				p1.facing = -1
			"car":
				place.call(p1, Vector2(level.PARK_X - 12, 52))
				place.call(p2, Vector2(200, 80))
				level._car_timer = 0.4
			"awning":
				place.call(p1, Vector2(190, 80))
			"rope":
				place.call(p1, Vector2(-454, 76))
				p1.facing = 1
	var focus: Vector2 = p1.torso.global_position
	match _mode:
		"kliko":
			_hold("p1_pickup", _t > 1.0 and _t < 1.05)
			_hold("p1_left", _t > 1.1 and _t < 3.6)
			if _t > 1.0 and int(_t * 10) % 3 == 0:
				print("kliko x=%.0f speed=%.0f rider=%s p2hp=%.0f" % [level._kliko.global_position.x, level._kliko.speed,
						level._kliko.rider != null, p2.hp])
		"car":
			if int(_t * 10) % 4 == 0:
				print("car x=%.0f v=%.0f state=%d p1=(%.0f,%.0f) grounded_on_car=%s p2hp=%.0f" % [level._car_x,
						level._car_speed, level._car_state, focus.x, focus.y, level._on_car(p1), p2.hp])
		"awning":
			_hold("p1_jump", _t > 1.0 and _t < 1.1)
			if int(_t * 10) % 3 == 0:
				print("p1 y=%.0f" % focus.y)
		"rope":
			var sw = level._swing
			_hold("p1_pickup", _t > 1.0 and _t < 1.05)
			var pump: bool = _t > 1.1 and _t < 4.5
			_hold("p1_right", pump and sw.angular > 0.0)
			_hold("p1_left", pump and sw.angular <= 0.0)
			_hold("p1_jump", _t > 4.5 and sw.rider == p1 and sw.angular > 0.5 and sw.angle > 0.1)
			if int(_t * 10) % 4 == 0:
				print("rope angle=%.2f rider=%s p1=(%.0f,%.0f)" % [sw.angle, sw.rider != null, focus.x, focus.y])
	var cam: Camera2D = _scene._camera
	_scene.set_process(false)
	cam.zoom = Vector2.ONE * (1.4 if _mode == "car" else 2.2)
	cam.position = focus + Vector2(0, -10)
	cam.offset = Vector2.ZERO
	if _t > 1.0 and _t >= _next_frame and _frame < 60:
		_next_frame = _t + 0.1
		_save("%s_%02d.png" % [_out, _frame])
		_frame += 1


func _droppie_shots() -> void:
	_scene.spawn_weapons = false
	var p1 = _scene.fighters[0]
	var cat = _scene.level.get("_droppie")
	if _frame == 0 and _t > 0.5 and cat.position.y < 100.0:
		cat.reset(7)
		cat.position = Vector2(-245, 110)
	var cam: Camera2D = _scene._camera
	_scene.set_process(false)
	cam.zoom = Vector2.ONE * 3.0
	cam.position = cat.global_position + Vector2(0, -20)
	cam.offset = Vector2.ZERO
	_hold("p1_left", _t > 0.8 and _t < 1.1)
	_hold("p1_pickup", _t > 1.8 and _t < 1.85)
	_hold("p1_jump", _t > 4.0 and _t < 4.3)
	if _t > 0.6 and _t >= _next_frame and _frame < 40:
		_next_frame = _t + 0.12
		_save("%s_%02d.png" % [_out, _frame])
		_frame += 1


func _droppie_scared_shots() -> void:
	_scene.spawn_weapons = false
	_scene.set_process(false)
	var cat = _scene.level.get("_droppie")
	var cam: Camera2D = _scene._camera
	cam.zoom = Vector2.ONE * 3.0
	cam.offset = Vector2.ZERO
	cat.set_process(false)   # stepped by hand: saving the frames makes it stutter
	if _t < 4.5 or _frame >= 40:   # once the round banner is gone
		return
	if _frame == 0:
		cat.reset(7)
		cat.position = Vector2(-300, 110)
		cat._startle(cat.global_position + Vector2(30, 0))
	cam.position = cat.global_position + Vector2(0, -16)
	if _t >= _next_frame:   # what's on screen now was drawn a frame ago, so leave it some time to catch up
		_next_frame = _t + 0.05
		if _frame > 0:
			_save("%s_%02d.png" % [_out, _frame])
		_frame += 1
		cat._process(0.04)


func _props_shots() -> void:
	_scene.spawn_weapons = false
	_scene.set_process(false)
	var args := OS.get_cmdline_user_args()
	var index := 0
	var zoom := 3.0
	for arg in args:
		if arg.begins_with("prop="):
			index = int(arg.trim_prefix("prop="))
		if arg.begins_with("zoom="):
			zoom = float(arg.trim_prefix("zoom="))
	var prop = _scene.level.props[index]
	var cam: Camera2D = _scene._camera
	cam.zoom = Vector2.ONE * zoom
	cam.position = prop.global_position + Vector2(0, -10)
	cam.offset = Vector2.ZERO
	var third: float = prop.max_hp / 3.0
	# Saves: intact at 0.7, worn by a third at 1.1 and two thirds at 1.5, then smashed: a burst of the debris.
	var saves := [0.7, 1.1, 1.5]
	if _frame < saves.size() and _t >= saves[_frame]:
		_save("%s_%02d.png" % [_out, _frame])
		_frame += 1
		if _frame < saves.size():
			prop.damage(third, Vector2(1, 0))
		else:
			prop.damage(prop.max_hp, Vector2(300, -100))
			_next_frame = _t
	elif _frame >= saves.size() and _frame < 24 and _t >= _next_frame:
		_next_frame = _t + 0.05
		_save("%s_%02d.png" % [_out, _frame])
		_frame += 1


func _hold(action: String, on: bool) -> void:
	for name: String in [action, action.insert(3, "menu_")]:   # (the menus have actions of their own)
		if on and not _pressed.get(action, false):
			Input.action_press(name)
		elif not on and _pressed.get(action, false):
			Input.action_release(name)
	_pressed[action] = on


func _save(file: String) -> void:
	var image := root.get_viewport().get_texture().get_image()
	image.save_png(file)
