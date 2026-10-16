class_name History
extends Control

## Standalone Hearthstone-style action log: one action per line, showing the
## card that performed it. Hovering (or holding the button on) a line opens a
## detail dialog with the actor, an arrow, the affected card or hero, and how
## it was affected (damage badges, death X).

const LINE_H := 30.0
const THUMB := 24.0
const DIV_H := 16.0
const DIALOG_W := 210.0
const DIALOG_THUMB := 60.0
const MAX_ENTRIES := 40

var entries: Array = []
var _lines: Array = []
var _hover_i := -1
## Row pinned by a click/hold; its detail popup stays open until dismissed.
var _selected_i := -1
## Local-space rect of the detail popup drawn last frame, for click-away tests.
var _dialog_rect: Rect2 = Rect2()


func log_turn(turn: int) -> void:
	_append({"text": "Turn %d" % turn, "side": -1, "kind": "turn"})


func log_play(side: int, def: CardDef, verb: String = "played",
		hp: int = -1, atk: int = -1) -> void:
	_append({"text": "%s %s %s%s" % [_who(side), verb, def.display_name,
			_stats_suffix(hp, atk)], "side": side, "kind": "play", "def": def,
			"actor_hp": hp, "actor_atk": atk})


func log_attack(side: int, def: CardDef, victim: CardDef, hero_side: int,
		dmg: int, taken: int, target_hp: int = -1, target_atk: int = -1,
		actor_hp: int = -1, actor_atk: int = -1, killed: bool = false) -> void:
	var victim_name: String
	if victim != null:
		victim_name = victim.display_name
	else:
		victim_name = _hero_name(hero_side)
	var text := "%s attacked %s (%d)" % [_who(side), victim_name, dmg]
	if taken > 0:
		text += " — took %d back" % taken
	text += _stats_suffix(target_hp, target_atk)
	_append({"text": text, "side": side, "kind": "attack", "def": def,
			"target": victim, "hero_side": hero_side, "value": dmg, "taken": taken,
			"target_hp": target_hp, "target_atk": target_atk,
			"actor_hp": actor_hp, "actor_atk": actor_atk, "killed": killed})


func log_death(side: int, def: CardDef, cause: String = "died",
		hp: int = -1, atk: int = -1) -> void:
	_append({"text": "%s %s%s" % [def.display_name, cause, _stats_suffix(hp, atk)],
			"side": side, "kind": "death", "def": def,
			"actor_hp": hp, "actor_atk": atk})


func log_ability(side: int, victim: CardDef, hero_side: int, dmg: int,
		target_hp: int = -1, target_atk: int = -1, killed: bool = false,
		target_side: int = -1, heal: bool = false) -> void:
	var text := "%s used %s" % [_who(side), _ability_name(side)]
	if victim != null:
		text += " on %s" % victim.display_name
	elif hero_side >= 0:
		text += " on %s" % _hero_name(hero_side)
	text += (" (+%d)" % dmg) if heal else (" (%d)" % dmg)
	text += _stats_suffix(target_hp, target_atk)
	_append({"text": text, "side": side, "kind": "ability", "target": victim,
			"hero_side": hero_side, "value": dmg, "heal": heal,
			"target_hp": target_hp, "target_atk": target_atk, "killed": killed,
			"target_side": target_side})


## " — 4 hp, 2 atk" tail describing a creature's state after the action.
func _stats_suffix(hp: int, atk: int) -> String:
	if hp < 0:
		return ""
	var text := " — %d hp" % maxi(0, hp)
	if atk >= 0:
		text += ", %d atk" % atk
	return text


func _stats_label(hp: int, atk: int) -> String:
	if atk >= 0:
		return "%d hp · %d atk" % [maxi(0, hp), atk]
	return "%d hp" % maxi(0, hp)


func _stats_color(hp: int) -> Color:
	return Color(0.6, 0.85, 0.62) if hp > 0 else Color(0.88, 0.42, 0.38)


