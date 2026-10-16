class_name Board
extends Control

const TABLE_TEXTURE: Texture2D = preload("res://assets/textures/wood.png")

var game: Node = null

var info_shown: bool = false
var highlight_lanes: Array = []
var highlight_creatures: Array = []
var highlight_heroes: Array = []
var highlight_slots: Array = []
## Sides whose hero would die to the pending attack/spell; draw a skull.
var lethal_heroes: Array = []
## Card-shaped placeholder showing the slot the creature being placed will take.
var lane_preview_active: bool = false
var lane_preview_rect: Rect2 = Rect2()
var _highlight_key: String = ""
## Radius of the hero portrait arch's rounded bottom corners.
const PORTRAIT_BOTTOM_ROUND := 16.0
## Transient portrait offset per side, used to lunge the hero at a target when
## attacking with a relic; resets to zero after the clash.
var hero_lunge: Array = [Vector2.ZERO, Vector2.ZERO]
## Hero art, one per side, clipped to the banner outline so the portrait fills
## the whole area without spilling past the pointed head.
var _hero_art: Array = [null, null]
## Node drawn on top of the art carrying the frame ring, health gem and any
## lethal marker.
var _hero_top: Node2D = null
const SIDE_ACCENT := {0: Color("8fd79b"), 1: Color("e2857a")}
## Hero portraits, one per side; both are cover-fit into the banner.
const PLAYER_HERO_ART := "res://assets/cards/hero/general_mesi.jpg"
const ENEMY_HERO_ART := "res://assets/cards/hero/furor_noster.jpg"


## Paints the hero frame over the clipped art; a separate node so it can sit
## above the art while the board's own _draw paints everything beneath it.
class HeroLayer:
	extends Node2D
	var board: Node = null

	func _draw() -> void:
		board._draw_hero_layer(self)


func setup(p_game: Node) -> void:
	game = p_game
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_create_hero_art()


func _hero_texture(side: int) -> Texture2D:
	var path := PLAYER_HERO_ART if side == Layout.SIDE_PLAYER else ENEMY_HERO_ART
	var portrait := load(path) as Texture2D
	if portrait != null:
		return portrait
	return CardLibrary.icon("rat" if side == Layout.SIDE_ENEMY else "mouse")


func _create_hero_art() -> void:
	for side in [Layout.SIDE_ENEMY, Layout.SIDE_PLAYER]:
		var tex := _hero_texture(side)
		if tex == null:
			continue
		var poly := Polygon2D.new()
		poly.texture = tex
		poly.modulate = Color.WHITE
		poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		poly.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		add_child(poly)
		_hero_art[side] = poly
	_hero_top = HeroLayer.new()
	_hero_top.board = self
	add_child(_hero_top)
	sync_hero_art()


## Re-fit each art polygon to its banner (including any lunge) so the portrait
## stays clipped to the outline while the hero moves.
func sync_hero_art() -> void:
	for side in [Layout.SIDE_ENEMY, Layout.SIDE_PLAYER]:
		var poly: Polygon2D = _hero_art[side]
		if poly == null:
			continue
		var rect := Layout.portrait_rect(side)
		var pts := _arch_points(rect)
		poly.polygon = pts
		var ts: Vector2 = poly.texture.get_size()
		# Cover: scale the portrait to fill the banner, cropping the sides.
		var cover := maxf(rect.size.x / ts.x, rect.size.y / ts.y)
		var shown := rect.size / cover
		var origin := (ts - shown) * 0.5
		var uv := PackedVector2Array()
		for p in pts:
			uv.append(origin + (p - rect.position) / rect.size * shown)
		poly.uv = uv
		poly.position = hero_lunge[side]
	if _hero_top != null:
		_hero_top.queue_redraw()


func set_highlights(lanes: Array, creatures: Array, heroes: Array, slots: Array) -> void:
	var key := "l"
	for entry in lanes:
		if entry is int:
			key += "s%d," % entry
		else:
			key += "%d%d," % entry
	key += "c"
	for creature in creatures:
		key += "%d;" % creature.get_instance_id()
	key += "h%s|s%s" % [str(heroes), str(slots)]
	if key == _highlight_key:
		return
	_highlight_key = key
	highlight_lanes = lanes
	highlight_creatures = creatures
	highlight_heroes = heroes
	highlight_slots = slots
	queue_redraw()


func refresh() -> void:
	sync_hero_art()
	queue_redraw()


## Show/hide the card-sized placeholder at the slot the creature being placed
## will occupy once dropped. Kept pulsing while active so it reads as a drop
## target rather than a landed card.
func set_lane_preview(active: bool, rect: Rect2) -> void:
	var changed := active != lane_preview_active or rect != lane_preview_rect
	lane_preview_active = active
	lane_preview_rect = rect
	if changed or active:
		queue_redraw()


