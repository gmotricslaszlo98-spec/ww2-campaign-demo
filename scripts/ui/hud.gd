extends CanvasLayer
## HUD: crosshair, hit marker, ammunition, control hints, and the asset
## credits screen (F1). The CC-BY licence of the Sketchfab models requires showing credits.

const CREDIT_FILES := ["res://assets/sketchfab/CREDITS.md", "res://assets/polyhaven/CREDITS.md", "res://assets/audio/CREDITS.md"]

const HINT_SECONDS := 25.0

var _weapon: Label
var _ammo: Label
var _hint: Label
var _notice: Label
var _crosshair: Control
var _holder: Node3D
var _marker := 0.0
var _marker_colour := Color.WHITE
var _shown_for := 0.0
var _credits: PanelContainer


func _ready() -> void:
	_weapon = _label(Vector2(24, -64), 22)
	_weapon.anchor_top = 1.0
	_weapon.anchor_bottom = 1.0
	_hint = _label(Vector2(24, -34), 14)
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.text = "Left mouse: fire    Right mouse: aim (+Shift: steady)    R: reload    1-4 / wheel: weapons    Shift: sprint    F1: credits    Esc: free mouse"
	_hint.modulate = Color(1, 1, 1, 0.7)

	_ammo = _label(Vector2(-260, -76), 36)
	_ammo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo.offset_left = -260
	_ammo.offset_right = -28
	_ammo.offset_top = -76
	_ammo.offset_bottom = -24
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_notice = _label(Vector2.ZERO, 18)
	_notice.set_anchors_preset(Control.PRESET_CENTER)
	_notice.offset_left = -200
	_notice.offset_right = 200
	_notice.offset_top = 90
	_notice.offset_bottom = 120
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var build := _label(Vector2(24, 16), 14)
	build.text = "Build " + str(ProjectSettings.get_setting("application/config/version"))
	build.modulate = Color(1, 1, 1, 0.55)

	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	add_child(_crosshair)

	_credits = PanelContainer.new()
	_credits.set_anchors_preset(Control.PRESET_FULL_RECT)
	_credits.offset_left = 80
	_credits.offset_right = -80
	_credits.offset_top = 60
	_credits.offset_bottom = -60
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.05, 0.88)
	style.set_content_margin_all(24)
	_credits.add_theme_stylebox_override("panel", style)
	var text := RichTextLabel.new()
	text.bbcode_enabled = false
	text.scroll_active = true
	text.text = "CREDITS  (F1 to close)\n\nCode: MIT. Third-party assets:\n\n" + _read_credits()
	_credits.add_child(text)
	_credits.visible = false
	add_child(_credits)

	_holder = get_parent().get_node_or_null("Head/Camera3D/WeaponHolder")
	if _holder:
		_holder.weapon_changed.connect(func(n: String) -> void: _weapon.text = n)
		_holder.ammo_changed.connect(_show_ammo)
		_holder.hit_landed.connect(_show_hit)
		if _holder.current >= 0:
			_weapon.text = _holder.WEAPONS[_holder.current][0]
			_show_ammo(_holder.stats["magazine"], _holder.stats["reserve"])


func _process(delta: float) -> void:
	_marker = move_toward(_marker, 0.0, delta * 4.0)
	_shown_for += delta
	_hint.modulate.a = 0.7 * clampf(HINT_SECONDS - _shown_for, 0.0, 1.0)
	_notice.visible = _holder.state != _holder.State.RELOADING
	_crosshair.queue_redraw()


func _show_ammo(in_magazine: int, reserve: int) -> void:
	_ammo.text = "%d / %d" % [in_magazine, reserve]
	var low: bool = in_magazine <= int(_holder.stats["magazine"]) / 4
	_ammo.modulate = Color(1.0, 0.55, 0.4) if low else Color.WHITE
	_notice.text = "" if in_magazine > 0 else ("Press R to reload" if reserve > 0 else "Out of ammunition")


func _show_hit(killed: bool, _headshot: bool) -> void:
	_marker = 1.0
	_marker_colour = Color(1.0, 0.25, 0.2) if killed else Color.WHITE


## Four lines that open up with the gun's current spread; hidden when aiming.
func _draw_crosshair() -> void:
	if _holder == null:
		return
	var c := _crosshair.size / 2.0
	var alpha: float = clampf(1.0 - _holder.aim * 2.5, 0.0, 1.0)
	if _holder.state == _holder.State.RELOADING or _holder.get_parent().owner.is_sprinting:
		alpha = 0.0
	if alpha > 0.0:
		var fov: float = _holder.get_parent().fov
		var gap: float = c.y * tan(deg_to_rad(_holder.spread)) / tan(deg_to_rad(fov) / 2.0)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_crosshair.draw_line(c + d * gap, c + d * (gap + 11.0), Color(0, 0, 0, 0.5 * alpha), 4.0)
			_crosshair.draw_line(c + d * gap, c + d * (gap + 10.0), Color(1, 1, 1, 0.9 * alpha), 2.0)
	if _marker > 0.0:
		var colour := Color(_marker_colour, minf(_marker * 1.6, 1.0))
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_crosshair.draw_line(c + d * 7.0, c + d * 15.0, colour, 2.5)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		_credits.visible = not _credits.visible


func _label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	add_child(l)
	return l


func _read_credits() -> String:
	var out := ""
	for path in CREDIT_FILES:
		var f := FileAccess.open(path, FileAccess.READ)
		if f:
			out += f.get_as_text().replace("# ", "") + "\n"
	return out
