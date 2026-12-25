extends SceneTree
## Headless physics smoke test. Run with:
##   godot --headless --script res://scripts/debug/sim_runner.gd
## It loads the arena, scripts some inputs for P1 and prints fighter state.
## Tables: `-- mizo_walk --level mizo walker=chris`: P1 walks right under/past table A, P2 walks left past table B and
## back; neither should get stuck (the log prints x and whether they're grounded on a table). Then P2 jumps
## onto table B and should land on it.
## Attacks: `-- kick` (or punch / pan / slipper / towel / nerf / sushi / sushi_eat), plus `block` or `parry` to have P2 guard,
## or `duck` / `lie` to have P2 hold down (and `low` to have P1 hold down while attacking).
## `-- throw`: P1 picks P2 up and throws them, see _throw_scenario.
## `-- soup`: P1 drinks Grandma's soup, runs at P2 and punches (`-- soup dry`: the same without the drink, to compare;
## `-- soup spill`: throws it at P2; `-- soup hit`: gets hit while drinking, so the pan should drop, still full;
## `-- soup moms`: it's Mom's UNOX soup, so P1 loses HP and is slower; `-- soup coffee`: Oma's Irish coffee).
## Super Soaker: `-- soaker --level padland`: P1 sprays P2 from 90 px away until the tank is empty (pushed, soaked), dribbles and
## throws it; add `block` for P2 to guard, `walk` for P2 to walk into it, `close` for P2 to start in P1's face. `ice` (`--level ijsbaan`, `far`: further left): both on
## the rink, P2 freezes; add `smash` for a heavy hit on the block. `walker=snowball`: two cats. `low`: P1 ducks and sprays along the floor. `-- soaker hover`: P1 jumps and sprays down.
## `-- soaker pond --level thuis`: P1 stands in the pond with an empty one, which should fill up.
## Specials: `-- ult_kai` (or ult_chris / ult_philas / ult_snowball / ult_grandma / ult_jan / ult_ivar / ult_janna / ult_johan): P1 fires their special
## at a 4-player match and the log shows everyone's HP, position and meter (and every prop's HP).
## `-- ult_johan [jump|block]`: Kai stands under the piano, jumps as it comes down, or guards.
## `-- ult_johan near [run|guard]`: Philas is put next to the landed piano: he is blown up, walks out of the
## blast, or faces it and guards.
## `-- ult_snowball maul`: the snow tiger walks up and holds the bite: a maul, then the fling.
## Props: `-- props --level thuis`: punches a crate to bits, launches P2 through the props, then the round reset.
## 't Padland: `-- school --level padland` (the recess football) and `-- school --level klas` (a falling TL lamp);
## both also smash an extinguisher / brick pile next to a fighter.
## IJsbaan Venhuizen: `-- ijs --level ijsbaan`: both walk off their roofs onto the ice and let go (they should glide on),
## then P2 throws three snowballs at P1 (each a flinch and a push, sliding P1 along the ice) and P1 turns hard.
## Grandma's House: `-- sled --level oma`: P1 is put next to the sled on the snow heap, climbs on and pushes off left;
## it should run down the heap, ram P2 standing in the meadow, swoop through the frozen ditch and swing back and forth
## in it. At 7 s P1 gets off.
## De Speeltuin: `-- zip_kick --level speeltuin` (or zip_super / swing / wheel / wall), see _playground_scenario.
## Restaurant Mizo: `-- mizo --level mizo`: P1 hops onto the sushi belt and stands still (it should carry them right),
## P2 climbs onto the stove by the wok and waits for the flambé (it should launch them, ~10 damage).
## Computer players: `-- bots [rounds=20] [skills=easy,hard] [fighters=kai,kai]`: they fight that many rounds, and the log
## shows who won and how long the rounds took. `gift=super_soaker`: everyone starts each round holding one.
## `teams=0,0,1,1` (four fighters): a 2 vs 2 with these teams; `ff`: with friendly fire. It checks that teammates never
## hurt each other without it. Also works with the specials (`-- ult_kai teams=0,0,1,1`).
## Comeback gifts are off here, unless you add `comeback`.
## `silly=some|every|double|triple`: with random silly rounds (it prints which). `--silly big_heads,tiny`: always these (SillyRounds.LIST).
## Comeback gift: `-- comeback [what=golden_pan|golden_slipper|mega_soaker]`: P2 loses until Grandma sends a present, fetches it and
## uses it on P1 (who gets all their HP back every time). `soon`: one lost round is enough. Works with `teams=` too.
## Run it with `--fixed-fps 60` to go as fast as the machine can.
## Sudden death: `-- sudden`: nobody presses anything, so only sudden death (after 3 s here) can end the round.

var _arena: Node
var _t := 0.0
var _next_print := 0.0
var _pressed := {}
var _min_y := 1000.0


const ULT_PICKS := ["kai", "chris", "philas", "snowball", "grandma", "jan", "ivar", "janna", "johan"]


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("ult_") and not ResourceLoader.exists("res://data/fighters/%s.tres" % arg.trim_prefix("ult_")):
			printerr("sim: no fighter called '%s'" % arg.trim_prefix("ult_"))
			quit(1)
			return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("ult_"):
			var caster: String = arg.trim_prefix("ult_")
			var order: Array = ([caster] + ULT_PICKS.filter(func(id: String) -> bool: return id != caster)).slice(0, 4)
			var picks := {}
			for i in order.size():
				picks[i] = load("res://data/fighters/%s.tres" % order[i])
			root.get_node("Game").picks = picks
	if "bots" in OS.get_cmdline_user_args():
		_setup_bots()
	if "throw" in OS.get_cmdline_user_args():
		var who := _option("fighters", "kai,chris").split(",")
		var picks := {}
		for i in who.size():
			picks[i] = load("res://data/fighters/%s.tres" % who[i])
		root.get_node("Game").picks = picks
	var teams := _option("teams", "")
	if teams != "":
		root.get_node("Game").team_match = true
		root.get_node("Game").teams.assign(Array(teams.split(",")).map(func(t: String) -> int: return int(t)))
		root.get_node("Settings").friendly_fire = "ff" in OS.get_cmdline_user_args()
	if "sudden" in OS.get_cmdline_user_args():
		root.get_node("Settings").sudden_death = 3
	if "cat" in OS.get_cmdline_user_args():
		root.get_node("Game").picks = {0: load("res://data/fighters/snowball.tres"),
				1: load("res://data/fighters/chris.tres")}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("walker="):
			var id: String = arg.trim_prefix("walker=")
			root.get_node("Game").picks = {0: load("res://data/fighters/%s.tres" % id),
					1: load("res://data/fighters/%s.tres" % id)}
	_arena = load("res://scenes/levels/test_arena.tscn").instantiate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("ult_"):   # a special needs a full meter, so don't depend on `--full-meter`
			# (Loaded here: naming Fighter in this script would compile it before the autoloads exist.)
			_arena.meters.fill(load("res://scripts/fighter/fighter.gd").METER_MAX)
	root.add_child.call_deferred(_arena)


