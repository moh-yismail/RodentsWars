class_name Card
extends Control

signal dropped(card: Card, drop_pos: Vector2)
signal tapped(card: Card)

const BORDER_RADIUS := 9.0
const NAME_H := 26.0
## Movement (px) under which a press-release counts as a tap instead of a drag.
const TAP_SLOP := 10.0

var def: CardDef
var side: int = Layout.SIDE_PLAYER
var zone: String = "hand"
var lane_index: int = -1
var face_up: bool = true

var atk: int = 0
var hp: int = 0
var max_hp: int = 0
var just_played: bool = false
var attacked: bool = false
var attack_ready: bool = false

var base_position: Vector2 = Vector2.ZERO
var interactive: bool = false
var hoverable: bool = false
var layer: int = 0
var targetable: bool = false
var selected: bool = false
var dragging: bool = false
var snap: bool = false
## A valid target that the current pending attack/spell/hero-power would kill
## outright; shows a skull badge on the card.
var lethal_target: bool = false
## Hand cards rest small and overlapped until the hand is opened.
var collapsed: bool = false
## Horizontal offset applied while neighbours make room for an incoming card.
var nudge_x: float = 0.0
## Transient visual offset used to lunge at a target when attacking; it never
## changes base_position, so the card snaps back to its slot afterwards.
var lunge_offset: Vector2 = Vector2.ZERO

var _hovered: bool = false
var _hover_t: float = 0.0
var _glow_t: float = 0.0
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_pos: Vector2 = Vector2.ZERO
var _press_pos: Vector2 = Vector2.ZERO


static func base_color_for(p_def: CardDef, p_side: int) -> Color:
	var player := p_side == Layout.SIDE_PLAYER
	var bg := Color("2f3a30") if player else Color("3a2e2e")
	match p_def.kind:
		CardDef.Kind.SPELL:
			bg = Color("33323f") if player else Color("3f3332")
		CardDef.Kind.RELIC:
			bg = Color("3a3125") if player else Color("3a2b2b")
		CardDef.Kind.ENVIRONMENT:
			bg = Color("24333a") if player else Color("2f2b33")
	return bg


static func accent_for(p_def: CardDef, p_side: int) -> Color:
	var player := p_side == Layout.SIDE_PLAYER
	var accent := Color("8fd79b") if player else Color("e2857a")
	match p_def.kind:
		CardDef.Kind.SPELL:
			accent = Color("8fa8e8") if player else Color("e2a085")
		CardDef.Kind.RELIC:
			accent = Color("e0b45c") if player else Color("e08a6c")
		CardDef.Kind.ENVIRONMENT:
			accent = Color("6fd3c0") if player else Color("b48fe0")
	return accent


## Health/durability colour: red damaged, green at base, blue buffed above base.
static func health_color(p_hp: int, p_def: CardDef) -> Color:
	if p_hp > p_def.health:
		return Color("4a80e0")
	if p_hp < p_def.health:
		return Color("c94434")
	return Color("4ea85c")


## Attack colour: red nerfed below base, gold at base, blue buffed above base.
static func attack_color(p_atk: int, p_def: CardDef) -> Color:
	if p_atk > p_def.attack:
		return Color("4a80e0")
	if p_atk < p_def.attack:
		return Color("c94434")
	return Color("e6c07a")


static func create(p_def: CardDef, p_side: int) -> Card:
	var card := new()
	card.def = p_def
	card.side = p_side
	card.size = Layout.CARD_SIZE
	card.pivot_offset = Layout.CARD_SIZE * 0.5
	card.atk = p_def.attack
	card.hp = p_def.health
	card.max_hp = p_def.health
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.focus_mode = Control.FOCUS_NONE
	card.clip_contents = false
	return card


func set_interactive(value: bool) -> void:
	interactive = value
	_refresh_mouse_filter()
	queue_redraw()


func set_hoverable(value: bool) -> void:
	hoverable = value
	_refresh_mouse_filter()
	queue_redraw()


func _refresh_mouse_filter() -> void:
	if interactive:
		mouse_filter = Control.MOUSE_FILTER_STOP
	elif hoverable:
		# Hover-only cards let clicks fall through to the game, so tapping a
		# creature resolves a staged spell or a selected attacker (no drag).
		mouse_filter = Control.MOUSE_FILTER_PASS
	else:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hovered = false


