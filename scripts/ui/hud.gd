extends CanvasLayer
## Minimal HUD: current weapon, control hints, and the asset credits screen
## (F1). The CC-BY licence of the Sketchfab models requires showing credits.

const CREDIT_FILES := ["res://assets/sketchfab/CREDITS.md", "res://assets/polyhaven/CREDITS.md"]

var _weapon: Label
var _credits: PanelContainer


func _ready() -> void:
	_weapon = _label(Vector2(24, -64), 22)
	_weapon.anchor_top = 1.0
	_weapon.anchor_bottom = 1.0
	var hint := _label(Vector2(24, -34), 14)
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.text = "1-4 / wheel: switch weapon    R: reload    F1: credits    Esc: free mouse"
	hint.modulate = Color(1, 1, 1, 0.7)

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

	var holder := get_parent().get_node_or_null("Head/Camera3D/WeaponHolder")
	if holder:
		holder.weapon_changed.connect(func(n: String) -> void: _weapon.text = n)
		if holder.current >= 0:
			_weapon.text = holder.WEAPONS[holder.current][0]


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
