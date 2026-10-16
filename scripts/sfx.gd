class_name SFX
extends RefCounted

## One-shot sound playback.
##  - per-card sounds: res://assets/cards/<kind>/<id>/<event>.wav, referenced
##    from each card's .tres (CardDef.sound_*), played via play_card()
##  - generic sounds: res://assets/cards/sfx/*.wav (card fallbacks) and
##    res://assets/cards/hero/*.wav (hero power / hero damage), via play()
## Sounds are skipped entirely during fast simulation runs.

static var _streams: Dictionary = {}


static func play(parent: Node, sfx_name: String, volume_db: float = -4.0) -> void:
	if _quiet(parent):
		return
	_play_stream(parent, _generic(sfx_name), volume_db)


## Plays a card's own sound for `event` ("play", "deploy", "attack", "hit",
## "death", "spell"). When the card has no sound for that event the generic
## `fallback` wav (res://assets/cards/sfx/<name>.wav) is used instead.
static func play_card(parent: Node, card: Card, event: String,
		fallback: String = "", volume_db: float = -4.0) -> void:
	if _quiet(parent):
		return
	var stream: AudioStream = null
	if card != null and is_instance_valid(card) and card.def != null:
		stream = card.def.sound_for(event)
	if stream == null and fallback != "":
		stream = _generic(fallback)
	_play_stream(parent, stream, volume_db)


static func _quiet(parent: Node) -> bool:
	return parent == null or not is_instance_valid(parent) \
			or parent.get("fast") == true


static func _generic(sfx_name: String) -> AudioStream:
	if sfx_name == "":
		return null
	var stream: AudioStream = _streams.get(sfx_name)
	if stream == null:
		var path := "res://assets/cards/sfx/%s.wav" % sfx_name
		if not ResourceLoader.exists(path):
			path = "res://assets/cards/hero/%s.wav" % sfx_name
			if not ResourceLoader.exists(path):
				return null
		stream = load(path)
		_streams[sfx_name] = stream
	return stream


static func _play_stream(parent: Node, stream: AudioStream, volume_db: float) -> void:
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
