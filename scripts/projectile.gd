class_name Projectile
extends Node2D

## A short-lived ranged bolt. Spawned by the game when an archer (or any
## ranged attacker) fires, it streaks from the attacker to the target and
## frees itself on arrival. Purely visual — damage is already resolved.

var _dir: Vector2 = Vector2.RIGHT
var _color: Color = Color.WHITE


func launch(from: Vector2, to: Vector2, color: Color, dur: float = 0.16) -> void:
	position = from
	_color = color
	var span := to - from
	_dir = span.normalized() if span.length() > 0.5 else Vector2.RIGHT
	z_index = 60
	queue_redraw()
	var tween := create_tween()
	tween.tween_property(self, "position", to, dur).set_trans(Tween.TRANS_LINEAR)
	tween.tween_callback(queue_free)


func _draw() -> void:
	var normal := Vector2(-_dir.y, _dir.x)
	var tail := -_dir * 30.0
	draw_colored_polygon(PackedVector2Array([
			tail, normal * 4.0, -normal * 4.0]),
			Color(_color.r, _color.g, _color.b, 0.75))
	draw_circle(Vector2.ZERO, 5.0, _color)
	draw_circle(Vector2.ZERO, 2.5, Color.WHITE)