## Slow sine used to breathe life into lit highlights while targeting.
func _pulse() -> float:
	return 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.007)


func _draw() -> void:
	_draw_table()
	_draw_lanes()
	_draw_lane_preview()
	_draw_hero(Layout.SIDE_ENEMY)
	_draw_hero(Layout.SIDE_PLAYER)
	_draw_pile(Layout.ENEMY_DECK_POS, game.get("enemy_deck_count"))
	_draw_pile(Layout.PLAYER_DECK_POS, game.get("player_deck_count"))
	_draw_enemy_hand()
	_draw_energy()
	_draw_banner()


func _draw_table() -> void:
	if TABLE_TEXTURE:
		draw_texture_rect(TABLE_TEXTURE, Rect2(Vector2.ZERO, Layout.VIEW), true)
	draw_rect(Rect2(Vector2.ZERO, Layout.VIEW), Color(0.04, 0.03, 0.02, 0.45))
	draw_rect(Rect2(0, Layout.PLAYER_LANE_Y - 8, Layout.VIEW.x, 2), Color(1, 1, 1, 0.06))
	draw_rect(Rect2(0, Layout.ENEMY_LANE_Y - 8, Layout.VIEW.x, 2), Color(1, 1, 1, 0.06))


## While a creature or untargeted spell is about to drop, each legal side of
## the board glows along its whole band (Hearthstone style) rather than at the
## individual card slots.
func _draw_lanes() -> void:
	if highlight_lanes.is_empty():
		return
	for side in highlight_lanes:
		if side != Layout.SIDE_ENEMY and side != Layout.SIDE_PLAYER:
			continue
		var rect := Layout.side_zone(side)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.55, 0.85, 0.6, 0.04 + 0.05 * _pulse())
		sb.set_corner_radius_all(16)
		sb.set_border_width_all(4)
		sb.border_color = Color(0.55, 0.85, 0.6, 0.25 + 0.45 * _pulse())
		draw_style_box(sb, rect)


## Dashed-look card ghost marking the slot the creature being placed will take,
## drawn beneath the cards so it reads as a hole in the row opening up.
func _draw_lane_preview() -> void:
	if not lane_preview_active:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.55, 0.85, 0.6, 0.08 + 0.06 * _pulse())
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(3)
	sb.border_color = Color(0.72, 0.96, 0.78, 0.30 + 0.35 * _pulse())
	draw_style_box(sb, lane_preview_rect)


func _draw_hero(side: int) -> void:
	var font := ThemeDB.fallback_font

	var env := Layout.env_rect(side)
	_slot_box(env, highlight_slots.has("env%d" % side))
	draw_string(font, Vector2(env.position.x, env.position.y + env.size.y + 13),
			"FIELD", HORIZONTAL_ALIGNMENT_CENTER, env.size.x, 10, Color(0.6, 0.6, 0.58))

	var weapon := Layout.weapon_rect(side)
	_slot_box(weapon, highlight_slots.has("weapon%d" % side))
	draw_string(font, Vector2(weapon.position.x, weapon.position.y + weapon.size.y + 13),
			"RELIC", HORIZONTAL_ALIGNMENT_CENTER, weapon.size.x, 10, Color(0.6, 0.6, 0.58))

	# Dark banner interior painted here so the clipped silhouette sits against
	# it; the frame ring and health are drawn later, above the art.
	var rect := Layout.portrait_rect(side)
	rect.position += hero_lunge[side]
	draw_colored_polygon(_arch_points(rect.grow(-1.0)), Color(0.03, 0.03, 0.04, 0.95))

	# Both powers are painted on the board (under the cards), so a card resting
	# over the player's power circle still draws on top and wins the tap; the
	# click is handled in Game._unhandled_input.
	_draw_ability_circle(side)


