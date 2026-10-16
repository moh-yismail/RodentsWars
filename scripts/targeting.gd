class_name TargetingArrow
extends Control

## Hearthstone-style aiming arrow. Drawn in its own overlay above the cards,
## so the source (a board creature, the equipped relic, a staged spell or the
## hero power) never has to move: the arrow follows the cursor instead.

## The shaft colour is kept close to the target reticle's gold so the arrow and
## its head read as one mark.
const PLAYER_COLOR := Color("f4c542")
const ABILITY_COLOR := Color("ffd35c")
## Size (px) of the target reticle drawn at the arrow's landing point.
const HEAD_SIZE := 57.2
## Gap (px) between the reticle's edge and the arrow shaft's tip.
const RETICLE_PAD := 5.0
## Dashed shaft: length (px) of each slice and of the empty gap between slices.
const DASH_ON := 15.0
const DASH_OFF := 11.0
## How fast (px/sec) the slices march along the shaft toward the reticle.
const DASH_SPEED := 63.0

var game: Node = null
var _was_active: bool = false
var _time: float = 0.0


func setup(p_game: Node) -> void:
	game = p_game
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# A zero-size Control gets its draw culled, so claim the whole viewport.
	position = Vector2.ZERO
	size = Layout.VIEW
	# Above the board and hand cards (z 0-60) and their projectiles, but below
	# the history popup (z 90) and the HUD result overlay (z 100).
	z_index = 70


func _process(delta: float) -> void:
	var active: bool = game != null and game.arrow_origin() != null
	# March the slices only while the aim is over a legal target; over empty
	# space or an invalid target the dashes stay still.
	if active:
		var cursor := get_local_mouse_position()
		if game.arrow_aim(cursor).distance_to(cursor) > 0.5:
			_time += delta
	if active or _was_active:
		queue_redraw()
	_was_active = active


func _draw() -> void:
	if game == null:
		return
	var origin = game.arrow_origin()
	if origin == null:
		return
	var color: Color = ABILITY_COLOR if game.pending_ability else PLAYER_COLOR
	_draw_arrow(origin, game.arrow_aim(get_local_mouse_position()), color)


func _draw_arrow(from: Vector2, to: Vector2, color: Color) -> void:
	var dist := from.distance_to(to)
	if dist < 6.0:
		draw_circle(from, 4.9, color)
		_draw_reticle(to)
		return
	var dir := (to - from).normalized()
	# Stop the shaft short of the reticle so a gap is left between them.
	var end := to - dir * (HEAD_SIZE * 0.5 + RETICLE_PAD)
	if from.distance_to(end) < 4.0:
		draw_circle(from, 4.9, color)
		_draw_reticle(to)
		return
	var normal := Vector2(-dir.y, dir.x)
	# A gentle bow in the shaft, widening with distance.
	var span := from.distance_to(end)
	var bend := clampf(span * 0.16, 0.0, 70.0)
	var ctrl := (from + end) * 0.5 + normal * bend

	var tail_half := 6.3
	var head_half := 2.45
	_draw_dashed_shaft(from, ctrl, end, tail_half, head_half, color)
	draw_circle(from, tail_half, color)
	_draw_reticle(to)


## The shaft, drawn as slices with empty gaps between them. The slices march
## along the curve toward the reticle, so the gaps scroll and the shaft reads as
## a rotating band.
func _draw_dashed_shaft(from: Vector2, ctrl: Vector2, end: Vector2,
		tail_half: float, head_half: float, color: Color) -> void:
	var steps := 90
	var period := DASH_ON + DASH_OFF
	var phase := fposmod(_time * DASH_SPEED, period)
	var prev_p := from
	var prev_t := 0.0
	var prev_tan := _bezier_tangent(from, ctrl, end, 0.0)
	var cum := 0.0
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var p := _bezier(from, ctrl, end, t)
		var tan := _bezier_tangent(from, ctrl, end, t)
		# Slices march toward the reticle as `_time` grows.
		if fposmod(cum - phase, period) < DASH_ON:
			var n0 := Vector2(-prev_tan.y, prev_tan.x).normalized()
			var n1 := Vector2(-tan.y, tan.x).normalized()
			var h0 := lerpf(tail_half, head_half, prev_t)
			var h1 := lerpf(tail_half, head_half, t)
			draw_colored_polygon(PackedVector2Array([
					prev_p + n0 * h0, p + n1 * h1,
					p - n1 * h1, prev_p - n0 * h0]), color)
		cum += prev_p.distance_to(p)
		prev_p = p
		prev_t = t
		prev_tan = tan


## The target reticle drawn where the arrow lands (assets/cards/ui/target.svg).
## When the arrow lands on a creature that would die, its death skull is shown
## instead, so drop the reticle to avoid the two markers overlapping.
func _draw_reticle(to: Vector2) -> void:
	if game != null:
		var victim: Card = game._creature_at(to)
		if victim != null and victim.lethal_target:
			return
	var tex := CardLibrary.icon("target")
	if tex == null:
		return
	var box := Vector2(HEAD_SIZE, HEAD_SIZE)
	draw_texture_rect(tex, Rect2(to - box * 0.5, box), false, Color.WHITE)


func _bezier(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return u * u * a + 2.0 * u * t * b + t * t * c


func _bezier_tangent(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return 2.0 * (1.0 - t) * (b - a) + 2.0 * t * (c - b)
