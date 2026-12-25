extends Node2D
## The fight: a stage (a Level, picked by Game.level_id) with fighters, a round loop, a camera and a HUD.
## The last fighter (or in a 2 vs 2, team: Game.team_match) standing wins the round, and the next round starts automatically.

## Used when the arena is run directly (F6 / the sim runner) without the character select.
const DEFAULT_ROSTER := [
	preload("res://data/fighters/kai.tres"),
	preload("res://data/fighters/chris.tres"),
	preload("res://data/fighters/philas.tres"),
	preload("res://data/fighters/snowball.tres"),
]
const VIEW_SIZE := Vector2(640, 360)

# Weapons drop from the sky every few seconds, up to a limit.
const WEAPON_TYPES := [
	preload("res://scripts/weapons/frying_pan.gd"),
	preload("res://scripts/weapons/slipper.gd"),
	preload("res://scripts/weapons/towel.gd"),
	preload("res://scripts/weapons/nerf_gun.gd"),
	preload("res://scripts/weapons/guitar.gd"),
	preload("res://scripts/weapons/super_soaker.gd"),
]
const WEAPON_INTERVAL := Vector2(4.0, 7.0)
const FIRST_WEAPON_DELAY := 1.5
# (The match rules stretch the interval and set the limit: Settings.WEAPON_DROPS.)
# Now and then a piece of sushi drops too: eat it for HP, or throw it. At most one at a time.
const SUSHI := preload("res://scripts/weapons/sushi.gd")
const SUSHI_INTERVAL := Vector2(25.0, 40.0)
# And a pan of Grandma's tomato soup: drink it and you're faster and stronger for a while. The wait carries on into the
# next round (rounds are often over sooner than this), but it never comes right at the start of one.
const SOUP := preload("res://scripts/weapons/soup.gd")
const SOUP_INTERVAL := Vector2(25.0, 40.0)
const SOUP_ROUND_DELAY := 6.0
# And a glass of Oma's Irish coffee (faster, higher, hard to knock back), which waits in the same way.
const COFFEE := preload("res://scripts/weapons/irish_coffee.gd")
const COFFEE_INTERVAL := Vector2(30.0, 45.0)
const COFFEE_ROUND_DELAY := 9.0

# Keep losing and Grandma drops a present with one of these in it (Settings.comeback_gift).
const GIFT_TYPES := [
	preload("res://scripts/weapons/golden_pan.gd"),
	preload("res://scripts/weapons/golden_slipper.gd"),
	preload("res://scripts/weapons/mega_soaker.gd"),
]

# Sudden death: a round that lasts longer than Settings.sudden_death gets a rain of weapons, and everyone flies
# further with every second. If that doesn't settle it either, everybody gets hungry and loses HP.
const SUDDEN_WEAPON_INTERVAL := Vector2(0.5, 1.1)
const SUDDEN_MAX_WEAPONS := 8
const SUDDEN_KNOCKBACK := Vector2(1.4, 2.2)   # at the start -> at most
const SUDDEN_GROW_TIME := 30.0                # seconds to get there
const HUNGER_DELAY := 20.0
const HUNGER := 3.0                           # HP per second
const COUNTDOWN := 10                         # the clock shows for the last seconds before it
const SUDDEN_LINES := ["Dinner's ready! Last one standing eats", "The food is getting cold!", "Grandma has had enough of this",
		"Bedtime! Finish it"]

var fighters: Array[Fighter] = []
var wins := [0, 0, 0, 0]          # per player; teammates win together
## Each player's FAM meter. It carries over between rounds and resets with a new match (a new arena).
var meters := [0.0, 0.0, 0.0, 0.0]
var round_over := false

const GOLD := Color("f2c94c")
const MAX_AWARDS := 6             # cards in the finale
const LOGO_BLUE := Color("1f4fa8")

var level: Level
var _camera: Camera2D
var _cards: Array[PlayerCard] = []
var _announcer: Announcer
var _combos: ComboCounter
var _cinema: Cinema
var _replay: Replay
var _last_out: Fighter = null     # whose knockout decided the round, for the replay
var _last_out_at := 0.0
var _last_flew := false           # ... by flying off the screen
var _round := 0
var _controls: ControlsPanel
var _shake := 0.0                 # pixels; fades out by itself
var _shake_t := 0.0
var _shake_noise := FastNoiseLite.new()
var _kick := Vector2.ZERO         # a shove of the camera along a hit, springing back
var _kick_v := Vector2.ZERO
var _weapon_timer := 0.0
var _sushi_timer := 0.0
var _soup_timer := randf_range(SOUP_INTERVAL.x, SOUP_INTERVAL.y) * 0.6   # the first one comes sooner
var _coffee_timer := randf_range(COFFEE_INTERVAL.x, COFFEE_INTERVAL.y) * 0.6
var _flash_rect: ColorRect
var _flash_tween: Tween
var _zoom_kick := 0.0
var _base_zoom := 1.0
## Set to false to stop random weapon drops (the test runner does this).
var spawn_weapons := true
var _hud_layer: CanvasLayer
var _dim: Node2D                  # darkens the world behind an ultimate's caster during the super-freeze
var _dim_alpha := 0.0
var _freezing := false            # a super-freeze is on
var _freeze_id := 0               # which freeze is the latest (a second ultimate restarts the freeze)
var _focus: Fighter = null        # the camera pushes in on the caster during the freeze
var _last_ult_ms := -100000
var _in_intro := false
var _finisher: Fighter = null     # the camera closes in on whoever just got knocked out for the round
var _last_real_us := 0
var _round_time := 0.0
var _sudden := false
var _clock: Label
var _silly := SillyAwards.new()
var _daft := SillyRounds.new()    # this round's silly effects, if any
var _daft_label: Label
var _lost := {}                   # side (Game.side_of) -> rounds lost in a row
var _first_out := {}              # side -> the player on it who was knocked out first in the last round
var _gift: ComebackGift = null
## The debug runs can choose what is in the present (null = a random one of GIFT_TYPES).
var gift_type: GDScript = null
var _stage_pick := ""             # Game.level_id when this match started