## Hearthstone-style hero power: a round button to the right of the portrait.
func _draw_ability_circle(side: int) -> void:
	var ability := Layout.ability_rect(side)
	var center := ability.get_center()
	var radius := ability.size.x * 0.5
	var usable: bool = game.can_use_ability(side)
	draw_circle(center + Vector2(0, 3), radius + 3.0, Color(0, 0, 0, 0.35))
	draw_circle(center, radius, Color("2f6f45") if usable else Color(0.16, 0.16, 0.17))
	var rim := Color("ffd35c") if usable else Color(1, 1, 1, 0.16)
	draw_arc(center, radius - 1.0, 0.0, TAU, 48, rim, 3.0, true)
	draw_arc(center, radius - 6.0, 0.0, TAU, 48, rim.darkened(0.45), 1.0, true)
	var font := ThemeDB.fallback_font
	var power: HeroPowerDef = CardLibrary.side_hero_power(side)
	var icon: Texture2D = null
	var label := ""
	var cost := ""
	if power != null:
		icon = CardLibrary.icon(power.icon)
		label = power.display_name
		cost = str(power.cost)
	if icon:
		var box := Vector2(46, 46)
		draw_texture_rect(icon, Rect2(center - box * 0.5 + Vector2(0, -8), box), false,
				Color.WHITE if usable else Color(0.72, 0.72, 0.72))
	elif label != "":
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(font, Vector2(center.x - w * 0.5, center.y + 1), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE if usable else Color(0.7, 0.7, 0.7))
	if cost != "":
		var wc := font.get_string_size(cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(font, Vector2(center.x - wc * 0.5, center.y + 36), cost,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
				Color(1, 0.9, 0.55) if usable else Color(0.55, 0.55, 0.55))


func _slot_box(rect: Rect2, lit: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.05)
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.14)
	if lit:
		sb.bg_color = Color(1, 0.84, 0.36, 0.08 + 0.09 * _pulse())
		sb.border_color = Color(1.0, 0.83, 0.36, 0.45 + 0.5 * _pulse())
	draw_style_box(sb, rect)


## Hero frame + health, painted above the clipped art polygons (drawn onto the
## passed canvas item so it can be the dedicated overlay node).
func _draw_hero_layer(c: CanvasItem) -> void:
	_draw_hero_banner(c, Layout.SIDE_ENEMY)
	_draw_hero_banner(c, Layout.SIDE_PLAYER)