func clear() -> void:
	entries.clear()
	_lines.clear()
	_hover_i = -1
	_selected_i = -1
	queue_redraw()


func is_empty() -> bool:
	return entries.is_empty()


## Global-space rect of a visible line (index 0 = newest), for tests/tools.
func line_rect(i: int) -> Rect2:
	if i < 0 or i >= _lines.size():
		return Rect2()
	return Rect2(get_global_transform() * _lines[i]["rect"].position,
			_lines[i]["rect"].size)


## The entry whose line is currently hovered, or {}.
func hovered_entry() -> Dictionary:
	if _hover_i < 0 or _hover_i >= _lines.size():
		return {}
	return _lines[_hover_i]["entry"]


## The entry whose detail popup is open (pinned by a click/hold), or {}.
func selected_entry() -> Dictionary:
	if _selected_i < 0 or _selected_i >= _lines.size():
		return {}
	return _lines[_selected_i]["entry"]


func _append(entry: Dictionary) -> void:
	entries.append(entry)
	if entries.size() > MAX_ENTRIES:
		entries.pop_front()
	queue_redraw()


func _who(side: int) -> String:
	return "You" if side == Layout.SIDE_PLAYER else "Rat Legion"


func _hero_name(side: int) -> String:
	return "the Mouse Line" if side == Layout.SIDE_PLAYER else "the Rat Legion"


func _side_color(side: int) -> Color:
	if side == Layout.SIDE_PLAYER:
		return Color(0.56, 0.85, 0.62)
	if side == Layout.SIDE_ENEMY:
		return Color(0.91, 0.57, 0.51)
	return Color(0.87, 0.8, 0.5)


func _ready() -> void:
	position = Layout.HISTORY_PANEL.position
	size = Layout.HISTORY_PANEL.size
	mouse_filter = Control.MOUSE_FILTER_PASS
	# Above board cards (z 0-70) so the side popup isn't covered by the field or
	# relic slots, but below the HUD result overlay (z 100).
	z_index = 90


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_update_hover(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		_update_hover(event.position)
		_selected_i = -1 if _selected_i == _hover_i else _hover_i
		queue_redraw()


## A click anywhere off the rail or its detail popup closes the pinned popup.
func _input(event: InputEvent) -> void:
	if _selected_i < 0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		var pos: Vector2 = event.position
		if not get_global_rect().has_point(pos) \
				and not (get_global_transform() * _dialog_rect).has_point(pos):
			_selected_i = -1
			queue_redraw()


func _update_hover(pos: Vector2) -> void:
	var found := -1
	for i in range(_lines.size()):
		if (_lines[i]["rect"] as Rect2).has_point(pos):
			found = i
			break
	if found != _hover_i:
		_hover_i = found
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover_i != -1:
		_hover_i = -1
		queue_redraw()


## The log is a narrow rail that holds action images only. Full detail lives
## in the side popup opened by a click/hold.
func _draw() -> void:
	_dialog_rect = Rect2()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.04, 0.78)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.14)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))

	_lines.clear()
	var y := 8.0
	var bottom := size.y - 8.0
	for i in range(entries.size()):
		var e: Dictionary = entries[entries.size() - 1 - i]
		var h := DIV_H if e["kind"] == "turn" else LINE_H
		if y + h > bottom:
			break
		var rect := Rect2(6.0, y, size.x - 12.0, h)
		var active: bool = _lines.size() == _hover_i or _lines.size() == _selected_i
		if e["kind"] == "turn":
			_draw_divider(rect, e)
		else:
			_draw_action_line(rect, e, active)
		_lines.append({"rect": rect, "entry": e})
		y += h

	if _selected_i >= 0 and _selected_i < _lines.size():
		_draw_dialog(_lines[_selected_i]["entry"], _lines[_selected_i]["rect"])