const WIN_LINES := ["Dinner is on the loser", "Mum saw everything", "Not in the good living room!", "Somebody call Grandma",
		"That's one for the family app", "Winner picks the film", "Loser does the dishes", "Back seat for you, then",
		"Still welcome at Christmas", "Who taught you that?!"]
const ROUND_LINES := ["No biting. (Snowball excepted)", "Mind the furniture", "Shoes off, gloves off", "Loser does the dishes",
		"First one to cry loses", "Hugs afterwards", "Keep it in the family", "Not in the face! Okay, in the face"]


func _ready() -> void:
	_stage_pick = Game.level_id
	level = (Game.level_script() as GDScript).new()
	level.arena = self
	add_child(level)
	_daft.arena = self
	add_child(_daft)
	for prop in level.props:
		prop.smashed.connect(func(_dir: Vector2, by: Node) -> void:
			if by is Fighter:
				_silly.count(by, "smashed"))
	_shake_noise.frequency = 1.0
	_replay = Replay.new(self, level)   # before the film pass, which goes over it
	add_child(_replay)
	_replay.began.connect(_on_replay_began)
	_replay.ended.connect(_unhide_hud)
	_replay.hit_shown.connect(_on_replay_hit)
	_cinema = Cinema.new()
	add_child(_cinema)
	_cinema.look(level.mood)
	_camera = Camera2D.new()
	_camera.ignore_rotation = false
	add_child(_camera)
	_camera.make_current()
	_build_hud()
	_dim = Node2D.new()
	_dim.z_index = 28
	_dim.draw.connect(func() -> void:
		if _dim_alpha > 0.0:   # (a clear one would still be blended over every pixel)
			_dim.draw_rect(Rect2(-2000, -2000, 4000, 4000), Color(0.03, 0.02, 0.1, _dim_alpha)))
	add_child(_dim)
	# Debug: start every fighter with a full meter (the screenshot / sim tools use this).
	if "--full-meter" in OS.get_cmdline_user_args():
		meters = [Fighter.METER_MAX, Fighter.METER_MAX, Fighter.METER_MAX, Fighter.METER_MAX]
	Audio.play_music("fight")
	Achievements.begin_match()
	if Game.show_intro:
		Game.show_intro = false
		await _play_intro()
	_start_round()


func _play_intro() -> void:
	_in_intro = true
	var intro := MatchIntro.new()
	intro.picks = Game.picks
	intro.bots = Game.bots
	intro.stage_name = Game.name_of_script(level.get_script())
	_hud_layer.add_child(intro)
	await intro.finished
	_in_intro = false


# --- HUD --------------------------------------------------------------------

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2   # over the film pass (Cinema)
	add_child(layer)
	_hud_layer = layer
	_cinema.share_layer(layer)
	_flash_rect = ColorRect.new()
	_flash_rect.size = VIEW_SIZE
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.visible = false
	layer.add_child(_flash_rect)
	var seats := Game.seat_order()
	for i in 4:
		var card := PlayerCard.new()
		card.player_index = i
		card.position = Vector2(4 + seats.find(i) * (PlayerCard.SIZE.x + 6), 3)
		card.visible = false
		layer.add_child(card)
		_cards.append(card)
	_clock = Label.new()
	MenuCard.style_label(_clock, 18, Color("ff6b5a"))
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.position = Vector2(0, 38)
	_clock.size = Vector2(VIEW_SIZE.x, 22)
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_clock)
	_daft_label = Label.new()   # what is going on, for whoever missed the banner
	MenuCard.style_label(_daft_label, 9, GOLD)
	_daft_label.position = Vector2(6, VIEW_SIZE.y - 16)
	_daft_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_daft_label)
	_combos = ComboCounter.new()
	layer.add_child(_combos)
	_announcer = Announcer.new()
	layer.add_child(_announcer)
	var hint := Label.new()
	hint.text = "Tab / Select: controls    Esc / Start: pause"
	hint.add_theme_font_size_override("font_size", 8)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 2)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.position = Vector2(0, VIEW_SIZE.y - 14)
	hint.size = Vector2(VIEW_SIZE.x - 6, 12)
	layer.add_child(hint)
	_controls = ControlsPanel.new()
	_controls.visible = false
	layer.add_child(_controls)
	var center := func() -> void: _controls.position = (VIEW_SIZE - _controls.get_combined_minimum_size()) / 2.0
	center.call()
	_controls.resized.connect(center)


func _unhandled_input(event: InputEvent) -> void:
	if _in_intro:
		return
	var key := event as InputEventKey
	var button := event as InputEventJoypadButton
	if (key and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE) \
			or (button and button.pressed and button.button_index == JOY_BUTTON_START):
		get_viewport().set_input_as_handled()
		_controls.visible = false   # the pause menu has it too
		_hud_layer.add_child(PauseMenu.new())
	elif (key and key.pressed and not key.echo and key.physical_keycode == KEY_TAB) \
			or (button and button.pressed and button.button_index == JOY_BUTTON_BACK):
		_controls.visible = not _controls.visible