func _draw_hero_banner(c: CanvasItem, side: int) -> void:
	var accent: Color = SIDE_ACCENT[side]
	var rect := Layout.portrait_rect(side)
	rect.position += hero_lunge[side]
	var font := ThemeDB.fallback_font

	# Frame drawn as outlines so the clipped art beneath stays visible: a dark
	# shell, bronze band, gold bevel and an accent inner line.
	_arch_outline(c, rect.grow(2.0), Color(0.06, 0.05, 0.04), 4.0)
	_arch_outline(c, rect, Color("6f4f26"), 4.0)
	_arch_outline(c, rect.grow(-3.0), Color("d9a94e"), 3.0)
	_arch_outline(c, rect.grow(-6.0), accent.darkened(0.72), 3.0)

	if highlight_heroes.has(side):
		_arch_outline(c, rect.grow(4.0), Color(1.0, 0.83, 0.36, 0.45 + 0.5 * _pulse()), 4.0)

	# Health: a blood drop tucked into the lower-right corner of the banner.
	var max_hp: int = game.get("hero_max_hp")
	var hp: int = game.get("player_hp") if side == Layout.SIDE_PLAYER else game.get("enemy_hp")
	var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
	var col := Color("c94434").lerp(Color("4ea85c"), ratio)
	if hp > max_hp:
		col = Color("4a80e0")
	var gem := Vector2(rect.end.x - 16.0, rect.end.y - 16.0)
	var gem_r := 15.0
	Card.draw_drop(c, gem + Vector2(0, 2), gem_r + 2.0, Color(0, 0, 0, 0.5))
	Card.draw_drop(c, gem, gem_r, col)
	var hp_label := str(maxi(hp, 0))
	var hw := font.get_string_size(hp_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	c.draw_string(font, Vector2(gem.x - hw * 0.5, gem.y + 8), hp_label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)

	if lethal_heroes.has(side):
		Card.draw_skull(c, rect.get_center(), 17.0)


func _arch_outline(c: CanvasItem, rect: Rect2, color: Color, width: float) -> void:
	var pts := _arch_points(rect)
	pts.append(pts[0])
	c.draw_polyline(pts, color, width, true)


## Outline of a hero banner: straight walls on a rounded base up to 70% of the
## height, then a curved head that draws in to a single apex above the centre.
func _arch_points(rect: Rect2, bottom_r: float = PORTRAIT_BOTTOM_ROUND, segments: int = 20) -> PackedVector2Array:
	var out := PackedVector2Array()
	var x0 := rect.position.x
	var x1 := rect.end.x
	var y0 := rect.position.y
	var y1 := rect.end.y
	var cx := rect.get_center().x
	# The lower 60% of the height is straight wall; the top 40% is the curved
	# pointed head.
	var head_h: float = rect.size.y * 0.40
	var sy: float = y0 + head_h
	var rb: float = clampf(bottom_r, 0.0, minf(rect.size.x * 0.5, maxf(0.0, (y1 - sy) * 0.5)))

	# Bottom-left corner: sweep 180deg -> 90deg.
	for s in range(segments + 1):
		var a: float = PI - PI * 0.5 * float(s) / float(segments)
		out.append(Vector2(x0 + rb + cos(a) * rb, y1 - rb + sin(a) * rb))
	# Bottom-right corner: sweep 90deg -> 0deg.
	for s in range(segments + 1):
		var a2: float = PI * 0.5 - PI * 0.5 * float(s) / float(segments)
		out.append(Vector2(x1 - rb + cos(a2) * rb, y1 - rb + sin(a2) * rb))
	# Right wall up to the spring line, then the curved head over to the apex.
	out.append(Vector2(x1, sy))
	var ctrl := Vector2(x1, y0 + head_h * 0.55)
	for s in range(1, segments + 1):
		var t := float(s) / float(segments)
		out.append(_quad(Vector2(x1, sy), ctrl, Vector2(cx, y0), t))
	# Left half of the head, mirrored, back down to the spring line.
	ctrl = Vector2(x0, y0 + head_h * 0.55)
	for s in range(segments, 0, -1):
		var t2 := float(s) / float(segments)
		out.append(_quad(Vector2(x0, sy), ctrl, Vector2(cx, y0), t2))
	return out


## Point on a quadratic Bezier at parameter `t`.
func _quad(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return u * u * p0 + 2.0 * u * t * p1 + t * t * p2


func _draw_pile(at: Vector2, count: int) -> void:
	var size := Layout.PILE_SIZE
	if count <= 0:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.04)
		sb.set_corner_radius_all(8)
		sb.set_border_width_all(2)
		sb.border_color = Color(1, 1, 1, 0.12)
		draw_style_box(sb, Rect2(at, size))
		return
	var tex := CardLibrary.card_back()
	if tex == null:
		return
	var layers := clampi(count, 1, Layout.PILE_MAX_LAYERS)
	for i in range(layers):
		var behind := float(layers - 1 - i)
		draw_texture_rect(tex, Rect2(at - Vector2(Layout.PILE_EDGE * behind, 0.0), size), false)


func _draw_enemy_hand() -> void:
	var count: int = game.get("enemy_hand_count")
	var rect := Layout.enemy_hand_rect(count)
	if count <= 0:
		return
	var tex := CardLibrary.card_back()
	if tex == null:
		return
	for i in range(count):
		draw_texture_rect(tex, Rect2(Vector2(rect.position.x + Layout.ENEMY_HAND_SPACING * float(i),
				Layout.ENEMY_HAND_Y), Layout.ENEMY_HAND_CARD), false)


func _draw_energy() -> void:
	var font := ThemeDB.fallback_font
	var at: Vector2 = Layout.ENERGY_POS
	var radius := 34.0
	var energy: int = game.get("player_energy")
	var max_energy: int = game.get("player_max_energy")

	var glow := Color(0.35, 0.65, 1.0, 0.18) if energy > 0 else Color(1, 1, 1, 0.06)
	draw_circle(at, radius + 8.0, glow)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.13, 0.24, 0.95)
	sb.set_corner_radius_all(int(radius))
	sb.set_border_width_all(3)
	sb.border_color = Color(0.4, 0.68, 1.0) if energy > 0 else Color(1, 1, 1, 0.18)
	draw_style_box(sb, Rect2(at - Vector2(radius, radius), Vector2(radius * 2, radius * 2)))

	var icon := CardLibrary.icon("resource_coin")
	if icon:
		draw_texture_rect(icon, Rect2(at - Vector2(16, 28), Vector2(32, 32)), false, Color.WHITE)
	var label := "%d/%d" % [energy, max_energy]
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string(font, Vector2(at.x - w * 0.5, at.y + 20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			Color.WHITE if energy > 0 else Color(0.6, 0.6, 0.6))
	draw_string(font, Vector2(at.x - 34, at.y + 52), "ENERGY", HORIZONTAL_ALIGNMENT_CENTER, 68, 11,
			Color(0.65, 0.7, 0.8))


func _draw_banner() -> void:
	if info_shown:
		return
	var text: String = game.get("banner_text")
	if text.is_empty():
		return
	var font := ThemeDB.fallback_font
	var max_width := Layout.BANNER_MAX_WIDTH
	var fs := 13
	# The left column is narrow, so long turn messages wrap inside it rather
	# than spilling onto the board.
	var size := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, max_width, fs)
	var at: Vector2 = Layout.BANNER_POS
	draw_rect(Rect2(at.x - 8, at.y - 4, size.x + 16, size.y + 12), Color(0, 0, 0, 0.5))
	draw_multiline_string(font, Vector2(at.x, at.y + fs), text, HORIZONTAL_ALIGNMENT_LEFT,
			max_width, fs, -1, Color(0.92, 0.9, 0.82))