func _physics_process(delta: float) -> bool:
	_t += delta * Engine.time_scale
	if Time.get_ticks_msec() > (540000 if "bots" in OS.get_cmdline_user_args() else 60000):
		printerr("sim: timed out")
		quit(1)
		return true
	if _arena == null or not _arena.is_inside_tree() or _arena.fighters.is_empty():
		return false
	_watch_teammates()
	var args := OS.get_cmdline_user_args()
	for scenario in ["kick", "punch", "pan", "slipper", "towel", "nerf", "guitar", "sushi_eat", "sushi"]:
		if scenario in args:
			_combat_scenario(scenario)
			return _t > 5.0
	for arg in args:
		if arg.begins_with("ult_"):
			_ult_scenario(arg.trim_prefix("ult_"))
			# Long enough for the whole special to play out, recovery included.
			return _t > float({"ult_snowball": 16.0, "ult_jan": 10.0, "ult_janna": 12.0}.get(arg, 6.0))
	if "bots" in args:
		return _bots_scenario()
	if "throw" in args:
		_throw_scenario()
		return _t > 5.0
	if "soup" in args:
		_soup_scenario()
		return _t > 6.0
	if "comeback" in args:
		return _comeback_scenario()
	if "sudden" in args:
		return _sudden_scenario()
	if "soaker" in args:
		_soaker_scenario()
		return _t > 9.0
	if "props" in args:
		_props_scenario()
		return _t > 9.0
	if "stuck" in args:
		_stuck_scenario(delta)
		return _t > 40.0
	if "mizo_walk" in args:
		_mizo_walk_scenario()
		return _t > 8.0
	if "mizo" in args:
		_mizo_scenario()
		return _t > 9.5
	if "droppie" in args:
		_droppie_scenario()
		return _t > 7.0
	if "sled" in args:
		_sled_scenario()
		return _t > 9.0
	for scenario in ["zip_kick", "zip_super", "swing", "wheel", "wall"]:
		if scenario in args:
			_playground_scenario(scenario)
			return _t > 8.0
	if "ijs_tree" in args:
		_ijs_tree_scenario()
		return _t > 8.0
	if "ijs" in args:
		_ijs_scenario()
		return _t > 8.0
	if "school" in args:
		_school_scenario()
		return _t > 8.0
	if "cat" in args:
		_cat_scenario()
		return _t > 7.5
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