func _update_hud() -> void:
	for i in _cards.size():
		_cards[i].wins = wins[i]


## Slam a banner across the middle of the screen. It stays until replaced, unless `hold` > 0.
func _show_banner(text: String, color := LOGO_BLUE, hold := 0.0, sub := "") -> void:
	_announcer.say(text, color, hold, sub)


# --- Round loop -------------------------------------------------------------

func _start_round() -> void:
	for f in fighters:
		f.queue_free()
	fighters.clear()
	for w in get_tree().get_nodes_in_group("weapons"):
		w.queue_free()
	if is_instance_valid(_gift):
		_gift.queue_free()
	_gift = null
	var helped := _player_to_help()
	_first_out.clear()
	_weapon_timer = FIRST_WEAPON_DELAY
	_sushi_timer = randf_range(SUSHI_INTERVAL.x, SUSHI_INTERVAL.y)
	_soup_timer = maxf(_soup_timer, SOUP_ROUND_DELAY)
	_coffee_timer = maxf(_coffee_timer, COFFEE_ROUND_DELAY)
	level.reset_round()
	_daft.pick()
	_cinema.look("frozen" if "ice" in _daft.active else level.mood)
	_daft_label.text = "" if _daft.active.is_empty() else _daft.names()
	round_over = false
	_round_time = 0.0
	_sudden = false
	_clock.text = ""
	_finisher = null
	_last_out = null
	_replay.start()
	_combos.reset()
	_round += 1
	_announcer.clear()
	Engine.time_scale = 1.0
	for card in _cards:
		card.visible = false
	var picks: Dictionary = Game.picks.duplicate()
	if picks.is_empty():
		for i in InputManager.player_count():
			picks[i] = DEFAULT_ROSTER[i]
	var players: Array = picks.keys()
	players.sort()
	var spots := _start_spots()
	for i: int in players:
		var f: Fighter = CatFighter.new() if picks[i].rig == "cat" else Fighter.new()
		f.player_index = i
		f.stats = picks[i]
		_daft.dress(f)
		f.color = Game.player_color(i)
		f.position = spots[i]
		f.facing = 1 if spots[i].x < 0.0 else -1
		if Game.team_match:
			f.team = Game.side_of(i)
			f.facing = 1 if f.team == 0 else -1   # at the other team
		f.name = "Player%d" % (i + 1)
		f.meter = meters[i]
		if i in Game.bots:
			f.input_slot = InputManager.MAX_PLAYERS + i
			var bot := Bot.new()
			bot.skill = Settings.CPU_SKILL[Settings.cpu_level]
			f.add_child(bot)
		f.allow_ultimate = Settings.ultimates
		add_child(f)
		f.hit_landed.connect(_on_hit_landed)
		f.died.connect(_on_fighter_died)
		f.took_hit.connect(_on_took_hit)
		f.meter_changed.connect(func(who: Fighter) -> void: meters[who.player_index] = who.meter)
		f.ultimate_started.connect(_on_ultimate_started)
		_silly.watch(f)
		fighters.append(f)
		_cards[i].set_fighter(f, f.fighter_id())
		_cards[i].visible = true
	for f in fighters:
		f.pass_through_teammates()
	_announce_round(helped)


## Where each player starts: the level's spots in player order, or in a team match one team left and the other right.
func _start_spots() -> Array[Vector2]:
	var spots := level.spawns.duplicate()
	if Game.team_match:
		var left_to_right := level.spawns.duplicate()
		left_to_right.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var seats := Game.seat_order()
		for i in seats.size():
			spots[seats[i]] = left_to_right[i]
	return spots


## The sides (Game.side_of) that still have somebody standing, not counting `except`.
func _sides_left(except: Fighter = null) -> Array[int]:
	var sides: Array[int] = []
	for f in fighters:
		var side := Game.side_of(f.player_index)
		if f.alive and f != except and side not in sides:
			sides.append(side)
	return sides


## Everybody on a side, knocked out or not.
func _side(side: int) -> Array[Fighter]:
	return fighters.filter(func(f: Fighter) -> bool: return Game.side_of(f.player_index) == side)


func _announce_round(helped: int) -> void:
	var round_number := _round
	_show_banner("ROUND %d" % round_number, LOGO_BLUE, 0.0, _round_line())
	Audio.play("round")
	await get_tree().create_timer(0.8, true, false, true).timeout
	if not _daft.active.is_empty() and _round == round_number and not round_over:
		_show_banner(_daft.title(), Color("8e44ad"), 0.0, _daft.line())
		Audio.play("boing")
		await get_tree().create_timer(1.5, true, false, true).timeout
	if _round == round_number and not round_over:
		_show_banner("FIGHT!", Color("c0392b"), 0.5)
		Audio.play("fight")
		Audio.play("bell", -6.0)
		flash(Color(1, 0.95, 0.8), 0.25)
	if helped < 0:
		return
	await get_tree().create_timer(1.0, true, false, true).timeout
	if _round == round_number and not round_over:
		_send_gift(helped)


# --- Comeback gift ----------------------------------------------------------

## How many rounds in a row you have to lose for a present: soon enough to still turn the match around.
## 0 = never (one round decides the match).
func _losses_for_gift() -> int:
	if not Settings.comeback_gift or Settings.wins_to_win <= 1:
		return 0
	return 2 if Settings.wins_to_win <= 3 else 3


