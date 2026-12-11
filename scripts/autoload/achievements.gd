extends Node
## Achievements: earned any number of times, unlocked for good the first time (saved to
## user://achievements.cfg). Nothing is announced mid-fight; the match finale lists who earned what
## during the match and how often (see `match_awards`).
## Gameplay code calls `Achievements.unlock("id", fighter)`.

const PATH := "user://achievements.cfg"

## Every achievement, in display order.
const LIST := {
	"towel_butt": {"title": "Locker Room Legend", "text": "Snap someone's butt with the towel"},
	"snowball_face": {"title": "Face Full of Winter", "text": "Hit someone in the face with a snowball"},
	"kick_groin": {"title": "Family Jewels", "text": "Kick someone in the groin"},
}

var _unlocked := {}            # id -> unix time it was unlocked
## Earned during the current match, in the order first earned:
## [{"id": String, "player": int, "count": int, "new": bool (first time ever)}].
var match_awards: Array[Dictionary] = []
## Debug runs (headless sims) never touch the saved file.
var _enabled := true


func _ready() -> void:
	_enabled = DisplayServer.get_name() != "headless"
	_load()


func is_unlocked(id: String) -> bool:
	return _unlocked.has(id)


## Called when a new match starts.
func begin_match() -> void:
	match_awards.clear()


## Award an achievement to the fighter who earned it (counted per match; unlocked for good the first time).
func unlock(id: String, by: Fighter) -> void:
	if not _enabled or not LIST.has(id) or by == null:
		return
	for award in match_awards:
		if award.id == id and award.player == by.player_index:
			award.count += 1
			return
	var first := not _unlocked.has(id)
	match_awards.append({"id": id, "player": by.player_index, "count": 1, "new": first})
	if first:
		_unlocked[id] = int(Time.get_unix_time_from_system())
		_save()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK or not cfg.has_section("unlocked"):
		return
	for id in cfg.get_section_keys("unlocked"):
		_unlocked[id] = cfg.get_value("unlocked", id, 0)


func _save() -> void:
	var cfg := ConfigFile.new()
	for id: String in _unlocked:
		cfg.set_value("unlocked", id, _unlocked[id])
	cfg.save(PATH)


# --- Icons ------------------------------------------------------------------

const INK := Color("1e1820")
const SKIN := Color("f2c4a0")
const SKIN_DARK := Color("d89a78")
const TOWEL := Color("3fb8af")
const TOWEL_STRIPE := Color("f4f1e8")
const SNOW := Color("f4f8ff")
const SNOW_SHADE := Color("b8cce8")
const SHOE := Color("e04040")
const STAR := Color("f2c94c")