func _option(key: String, standard: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.trim_prefix(key + "=")
	return standard


var _watched := {}
var _mate_hits := 0


## Counts (and without friendly fire complains about) hits from a teammate.
func _watch_teammates() -> void:
	for f in _arena.fighters:
		if f.team < 0 or _watched.has(f):
			continue
		_watched[f] = true
		f.took_hit.connect(func(victim, damage: float, _knockback: Vector2, _part, _heavy: bool) -> void:
			if victim.hit_by and victim.is_ally(victim.hit_by):
				_mate_hits += 1
				if not root.get_node("Settings").friendly_fire:
					printerr("sim: P%d hurt their teammate P%d (%.0f)" % [victim.hit_by.player_index + 1, victim.player_index + 1, damage]))


var _bot_skills: PackedStringArray
var _bot_round := 0
var _bot_start := 0.0
var _bot_wins := {}
var _bot_lengths: Array[float] = []


func _setup_bots() -> void:
	_bot_skills = _option("skills", "normal,normal").split(",")
	var who := _option("fighters", "kai,kai").split(",")
	var picks := {}
	var seats: Array[int] = []
	for i in who.size():
		picks[i] = load("res://data/fighters/%s.tres" % who[i])
		seats.append(i)
	root.get_node("Game").picks = picks
	root.get_node("Game").bots = seats
	root.get_node("Settings").comeback_gift = "comeback" in OS.get_cmdline_user_args()
	root.get_node("Settings").silly_rounds = _option("silly", "off")


var _cb_round := 0
var _cb_start := 0.0
var _cb_got := 0.0
var _cb_line := ""


func _comeback_scenario() -> bool:
	_arena.spawn_weapons = false
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	if _arena._round != _cb_round:
		_cb_round = _arena._round
		_cb_start = _t
		if "soon" in OS.get_cmdline_user_args() and _cb_round == 1:
			_arena._lost = {root.get_node("Game").side_of(1): 2}
		_arena.gift_type = load("res://scripts/weapons/%s.gd" % _option("what", "golden_pan"))
	var since := _t - _cb_start
	var gift = _arena._gift if is_instance_valid(_arena._gift) else null
	if _cb_got == 0.0 and not _arena.round_over:
		if gift == null and p2.weapon == null and since > 3.0:
			print("t=%.1f round %d: no present, lost in a row %s" % [_t, _cb_round, _arena._lost])
			for f in _arena.fighters:
				if f != p1 and not p1.is_ally(f):
					f.kill()
		elif gift:
			if gift.fighter != p2:
				print("the present is for P%d" % (gift.fighter.player_index + 1))
				return true
			if _t >= _next_print:
				_next_print = _t + 1.0
				print("t=%.1f present at %s, P2 at %s grounded=%s can_take=%s" % [_t, gift.global_position.round(),
						p2.torso.global_position.round(), p2.grounded, p2.can_take()])
			var dx: float = gift.global_position.x - p2.torso.global_position.x
			_hold("p2_right", dx > 8.0 and since > 3.5)
			_hold("p2_left", dx < -8.0 and since > 3.5)
		if p2.weapon:
			print("t=%.1f round %d: P2 got the %s" % [_t, _cb_round, p2.weapon.weapon_name])
			_cb_got = _t
			_hold("p2_right", false)
			_hold("p2_left", false)
	if _cb_got > 0.0:
		var at := _t - _cb_got
		if p1.hp < p1.stats.max_hp:
			print("t=%.1f P1 took %.0f" % [_t, p1.stats.max_hp - p1.hp])
		p1.hp = p1.stats.max_hp
		if fmod(at, 2.0) < 0.02 and at > 0.5:   # P1 back in front of P2
			_shift(p1, p2.torso.global_position + Vector2(p2.facing * (18 if _option("what", "golden_pan") == "golden_pan" else 80), -6))
		_hold("p2_attack", at > 1.0 and fmod(at, 2.0) > 0.4 and fmod(at, 2.0) < (1.6 if _option("what", "") == "mega_soaker" else 0.5))
		var line := "P2 holds %s" % (p2.weapon.weapon_name if p2.weapon else "nothing")
		for w in _arena.get_tree().get_nodes_in_group("weapons"):
			for left in ["_hits_left", "_throws_left"]:
				if w.get(left) != null:
					line += " %s=%d" % [left, w.get(left)]
			if w.get("water") != null:
				line += " water=%.1f" % w.water
		if _arena.round_over:
			line += " (round over)"
		if line != _cb_line:
			_cb_line = line
			print("t=%.1f %s, P1 v=%s" % [_t, line, p1.torso.linear_velocity.round()])
		return at > 14.0
	return _t > 40.0


var _soakings := 0
var _was_soaked := {}


func _bots_scenario() -> bool:
	if _arena._round != _bot_round:   # a new round: hand out the skills
		_bot_round = _arena._round
		_bot_start = _t
		if not _arena._daft.active.is_empty():
			print("round %d: %s" % [_bot_round, _arena._daft.names()])
		_arena.wins = [0, 0, 0, 0]   # so the match never ends
		var gift := _option("gift", "")
		for f in _arena.fighters:
			if gift != "":
				var w = load("res://scripts/weapons/%s.gd" % gift).new()
				_arena.add_child(w)
				w.hit_landed.connect(_arena._on_hit_landed)
				f.weapon = w
				w.pick_up(f)
			for child in f.get_children():
				if child.get_script() == load("res://scripts/fighter/bot.gd"):
					child.skill = root.get_node("Settings").CPU_SKILL[_bot_skills[f.player_index % _bot_skills.size()]]
	elif _arena.round_over and _bot_lengths.size() < _bot_round:
		_bot_lengths.append(_t - _bot_start)
		var winner := "draw"
		for f in _arena.fighters:
			if f.alive:
				winner = "P%d %s" % [f.player_index + 1, _bot_skills[f.player_index % _bot_skills.size()]]
				if f.team >= 0:
					winner = "team %d" % f.team
		_bot_wins[winner] = _bot_wins.get(winner, 0) + 1
	for f in _arena.fighters:
		if f.is_soaked() and not _was_soaked.get(f, false):
			_soakings += 1
		_was_soaked[f] = f.is_soaked()
	if _bot_lengths.size() < int(_option("rounds", "20")):
		return false
	# What the silly awards counted, per round (SillyAwards.LIST's "usual" is about the highest of these).
	for id: String in _arena._silly.LIST:
		print("silly %s: %s" % [id, _arena.fighters.map(func(f) -> String:
			return "%.2f" % (_arena._silly.counted(f.player_index, id) / _bot_round))])
	print("silly awards: %s" % [_arena._silly.hand_out(_arena.fighters.map(func(f) -> int: return f.player_index), _bot_round).map(
			func(a: Dictionary) -> String: return "P%d %s %s" % [a.player + 1, a.title, a.value])])
	_bot_lengths.sort()
	print("soakings: %d, hits on a teammate: %d" % [_soakings, _mate_hits])
	print("bots: %s | seconds: median %.0f, longest %.0f" % [_bot_wins, _bot_lengths[_bot_lengths.size() / 2], _bot_lengths[-1]])
	return true


func _sudden_scenario() -> bool:
	if _t >= _next_print or _arena.round_over:
		_next_print = _t + 2.0
		print("t=%.1f sudden=%s weapons=%d hp=%s knockback=%.2f over=%s" % [_t, _arena._sudden,
				_arena.get_tree().get_nodes_in_group("weapons").size(),
				_arena.fighters.map(func(f) -> int: return roundi(f.hp)), _arena.fighters[0].knockback_scale, _arena.round_over])
	return _arena.round_over or _t > 90.0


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


## P1 (Snowball) walks up to P2 (Chris), scratches twice and bites, turns around and back, then triple-jumps.
func _cat_scenario() -> void:
	_arena.spawn_weapons = false
	_hold("p1_right", (_t > 1.0 and _t < 2.6) or (_t > 4.6 and _t < 4.8))
	_hold("p1_attack", (_t > 2.8 and _t < 2.85) or (_t > 3.2 and _t < 3.25))
	_hold("p1_kick", _t > 3.6 and _t < 3.65)
	_hold("p1_left", _t > 4.2 and _t < 4.4)
	_hold("p1_jump", (_t > 5.5 and _t < 5.7) or (_t > 5.8 and _t < 6.0) or (_t > 6.1 and _t < 6.3))
	var cat = _arena.fighters[0]
	_min_y = minf(_min_y, cat.torso.global_position.y)
	if _t >= _next_print:
		_next_print += 0.2
		var chris = _arena.fighters[1]
		var head: Vector2 = cat.parts["Head"].global_position
		var tail: Vector2 = cat.parts["Tail2"].global_position
		print("t=%.1f cat pos=(%.0f,%.0f) rot=%.2f face=%d head=(%+.0f,%+.0f) tail=(%+.0f,%+.0f) grd=%s jumps=%d move=%s | Chris x=%.0f hp=%.0f stiff=%.2f | minY=%.0f" % [
			_t, cat.torso.global_position.x, cat.torso.global_position.y, cat.torso.global_rotation, cat.facing,
			head.x - cat.torso.global_position.x, head.y - cat.torso.global_position.y,
			tail.x - cat.torso.global_position.x, tail.y - cat.torso.global_position.y,
			cat.grounded, cat._jumps_used, cat._move_name, chris.torso.global_position.x, chris.hp, chris.stiffness, _min_y])


## P1 (Kai) tests one attack on P2 (Chris), who stands still.
## kick: walk up and kick three times. Weapons: pick one up, walk up (or stay back for the slipper) and use it.
var _spawned := false


## `-- throw --level padland [mash|high|low|bowl|hit|ko] [fighters=kai,chris]`: P2 is dazed next to P1, who picks them up, walks and throws. `mash`: P2 hammers the
## buttons and should get loose; `high` / `low`: the aim; `bowl`: P2 is thrown at P3 (give three fighters); `hit`: the carrier is hit;
## `ko`: P2 is knocked out first (three fighters, or the round ends).
func _throw_scenario() -> void:
	_arena.spawn_weapons = false
	var args := OS.get_cmdline_user_args()
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	if not _spawned and _t > 1.0:
		_spawned = true
		for prop in _arena.level.props:
			prop.damage(999.0, Vector2.RIGHT)
		_shift(p2, p1.torso.global_position + Vector2(24, p1._ride_height - p2._ride_height - 2.0))
		if "bowl" in args:
			_shift(_arena.fighters[2], p1.torso.global_position + Vector2(190, -8))
		p2.stagger(1.0, Vector2.ZERO)
		if "ko" in args:
			p2.kill()
	_hold("p1_pickup", _t > 1.3 and _t < 1.35)
	_hold("p1_right", _t > 1.6 and _t < 1.9)
	_hold("p2_jump", "mash" in args and _t > 1.4 and _t < 3.4 and fmod(_t, 0.12) < 0.05)
	_hold("p1_up", "high" in args and _t > 1.9 and _t < 2.2)
	_hold("p1_down", "low" in args and _t > 1.9 and _t < 2.2)
	if "hit" in args and _t > 1.9 and not _pressed.has("throw_hit"):
		_pressed["throw_hit"] = true
		p1.take_hit(5.0, Vector2(-100, 0), p1.torso, false, null)
	_hold("p1_attack", "mash" not in args and "hit" not in args and _t > 2.1 and _t < 2.15)
	if _t >= _next_print and _t > 1.2:
		_next_print = _t + 0.1
		var line := "t=%.1f holding=%s" % [_t, p1.carrying != null]
		for f in _arena.fighters:
			line += " | P%d (%.0f,%.0f) rot=%.1f hp=%.0f stun=%.2f stiff=%.1f %s" % [f.player_index + 1, f.torso.global_position.x,
					f.torso.global_position.y, f.torso.global_rotation, f.hp, maxf(f.stun_time, 0.0), f.stiffness, "" if f.alive else "KO"]
		print(line)


func _combat_scenario(scenario: String) -> void:
	_arena.spawn_weapons = false
	if scenario not in ["kick", "punch"] and not _spawned and _t > 0.5:
		_spawned = true
		var types := {"pan": "frying_pan", "slipper": "slipper", "towel": "towel", "nerf": "nerf_gun", "guitar": "guitar",
				"sushi": "sushi", "sushi_eat": "sushi"}
		if scenario == "sushi_eat":
			_arena.fighters[0].hp = 50.0   # hungry and hurt
		_arena.spawn_weapon(load("res://scripts/weapons/%s.gd" % types[scenario]), Vector2(-105, 85))
	var walk_until := 1.5 if scenario in ["slipper", "nerf", "sushi", "sushi_eat"] else 2.9
	_hold("p1_pickup", _t > 1.0 and _t < 1.05)
	var gap: float = _arena.fighters[1].torso.global_position.x - _arena.fighters[0].torso.global_position.x
	_hold("p1_right", _t > 1.2 and (_t < walk_until or (scenario in ["punch", "kick"] and _t < 3.0 and gap > 26.0)))
	if scenario == "punch":
		_hold("p1_attack", (_t > 3.0 and _t < 3.05) or (_t > 3.5 and _t < 3.55) or (_t > 4.0 and _t < 4.05))
	elif scenario == "kick":
		_hold("p1_kick", (_t > 3.0 and _t < 3.05) or (_t > 3.5 and _t < 3.55) or (_t > 4.0 and _t < 4.05))
	elif scenario == "nerf":
		if _t < 0.6:
			for prop in _arena.level.props:
				prop.damage(999.0, Vector2.RIGHT)   # clear the line of fire (the bridge crate would catch every dart)
		_hold("p1_attack", _t > 3.0 and _t < 4.9 and fmod(_t - 3.0, 0.25) < 0.05)   # six darts, a dry fire, a throw
	elif scenario == "sushi":
		_hold("p1_pickup", (_t > 1.0 and _t < 1.05) or (_t > 3.0 and _t < 3.05))   # pick up, then throw it
	else:
		_hold("p1_attack", _t > 3.0 and _t < 3.05)
	# Add `block` (Chris holds his guard) or `parry` (he raises it just before the first hit).
	var args := OS.get_cmdline_user_args()
	if "block" in args:
		_hold("p2_block", _t > 2.0)
	elif "parry" in args:
		_hold("p2_block", _t > 3.03)
	elif "duck" in args:
		_hold("p2_down", (_t > 2.75 and _t < 3.4) or (_t > 3.45 and _t < 4.2))   # two ducks, too short to lie down
	elif "lie" in args:
		_hold("p2_down", _t > 2.0 and _t < 4.6)
	if "low" in args:
		_hold("p1_down", _t > 2.9 and _t < 4.5 and (gap < 30.0 or _pressed.get("p1_down", false)))   # Kai ducks too and his attacks aim low
	if _t >= _next_print and _t > 2.8:
		_next_print = _t + (0.05 if _t < 3.4 else 0.25)
		var kai = _arena.fighters[0]
		var chris = _arena.fighters[1]
		var held: String = kai.weapon.weapon_name if kai.weapon else "-"
		var head: Vector2 = chris.parts["Head"].global_position
		var line := "t=%.1f  Kai x=%.0f hp=%.0f holding=%s meter=%.0f  |  Chris pos=(%.0f,%.0f) rot=%.2f head=(%.0f,%.0f) posture=%d hp=%.0f stiff=%.2f alive=%s meter=%.0f" % [
			_t, kai.torso.global_position.x, kai.hp, held, kai.meter, chris.torso.global_position.x,
			chris.torso.global_position.y, chris.torso.global_rotation, head.x, head.y, chris.posture, chris.hp,
			chris.stiffness, chris.alive, chris.meter]
		for w in _arena.get_tree().get_nodes_in_group("weapons"):
			line += "  | %s at (%.0f,%.0f) v=%.0f" % [w.weapon_name, w.global_position.x, w.global_position.y, w.linear_velocity.length()]
		print(line)


func _soup_scenario() -> void:
	_arena.spawn_weapons = false
	var args := OS.get_cmdline_user_args()
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	if not _spawned and _t > 0.7:
		_spawned = true
		for prop in _arena.level.props:
			prop.damage(999.0, Vector2.RIGHT)
		_shift(p2, p1.torso.global_position + Vector2(170, -6))
		load("res://scripts/weapons/soup.gd").moms_chance = 1.0 if "moms" in args else 0.0
		_arena.spawn_weapon(load("res://scripts/weapons/%s.gd" % ("irish_coffee" if "coffee" in args else "soup")), p1.torso.global_position + Vector2(0, -10))
	var gap: float = p2.torso.global_position.x - p1.torso.global_position.x
	_hold("p1_pickup", (_t > 1.2 and _t < 1.25) or ("spill" in args and _t > 1.8 and _t < 1.85))
	_hold("p1_attack", ("dry" not in args and "spill" not in args and _t > 1.8 and _t < 1.85)
			or (_t > 4.0 and fmod(_t, 0.4) < 0.05))
	if "hit" in args and _t > 2.2 and not _pressed.has("soup_hit"):
		_pressed["soup_hit"] = true
		p1.take_hit(5.0, Vector2(-300, -100), p1.torso, true, p2)
	_hold("p1_right", "hit" not in args and "spill" not in args and _t > 3.0 and _t < 4.0 and gap > 26.0)
	if _t >= _next_print and _t > 1.0:
		_next_print = _t + 0.1
		var line := "t=%.1f  Kai x=%.0f v=%.0f hp=%.0f soup=%.1f coffee=%.1f holding=%s  |  Chris x=%.0f hp=%.1f" % [_t,
				p1.torso.global_position.x, p1.torso.linear_velocity.x, p1.hp, p1._soup_time, p1._coffee_time,
				p1.weapon.weapon_name if p1.weapon else "-", p2.torso.global_position.x, p2.hp]
		for w in _arena.get_tree().get_nodes_in_group("weapons"):
			line += "  | %s at (%.0f,%.0f) rot=%.2f" % [w.weapon_name, w.global_position.x, w.global_position.y, w.global_rotation]
		print(line)


var _soaker = null
var _soaker_placed := false


func _soaker_scenario() -> void:
	_arena.spawn_weapons = false
	var args := OS.get_cmdline_user_args()
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	if "ice" in args and _pressed.get("on_ice") == null and _t > 0.7:
		_pressed["on_ice"] = true
		_shift(p1, Vector2(-318 if "far" in args else -250, 80))
	if "smash" in args and absf(_t - 4.2) < 0.009:
		p2.take_hit(10.0, Vector2(400, -150), p2.torso, true, p1)
	if _soaker == null and _t > 1.0:
		for prop in _arena.level.props:
			prop.damage(999.0, Vector2.RIGHT)   # a clear line of fire
		_soaker = load("res://scripts/weapons/super_soaker.gd").new()
		_arena.add_child(_soaker)
		p1.weapon = _soaker
		_soaker.pick_up(p1)
		p1.facing = 1
	if not _soaker_placed and _t > 1.4:   # (once the smashed props are out of the way)
		_soaker_placed = true
		if "pond" in args:
			_soaker.water = 0.0
			_shift(p1, _arena.level.ponds[0].get_center())
		else:
			_shift(p2, p1.torso.global_position + Vector2(15 if "close" in args else 90, -6))
	if "hover" in args:
		_hold("p1_jump", _t > 2.0 and _t < 2.3)
		_hold("p1_down", _t > 2.3 and _t < 5.0)
		_hold("p1_attack", _t > 2.35 and _t < 5.0)
	elif "pond" not in args:
		_hold("p1_attack", (_t > 2.0 and _t < 5.5) or (_t > 6.0 and _t < 6.1) or (_t > 7.0 and _t < 7.1))
	_hold("p2_left", ("walk" in args and _t > 2.0) or ("block" in args and _t > 1.6 and _t < 1.65))
	_hold("p2_block", "block" in args and _t > 1.7)
	if "low" in args:
		_hold("p1_down", _t > 1.9)
	if _t >= _next_print and _t > 1.0:
		_next_print = _t + 0.25
		var line := "t=%.2f" % _t
		for f in [p1, p2]:
			line += " | P%d (%.0f,%.0f) v=(%.0f,%.0f) hp=%.0f soak=%.2f wet=%.1f push=%.0f grip=%.2f frozen=%.1f alive=%s" % [
					f.player_index + 1, f.torso.global_position.x, f.torso.global_position.y, f.torso.linear_velocity.x,
					f.torso.linear_velocity.y, f.hp, f._soak, f._wet_time, f._spray_push, f.traction(), maxf(f._frozen_time, 0.0), f.alive]
		print(line, " | water=%s holding=%s" % [("%.2f" % _soaker.water) if is_instance_valid(_soaker) else "gone", p1.weapon != null])


## Put a whole fighter somewhere else.
func _shift(f, to: Vector2) -> void:
	var by: Vector2 = to - f.torso.global_position
	for part in f.parts.values():
		part.global_position += by
		part.linear_velocity = Vector2.ZERO


## Destructible props (run with `--level thuis`): P1 (Kai) walks up to the first prop (a crate) and punches it to bits; at 5 s
## P2 (Chris) is launched right through the props beside them, and at 6.5 s launched again, low and flat; at 8 s the round resets the props.
func _props_scenario() -> void:
	_arena.spawn_weapons = false
	var kai = _arena.fighters[0]
	var chris = _arena.fighters[1]
	var crate_x: float = _arena.level.props[0].global_position.x
	var reached: bool = crate_x - kai.torso.global_position.x < 26.0
	_hold("p1_right", _t > 1.0 and _t < 4.8 and not reached)
	_hold("p1_attack", _t > 1.0 and _t < 4.8 and reached and fmod(_t, 0.35) < 0.05)
	if absf(_t - 5.0) < 0.009:
		chris.take_hit(0.0, Vector2(720, -60), chris.torso, true, null, 0)   # (no class names here: the autoloads aren't up when this compiles)
	if absf(_t - 6.5) < 0.009:
		chris.take_hit(0.0, Vector2(500, 0), chris.torso, true, null, 0)
		chris.set_velocity(Vector2(1000, 250))   # a low, flat launch
	if absf(_t - 8.0) < 0.009:
		_arena.level.reset_round()
	if _t >= _next_print:
		_next_print += 0.02 if _t > 6.5 and _t < 6.9 else 0.25
		var line := "t=%.2f Kai x=%.0f | Chris pos=(%.0f,%.0f) v=%.0f stun=%.2f alive=%s |" % [_t, kai.torso.global_position.x,
				chris.torso.global_position.x, chris.torso.global_position.y, chris.torso.linear_velocity.length(), chris.stun_time, chris.alive]
		for prop in _arena.level.props:
			line += " %s@%.0f hp=%.0f%s" % [["CRATE", "BIN", "FENCE", "POT"][prop.kind], prop.global_position.x, prop.hp,
					" BROKEN" if prop.broken else ""]
		for w in _arena.get_tree().get_nodes_in_group("weapons"):
			line += "  | %s at (%.0f,%.0f)" % [w.weapon_name, w.global_position.x, w.global_position.y]
		print(line)


## 't Padland (--level padland): the recess football is kicked in at 0.5 s and should bowl both fighters over.
## The classroom (--level klas): the middle TL lamp drops onto P2 standing under it. Both levels: at 5 s every
## extinguisher and brick pile next to a fighter is smashed by the other one (the burst should hurt them).
var _school_setup := false
var _school_burst := false


func _school_scenario() -> void:
	_arena.spawn_weapons = false
	var level = _arena.level
	var yard: bool = "_ball" in level
	var klas: bool = "_lamp_state" in level
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	if not _school_setup:
		_school_setup = true
		if yard:
			level._ball_timer = 0.5
		if klas:
			level._next_drop = 999.0
	if klas and _t > 1.0 and level._lamp_state[1] == 0 and _t < 2.0:
		level._lamp_side[1] = -1.0
		level._start_warn(1)
		level._lamp_side[1] = -1.0
	# Walk P2 under the lamp's swing (the free end comes down left of the right-hand hinge).
	if klas:
		_hold("p2_left", p2.torso.global_position.x > 20.0 and _t < 2.0)
	if _t > 5.0 and _t < 5.3:
		return
	if _t > 5.3 and not _school_burst:
		_school_burst = true
		for prop in level.props:
			if prop.kind in [6, 7]:   # EXTINGUISHER, BRICKS
				var victim = p2 if prop.kind == 7 else p1
				var breaker = p1 if victim == p2 else p2
				var shift: Vector2 = prop.global_position + Vector2(20, -24) - victim.torso.global_position
				for part in victim.parts.values():
					part.global_position += shift
					part.linear_velocity = Vector2.ZERO
				print("burst %s next to P%d, hp before %.0f" % [["EXTINGUISHER", "BRICKS"][prop.kind - 6], 1 if victim == p1 else 2, victim.hp])
				prop.damage(999.0, Vector2(1, 0), breaker)
				break
	if _t >= _next_print:
		_next_print += 0.25
		var extra := ""
		if yard:
			extra = "ball=%d at (%.0f,%.0f)" % [level._ball, level._ball_pos.x, level._ball_pos.y]
		if klas:
			extra = "lamp1=%d phi=%.2f end=(%.0f,%.0f)" % [level._lamp_state[1], level._lamp_phi[1], level._free_end(1).x, level._free_end(1).y]
		print("t=%.2f P1 (%.0f,%.0f) hp=%.0f | P2 (%.0f,%.0f) hp=%.0f | %s" % [_t, p1.torso.global_position.x,
				p1.torso.global_position.y, p1.hp, p2.torso.global_position.x, p2.torso.global_position.y, p2.hp, extra])


var _ijs_throws := 0
var _sled_placed := false


## Grandma's House: `-- droppie --level oma`: Droppie is put in the garden left of P1, who walks up to her, stops and
## pets her (Pick up: she purrs, P1 gets a few HP back), then jumps right next to her (she should hiss and flee
## to a high spot).
func _droppie_scenario() -> void:
	_arena.spawn_weapons = false
	var p1 = _arena.fighters[0]
	var cat = _arena.level.get("_droppie")
	if absf(_t - 0.5) < 0.01:
		cat.reset(7)
		cat.position = Vector2(-245, 110)
		p1.hp = 80.0
	_hold("p1_left", _t > 0.8 and _t < 1.1)
	_hold("p1_pickup", _t > 1.8 and _t < 1.85)
	_hold("p1_jump", _t > 4.0 and _t < 4.3)
	if _t >= _next_print:
		_next_print += 0.25
		print("t=%.2f cat (%.0f,%.0f) state=%d | P1 (%.0f,%.0f) v=%.0f hp=%.0f" % [_t, cat.position.x, cat.position.y,
				cat.state, p1.torso.global_position.x, p1.torso.global_position.y, p1.torso.linear_velocity.length(), p1.hp])


func _sled_scenario() -> void:
	_arena.spawn_weapons = false
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	var sled = _arena.level.get("_sled")
	if not _sled_placed and _t > 0.6:
		_sled_placed = true
		var to: Vector2 = sled.global_position + Vector2(10, -30) - p1.torso.global_position
		for part in p1.parts.values():
			part.global_position += to
		p1.set_velocity(Vector2.ZERO)
		p1.facing = -1
	_hold("p1_left", _t > 1.4 and _t < 2.0)
	_hold("p1_pickup", (_t > 1.2 and _t < 1.25) or (_t > 7.0 and _t < 7.05))
	if _t >= _next_print:
		_next_print += 0.2
		print("t=%.1f sled (%.0f,%.0f) v=%.0f grd=%s rider=%s | P1 (%.0f,%.0f) hp=%.0f | P2 (%.0f,%.0f) hp=%.0f" % [_t,
				sled.global_position.x, sled.global_position.y, sled.speed if sled.grounded else sled.velocity.length(),
				sled.grounded, sled.rider != null, p1.torso.global_position.x, p1.torso.global_position.y, p1.hp,
				p2.torso.global_position.x, p2.torso.global_position.y, p2.hp])



var _pg_placed := false


## De Speeltuin (`--level speeltuin`): `zip_kick` / `zip_super`: P1 is put on the zipline tower, grabs the handle
## and rides down toward P2 standing on the path, then kicks (or lets go into a Superman punch) as they come
## close. `swing`: P1 sits on a swing, pumps it up and jumps off flying. `wheel`: P2 stands on the spinning disc
## while P1 kicks its rim to spin it up (P2 should be flung off). `wall`: P1 climbs the climbing wall onto its
## top bar.
func _playground_scenario(scenario: String) -> void:
	_arena.spawn_weapons = false
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	var level = _arena.level
	var zip = level.get("_zip")
	var place := func(f, at: Vector2) -> void:
		var to: Vector2 = at - f.torso.global_position
		for part in f.parts.values():
			part.global_position += to
		f.set_velocity(Vector2.ZERO)
	if not _pg_placed and _t > 0.6:
		_pg_placed = true
		match scenario:
			"zip_kick", "zip_super":
				place.call(p1, Vector2(-440, -4))
				place.call(p2, Vector2(200, 80))
			"swing":
				place.call(p1, level._swings[0].seat() + Vector2(0, 12))
				place.call(p2, Vector2(-120, 80))
			"wheel":
				place.call(p2, Vector2(-30, 58))
				place.call(p1, Vector2(-112, 80))
				p1.facing = 1
			"wall":
				place.call(p1, Vector2(384, 80))
				p1.facing = 1
	var v1: Vector2 = p1.torso.global_position
	var info := ""
	match scenario:
		"zip_kick", "zip_super":
			_hold("p1_pickup", _t > 1.2 and _t < 1.25)
			var near: bool = zip.rider == p1 and p2.torso.global_position.x - v1.x < 80.0 and p2.torso.global_position.x > v1.x
			_hold("p1_kick", scenario == "zip_kick" and near)
			_hold("p1_attack", scenario == "zip_super" and near and p2.torso.global_position.x - v1.x < 120.0)
			info = "zip s=%.0f v=%.0f swing=%.2f rider=%s" % [zip.s, zip.speed, zip.swing, zip.rider != null]
		"swing":
			var sw = level._swings[0]
			_hold("p1_pickup", _t > 1.0 and _t < 1.05)
			var pump: bool = _t > 1.2 and _t < 5.0
			_hold("p1_right", pump and sw.angular > 0.0)
			_hold("p1_left", pump and sw.angular <= 0.0)
			_hold("p1_jump", _t > 5.0 and sw.rider == p1 and sw.angular > 0.5 and sw.angle > 0.2 and sw.angle < 0.6)
			info = "swing angle=%.2f ang=%.2f rider=%s" % [sw.angle, sw.angular, sw.rider != null]
		"wheel":
			_hold("p1_kick", _t > 1.2 and fmod(_t, 0.5) < 0.05 and _t < 5.0)
			info = "wheel spin=%.2f on=%s grd=%s" % [level._wheel_spin, p2.ground_body == level._wheel, p2.grounded]
		"wall":
			var wall = level._wall
			_hold("p1_pickup", _t > 1.0 and _t < 1.05)
			_hold("p1_up", _t > 1.1 and _t < 4.0)
			info = "wall p=%.2f rider=%s" % [wall.p, wall.rider != null]
	if _t >= _next_print:
		_next_print += 0.2
		print("t=%.1f %s | P1 (%.0f,%.0f) hp=%.0f ride=%s grd=%s | P2 (%.0f,%.0f) hp=%.0f stiff=%.2f" % [_t, info,
				v1.x, v1.y, p1.hp, p1.ride.get_class() if p1.ride else "-", p1.grounded,
				p2.torso.global_position.x, p2.torso.global_position.y, p2.hp, p2.stiffness])


func _ijs_scenario() -> void:
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	_hold("p1_right", _t > 0.5 and _t < 1.9)
	_hold("p2_left", _t > 0.5 and _t < 2.1)
	_hold("p1_left", _t > 6.0 and _t < 6.8)
	# P2 gets a snowball handed to them and throws it, three times.
	for k in 3:
		var at := 3.6 + k * 0.7
		if _ijs_throws == k and _t > at - 0.3:
			_ijs_throws += 1
			var ball = load("res://scripts/weapons/snowball_weapon.gd").new()
			_arena.add_child(ball)
			p2.weapon = ball
			ball.pick_up(p2)
			p2.facing = -1
		_hold("p2_attack", _t > at and _t < at + 0.05)
	if _t >= _next_print:
		_next_print += 0.25
		var line := "t=%.2f" % _t
		for f in [p1, p2]:
			line += " | P%d x=%.0f y=%.0f vx=%.0f grd=%s grip=%.2f hp=%.0f stun=%.2f" % [f.player_index + 1,
					f.torso.global_position.x, f.torso.global_position.y, f.torso.linear_velocity.x, f.grounded,
					f.traction(), f.hp, f.stun_time]
		for w in _arena.get_tree().get_nodes_in_group("weapons"):
			line += "  | %s (%.0f,%.0f)" % [w.weapon_name, w.global_position.x, w.global_position.y]
		print(line)


## The rink's Christmas tree (`-- ijs_tree --level ijsbaan`): P2 skates onto the ice to the right of the tree; at 3 s
## P1 fells it toward them (it should topple, land at ~3.8 s and flatten P2: ~16 damage and a slide). At 5 s every
## other prop is smashed (the fire baskets burn whoever's close), at 7 s the round reset stands everything up again.
func _ijs_tree_scenario() -> void:
	_arena.spawn_weapons = false
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	var level = _arena.level
	_hold("p2_left", _t > 0.5 and p2.torso.global_position.x > 130.0 and _t < 2.8)
	if absf(_t - 3.0) < 0.009:
		level._tree.damage(999.0, Vector2.RIGHT, p1)
	if absf(_t - 5.0) < 0.009:
		for prop in level.props:
			prop.damage(999.0, Vector2.LEFT)
	if absf(_t - 7.0) < 0.009:
		level.reset_round()
	if _t >= _next_print:
		_next_print += 0.1 if _t > 2.9 and _t < 4.2 else 0.5
		var line := "t=%.2f tree=%.2f star=%s" % [_t, level._tree_angle, not level._star.get_child(0).disabled]
		for f in [p1, p2]:
			line += " | P%d x=%.0f y=%.0f vx=%.0f hp=%.0f" % [f.player_index + 1, f.torso.global_position.x,
					f.torso.global_position.y, f.torso.linear_velocity.x, f.hp]
		var broken := 0
		for prop in level.props:
			broken += 1 if prop.broken else 0
		line += " | broken %d/%d" % [broken, level.props.size()]
		print(line)


func _mizo_scenario() -> void:
	_arena.spawn_weapons = false
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	var x1: float = p1.torso.global_position.x
	var x2: float = p2.torso.global_position.x
	var on_belt: bool = p1.grounded and p1.ground_body == _arena.level._belt
	_hold("p1_right", _t > 0.8 and not on_belt and x1 < 60.0)
	_hold("p1_jump", _t > 0.8 and x1 > -70.0 and x1 < -30.0 and not on_belt)
	_hold("p2_right", _t > 0.8 and x2 < 368.0)
	_hold("p2_jump", _t > 0.8 and x2 > 300.0 and x2 < 330.0)
	if _t >= _next_print:
		_next_print += 0.25
		print("t=%.2f P1 x=%.0f y=%.0f belt=%s | P2 pos=(%.0f,%.0f) hp=%.0f | wok=%d" % [_t, x1, p1.torso.global_position.y,
				on_belt, x2, p2.torso.global_position.y, p2.hp, _arena.level._wok])


## Every fighter wanders about at random (walking, jumping, double-jumping) and the log flags anyone hung up on
## the level: not standing on anything, yet hardly moving for 1.5 s, though it keeps trying to jump (a hang it can't get out of).
## `-- stuck --level thuis` (any level; walker=<id> for the fighter). It should print "stuck: 0".
var _wander := {}
var _hang := {}
var _stuck_count := 0


func _stuck_scenario(_dt: float) -> void:
	_arena.spawn_weapons = false
	for f in _arena.fighters:
		var i: int = f.player_index
		var p := "p%d_" % (i + 1)
		f.hp = f.stats.max_hp   # no rounds ending on a ring-out mid-test
		if _t >= _wander.get(i, 0.0):
			_wander[i] = _t + randf_range(0.4, 1.4)
			var dir := randi_range(-1, 1)
			var pos: Vector2 = f.torso.global_position
			var lr: Rect2 = _arena.level.view_rect
			if pos.x < lr.position.x + 200.0:
				dir = 1
			elif pos.x > lr.end.x - 200.0:
				dir = -1
			_hold(p + "left", dir < 0)
			_hold(p + "right", dir > 0)
		_hold(p + "jump", fmod(_t * (1.3 + 0.4 * i), 1.0) < 0.12 and randf() < 0.9)
		var slow: bool = f.alive and not f.grounded and f.stiffness > 0.6 and f.torso.linear_velocity.length() < 25.0
		_hang[i] = _hang.get(i, 0.0) + _dt if slow else 0.0
		if _hang[i] > 1.5:
			_hang[i] = -10.0   # report once per hang
			_stuck_count += 1
			var touching := []
			for part_name in f.parts:
				var part: RigidBody2D = f.parts[part_name]
				var q := PhysicsShapeQueryParameters2D.new()
				q.shape = (part.get_child(0) as CollisionShape2D).shape
				q.transform = (part.get_child(0) as CollisionShape2D).global_transform
				q.collision_mask = 1
				q.margin = 1.5
				for h in part.get_world_2d().direct_space_state.intersect_shape(q):
					touching.append("%s>%s" % [part_name, h.collider.position])
			var others := []
			for o in _arena.fighters:
				if o != f:
					others.append("(%.0f,%.0f)" % [o.torso.global_position.x, o.torso.global_position.y])
			print("STUCK t=%.1f %s at (%.0f,%.0f) holding %s touching %s; others at %s" % [_t, f.fighter_id(),
					f.torso.global_position.x, f.torso.global_position.y,
					_pressed.keys().filter(func(k: String) -> bool: return _pressed[k] and k.begins_with(p)), touching, others])
	if _t > 39.9 and _t - _dt <= 39.9:
		print("stuck: %d" % _stuck_count)


## Both fighters walk past a table and back; the log flags when one stops moving while holding a direction.
func _mizo_walk_scenario() -> void:
	_arena.spawn_weapons = false
	var lvl = _arena.level
	var p1 = _arena.fighters[0]
	var p2 = _arena.fighters[1]
	var x1: float = p1.torso.global_position.x
	var x2: float = p2.torso.global_position.x
	# P1: right from the door past table A to the bar, then back. P2: left past table B to the bar, then back.
	_hold("p1_right", _t > 0.8 and _t < 4.4 and x1 < -40.0)
	_hold("p1_left", _t >= 4.4 and x1 > -220.0)
	_hold("p2_right", _t >= 4.4 and _t < 6.0 and x2 < 300.0)
	# Then P2 jumps back onto table B: it should still catch them (they end up standing on it, y about 55).
	_hold("p2_left", (_t > 0.8 and _t < 4.4 and x2 > 185.0) or (_t >= 6.0 and x2 > 245.0))
	_hold("p2_jump", _t >= 6.0 and _t < 6.25)
	if _t >= _next_print:
		_next_print += 0.2
		var tag := func(f) -> String:
			var g = f.ground_body
			if not f.grounded:
				return "air"
			return "floor" if g and g.position.y > 120.0 else "TABLE/other"
		print("t=%.1f P1 x=%.0f y=%.0f %s | P2 x=%.0f y=%.0f %s" % [_t, x1, p1.torso.global_position.y, tag.call(p1),
				x2, p2.torso.global_position.y, tag.call(p2)])
		if "touch" in OS.get_cmdline_user_args():
			for f in [p1, p2]:
				var hits := []
				for part_name in f.parts:
					var part: RigidBody2D = f.parts[part_name]
					var cs: CollisionShape2D = part.get_child(0)
					var q := PhysicsShapeQueryParameters2D.new()
					q.shape = cs.shape
					q.transform = cs.global_transform
					q.collision_mask = 1
					q.margin = 1.0
					for h in part.get_world_2d().direct_space_state.intersect_shape(q):
						if h.collider.position.y < 105.0:
							hits.append("%s@%.0f(%.0f,%.0f)" % [part_name, h.collider.position.y, part.global_position.x, part.global_position.y])
				if not hits.is_empty():
					print("   ", f.fighter_id(), " touches: ", hits)


## P1 fires their ultimate at 1.5 s. Chris steers right while hovering, Kai hops his crate right,
## Snowball (as the tiger) runs right scratching and biting.
func _ult_scenario(caster: String) -> void:
	_arena.spawn_weapons = false
	_hold("p1_special", _t > 1.5 and _t < 1.7)
	if caster == "chris":
		_hold("p1_right", _t > 2.2 and _t < 2.4)
	if caster == "kai":
		_hold("p1_right", _t > 2.3 and _t < 4.0)
	if caster == "johan":   # steer the magic circle right a little, then Kai walks right under it
		_hold("p1_right", _t > 2.4 and _t < 2.7)
		var circle = _arena.fighters[0].ultimate._circle
		if circle and circle.k > 0.6 and _t > 2.75 and not _pressed.get("johan_victim", false):
			_pressed["johan_victim"] = true
			var kai = _arena.fighters[1]
			var to: Vector2 = circle.global_position + Vector2(0, -20) - kai.torso.global_position
			for part in kai.parts.values():
				part.global_position += to
			kai.set_velocity(Vector2.ZERO)
		# `jump`: Kai jumps as the piano comes down (it should miss him); `block`: he guards (half the launch).
		var args := OS.get_cmdline_user_args()
		var ult = _arena.fighters[0].ultimate
		if ult._piano and is_instance_valid(ult._piano) and not _pressed.has("johan_drop_t"):
			_pressed["johan_drop_t"] = _t
		var since: float = _t - _pressed.get("johan_drop_t", 999.0)
		_hold("p2_jump", "jump" in args and since > 0.12 and since < 0.4)
		_hold("p2_block", "block" in args and _pressed.has("johan_victim") and since < 1.0)
		# `near [run|guard]`: Philas is put right next to the landed piano (inside the blast). He stays, walks
		# away before it goes off, or turns to face it and guards.
		var philas = _arena.fighters[3]
		if "near" in args and since > 0.5 and _pressed.has("johan_piano") and not _pressed.has("johan_near"):
			_pressed["johan_near"] = true
			print("near: Philas put next to the piano at ", _pressed["johan_piano"])
			var piano: Vector2 = _pressed.get("johan_piano", Vector2.ZERO)
			var to: Vector2 = piano + Vector2(55.0, -26.0) - philas.torso.global_position
			for part in philas.parts.values():
				part.global_position += to
			philas.set_velocity(Vector2.ZERO)
		if ult._piano and is_instance_valid(ult._piano):
			_pressed["johan_piano"] = ult._piano._ground
		_hold("p4_right", "near" in args and "run" in args and since > 0.55 and since < 1.1)
		_hold("p4_left", "near" in args and "guard" in args and since > 0.55 and since < 0.6)
		_hold("p4_block", "near" in args and "guard" in args and since > 0.65 and since < 1.8)
	if caster == "snowball" and "maul" in OS.get_cmdline_user_args():
		# The tiger walks up to the next fighter and bites, holding the button: the maul, then the fling.
		# Chris (the third pick) is put right in front of the tiger, then she holds the bite.
		var chris = _arena.fighters[2]
		if _t > 2.6 and _t < 2.62:
			var to: Vector2 = _arena.fighters[0].torso.global_position + Vector2(45, -10) - chris.torso.global_position
			for part in chris.parts.values():
				part.global_position += to
			chris.set_velocity(Vector2.ZERO)
		_hold("p1_right", _t > 2.2 and _t < 2.5)
		_hold("p1_kick", _t > 3.0 and _t < 4.4)
	elif caster == "snowball":
		_hold("p1_right", _t > 2.2 and _t < 3.4)
		_hold("p1_attack", _t > 2.2 and fmod(_t, 0.3) < 0.05)
		_hold("p1_jump", _t > 6.0 and _t < 6.3)
	if _t >= _next_print:
		_next_print += 0.1
		var p1 = _arena.fighters[0]
		var ult = p1.ultimate
		var line := "t=%.1f ts=%.2f %s phase=%d inv=%s scale=%.1f" % [_t, Engine.time_scale, caster, ult.phase,
				p1.invulnerable, p1.stats.body_scale]
		for f in _arena.fighters:
			var p: Vector2 = f.torso.global_position
			line += " | %s (%.0f,%.0f) hp=%.0f m=%.0f%s%s" % [f.fighter_id(), p.x, p.y, f.hp, f.meter,
					" BLIND" if f.is_blinded() else "", "" if f.alive else " KO"]
		for prop in _arena.level.props:
			line += " prop%d=%.0f" % [prop.kind, prop.hp]
		print(line)