## The player who gets a present this round, or -1. Only one a round: for the side that has been losing the longest, then
## the one with the fewest wins. In a team it goes to whoever was knocked out first.
func _player_to_help() -> int:
	var needed := _losses_for_gift()
	if needed == 0:
		return -1
	var best := -1
	var best_score := -INF
	for side: int in _lost:
		if _lost[side] < needed or not _first_out.has(side):
			continue
		var player: int = _first_out[side]
		var score: float = _lost[side] * 100.0 - wins[player] + randf() * 0.5
		if score > best_score:
			best = player
			best_score = score
	return best


func _send_gift(player: int) -> void:
	for f in fighters:
		if f.player_index == player and f.alive:
			_gift = ComebackGift.new()
			_gift.fighter = f
			_gift.type = gift_type if gift_type else GIFT_TYPES.pick_random()
			_gift.arena = self
			add_child(_gift)
			_show_banner("GRANDMA'S HELP!", f.color.darkened(0.1), 0.9, "A present for %s" % f.stats.display_name)
			Audio.play("sparkle")


## Count the rounds everybody lost in a row. A draw changes nothing.
func _count_losses(winner: int) -> void:
	if winner < 0:
		return
	for f in fighters:
		_lost[Game.side_of(f.player_index)] = _lost.get(Game.side_of(f.player_index), 0)
	for side: int in _lost:
		_lost[side] = 0 if side == winner else _lost[side] + 1


## A line under the round number: match point if somebody is one win away, or else a house rule.
func _round_line() -> String:
	if Settings.wins_to_win == 1:
		return "WINNER TAKES ALL!"
	for i in wins.size():
		if wins[i] == Settings.wins_to_win - 1:
			return "MATCH POINT!"
	return ROUND_LINES.pick_random()


func _physics_process(delta: float) -> void:
	if _replay.playing:
		return
	for f in fighters:
		if f.alive and not level.kill_rect.has_point(f.torso.global_position):
			_ko_blast(f)
			_silly.flew_off(f)
			f.kill()
	_silly.update(fighters, delta)
	_update_sudden_death(delta)
	_update_weapons(delta)
	if not round_over and not fighters.is_empty():
		var left := _sides_left()
		if left.size() <= 1:
			_end_round(left[0] if left.size() == 1 else -1)


# --- Sudden death -----------------------------------------------------------

func _update_sudden_death(delta: float) -> void:
	if round_over or fighters.is_empty() or Settings.sudden_death <= 0:
		_clock.text = ""
		return
	_round_time += delta
	var over := _round_time - Settings.sudden_death
	if over < 0.0:
		var left := ceili(-over)
		var text := str(left) if left <= COUNTDOWN else ""
		if text != _clock.text:
			_clock.text = text
			if text != "":
				Audio.play("tick", -4.0, 1.0 if left > 3 else 1.3, 0.0)
		return
	if not _sudden:
		_sudden = true
		_clock.text = ""
		_weapon_timer = 0.0
		_show_banner("SUDDEN DEATH!", Color("c0392b"), 1.2, SUDDEN_LINES.pick_random())
		Audio.play("bell")
		Audio.play("thunder", -6.0)
		flash(Color(1.0, 0.4, 0.3), 0.3)
		_shake = maxf(_shake, 4.0)
	var k := clampf(over / SUDDEN_GROW_TIME, 0.0, 1.0)
	for f in fighters:
		f.knockback_scale = _daft.product("knockback") * lerpf(SUDDEN_KNOCKBACK.x, SUDDEN_KNOCKBACK.y, k)
		if over > HUNGER_DELAY:
			f.starve(HUNGER * delta)


# --- Weapons ----------------------------------------------------------------

func _update_weapons(delta: float) -> void:
	var weapons := get_tree().get_nodes_in_group("weapons")
	for w: Weapon in weapons:
		if w.holder == null and not level.kill_rect.has_point(w.global_position):
			w.queue_free()
	var drops: Dictionary = Settings.WEAPON_DROPS[Settings.weapon_drops]
	if not spawn_weapons or round_over or drops.most == 0:
		return
	var every: Vector2 = SUDDEN_WEAPON_INTERVAL if _sudden else WEAPON_INTERVAL * drops.every
	var most: int = SUDDEN_MAX_WEAPONS if _sudden else drops.most
	var only: GDScript = _daft.value("only", null)
	if only:
		most = _daft.value("most", most)
		every = _daft.value("every", every)
	_weapon_timer -= delta
	if _weapon_timer <= 0.0:
		_weapon_timer = randf_range(every.x, every.y)
		if weapons.filter(func(w: Weapon) -> bool: return w.counts_as_drop).size() < most:
			spawn_weapon(only if only else WEAPON_TYPES.pick_random(), Vector2(randf_range(level.drop_range.x, level.drop_range.y), -200))
	if _sudden:
		return   # no more healing (or soup, or coffee)
	_sushi_timer -= delta
	if _sushi_timer <= 0.0:
		_sushi_timer = randf_range(SUSHI_INTERVAL.x, SUSHI_INTERVAL.y)
		if not weapons.any(func(w: Weapon) -> bool: return w is Sushi and not w.is_queued_for_deletion()):
			spawn_weapon(SUSHI, Vector2(randf_range(level.drop_range.x, level.drop_range.y), -200))
	_soup_timer -= delta
	if _soup_timer <= 0.0:
		_soup_timer = randf_range(SOUP_INTERVAL.x, SOUP_INTERVAL.y)
		if not weapons.any(func(w: Weapon) -> bool: return w is Soup and w is not IrishCoffee and not w.is_queued_for_deletion()):
			spawn_weapon(SOUP, Vector2(randf_range(level.drop_range.x, level.drop_range.y), -200))
			_show_banner("GRANDMA'S SOUP!", Soup.SOUP.darkened(0.1), 0.9, "First come, first served")
	_coffee_timer -= delta
	if _coffee_timer <= 0.0:
		_coffee_timer = randf_range(COFFEE_INTERVAL.x, COFFEE_INTERVAL.y)
		if not weapons.any(func(w: Weapon) -> bool: return w is IrishCoffee and not w.is_queued_for_deletion()):
			spawn_weapon(COFFEE, Vector2(randf_range(level.drop_range.x, level.drop_range.y), -200))
			_show_banner("OMA'S IRISH COFFEE!", IrishCoffee.COFFEE_LIGHT.darkened(0.2), 0.9, "It puts hair on your chest")