## Turn separators are a plain rule; the rail carries no text.
func _draw_divider(rect: Rect2, _e: Dictionary) -> void:
	var mid := rect.get_center().y
	draw_line(Vector2(rect.position.x + 2, mid), Vector2(rect.end.x - 2, mid),
			Color(1, 1, 1, 0.14), 1.0)


## A history row shows only the event's target: the victim of an attack or
## ability, or the card involved in a play/death. The full detail (actor,
## arrow, stats) lives in the side popup opened by a click/hold.
func _draw_action_line(rect: Rect2, e: Dictionary, active: bool) -> void:
	if active:
		var hl := StyleBoxFlat.new()
		hl.bg_color = Color(1, 1, 1, 0.10)
		hl.set_corner_radius_all(6)
		draw_style_box(hl, rect)
	var t := _event_target(e)
	var thumb := Rect2(rect.position + (rect.size - Vector2(THUMB, THUMB)) * 0.5,
			Vector2(THUMB, THUMB))
	if t.get("hero_side", -1) >= 0:
		_hero_thumb(thumb, t["hero_side"])
	else:
		_thumb(thumb, t["def"], t["side"], Color.WHITE)
	if t.get("killed", false):
		_x_mark(thumb)


## The card (or hero) a history event acts upon, for the row thumbnail.
func _event_target(e: Dictionary) -> Dictionary:
	var kind: String = e["kind"]
	var side: int = e["side"]
	match kind:
		"play":
			return {"def": e["def"], "side": side, "hero_side": -1}
		"death":
			return {"def": e["def"], "side": side, "hero_side": -1, "killed": true}
		"attack", "ability":
			var hs: int = e.get("hero_side", -1)
			if e.get("target") == null and hs >= 0:
				return {"def": null, "side": e.get("target_side", 1 - side),
						"hero_side": hs}
			return {"def": e.get("target"), "side": e.get("target_side", 1 - side),
					"hero_side": -1, "killed": e.get("killed", false)}
	return {"def": e.get("def"), "side": side, "hero_side": -1}


