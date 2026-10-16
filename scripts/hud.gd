class_name HUD
extends Control

signal end_turn_pressed
signal restart_pressed
signal ability_pressed

var end_turn_button: Button = null
var overlay: Control = null
var overlay_title: Label = null
var overlay_body: Label = null
var restart_button: Button = null
var hint_label: Label = null
var ability_button: Button = null
var game: Node = null


func setup(p_game: Node) -> void:
	game = p_game
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	hint_label = Label.new()
	hint_label.text = "Tap a card to fan the hand open, then tap it again to stage it at the bottom; tap a glowing lane, hero or target to play it. Tap a ready (green) creature, then a glowing enemy, to attack. End Turn when done."
	hint_label.position = Layout.HINT_POS
	hint_label.size = Layout.HINT_SIZE
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 13)
	hint_label.add_theme_color_override("font_color", Color(0.78, 0.76, 0.7))
	add_child(hint_label)

	ability_button = Button.new()
	var power: HeroPowerDef = CardLibrary.side_hero_power(Layout.SIDE_PLAYER)
	if power != null:
		ability_button.text = "%s\n%d" % [power.display_name, power.cost]
	ability_button.position = Layout.ability_rect(Layout.SIDE_PLAYER).position
	ability_button.size = Layout.ability_rect(Layout.SIDE_PLAYER).size
	ability_button.add_theme_font_size_override("font_size", 16)
	ability_button.add_theme_color_override("font_color", Color.WHITE)
	ability_button.add_theme_color_override("font_hover_color", Color.WHITE)
	ability_button.add_theme_color_override("font_pressed_color", Color.WHITE)
	ability_button.add_theme_stylebox_override("normal", _circle_sb(Color("2f6f45")))
	ability_button.add_theme_stylebox_override("hover", _circle_sb(Color("3d8b58")))
	ability_button.add_theme_stylebox_override("pressed", _circle_sb(Color("24573a")))
	ability_button.add_theme_stylebox_override("disabled", _circle_sb(Color(0.16, 0.16, 0.17)))
	ability_button.pressed.connect(func() -> void: ability_pressed.emit())
	# The circle is painted by the board (under the cards) so hand cards resting
	# over the power still take the tap; Game._unhandled_input routes the click.
	ability_button.visible = false
	add_child(ability_button)

	end_turn_button = Button.new()
	end_turn_button.text = "END TURN"
	end_turn_button.position = Layout.END_TURN_RECT.position
	end_turn_button.size = Layout.END_TURN_RECT.size
	_style_button(end_turn_button, Color("2f6f45"), Color("3d8b58"), 20)
	end_turn_button.pressed.connect(func() -> void: end_turn_pressed.emit())
	add_child(end_turn_button)

	_build_overlay()
	visible = true


func set_hint_visible(show: bool) -> void:
	if hint_label:
		hint_label.visible = show


func set_ability_enabled(enabled: bool) -> void:
	if ability_button:
		ability_button.disabled = not enabled


func set_end_turn_enabled(enabled: bool) -> void:
	if end_turn_button:
		end_turn_button.disabled = not enabled
		end_turn_button.modulate = Color(1, 1, 1, 1.0) if enabled else Color(1, 1, 1, 0.5)


func show_result(title: String, body: String) -> void:
	overlay.visible = true
	overlay_title.text = title
	overlay_body.text = body


func _build_overlay() -> void:
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 100

	var dim := Panel.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim_sb := StyleBoxFlat.new()
	dim_sb.bg_color = Color(0.02, 0.02, 0.03, 0.82)
	dim.add_theme_stylebox_override("panel", dim_sb)
	overlay.add_child(dim)

	var panel := Panel.new()
	panel.position = Vector2(420, 230)
	panel.size = Vector2(440, 250)
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.10, 0.09, 0.09)
	panel_sb.set_corner_radius_all(16)
	panel_sb.set_border_width_all(2)
	panel_sb.border_color = Color(0.75, 0.62, 0.35)
	panel.add_theme_stylebox_override("panel", panel_sb)
	overlay.add_child(panel)

	overlay_title = Label.new()
	overlay_title.position = Vector2(440, 268)
	overlay_title.size = Vector2(400, 50)
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_title.add_theme_font_size_override("font_size", 40)
	overlay_title.add_theme_color_override("font_color", Color("ffe08a"))
	overlay.add_child(overlay_title)

	overlay_body = Label.new()
	overlay_body.position = Vector2(450, 330)
	overlay_body.size = Vector2(380, 46)
	overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_body.add_theme_font_size_override("font_size", 17)
	overlay_body.add_theme_color_override("font_color", Color(0.85, 0.84, 0.8))
	overlay.add_child(overlay_body)

	restart_button = Button.new()
	restart_button.text = "PLAY AGAIN"
	restart_button.position = Vector2(555, 396)
	restart_button.size = Vector2(170, 54)
	_style_button(restart_button, Color("6f4a20"), Color("8d5f2a"), 20)
	restart_button.pressed.connect(func() -> void: restart_pressed.emit())
	overlay.add_child(restart_button)

	add_child(overlay)


func _style_button(btn: Button, base: Color, hover: Color, font_size: int) -> void:
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", _sb(base))
	btn.add_theme_stylebox_override("hover", _sb(hover))
	btn.add_theme_stylebox_override("pressed", _sb(base.darkened(0.2)))
	btn.add_theme_stylebox_override("disabled", _sb(Color(0.2, 0.2, 0.2)))