func spawn_weapon(type: GDScript, at: Vector2) -> Weapon:
	var w: Weapon = type.new()
	w.position = at
	w.rotation = randf_range(-PI, PI)
	w.angular_velocity = randf_range(-6, 6)
	add_child(w)
	w.hit_landed.connect(_on_hit_landed)
	Audio.play_at("weapon_fall", at + Vector2(0, 150), -8.0, 1.0, 0.1)
	return w


## `side` won (see Game.side_of), or nobody did (-1).
func _end_round(side: int) -> void:
	round_over = true
	_end_freeze()
	_count_losses(side)
	var winners := _side(side)
	for f in winners:
		wins[f.player_index] += 1
	var by_ultimate := Time.get_ticks_msec() - _last_ult_ms < 4000
	# Slow-mo on the final KO, with the music muffled: nearly stopped for the impact frame, then easing out of it.
	# Somebody who flew off the screen (no _finisher) only gets a short, light slow-down.
	Audio.muffle_music(true)
	if _finisher:
		Engine.time_scale = 0.06
		await get_tree().create_timer(0.16, true, false, true).timeout
	Engine.time_scale = 0.28 if _finisher else 0.6
	await get_tree().create_timer(0.75, true, false, true).timeout
	Engine.time_scale = 1.0
	Audio.muffle_music(false, 0.6)
	# First the replay, then who won.
	await _replay.play(_last_out, _last_out_at, _last_flew, "REPLAY", Game.side_color(side) if side >= 0 else LOGO_BLUE)
	if not is_inside_tree():
		return   # quit from the pause menu
	if not winners.is_empty():
		var who: String = Game.TEAM_NAMES[side] if Game.team_match else winners[0].stats.display_name
		_show_banner("%s WINS!" % who.to_upper(), Game.side_color(side).darkened(0.1), 0.0, WIN_LINES.pick_random())
		Audio.play("win", -2.0)
		_confetti(Game.side_color(side))
		if by_ultimate:   # extra confetti
			var half := VIEW_SIZE / (2.0 * _camera.zoom.x)
			Vfx.confetti(self, Rect2(_camera.position - half, half * 2.0), 160, winners[0].stats.vfx_color)
	else:
		_show_banner("DRAW!")
		Audio.play("draw")
	if not winners.is_empty() and wins[winners[0].player_index] >= Settings.wins_to_win:
		await get_tree().create_timer(0.4).timeout
		await _match_won(winners)
		return
	await get_tree().create_timer(2.0).timeout
	_start_round()


var _hidden: Array[CanvasItem] = []


## The replay has the screen to itself. (A pause menu that opens during it still shows.)
func _on_replay_began() -> void:
	_base_zoom = _replay.zoom   # a cut, not a pan
	_camera.position = _replay.focus
	for item: CanvasItem in _hud_layer.get_children():
		if item.visible and item is not PauseMenu and not _cinema.is_pass(item):
			item.visible = false
			_hidden.append(item)


func _on_replay_hit(at: Vector2) -> void:
	_cinema.ripple(at, 1.2)
	_cinema.punch(0.5)
	_shake = maxf(_shake, 3.0)
	Audio.play("kaboom", -12.0, 0.7, 0.0)


func _unhide_hud() -> void:
	for item in _hidden:
		if is_instance_valid(item):
			item.visible = true
	_hidden.clear()


## First to Settings.wins_to_win rounds: a big finale with everybody on the podium (VictoryPodium), then the MatchMenu
## (rematch, next stage or other fighters).
func _match_won(winners: Array[Fighter]) -> void:
	await get_tree().create_timer(0.6).timeout
	var col := Game.side_color(Game.side_of(winners[0].player_index))
	var names := " & ".join(winners.map(func(f: Fighter) -> String: return f.stats.display_name.to_upper()))
	var verb := "WINS" if winners.size() == 1 else "WIN"
	var finale := Control.new()
	finale.size = VIEW_SIZE
	finale.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := [0.0]
	var shown := [1.0]   # the award cards make way for the menu
	var awards := _finale_awards()
	var podium := VictoryPodium.new()
	podium.setup(fighters, wins)
	var awards_at := podium.reveal_time() + 0.4
	finale.draw.connect(func() -> void:
		finale.draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.04, 0.05, 0.12, 0.72))
		MenuArt.sunburst(finale, Vector2(VIEW_SIZE.x / 2.0, 150), 420.0, 24, t[0] * 0.3, Color(0, 0, 0, 0),
				Color(col.lightened(0.4), 0.18))
		MenuArt.logo_text(finale, Vector2(VIEW_SIZE.x / 2.0, 52), "%s %s THE MATCH!" % [names, verb],
				26 if winners.size() == 1 else 22, t[0], 1.5, -1.0, MenuArt.GOLD, col.darkened(0.3))
		_draw_awards(finale, awards, t[0] - awards_at, shown[0]))
	finale.process_mode = Node.PROCESS_MODE_ALWAYS
	_hud_layer.add_child(finale)
	finale.add_child(podium)
	_announcer.clear()
	podium.winner_shown.connect(func() -> void:
		Audio.play("win")
		Audio.play("crowd_cheer", -6.0)
		_confetti(col))
	finale.create_tween().tween_method(func(v: float) -> void:
		t[0] = v
		finale.queue_redraw(), 0.0, 12.0, 12.0)
	# Leave time to read the awards. Punch, A or Enter goes on sooner.
	var wait := awards_at + 2.3 + 0.7 * awards.size()
	var waited := 0.0
	while waited < wait and not (waited > podium.reveal_time() and _go_on_pressed()):
		await get_tree().process_frame
		if not is_inside_tree():
			return   # quit from the pause menu
		if not get_tree().paused:
			waited += get_process_delta_time()
	var menu := MatchMenu.new()
	menu.stage = Game.id_of_script(level.get_script())
	menu.stage_repicked = Game.level_id != _stage_pick
	_hud_layer.add_child(menu)
	finale.create_tween().tween_method(func(v: float) -> void:
		shown[0] = v
		finale.queue_redraw(), 1.0, 0.0, 0.2)


