extends SceneTree
## Headless physics smoke test. Run with:
##   godot --headless --script res://scripts/debug/sim_runner.gd
## It loads the arena, scripts some inputs for P1 and prints fighter state.

var _arena: Node
var _t := 0.0
var _next_print := 0.0
var _pressed := {}
var _min_y := 1000.0


func _initialize() -> void:
	_arena = load("res://scenes/levels/test_arena.tscn").instantiate()
	root.add_child.call_deferred(_arena)


func _physics_process(delta: float) -> bool:
	_t += delta * Engine.time_scale
	if Time.get_ticks_msec() > 60000:
		print("sim: timed out")
		return true
	if _arena == null or not _arena.is_inside_tree() or _arena.fighters.is_empty():
		return false
	var args := OS.get_cmdline_user_args()
	for scenario in ["kick", "pan", "slipper", "towel"]:
		if scenario in args:
			_combat_scenario(scenario)
			return _t > 5.0
	if "jump" in args:
		_jump_scenario()
		return _t > 6.0
	_hold("p1_right", (_t > 1.5 and _t < 2.9) or (_t > 3.4 and _t < 4.9))
	_hold("p1_jump", _t > 8.0 and _t < 8.3)
	_hold("p1_attack", _t > 3.2 and _t < 7.5 and fmod(_t, 0.4) < 0.05)
	if _t >= _next_print:
		_next_print += 0.25
		var line := "t=%.1f" % _t
		for f in _arena.fighters:
			var p: Vector2 = f.torso.global_position
			line += " | P%d pos=(%.0f,%.0f) rot=%.2f hp=%.0f grd=%s stiff=%.2f alive=%s" % [
				f.player_index + 1, p.x, p.y, f.torso.global_rotation, f.hp, f.grounded, f.stiffness, f.alive]
		for w in _arena.get_tree().get_nodes_in_group("weapons"):
			line += "  | %s at (%.0f,%.0f) v=%.0f" % [w.weapon_name, w.global_position.x, w.global_position.y, w.linear_velocity.length()]
		print(line)
	return _t > 10.0


func _hold(action: String, on: bool) -> void:
	if on and not _pressed.get(action, false):
		Input.action_press(action)
	elif not on and _pressed.get(action, false):
		Input.action_release(action)
	_pressed[action] = on


## P2 (Chris) single-jumps onto the right porch, then P1 (Kai) double-jumps onto the top beam.
func _jump_scenario() -> void:
	_hold("p2_right", _t > 0.8 and _t < 1.6)
	_hold("p2_jump", _t > 1.0 and _t < 1.4)
	_hold("p1_right", _t > 2.35 and _t < 2.9)
	_hold("p1_jump", (_t > 2.0 and _t < 2.3) or (_t > 2.35 and _t < 2.7))
	var kai = _arena.fighters[0]
	_min_y = minf(_min_y, kai.torso.global_position.y)
	if absf(_t - 3.0) < 0.005:
		print("Kai highest torso y: %.0f (beam needs <= -66)" % _min_y)
	if _t >= _next_print:
		_next_print += 0.5
		var line := "t=%.1f" % _t
		for f in _arena.fighters:
			var p: Vector2 = f.torso.global_position
			line += " | P%d pos=(%.0f,%.0f) grd=%s" % [f.player_index + 1, p.x, p.y, f.grounded]
		for w in _arena.get_tree().get_nodes_in_group("weapons"):
			line += "  | %s at (%.0f,%.0f) v=%.0f" % [w.weapon_name, w.global_position.x, w.global_position.y, w.linear_velocity.length()]
		print(line)


## P1 (Kai) tests one attack on P2 (Chris), who stands still.
## kick: walk up and kick three times. Weapons: pick one up, walk up (or stay back for the slipper) and use it.
var _spawned := false
func _combat_scenario(scenario: String) -> void:
	_arena.spawn_weapons = false
	if scenario != "kick" and not _spawned and _t > 0.5:
		_spawned = true
		var types := {"pan": "frying_pan", "slipper": "slipper", "towel": "towel"}
		_arena.spawn_weapon(load("res://scripts/weapons/%s.gd" % types[scenario]), Vector2(-105, 85))
	var walk_until := 1.5 if scenario == "slipper" else 2.9
	_hold("p1_pickup", _t > 1.0 and _t < 1.05)
	_hold("p1_right", _t > 1.2 and _t < walk_until)
	if scenario == "kick":
		_hold("p1_kick", (_t > 3.0 and _t < 3.05) or (_t > 3.5 and _t < 3.55) or (_t > 4.0 and _t < 4.05))
	else:
		_hold("p1_attack", _t > 3.0 and _t < 3.05)
	if _t >= _next_print and _t > 2.8:
		_next_print = _t + (0.05 if _t < 3.4 else 0.25)
		var kai = _arena.fighters[0]
		var chris = _arena.fighters[1]
		var held: String = kai.weapon.weapon_name if kai.weapon else "-"
		var line := "t=%.1f  Kai x=%.0f holding=%s  |  Chris pos=(%.0f,%.0f) hp=%.0f stiff=%.2f alive=%s" % [
			_t, kai.torso.global_position.x, held, chris.torso.global_position.x,
			chris.torso.global_position.y, chris.hp, chris.stiffness, chris.alive]
		for w in _arena.get_tree().get_nodes_in_group("weapons"):
			line += "  | %s at (%.0f,%.0f) v=%.0f" % [w.weapon_name, w.global_position.x, w.global_position.y, w.linear_velocity.length()]
		print(line)