## Draw the achievement's badge (a round medallion with a little picture) centred on `c`, `r` in radius.
static func draw_icon(ci: CanvasItem, id: String, c: Vector2, r: float, alpha := 1.0) -> void:
	var a := func(col: Color) -> Color: return Color(col, col.a * alpha)
	ci.draw_circle(c, r + 1.5, a.call(INK))
	ci.draw_circle(c, r + 0.5, a.call(STAR))
	ci.draw_circle(c, r - 0.8, a.call(Color("3a2f5c")))
	ci.draw_circle(c + Vector2(0, -r * 0.35), r * 0.55, a.call(Color(1, 1, 1, 0.08)))
	var u := r / 10.0   # icon unit: the art below is laid out on a 20 x 20 grid
	match id:
		"towel_butt":
			# A butt, with a fresh red welt, and the tip of a towel cracking at it.
			for side in [-1.0, 1.0]:
				ci.draw_circle(c + Vector2(side * 3.2, 1.5) * u, 4.4 * u, a.call(INK))
			for side in [-1.0, 1.0]:
				ci.draw_circle(c + Vector2(side * 3.2, 1.5) * u, 3.7 * u, a.call(SKIN))
			ci.draw_line(c + Vector2(0, -1.5) * u, c + Vector2(0, 4.5) * u, a.call(SKIN_DARK), 0.9 * u)
			ci.draw_circle(c + Vector2(3.6, 1.0) * u, 1.6 * u, a.call(Color("ff6a6a")))
			var tip := [Vector2(-9, -7), Vector2(-5, -6.5), Vector2(-2, -4.5), Vector2(1, -2.5)]
			for i in tip.size() - 1:
				ci.draw_line(c + tip[i] * u, c + tip[i + 1] * u, a.call(INK), 3.2 * u)
			for i in tip.size() - 1:
				ci.draw_line(c + tip[i] * u, c + tip[i + 1] * u, a.call(TOWEL if i != 1 else TOWEL_STRIPE), 2.0 * u)
			for k in 3:
				var d := Vector2.from_angle(-0.9 + k * 0.6)
				ci.draw_line(c + Vector2(3.5, -4.5) * u + d * 1.5 * u, c + Vector2(3.5, -4.5) * u + d * 4.0 * u,
						a.call(Color.WHITE), 0.9 * u)
		"snowball_face":
			# A face with squeezed-shut eyes and a snowball bursting on its cheek.
			ci.draw_circle(c + Vector2(-1.5, 1) * u, 6.3 * u, a.call(INK))
			ci.draw_circle(c + Vector2(-1.5, 1) * u, 5.6 * u, a.call(SKIN))
			for x in [-4.0, -0.5]:
				var e := c + Vector2(x, -0.5) * u
				ci.draw_line(e + Vector2(-1, -1) * u, e + Vector2(1, 0) * u, a.call(INK), 0.8 * u)
				ci.draw_line(e + Vector2(1, 0) * u, e + Vector2(-1, 1) * u, a.call(INK), 0.8 * u)
			ci.draw_arc(c + Vector2(-2, 4.5) * u, 1.3 * u, PI, TAU, 6, a.call(INK), 0.8 * u)
			var hit := c + Vector2(4, -1) * u
			for k in 7:
				var d := Vector2.from_angle(TAU * k / 7.0 + 0.2)
				ci.draw_circle(hit + d * 3.6 * u, (1.1 + 0.4 * (k % 2)) * u, a.call(SNOW))
			ci.draw_circle(hit, 3.6 * u, a.call(INK))
			ci.draw_circle(hit, 3.0 * u, a.call(SNOW))
			ci.draw_circle(hit + Vector2(0.8, 0.9) * u, 1.6 * u, a.call(SNOW_SHADE))
		"kick_groin":
			# A sneaker kicking up into a gold DING star.
			var star := c + Vector2(3.5, -3.5) * u
			var pts := PackedVector2Array()
			for k in 10:
				pts.append(star + Vector2.from_angle(-PI / 2.0 + TAU * k / 10.0) * (5.2 if k % 2 == 0 else 2.4) * u)
			var outline := PackedVector2Array()
			for k in 10:
				outline.append(star + Vector2.from_angle(-PI / 2.0 + TAU * k / 10.0) * (6.2 if k % 2 == 0 else 3.2) * u)
			ci.draw_colored_polygon(outline, a.call(INK))
			ci.draw_colored_polygon(pts, a.call(STAR))
			var shoe := PackedVector2Array([Vector2(-7, 2), Vector2(-3, -2), Vector2(1, 0), Vector2(2, 3),
					Vector2(0, 5.5), Vector2(-5, 6.5), Vector2(-8, 5)])
			var ink := PackedVector2Array()
			var fill := PackedVector2Array()
			for p: Vector2 in shoe:
				ink.append(c + (p + (p - Vector2(-3, 3)).normalized() * 1.0) * u)
				fill.append(c + p * u)
			ci.draw_colored_polygon(ink, a.call(INK))
			ci.draw_colored_polygon(fill, a.call(SHOE))
			ci.draw_line(c + Vector2(-7.5, 5) * u, c + Vector2(0, 4.6) * u, a.call(Color.WHITE), 1.1 * u)
			ci.draw_line(c + Vector2(-4, 0) * u, c + Vector2(-2, 1.5) * u, a.call(Color.WHITE), 0.7 * u)
			for k in 3:
				var y := 6.0 + k * 2.2
				ci.draw_line(c + Vector2(-9.5, y - 5) * u, c + Vector2(-13, y - 3.5) * u, a.call(Color(1, 1, 1, 0.6)), 0.7 * u)