func _go_on_pressed() -> bool:
	if get_tree().paused:
		return false
	return InputManager.anyone_confirmed()


## What the finale lists (MAX_AWARDS at most): a silly award for everyone, then the achievements earned this match, new
## ones first.
func _finale_awards() -> Array[Dictionary]:
	var list := _silly.hand_out(fighters.map(func(f: Fighter) -> int: return f.player_index), _round)
	for fresh: bool in [true, false]:
		for entry in Achievements.match_awards:
			if entry.new == fresh:
				var info: Dictionary = Achievements.LIST[entry.id]
				list.append({"id": entry.id, "title": info.title, "text": info.text, "value": "x%d" % entry.count,
						"player": entry.player, "new": fresh, "achievement": true})
	return list.slice(0, MAX_AWARDS)


## The awards as cards under the podium (up to three rows, filled left to right), sliding in one after another.
func _draw_awards(ci: CanvasItem, list: Array[Dictionary], t: float, alpha := 1.0) -> void:
	var font := SuburbArt.heading_font()
	var cols := 1 if list.size() <= 3 else 2
	var gap := 10.0
	var card := Vector2(270 if cols == 1 else 290, 24)
	var left := (VIEW_SIZE.x - card.x * cols - gap * (cols - 1)) / 2.0
	var stagger := 0.35 if cols == 1 else 0.22
	for i in list.size():
		var k := clampf((t - i * stagger) / 0.25, 0.0, 1.0) * alpha   # each card slides up and fades in
		if k <= 0.0:
			break
		var entry: Dictionary = list[i]
		var pcol := Game.player_color(entry.player)
		var r := Rect2(Vector2(left + (i % cols) * (card.x + gap), 273 + (i / cols) * 28 + (1.0 - k) * 10.0), card)
		ci.draw_rect(r.grow(2), Color(MenuArt.INK, k))
		ci.draw_rect(r.grow(1), Color(GOLD, k))
		ci.draw_rect(r, Color(0.1, 0.08, 0.18, 0.92 * k))
		ci.draw_rect(Rect2(r.position + Vector2(0, 1), Vector2(card.x, 1)), Color(1, 1, 1, 0.08 * k))
		# The badge pops in (a little overshoot) and sits on the card's left edge.
		var pop := 1.0 + 0.35 * sin(clampf((t - 0.1 - i * stagger) / 0.3, 0.0, 1.0) * PI)
		var badge := r.position + Vector2(13, card.y / 2.0)
		if entry.has("achievement"):
			Achievements.draw_icon(ci, entry.id, badge, 13.0 * pop * k, k)
		else:
			SillyAwards.draw_icon(ci, entry.id, badge, 13.0 * pop * k, k)
		var x := r.position.x + 32
		var times: String = entry.value
		var tw := font.get_string_size(times, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var room := card.x - 72 - tw
		ci.draw_string(font, Vector2(x, r.position.y + 11), entry.title, HORIZONTAL_ALIGNMENT_LEFT,
				room, 10, Color(GOLD, k))
		ci.draw_string(ThemeDB.fallback_font, Vector2(x, r.position.y + 20), entry.text,
				HORIZONTAL_ALIGNMENT_LEFT, room, 7, Color(1, 1, 1, 0.8 * k))
		# How often, then who earned it: a tag in the player's colour on the right.
		var tp := Vector2(r.end.x - 36 - tw, r.position.y + 17)
		ci.draw_string_outline(font, tp, times, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(MenuArt.INK, k))
		ci.draw_string(font, tp, times, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, k))
		if entry.get("new", false):
			# A NEW! ribbon on the card's top edge, the first time it was ever unlocked.
			var nw := font.get_string_size("NEW!", HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x
			var nr := Rect2(Vector2(r.end.x - 40 - nw - 4, r.position.y - 5), Vector2(nw + 6, 9))
			ci.draw_rect(nr.grow(1), Color(MenuArt.INK, k))
			ci.draw_rect(nr, Color(Color("ff7a59"), k))
			ci.draw_string(font, nr.position + Vector2(3, 7.5), "NEW!", HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(1, 1, 1, k))
		var tag := Rect2(r.end - Vector2(30, card.y - 5), Vector2(24, 14))
		ci.draw_rect(tag.grow(1), Color(MenuArt.INK, k))
		ci.draw_rect(tag, Color(pcol, k))
		var label := "P%d" % (entry.player + 1)
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		ci.draw_string(font, tag.position + Vector2((tag.size.x - w) / 2.0, 11), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, k))