## Right-side creature state. Attack lines show both: actor "→" target;
## play/death show the row's own creature; ability lines show the target.
func _draw_line_stats(rect: Rect2, e: Dictionary) -> void:
	var ahp: int = e.get("actor_hp", -1)
	var aatk: int = e.get("actor_atk", -1)
	var thp: int = e.get("target_hp", -1)
	var tatk: int = e.get("target_atk", -1)
	if ahp < 0 and thp < 0:
		return
	var font := ThemeDB.fallback_font
	var mid_y := rect.get_center().y + 3.0
	var x := rect.end.x - 6.0
	if thp >= 0:
		var t_text := _stats_label(thp, tatk)
		var tw := font.get_string_size(t_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		x -= tw
		draw_string(font, Vector2(x, mid_y), t_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
				_stats_color(thp))
		if ahp >= 0:
			var arrow := "→"
			var aw := font.get_string_size(arrow, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
			x -= aw + 7.0
			draw_string(font, Vector2(x, mid_y), arrow, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
					Color(0.8, 0.8, 0.76))
			x -= 7.0
	if ahp >= 0:
		var a_text := _stats_label(ahp, aatk)
		var aw2 := font.get_string_size(a_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		x -= aw2
		draw_string(font, Vector2(x, mid_y), a_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
				_stats_color(ahp))


func _thumb(rect: Rect2, def: CardDef, side: int, modulate: Color) -> void:
	var color := _side_color(side)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.07, 0.95)
	bg.set_corner_radius_all(5)
	bg.set_border_width_all(2)
	bg.border_color = color
	draw_style_box(bg, rect)
	var inner := Rect2(rect.position + Vector2(3, 3), rect.size - Vector2(6, 6))
	if def != null and def.art != null:
		Card.draw_cover(self, def.art, inner, modulate)
	else:
		var font := ThemeDB.fallback_font
		var letter := "?" if def == null else def.display_name.left(1)
		var w := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, Vector2(inner.get_center().x - w * 0.5, inner.get_center().y + 5),
				letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)


func _nip_thumb(rect: Rect2, side: int) -> void:
	_chip(rect, _ability_name(side).to_upper(), _side_color(side), 8)


func _chip(rect: Rect2, label: String, color: Color, font_size: int) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(color.r, color.g, color.b, 0.16)
	bg.set_corner_radius_all(5)
	bg.set_border_width_all(2)
	bg.border_color = Color(color.r, color.g, color.b, 0.8)
	draw_style_box(bg, rect)
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(rect.get_center().x - w * 0.5,
			rect.get_center().y + font_size * 0.35), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _x_mark(rect: Rect2) -> void:
	var inner := Rect2(rect.position + Vector2(3, 3), rect.size - Vector2(6, 6))
	var red := Color(0.92, 0.28, 0.28, 0.95)
	draw_line(inner.position, inner.end, red, 3.0)
	draw_line(Vector2(inner.end.x, inner.position.y),
			Vector2(inner.position.x, inner.end.y), red, 3.0)


func _swords_badge(thumb: Rect2) -> void:
	var icon := CardLibrary.addon_icon("crossed-swords")
	if icon == null:
		return
	var at := thumb.end - Vector2(7, 7)
	draw_circle(at, 7.5, Color(0.02, 0.02, 0.03, 0.92))
	draw_texture_rect(icon, Rect2(at - Vector2(5, 5), Vector2(10, 10)), false,
			Color(1.0, 0.85, 0.5))


## Detail dialog for the hovered line: text summary on top, then the actor,
## an arrow, and the affected card/hero with damage or death markers.
func _draw_dialog(e: Dictionary, anchor: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var text: String = e["text"]
	var text_w := DIALOG_W - 20.0
	var th: float = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
			text_w, 10).y
	var kind: String = e["kind"]
	var has_row: bool = kind != "turn"
	var hp: int = e.get("target_hp", -1)
	var ahp: int = e.get("actor_hp", -1)
	var has_stats: bool = hp >= 0 and (kind == "attack" or kind == "ability")
	var has_actor_stats: bool = ahp >= 0 and has_row
	var row_h := DIALOG_THUMB + 14.0 if has_row else 0.0
	if has_stats or has_actor_stats:
		row_h += 13.0
	var h := 12.0 + th + 10.0 + row_h + 10.0
	# Side popup: a panel that opens just to the right of the log, aligned with
	# the row it describes (and clamped to stay on screen).
	var top := Vector2(size.x + 8.0,
			clampf(anchor.position.y, 6.0, maxf(6.0, size.y - h - 6.0)))
	_dialog_rect = Rect2(top, Vector2(DIALOG_W, h))

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.04, 0.96)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = _side_color(e["side"])
	draw_style_box(sb, Rect2(top, Vector2(DIALOG_W, h)))

	draw_multiline_string(font, top + Vector2(10, 17), text, HORIZONTAL_ALIGNMENT_LEFT,
			text_w, 10, 4, Color(0.9, 0.9, 0.85))
	if not has_row:
		return

	var side: int = e["side"]
	var victim_def: CardDef = e.get("target")
	var hero_side: int = e.get("hero_side", -1)
	var is_pair: bool = kind == "attack" or kind == "ability"
	var pair_w := DIALOG_THUMB * 2.0 + 30.0 if is_pair else DIALOG_THUMB
	var x0 := top.x + (DIALOG_W - pair_w) * 0.5
	var row_y := top.y + 12.0 + th + 10.0
	var actor := Rect2(Vector2(x0, row_y), Vector2(DIALOG_THUMB, DIALOG_THUMB))

	if kind == "ability":
		_chip(actor, _ability_name(side).to_upper(), _side_color(side), 14)
	elif kind == "death":
		_thumb(actor, e["def"], side, Color(0.5, 0.5, 0.5))
		_x_mark(actor)
	else:
		_thumb(actor, e["def"], side, Color.WHITE)
		if kind == "attack":
			var taken: int = e["taken"]
			if taken > 0:
				_badge(actor.position + Vector2(9, DIALOG_THUMB - 9), str(taken),
						Color(0.95, 0.4, 0.4), 11)

	if is_pair:
		var a_mid := actor.position.y + DIALOG_THUMB * 0.5
		_arrow(Vector2(actor.end.x + 4, a_mid),
				Vector2(actor.end.x + 26, a_mid))
		var victim := Rect2(Vector2(actor.end.x + 30, row_y),
				Vector2(DIALOG_THUMB, DIALOG_THUMB))
		if victim_def != null:
			_thumb(victim, victim_def, e.get("target_side", 1 - side), Color.WHITE)
		elif hero_side >= 0:
			_hero_thumb(victim, hero_side)
		var dmg: int = e["value"]
		if dmg > 0:
			var heal: bool = e.get("heal", false)
			_badge(victim.position + Vector2(9, DIALOG_THUMB - 9),
					("+%d" % dmg) if heal else str(dmg),
					Color("6fce7a") if heal else Color("e8a44f"), 11)
		_name_label(_actor_name(e), actor, font)
		_name_label(victim_def.display_name if victim_def != null
				else _hero_name(hero_side).replace("the ", ""), victim, font)
		if has_actor_stats:
			_stat_line(_stats_label(ahp, e.get("actor_atk", -1)), actor, font,
					_stats_color(ahp))
		if has_stats:
			_stat_line(_stats_label(hp, e.get("target_atk", -1)), victim, font,
					_stats_color(hp))
			if e.get("killed", false):
				_x_mark(victim)
	else:
		_name_label(e["def"].display_name, actor, font)
		if has_actor_stats:
			_stat_line(_stats_label(ahp, e.get("actor_atk", -1)), actor, font,
					_stats_color(ahp))