## Round stylebox for the circular hero-power button.
func _circle_sb(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(Layout.ABILITY_DIAMETER * 0.5))
	sb.set_border_width_all(3)
	sb.border_color = color.lightened(0.25)
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	return sb


func _sb(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = color.lightened(0.25)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	return sb


## Hover UI: card details in the top-left toolbar, plus a count tooltip for the
## hidden enemy hand and the deck piles.
func _draw() -> void:
	if game == null:
		return
	if game.get("info_shown") and game.get("hovered_card") != null:
		var card: Card = game.get("hovered_card")
		_draw_info_panel(card)
	_draw_count_hint()


## A small gold-rimmed tooltip showing a hidden count (enemy hand / deck piles).
func _draw_count_hint() -> void:
	var hint: Dictionary = game.get("count_hint")
	if hint.is_empty():
		return
	var font := ThemeDB.fallback_font
	var text: String = hint["text"]
	var fs := 16
	var pad := Vector2(10.0, 7.0)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var box := Rect2(hint["pos"], Vector2(w, float(fs)) + pad * 2.0)
	box.position.x = clampf(box.position.x, 4.0, Layout.VIEW.x - box.size.x - 4.0)
	box.position.y = clampf(box.position.y, 4.0, Layout.VIEW.y - box.size.y - 4.0)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.04, 0.95)
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(2)
	sb.border_color = Color("ffd35c")
	draw_style_box(sb, box)
	draw_string(font, box.position + Vector2(pad.x, pad.y + float(fs) * 0.85), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.96, 0.92, 0.8))


func _draw_info_panel(card: Card) -> void:
	var font := ThemeDB.fallback_font
	var rect: Rect2 = Layout.INFO_PANEL
	var accent := Card.accent_for(card.def, card.side)
	var bg := Card.base_color_for(card.def, card.side)

	var panel := StyleBoxFlat.new()
	panel.bg_color = bg.lerp(Color(0.03, 0.03, 0.04), 0.5)
	panel.set_corner_radius_all(10)
	panel.set_border_width_all(2)
	panel.border_color = accent
	draw_style_box(panel, rect)

	var head := Rect2(rect.position, Vector2(rect.size.x, 28.0))
	var head_sb := StyleBoxFlat.new()
	head_sb.bg_color = accent.darkened(0.55)
	head_sb.set_corner_radius_all(10)
	draw_style_box(head_sb, head)
	draw_rect(Rect2(rect.position + Vector2(0, 26), Vector2(rect.size.x, 2)), accent.darkened(0.3))

	var cost_pos := Vector2(rect.position.x + 18, rect.position.y + 14)
	var cost_sb := StyleBoxFlat.new()
	cost_sb.bg_color = Color("3f7fd0")
	cost_sb.set_corner_radius_all(13)
	draw_style_box(cost_sb, Rect2(cost_pos - Vector2(13, 13), Vector2(26, 26)))
	_center_text(font, cost_pos, str(card.def.cost), 14, Color.WHITE)

	var name := card.def.display_name
	var fs := 15
	var name_width := rect.size.x - 90.0
	while fs > 9 and font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > name_width:
		fs -= 1
	draw_string(font, Vector2(rect.position.x + 38, rect.position.y + 19), name,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

	var type_label := _type_label(card)
	var tw := font.get_string_size(type_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font, Vector2(rect.end.x - 10.0 - tw, rect.position.y + 18), type_label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, accent)

	var has_stats: bool = card.def.is_creature() or card.def.is_relic()
	var text_top := rect.position.y + 66.0 if has_stats else rect.position.y + 44.0
	if has_stats:
		var row_y := rect.position.y + 50.0
		var x := rect.position.x + 12.0
		var atk_str := str(card.atk)
		draw_string(font, Vector2(x, row_y), atk_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				Color("e8a44f"))
		x += font.get_string_size(atk_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 5.0
		draw_string(font, Vector2(x, row_y), "attack", HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Color(0.7, 0.7, 0.68))
		x = rect.position.x + 130.0
		var hp_str := str(card.hp)
		draw_string(font, Vector2(x, row_y), hp_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				Card.health_color(card.hp, card.def))
		x += font.get_string_size(hp_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 5.0
		var word := "health" if card.def.is_creature() else "durability"
		draw_string(font, Vector2(x, row_y), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Color(0.7, 0.7, 0.68))

	var width := rect.size.x - 20.0
	if not card.def.text.is_empty():
		draw_multiline_string(font, Vector2(rect.position.x + 10, text_top + 12), card.def.text,
				HORIZONTAL_ALIGNMENT_LEFT, width, 11, 4, Color(0.86, 0.85, 0.8))
		var used := font.get_multiline_string_size(card.def.text, HORIZONTAL_ALIGNMENT_LEFT,
				width, 11).y
		text_top += used + 4.0
	if card.def.has_subtype() and text_top + 24.0 < rect.end.y:
		draw_string(font, Vector2(rect.position.x + 10, text_top + 22), card.def.subtype_flavor(),
				HORIZONTAL_ALIGNMENT_LEFT, width, 10, accent.lerp(Color.WHITE, 0.3))


func _type_label(card: Card) -> String:
	if card.def.is_creature():
		return card.def.subtype.to_upper()
	if card.def.is_relic():
		return "RELLIC".replace("LL", "L")
	if card.def.is_environment():
		return "FIELD"
	return "SPELL"


func _center_text(font: Font, center: Vector2, text: String, font_size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(center.x - w * 0.5, center.y + font_size * 0.35), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