func _on_hit_landed(strength: float, at: Vector2, color: Color) -> void:
	_shake = maxf(_shake, 1.0 + strength * 2.0)
	Vfx.burst(self, at, color, strength)
	if strength >= 1.0:
		_cinema.ripple(at, clampf(strength * 0.3, 0.25, 1.4))
	if strength >= 2.0:
		_cinema.punch(clampf(strength * 0.2, 0.3, 1.0))
	if strength >= 2.0:
		flash(Color.WHITE, clampf(strength * 0.06, 0.1, 0.3))
		_zoom_kick = maxf(_zoom_kick, clampf(strength * 0.03, 0.04, 0.12))
	if round_over or _frozen():
		return
	# Hit-stop: freeze for a few frames to sell the impact.
	Engine.time_scale = 0.05
	await get_tree().create_timer(0.04 + strength * 0.02, true, false, true).timeout
	if not round_over and not _frozen():
		Engine.time_scale = 1.0


## A fighter took a hit: count the combo, shove the camera along with a hard one and buzz both players' pads.
func _on_took_hit(victim: Fighter, damage: float, knockback: Vector2, _part: RigidBody2D, heavy: bool) -> void:
	var attacker := victim.last_attacker()
	_replay.note_hit(victim, attacker)
	_combos.hit(attacker, victim)
	var k := clampf(damage / 25.0, 0.1, 1.0)
	InputManager.rumble(victim.player_index, 0.3 + k * 0.5, k if heavy else 0.0, 0.12 + 0.22 * k)
	if attacker and attacker != victim:
		InputManager.rumble(attacker.player_index, 0.25 + 0.3 * k, 0.0, 0.08)
	if heavy:
		_kick_v += knockback.limit_length(900.0) * 0.35 * Settings.shake


# --- Ultimates --------------------------------------------------------------

## The super-freeze: time nearly stops, the world darkens behind the caster, the camera pushes in and the
## cut-in banner slides across. Then time snaps back and the ultimate plays out.
func _on_ultimate_started(f: Fighter, title: String) -> void:
	if round_over:
		return
	_last_ult_ms = Time.get_ticks_msec()
	_freezing = true
	_freeze_id += 1
	var id := _freeze_id
	if _focus and is_instance_valid(_focus):
		_focus.z_index = 0
	_focus = f
	f.z_index = 30   # above the darkening
	Engine.time_scale = 0.05
	_set_dim(0.62, 0.08)
	_zoom_kick = maxf(_zoom_kick, 0.3)
	flash(f.stats.vfx_color.lightened(0.6), 0.35, 0.25)
	Vfx.burst(self, f.torso.global_position, f.stats.vfx_color, 3.0)
	_cinema.focus_lines(f.torso.global_position, f.stats.vfx_color.lightened(0.75), Ultimate.FREEZE_TIME - 0.1)
	_cinema.ripple(f.torso.global_position, 1.6)
	InputManager.rumble(f.player_index, 0.6, 0.8, 0.4)
	Audio.play("ult_start", -1.0, 1.0, 0.0)
	var cut := UltCutIn.new()
	cut.fighter_id = f.fighter_id()
	cut.title = title
	cut.color = f.stats.vfx_color
	cut.player_color = Game.player_color(f.player_index)
	_hud_layer.add_child(cut)
	await get_tree().create_timer(Ultimate.FREEZE_TIME, true, false, true).timeout
	if id == _freeze_id:
		_end_freeze()


func _end_freeze() -> void:
	if _focus and is_instance_valid(_focus):
		_focus.z_index = 0
	_focus = null
	_set_dim(0.0, 0.2)
	_freezing = false
	if not round_over:
		Engine.time_scale = 1.0


func _frozen() -> bool:
	return _freezing


func _set_dim(alpha: float, time: float) -> void:
	var tween := _dim.create_tween().set_ignore_time_scale()
	tween.tween_method(func(a: float) -> void:
		_dim_alpha = a
		_dim.queue_redraw(), _dim_alpha, alpha, time)


## A small blast of light at the screen edge where a fighter flew out. Kept modest, also when it decides the round: no
## impact frame, and the camera doesn't chase them (that's for a knockout by damage, see _finish_shot).
func _ko_blast(f: Fighter) -> void:
	var half := VIEW_SIZE / (2.0 * _camera.zoom.x)
	var view := Rect2(_camera.position - half, half * 2.0)
	var p := f.torso.global_position
	var at := Vector2(clampf(p.x, view.position.x, view.end.x), clampf(p.y, view.position.y, view.end.y))
	Vfx.ko_blast(self, at, view.get_center() - at, f.stats.vfx_color)
	_cinema.ripple(at, 0.8)
	_cinema.punch(0.3)
	_shake = maxf(_shake, 2.5)
	Audio.play_at("ko", at, -5.0)
	flash(f.stats.vfx_color.lightened(0.5), 0.12)


## A fighter knocked out by damage (not by flying off the screen): a K.O.! bubble and a puff of smoke.
func _on_fighter_died(f: Fighter) -> void:
	if not round_over and not _first_out.has(Game.side_of(f.player_index)):
		_first_out[Game.side_of(f.player_index)] = f.player_index
	if not round_over:
		_last_out = f
		_last_out_at = _replay.now()
		_last_flew = not level.kill_rect.has_point(f.torso.global_position)
	if not level.kill_rect.has_point(f.torso.global_position):
		return
	var at := f.torso.global_position
	Vfx.comic_word(self, at + Vector2(0, -20), "K.O.!", Color("ff5a5f"), true)
	Vfx.smoke(self, at, 10)
	Vfx.sparks(self, at, f.stats.vfx_color, 14, 240.0)
	Audio.play_at("ko", at, -4.0)
	_shake = maxf(_shake, 5.0)
	flash(Color.WHITE, 0.3)
	_cinema.ripple(at, 1.6)
	_cinema.punch(0.8)
	_finish_shot(f, at)


