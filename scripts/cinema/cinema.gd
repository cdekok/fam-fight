class_name Cinema
extends CanvasLayer
## The film look over a scene: one full-screen shader pass (cinema.gdshader) between the world and the HUD, plus the
## short effects that ride on it. A stage picks its colour grade with `look()`.
##   cinema.ripple(world_position, 1.0)      # a shockwave that bends the picture
##   cinema.punch(0.6)                       # colour fringing that snaps back
##   cinema.focus_lines(world_position, col, 0.4)
##   cinema.impact_frame(world_position, col)
## Everything runs on real time, so it plays through hit-stop and slow-mo. Settings.effects turns parts of it off:
## "low" drops the pass altogether; Settings.flashes off drops the impact frame.

const SHADER := preload("res://scripts/cinema/cinema.gdshader")
## Godot copies the screen's whole mipmap chain for a shader that asks for it, even while the bloom that reads it is off.
static var _plain_shader: Shader     # the same without mipmaps, for when there is no bloom
const MAX_RIPPLES := 4
const RIPPLE_TIME := 0.5

## Colour grades by mood. Every key is a shader uniform.
const LOOKS := {
	"sunny": {"shadow_tint": Color(0.9, 0.93, 1.1), "light_tint": Color(1.02, 1.0, 0.985), "contrast": 0.3,
			"saturation": 1.22, "bloom": 0.2, "bloom_threshold": 0.78, "vignette": 0.38},
	"winter": {"shadow_tint": Color(0.86, 0.92, 1.16), "light_tint": Color(0.97, 0.98, 1.02), "contrast": 0.4,
			"saturation": 1.3, "bloom": 0.12, "bloom_threshold": 0.86, "vignette": 0.42},
	"frozen": {"shadow_tint": Color(0.68, 0.88, 1.3), "light_tint": Color(0.78, 0.93, 1.1), "contrast": 0.3,
			"saturation": 0.72, "bloom": 0.12, "bloom_threshold": 0.86, "vignette": 0.45},   # an ice round (SillyRounds)
	"cosy": {"shadow_tint": Color(0.96, 0.9, 1.06), "light_tint": Color(1.03, 1.0, 0.95), "contrast": 0.32,
			"saturation": 1.14, "bloom": 0.4, "bloom_threshold": 0.7, "vignette": 0.48},
	"menu": {"shadow_tint": Color(0.92, 0.92, 1.1), "light_tint": Color(1.05, 1.01, 0.92), "contrast": 0.3,
			"saturation": 1.22, "bloom": 0.4, "bloom_threshold": 0.72, "vignette": 0.55},
}

var _rect: ColorRect
var _mat: ShaderMaterial
var _ripples: Array[Vector4] = []   # world x, world y, age, strength
var _fringe := 0.0
var _lines := 0.0
var _lines_time := 0.0
var _impact := 0.0
var _focus := Vector2.ZERO          # world position
var _last_us := 0
var _clock := 0.0
var _sent := {}                     # the last value sent per uniform (most of them rarely change)


func _init() -> void:
	layer = 1
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_rect = ColorRect.new()
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	Settings.graphics_changed.connect(_apply_quality)
	_apply_quality()


## Moves the pass to the bottom of the layer that comes right over it. It looks the same, but every CanvasLayer with
## something on it is a render pass of its own that loads and resolves the whole anti-aliased screen: about a
## fifth of what the graphics card does in a frame.
func share_layer(over: CanvasLayer) -> void:
	_rect.reparent(over, false)
	over.move_child(_rect, 0)


## Whether `item` is the film pass itself (which stays when the rest of a shared layer is hidden).
func is_pass(item: CanvasItem) -> bool:
	return item == _rect


func _apply_quality() -> void:
	_rect.visible = Settings.effects != "low"
	_mat.shader = SHADER if Settings.effects == "high" else _without_mipmaps()
	_send("bloom", _look.get("bloom", 0.3) if Settings.effects == "high" else 0.0)


static func _without_mipmaps() -> Shader:
	if _plain_shader == null:
		_plain_shader = Shader.new()
		_plain_shader.code = SHADER.code.replace("filter_linear_mipmap", "filter_linear")
	return _plain_shader


var _look: Dictionary = LOOKS.sunny


func look(mood: String) -> void:
	_look = LOOKS.get(mood, LOOKS.sunny)
	for key: String in _look:
		var v: Variant = _look[key]
		_mat.set_shader_parameter(key, Vector3(v.r, v.g, v.b) if v is Color else v)
	_apply_quality()


## A shockwave spreading from a world position. `power` 1 is a solid hit, 3 an explosion.
func ripple(at: Vector2, power := 1.0) -> void:
	if not _rect.visible:
		return
	if _ripples.size() >= MAX_RIPPLES:
		_ripples.pop_front()
	_ripples.append(Vector4(at.x, at.y, 0.0, minf(power, 3.0)))


func punch(amount: float) -> void:
	_fringe = maxf(_fringe, amount)


func focus_lines(at: Vector2, col: Color, time: float) -> void:
	_focus = at
	_lines = 1.0
	_lines_time = time
	_mat.set_shader_parameter("line_color", col)


## The comic frame of a finishing blow: about a tenth of a second in two tones.
func impact_frame(at: Vector2, col: Color) -> void:
	if not Settings.flashes:
		return
	_focus = at
	_impact = 1.0
	_mat.set_shader_parameter("impact_color", col)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real := clampf((now - _last_us) / 1000000.0, 0.0, 0.05)
	_last_us = now
	if not _rect.visible or get_tree().paused:
		return
	_clock += real
	var view := get_viewport()
	var size := view.get_visible_rect().size
	var to_uv := view.get_canvas_transform()
	var packed := PackedVector4Array()
	for i in _ripples.size():
		_ripples[i].z += real
	_ripples = _ripples.filter(func(r: Vector4) -> bool: return r.z < RIPPLE_TIME)
	for r in _ripples:
		var k := r.z / RIPPLE_TIME
		var uv := to_uv * Vector2(r.x, r.y) / size
		packed.append(Vector4(uv.x, uv.y, ease(k, 0.55) * (0.22 + 0.16 * r.w), 0.016 * r.w * (1.0 - k)))
	if not packed.is_empty():
		packed.resize(MAX_RIPPLES)
		_mat.set_shader_parameter("ripples", packed)
	_send("ripple_count", _ripples.size())
	_fringe = move_toward(_fringe, 0.0, real * 3.5)
	_send("fringe", _fringe * 0.014)
	_lines_time -= real
	if _lines_time <= 0.0:
		_lines = move_toward(_lines, 0.0, real * 5.0)
	_send("lines", _lines)
	# Held for a few frames, then gone quickly.
	_impact = move_toward(_impact, 0.0, real * 7.0)
	_send("impact", smoothstep(0.0, 0.55, _impact))
	if _lines > 0.0 or _impact > 0.0:
		_send("focus", to_uv * _focus / size)
		_send("time", fmod(_clock, 100.0))


func _send(uniform: String, value: Variant) -> void:
	if _sent.get(uniform) != value:
		_sent[uniform] = value
		_mat.set_shader_parameter(uniform, value)