func _ability_name(side: int) -> String:
	var power: HeroPowerDef = CardLibrary.side_hero_power(side)
	return power.display_name if power != null else "Power"


func _actor_name(e: Dictionary) -> String:
	if e["kind"] == "ability":
		return _ability_name(e["side"])
	var def: CardDef = e["def"]
	return "?" if def == null else def.display_name


func _hero_thumb(rect: Rect2, hero_side: int) -> void:
	var icon := CardLibrary.icon("rat" if hero_side == Layout.SIDE_ENEMY else "mouse")
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.07, 0.95)
	bg.set_corner_radius_all(5)
	bg.set_border_width_all(2)
	bg.border_color = _side_color(hero_side)
	draw_style_box(bg, rect)
	if icon != null:
		draw_texture_rect(icon, Rect2(rect.position + Vector2(4, 4),
				rect.size - Vector2(8, 8)), false, Color(1, 1, 1, 0.9))


func _name_label(label_text: String, under: Rect2, font: Font) -> void:
	draw_string(font, Vector2(under.get_center().x - 45.0, under.end.y + 11.0), label_text,
			HORIZONTAL_ALIGNMENT_LEFT, 90.0, 9, Color(0.75, 0.75, 0.7))


## Centred hp/atk state line under a thumbnail in the dialog.
func _stat_line(text: String, under: Rect2, font: Font, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	draw_string(font, Vector2(under.get_center().x - w * 0.5, under.end.y + 23.0),
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, color)


func _badge(at: Vector2, text: String, color: Color, font_size: int) -> void:
	var font := ThemeDB.fallback_font
	draw_circle(at, 9.0, Color(0.02, 0.02, 0.03, 0.92))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(at.x - w * 0.5, at.y + font_size * 0.35), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _arrow(from: Vector2, to: Vector2) -> void:
	var col := Color(1, 1, 1, 0.8)
	draw_line(from, to, col, 2.5)
	var dir := (to - from).normalized()
	var perp := Vector2(-dir.y, dir.x)
	draw_line(to, to - dir * 7.0 + perp * 5.0, col, 2.5)
	draw_line(to, to - dir * 7.0 - perp * 5.0, col, 2.5)