## The knockout that decides the round gets the full treatment: an impact frame in the hitter's colour, focus lines
## and a camera that closes in on the victim.
func _finish_shot(f: Fighter, at: Vector2) -> void:
	if round_over or _sides_left(f).size() > 1:
		return
	var by := f.last_attacker()
	var col: Color = by.stats.vfx_color if by else f.stats.vfx_color
	_finisher = f
	_cinema.impact_frame(at, col)
	_cinema.focus_lines(at, col.lightened(0.7), 0.55)
	Audio.play("kaboom", -8.0, 0.8, 0.0)


## Flash the whole screen a colour, fading out quickly.
func flash(col: Color, alpha: float, time := 0.18) -> void:
	if not Settings.flashes:
		return
	if _flash_tween:
		_flash_tween.kill()
	_flash_rect.color = Color(col, alpha)
	_flash_rect.visible = not _replay.playing   # (only while it flashes: a clear one still costs a full screen of blending)
	_flash_tween = _flash_rect.create_tween().set_ignore_time_scale()
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, time)
	_flash_tween.tween_callback(_flash_rect.hide)


func _confetti(tint: Color) -> void:
	var half := VIEW_SIZE / (2.0 * _camera.zoom.x)
	var view := Rect2(_camera.position - half, half * 2.0)
	Vfx.confetti(self, view, 90, tint)
	Audio.play("sparkle", -4.0)


# --- Camera -----------------------------------------------------------------

func _process(delta: float) -> void:
	_update_hud()
	_update_camera(delta)


func _update_camera(delta: float) -> void:
	var box := Rect2()
	var first := true
	for f in fighters:
		if not f.alive or not level.kill_rect.has_point(f.torso.global_position):
			continue
		var p := f.torso.global_position
		if first:
			box = Rect2(p, Vector2.ZERO)
			first = false
		else:
			box = box.expand(p)
	if first:
		box = Rect2(Vector2.ZERO, Vector2.ZERO)
	box = box.grow_individual(140, 110, 140, 80)
	# Zoom out as the fighters spread apart, down to the zoom that shows the level's whole view rect.
	var limits := level.view_rect
	var min_zoom := maxf(VIEW_SIZE.x / limits.size.x, VIEW_SIZE.y / limits.size.y)
	var zoom := clampf(minf(VIEW_SIZE.x / box.size.x, VIEW_SIZE.y / box.size.y), min_zoom, 1.8)
	var t := 1.0 - exp(-4.0 * delta)
	if _focus and is_instance_valid(_focus) and _focus.alive:
		# The super-freeze: push in on the caster, on real time (the game is nearly paused).
		var real := delta / maxf(Engine.time_scale, 0.05)
		t = 1.0 - exp(-12.0 * real)
		box = Rect2(_focus.torso.global_position, Vector2.ZERO)
		zoom = clampf(_base_zoom + 0.35, 1.0, 2.2)
	var now := Time.get_ticks_usec()
	var real_delta := clampf((now - _last_real_us) / 1000000.0, 0.0, 0.05)
	_last_real_us = now
	if round_over and _finisher and is_instance_valid(_finisher) and Engine.time_scale < 1.0:
		# The deciding knockout: a quick push toward the victim, on real time.
		t = 1.0 - exp(-7.0 * real_delta)
		box = Rect2(_finisher.torso.global_position, Vector2.ZERO)
		zoom = 1.9
	if _replay.playing:
		t = 1.0 - exp(-12.0 * real_delta)
		box = Rect2(_replay.focus, Vector2.ZERO)
		zoom = _replay.zoom
	_base_zoom = lerpf(_base_zoom, zoom, t)
	# A quick punch-in on big hits (on real time, so it still plays out during hit-stop).
	_zoom_kick = move_toward(_zoom_kick, 0.0, delta / maxf(Engine.time_scale, 0.05) * 0.5)
	_camera.zoom = Vector2.ONE * (_base_zoom + _zoom_kick)
	# Keep the camera inside the level's view rect: zoomed all the way out it sits at its centre.
	var half := VIEW_SIZE / (2.0 * _camera.zoom.x)
	var center := box.get_center()
	center.x = clampf(center.x, limits.position.x + half.x, limits.end.x - half.x)
	center.y = clampf(center.y, limits.position.y + half.y, limits.end.y - half.y)
	_camera.position = _camera.position.lerp(center, t)
	# The shake: smooth noise rather than random jumps, with a little roll, fading fast at first. The kick is a spring.
	_shake = maxf(_shake - (6.0 + _shake * 5.0) * real_delta, 0.0)
	_shake_t += real_delta
	_kick_v += (-_kick * 420.0 - _kick_v * 26.0) * real_delta
	_kick += _kick_v * real_delta
	var amount := _shake * Settings.shake
	_camera.offset = _kick + Vector2(_shake_noise.get_noise_2d(_shake_t * 22.0, 0.0),
			_shake_noise.get_noise_2d(0.0, _shake_t * 22.0 + 50.0)) * amount * 2.0
	_camera.rotation = _shake_noise.get_noise_2d(_shake_t * 16.0, 90.0) * amount * 0.004