func hover_amount() -> float:
	return _hover_t


func snap_card() -> void:
	snap = true
	return def.is_creature()


## Whether a dragged card should chase the cursor. Attack sources and
## targeted spells aim with an arrow and stay put; everything else (playing
## a creature, relic or field) is dragged into place.
func _follows_cursor() -> bool:
	if zone == "board" or zone == "weapon":
		return false
	if zone == "hand" and (def.needs_creature_target() or collapsed):
		return false
	return true


func zone_scale() -> float:
	if zone == "reveal":
		return 1.75
	if zone == "board":
		return Layout.BOARD_SCALE
	if zone == "weapon":
		return 0.36
	if zone == "environment":
		return 0.5
	if zone == "hand" and collapsed:
		return Layout.HAND_COLLAPSED_SCALE
	return 1.0


func take_damage(amount: int) -> void:
	hp -= amount
	queue_redraw()


func is_dead() -> bool:
	return hp <= 0


func _process(delta: float) -> void:
	var previous_hover := _hover_t
	var wanted_hover := 1.0 if _hovered and not dragging else 0.0
	_hover_t = lerpf(_hover_t, wanted_hover, minf(1.0, delta * 14.0))
	if absf(_hover_t - wanted_hover) < 0.002:
		_hover_t = wanted_hover

	if targetable or selected:
		_glow_t += delta
		queue_redraw()

	var wanted_position: Vector2
	if dragging:
		# Attacking and targeted casting aim with an arrow instead of dragging
		# the card around, so the card holds its slot.
		if _follows_cursor():
			z_index = 50
			position = _drag_pos - _drag_offset
			scale = Vector2.ONE
		elif zone == "hand" and collapsed:
			# A resting (collapsed) hand card never moves: a press only fans the
			# hand open, so hold it exactly where it rests.
			z_index = layer
			position = base_position
			scale = Vector2.ONE * Layout.HAND_COLLAPSED_SCALE
		else:
			z_index = 50
			position = base_position
			scale = Vector2.ONE
	else:
		var base_scale := zone_scale()
		wanted_position = base_position + lunge_offset \
				+ Vector2(nudge_x, -18.0 * _hover_t * base_scale)
		var weight := minf(1.0, delta * 14.0)
		var wanted_z := layer + (40 if _hover_t > 0.02 else 0)
		if z_index != wanted_z:
			z_index = wanted_z
		var hover_bump := 0.18 if zone == "board" else 0.07
		if snap:
			position = wanted_position
			scale = Vector2.ONE * base_scale * (1.0 + hover_bump * _hover_t)
			snap = false
		else:
			position = position.lerp(wanted_position, weight)
			if position.distance_to(wanted_position) < 0.4:
				position = wanted_position
			var target_scale := Vector2.ONE * base_scale * (1.0 + hover_bump * _hover_t)
			scale = scale.lerp(target_scale, weight)

	if dragging or absf(_hover_t - previous_hover) > 0.0005:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		print("DBGPRESS %s zone=%s pos=%s ev_local=%s ev_global=%s" % [
				def.display_name, zone, str(position), str(event.position),
				str(event.global_position)])
		dragging = true
		_press_pos = event.global_position
		_drag_pos = event.global_position
		_drag_offset = event.global_position - position
		if _follows_cursor():
			scale = Vector2.ONE
		queue_redraw()
		# Keep the press away from click-to-target handling in the game.
		accept_event()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and dragging:
		_drag_pos = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and dragging:
		dragging = false
		var drop_pos: Vector2 = event.position
		if zone == "board":
			layer = 5
			snap = true
		elif zone == "weapon" or zone == "environment":
			layer = 6
			snap = true
		queue_redraw()
		if _press_pos.distance_to(drop_pos) < TAP_SLOP:
			tapped.emit(self)
		else:
			dropped.emit(self, drop_pos)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER and (interactive or hoverable):
		_hovered = true
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT and _hovered:
		_hovered = false
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if not face_up:
		_draw_back(font)
		return

	var bg := base_color_for(def, side)
	var accent := accent_for(def, side)

	if targetable or selected:
		_draw_selection_glow()

	if _minimal_board():
		_draw_minimal(font, bg, accent)
		if lethal_target:
			# The kill marker is a big skull centred over the minion.
			draw_skull(self, size * 0.5, 42.0)
		return

	if lethal_target:
		draw_skull(self, Vector2(22.0, 22.0), 15.0)

	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(int(BORDER_RADIUS))
	sb.set_border_width_all(2)
	sb.border_color = accent.darkened(0.35)
	if _hover_t > 0.05:
		sb.border_color = sb.border_color.lerp(Color("ffe08a"), _hover_t)
	if attack_ready:
		sb.border_color = Color("6fe08a")
		sb.set_border_width_all(3)
	if targetable:
		sb.border_color = Color("ffd35c")
		sb.set_border_width_all(3)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))

	_draw_name(font, accent)
	_draw_art(font, accent)
	# Board cards only reach this branch while hovered, so they get the
	# detail treatment (rules text + cost gem) too.
	var show_detail: bool = zone == "hand" or zone == "board"
	if show_detail:
		_draw_text(font)
	if def.is_creature() or def.is_relic():
		_draw_stat_badges(font)
	if show_detail:
		_draw_cost()


## Pulsing golden halo drawn just outside the card while it is a valid
## target (or the selected attacker) — the "tap me" glow.
func _draw_selection_glow() -> void:
	var pulse := 0.5 + 0.5 * sin(_glow_t * 6.0)
	var glow := Color(1.0, 0.83, 0.36, 0.35 + 0.5 * pulse)
	# A board creature is an oval, so halo it as an oval rather than a card.
	if def.is_creature() and zone == "board":
		var pts := _ellipse_points(size * 0.5, _oval_radii() + Vector2(5.0, 5.0), 56)
		pts.append(pts[0])
		draw_polyline(pts, glow, 5.0, true)
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.83, 0.36, 0.0)
	sb.set_corner_radius_all(int(BORDER_RADIUS + 6))
	sb.set_border_width_all(5)
	sb.border_color = glow
	draw_style_box(sb, Rect2(Vector2(-6.0, -6.0), size + Vector2(12.0, 12.0)))


## Radii of a board creature's oval body (fills the card with a small margin).
func _oval_radii() -> Vector2:
	return Vector2(size.x * 0.5 - 3.0, size.y * 0.5 - 3.0)


## Points tracing an ellipse, for polygon fill or outline drawing.
func _ellipse_points(center: Vector2, radii: Vector2, segments: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in segments:
		var t := TAU * float(i) / float(segments)
		pts.append(center + Vector2(cos(t) * radii.x, sin(t) * radii.y))
	return pts


## Load an icon and bake it to a white silhouette so a badge colour can tint it
## via modulate.
static func _bake_white(icon_name: String) -> Texture2D:
	var src := CardLibrary.icon(icon_name)
	if src == null:
		return null
	var img := src.get_image()
	if img == null:
		return src
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var a := img.get_pixel(x, y).a
			if a > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## The lethal skull icon, baked white so the badge colour can tint it.
static var _skull_tex: Texture2D = null


static func skull_texture() -> Texture2D:
	if _skull_tex == null:
		_skull_tex = _bake_white("skull")
		if _skull_tex == null:
			_skull_tex = CardLibrary.icon("skull")
	return _skull_tex


## The deathrattle marker icon (assets/cards/ui/deathrattle_skull.svg), baked
## white; falls back to the lethal skull if it is missing.
static var _deathrattle_skull_tex: Texture2D = null


static func deathrattle_skull_texture() -> Texture2D:
	if _deathrattle_skull_tex == null:
		_deathrattle_skull_tex = _bake_white("deathrattle_skull")
		if _deathrattle_skull_tex == null:
			_deathrattle_skull_tex = skull_texture()
	return _deathrattle_skull_tex


## A skull marker predicting an imminent kill. Used for lethal creature targets
## and lethal hero targets.
static func draw_skull(c: CanvasItem, center: Vector2, radius: float) -> void:
	var tex := skull_texture()
	if tex == null:
		return
	var box := Vector2(radius, radius) * 2.0
	var rect := Rect2(center - box * 0.5, box)
	c.draw_texture_rect(tex, Rect2(rect.position + Vector2(radius * 0.09, radius * 0.09), rect.size),
			false, Color(0, 0, 0, 0.55))
	c.draw_texture_rect(tex, rect, false, Color(0.96, 0.92, 0.9))


## The blood-drop health icon, baked to a white silhouette so the current
## health colour can tint it via modulate.
static var _drop_tex: Texture2D = null


static func drop_texture() -> Texture2D:
	if _drop_tex == null:
		var src := CardLibrary.icon("blood_drop")
		if src != null:
			var img := src.get_image()
			if img != null:
				if img.is_compressed():
					img.decompress()
				img.convert(Image.FORMAT_RGBA8)
				for y in img.get_height():
					for x in img.get_width():
						var a := img.get_pixel(x, y).a
						if a > 0.0:
							img.set_pixel(x, y, Color(1, 1, 1, a))
				_drop_tex = ImageTexture.create_from_image(img)
		if _drop_tex == null:
			_drop_tex = CardLibrary.icon("blood_drop")
	return _drop_tex


## Health badge: the blood-drop icon from assets/cards/ui/blood_drop.svg,
## tinted by `color` (green at base, red when damaged, blue when buffed).
static func draw_drop(c: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var tex := drop_texture()
	if tex == null:
		return
	var box := Vector2(radius, radius) * 2.0
	c.draw_texture_rect(tex, Rect2(center - box * 0.5, box), false, color)


## Draws `tex` filling `dest` at an explicit `scale` (texture pixels per unit),
## cropping the overflow and keeping the source centred.
static func draw_cover_scaled(c: CanvasItem, tex: Texture2D, dest: Rect2, scale: float, modulate: Color) -> void:
	if tex == null or scale <= 0.0 or dest.size.x <= 0.0 or dest.size.y <= 0.0:
		return
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var src_size := dest.size / scale
	var src_pos := (ts - src_size) * 0.5
	c.draw_texture_rect_region(tex, dest, Rect2(src_pos, src_size), modulate, false, true)


## Draws `tex` filling `rect` without distortion, cropping the overflow
## (Hearthstone-style "cover" fit) so any source aspect ratio works.
static func draw_cover(c: CanvasItem, tex: Texture2D, rect: Rect2, modulate: Color) -> void:
	if tex == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	draw_cover_scaled(c, tex, rect, maxf(rect.size.x / ts.x, rect.size.y / ts.y), modulate)


## Zoom the board oval uses for a card of `card_size`: fit by the body's height.
## Card mode reuses it so a creature keeps the same zoom off the board.
static func oval_art_scale(tex: Texture2D, card_size: Vector2) -> float:
	if tex == null:
		return 1.0
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return 1.0
	var body := card_size - Vector2(6.0, 6.0)
	return maxf(body.x / ts.x, body.y / ts.y)


## Fills an ellipse with `tex` (cover-fit, no distortion), clipped to the oval
## so a board creature's art matches its rounded body instead of a box.
static func draw_oval_cover(c: CanvasItem, tex: Texture2D, center: Vector2, radii: Vector2, modulate: Color) -> void:
	if tex == null:
		return
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var rect := Rect2(center - radii, radii * 2.0)
	var scale := maxf(rect.size.x / ts.x, rect.size.y / ts.y)
	var src_size := rect.size / scale
	var src_pos := (ts - src_size) * 0.5
	var segments := 56
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	for i in segments:
		var t := TAU * float(i) / float(segments)
		var p := center + Vector2(cos(t) * radii.x, sin(t) * radii.y)
		points.append(p)
		colors.append(modulate)
		uvs.append((src_pos + (p - rect.position) / rect.size * src_size) / ts)
	c.draw_polygon(points, colors, uvs, tex)


## Sword silhouette for a warrior's attack: pointed blade, crossguard and grip.
static func draw_sword(c: CanvasItem, center: Vector2, half: float, blade: Color, metal: Color) -> void:
	var bw := half * 0.17
	var guard_y := center.y + half * 0.3
	c.draw_colored_polygon(PackedVector2Array([
			center + Vector2(0.0, -half),
			Vector2(center.x + bw, center.y - half * 0.45),
			Vector2(center.x + bw, guard_y),
			Vector2(center.x - bw, guard_y),
			Vector2(center.x - bw, center.y - half * 0.45)]), blade)
	c.draw_rect(Rect2(center.x - half * 0.48, guard_y, half * 0.96, half * 0.16), metal)
	c.draw_rect(Rect2(center.x - bw * 0.55, guard_y + half * 0.16, bw * 1.1, half * 0.4),
			metal.darkened(0.35))
	c.draw_circle(Vector2(center.x, guard_y + half * 0.56 + bw * 0.6), bw * 0.9, metal)


## Spear silhouette for an archer's attack: a long shaft with a leaf-shaped head.
static func draw_spear(c: CanvasItem, center: Vector2, half: float, shaft: Color, tip: Color) -> void:
	var sw := half * 0.11
	c.draw_colored_polygon(PackedVector2Array([
			Vector2(center.x + sw, center.y - half * 0.5),
			Vector2(center.x + sw, center.y + half),
			Vector2(center.x - sw, center.y + half),
			Vector2(center.x - sw, center.y - half * 0.5)]), shaft)
	c.draw_colored_polygon(PackedVector2Array([
			center + Vector2(0.0, -half),
			Vector2(center.x + half * 0.2, center.y - half * 0.5),
			center + Vector2(0.0, -half * 0.2),
			Vector2(center.x - half * 0.2, center.y - half * 0.5)]), tip)
	c.draw_rect(Rect2(center.x - half * 0.14, center.y - half * 0.52, half * 0.28, half * 0.12),
			tip.darkened(0.25))


## Cards sitting in a lane drop the card framework (frame, name, ribbon, cost)
## and show only art, type and stats. Hovering pops the whole card back with
## its rules text. Transient zone changes (spells mid-play) keep the full card.
func _minimal_board() -> bool:
	# While this card is the target of an aim, keep it small so its lethal
	# skull stays visible instead of being covered by the popped-up card.
	return zone == "board" and lane_index >= 0 and (_hover_t < 0.4 or targetable)


func _draw_minimal(font: Font, bg: Color, accent: Color) -> void:
	if def.is_creature():
		_draw_oval_minion(font, bg, accent)
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(int(BORDER_RADIUS))
	sb.set_border_width_all(1)
	sb.border_color = Color(1, 1, 1, 0.14)
	if attack_ready:
		sb.border_color = Color("6fe08a")
		sb.set_border_width_all(3)
	if targetable:
		sb.border_color = Color("ffd35c")
		sb.set_border_width_all(3)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))

	var icon := def.art
	if icon:
		draw_cover(self, icon, Rect2(Vector2(17, 34), Vector2(84, 84)),
				accent.lerp(Color.WHITE, 0.35))
	else:
		draw_string(font, Vector2(size.x * 0.5 - 13, 86), def.display_name.substr(0, 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 26, accent)

	_draw_stat_badges(font)


## A board creature renders as an oval minion: the art fills an ellipse with
## small ATK/HP badges tucked into the lower corners (and a deathrattle skull
## between them). Hovering pops the full rectangular card back.
func _draw_oval_minion(font: Font, bg: Color, accent: Color) -> void:
	var center := size * 0.5
	var radii := _oval_radii()

	# Soft drop shadow so the oval reads against the board.
	draw_colored_polygon(_ellipse_points(center + Vector2(0, 3), radii, 56), Color(0, 0, 0, 0.35))
	draw_colored_polygon(_ellipse_points(center, radii, 56), bg)

	# Art, cover-fit and clipped to the oval body.
	var icon := def.art
	if icon:
		draw_oval_cover(self, icon, center, radii, accent.lerp(Color.WHITE, 0.35))
	else:
		draw_string(font, center + Vector2(-14, 9), def.display_name.substr(0, 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 34, accent)

	# Rim: green while attack-ready, gold while targetable, else the accent.
	var rim := accent.darkened(0.35)
	var width := 2.0
	if attack_ready:
		rim = Color("6fe08a")
		width = 3.0
	if targetable:
		rim = Color("ffd35c")
		width = 3.0
	var outline := _ellipse_points(center, radii, 56)
	outline.append(outline[0])
	draw_polyline(outline, rim, width, true)

	# ATK and HP sit together on one line, 1.2x bigger, their centres resting on
	# the oval border (left and right).
	var r := 13.5 * 1.2
	var stats_y := radii.y * 0.52
	var stats_x := sqrt(1.0 - 0.52 * 0.52)
	var atk_pos := center + Vector2(-radii.x * stats_x, stats_y)
	var hp_pos := center + Vector2(radii.x * stats_x, stats_y)
	draw_drop(self, hp_pos + Vector2(0, 1.5), r + 1.5, Color(0, 0, 0, 0.45))
	draw_drop(self, hp_pos, r, health_color(hp, def))
	_center_text(font, hp_pos + Vector2(0, 3), str(maxi(hp, 0)), 18, Color.WHITE)
	_draw_attack_badge(atk_pos, r)
	_center_text(font, atk_pos, str(atk), 18, Color.WHITE)

	if def.has_deathrattle():
		_draw_deathrattle_badge(center + Vector2(0, radii.y), r * 0.9)


func _art_top() -> float:
	return 31.0


func _art_height() -> float:
	return 60.0


func _draw_back(font: Font) -> void:
	var tex := CardLibrary.card_back()
	if tex:
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("28425c"))


func _draw_name(font: Font, accent: Color) -> void:
	var color := Color(0.96, 0.95, 0.9)
	var fs := 13
	while fs > 7 and font.get_string_size(def.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 8.0 - 8.0:
		fs -= 1
	var w := font.get_string_size(def.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var name_rect_width := size.x - 8.0 - 8.0
	draw_string(font, Vector2(8.0 + (name_rect_width - w) * 0.5, 19.0), def.display_name,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	draw_line(Vector2(8, NAME_H + 1), Vector2(size.x - 8, NAME_H + 1), accent.darkened(0.2), 1.0)


func _draw_art(font: Font, accent: Color) -> void:
	var art := Rect2(8, _art_top(), size.x - 16, _art_height())
	var art_sb := StyleBoxFlat.new()
	art_sb.bg_color = Color(0.06, 0.06, 0.07, 0.55)
	art_sb.set_corner_radius_all(6)
	art_sb.set_border_width_all(1)
	art_sb.border_color = Color(1, 1, 1, 0.08)
	draw_style_box(art_sb, art)

	var icon := def.art
	if icon == null:
		draw_string(font, art.position + Vector2(10, art.size.y * 0.62),
				def.display_name.substr(0, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, accent)
		return
	# Reuse the board oval's zoom so a creature looks the same in card mode,
	# backed off to 0.49x so the card shows more of the art.
	draw_cover_scaled(self, icon, Rect2(art.position, art.size), oval_art_scale(icon, size) * 0.49,
			accent.lerp(Color(1, 1, 1, 1), 0.35))


func _draw_text(font: Font) -> void:
	# Vanilla cards (no effect, target or deathrattle) only carry flavour text;
	# don't render it — the card shows just its art and stats.
	if not def.affects_game():
		return
	var top := _art_top() + _art_height() + 6.0
	var bottom := size.y - (30.0 if (def.is_creature() or def.is_relic()) else 8.0)
	var width := size.x - 14.0
	var fs := 10
	var text: String = def.text
	while fs > 7 and font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width, fs).y > bottom - top:
		fs -= 1
	draw_multiline_string(font, Vector2(7, top + 9), text,
			HORIZONTAL_ALIGNMENT_CENTER, width, fs, -1, Color(0.8, 0.8, 0.78))


func _draw_stat_badges(font: Font) -> void:
	var r := 15.6
	var atk_pos := Vector2(r + 3.0, size.y - r - 3.0)
	var hp_pos := Vector2(size.x - r - 3.0, size.y - r - 3.0)

	# Health: a blood drop (Hearthstone style), coloured by damage.
	draw_drop(self, hp_pos + Vector2(0, 1.5), r + 1.5, Color(0, 0, 0, 0.45))
	draw_drop(self, hp_pos, r, health_color(hp, def))
	_center_text(font, hp_pos + Vector2(0, 3), str(maxi(hp, 0)), 16, Color.WHITE)

	# Attack: a sword for warriors/relics, a bow for archers. Both carry a filled
	# gem whose colour tracks a buff (blue) or nerf (red) to its attack.
	_draw_attack_badge(atk_pos, r)
	_center_text(font, atk_pos, str(atk), 14, Color.WHITE)
	# Deathrattle cards carry a skull between their attack and health badges,
	# but only while they sit on the board — never in hand.
	if zone == "board" and def.has_deathrattle():
		_draw_deathrattle_badge(Vector2(size.x * 0.5, size.y - r), r * 0.9)


## The deathrattle marker: just the deathrattle_skull icon centred between the
## attack and health badges on board cards, with a faint drop shadow for
## legibility over bright art.
func _draw_deathrattle_badge(center: Vector2, radius: float) -> void:
	var tex := deathrattle_skull_texture()
	if tex == null:
		return
	var box := Vector2(radius, radius) * 2.0
	var rect := Rect2(center - box * 0.5, box)
	draw_texture_rect(tex, Rect2(rect.position + Vector2(1.2, 1.2), rect.size), false,
			Color(0, 0, 0, 0.55))
	draw_texture_rect(tex, rect, false, Color(0.97, 0.95, 0.9))


## Weapon attack badge: a sword icon (assets/cards/ui/sword.svg) for warriors/
## relics or a bow icon (assets/cards/ui/bow_arrow.svg) for archers, with a
## buff/nerf gem sitting in the middle of the weapon.
func _draw_attack_badge(center: Vector2, r: float) -> void:
	var icon_name := "bow_arrow" if def.subtype == "archer" else "sword"
	var tex := CardLibrary.icon(icon_name)
	if tex:
		var box := Vector2(r, r) * 2.32
		draw_texture_rect(tex, Rect2(center - box * 0.5, box), false, Color.WHITE)
	elif def.subtype == "archer":
		draw_spear(self, center, r, Color("e6c07a"), Color("b9822f"))
	else:
		draw_sword(self, center, r, Color("e6c07a"), Color("b9822f"))
	# Buff/nerf gem in the middle of the weapon.
	var gem_r := r * 0.6
	draw_circle(center + Vector2(0, 1.5), gem_r + 1.5, Color(0, 0, 0, 0.6))
	draw_circle(center, gem_r, attack_color(atk, def))


func _draw_cost() -> void:
	var r := 15.6
	var pos := Vector2(r, r)
	var icon := CardLibrary.icon("coins")
	if icon:
		var box := Vector2(r, r) * 2.5
		draw_texture_rect(icon, Rect2(pos - box * 0.5, box), false, Color.WHITE)
	else:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("3f7fd0")
		sb.set_corner_radius_all(int(r))
		draw_style_box(sb, Rect2(pos - Vector2(r, r), Vector2(r * 2, r * 2)))
	# Cost numeral sits on the coin face: bold rounded digits with a light border
	# so they read over the orange coin (and its dark imprint).
	var text := str(def.cost)
	var fs := 22
	var cost_f := cost_font()
	var max_w := r * 1.9
	var w := cost_f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if w > max_w:
		fs = maxi(10, int(float(fs) * max_w / w))
		w = cost_f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var baseline := pos + Vector2(-w * 0.5, fs * 0.35)
	draw_string_outline(cost_f, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3,
			Color("e7e7e7"))
	draw_string(cost_f, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("354550"))


static var _cost_font: Font = null

## Bold rounded face for the cost numeral: a rounded system font at bold weight
## (falls back to a system sans, emboldened, when no rounded face is installed).
func cost_font() -> Font:
	if _cost_font != null:
		return _cost_font
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray([
			"Arial Rounded MT Bold", "SF Pro Rounded", "Varela Round",
			"Nunito", "Quicksand", "Comic Sans MS"])
	sys.font_weight = 700
	sys.font_italic = false
	sys.allow_system_fallback = true
	var v := FontVariation.new()
	v.base_font = sys
	v.variation_embolden = 0.15
	_cost_font = v
	return _cost_font


func _center_text(font: Font, center: Vector2, text: String, font_size: int, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(center.x - w * 0.5, center.y + font_size * 0.35), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
