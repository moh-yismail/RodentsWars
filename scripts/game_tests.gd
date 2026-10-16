class_name GameTests
extends Node

## Development-only QA harness, kept out of game.gd so the match logic stays
## readable. Run with the user args --combat-test (deterministic geometry and
## combat/logic checks) or --itest (scripted mouse input + screenshots).

var game: Game = null


func setup(p_game: Game) -> void:
	game = p_game


func run_combat(p_game: Game) -> void:
	game = p_game
	_combat_test()


func run_input(p_game: Game) -> void:
	game = p_game
	await _run_input_test()


func _run_input_test() -> void:
	var fails: Array = []
	var drag_ok := false
	for attempt in range(6):
		if not await _wait_player_turn(900):
			fails.append("never reached player turn (phase=%d)" % game.phase)
			break
		if _pick_affordable_creature() != null and _first_empty_player_lane() >= 0:
			await _itest_stage_tap(fails)
			await _itest_step_drag(fails)
			drag_ok = fails.is_empty()
			break
		var skip := game.turn_number
		if not await _press_end_turn():
			fails.append("End Turn ignored on turn %d" % game.turn_number)
			break
		if not await _wait_turn_change(skip, fails):
			break
	if not drag_ok and fails.is_empty():
		fails.append("no creature could be played in 6 turns")
	if fails.is_empty():
		var after_play := game.turn_number
		if not await _press_end_turn():
			fails.append("End Turn ignored after playing a creature")
		elif await _wait_turn_change(after_play, fails):
			await _frames(4)
			_save_screenshot()
			await _itest_tap_play(fails)
			await _itest_attack(fails)
	if fails.is_empty() and not game.history.is_empty():
		var line := game.history.line_rect(0)
		if line.size == Vector2.ZERO:
			fails.append("history line not visible for hover")
		else:
			var dialog_ok := false
			var press := line.position + line.size * 0.5
			for frame in range(8):
				_send_motion(press)
				await _frames(1)
				_send_button(press, true)
				await _frames(1)
				_send_button(press, false)
				await _frames(1)
				if not game.history.selected_entry().is_empty():
					dialog_ok = true
					break
			if not dialog_ok:
				fails.append("history popup did not open on click")
			else:
				_save_screenshot("history")
			_send_motion(Vector2(640.0, 400.0))
			await _frames(2)
	if game.history.is_empty():
		fails.append("turn log recorded nothing")
	if fails.is_empty():
		print("ITEST_PASS turns=%d energy=%d enemy_hp=%d" % [game.turn_number, game.player_energy, game.enemy_hp])
		get_tree().quit(0)
	else:
		for f in fails:
			print("ITEST_FAIL " + str(f))
		get_tree().quit(1)


## Press point for a hand card in the fan (centre of the card).
func _stack_press(card: Card) -> Vector2:
	return card.base_position + card.size * 0.5


## Tap a resting (collapsed) hand card once so the fan opens. Cards can only be
## played or cast once the hand is open, so the input test opens it first.
func _itest_open_hand() -> void:
	if game.hand_open:
		return
	var card: Card = null
	for c in game.player_hand:
		if is_instance_valid(c):
			card = c
			break
	if card == null:
		return
	var settle := 0
	while settle < 180 and card.position.distance_to(card.base_position) > 2.0:
		await get_tree().process_frame
		settle += 1
	var at := _stack_press(card)
	_send_motion(at)
	await _frames(3)
	_send_button(at, true)
	await _frames(2)
	_send_button(at, false)
	await _frames(6)


## Tap a hand card: the hand fans open and the card stages in its own slot
## (never lifted to the centre) with lane glows; a second tap sends it back.
func _itest_stage_tap(fails: Array) -> void:
	await _itest_open_hand()
	var card := _pick_affordable_creature()
	if card == null:
		return
	var settle := 0
	while settle < 180 and card.position.distance_to(card.base_position) > 2.0:
		await get_tree().process_frame
		settle += 1
	var strip := _stack_press(card)
	_send_motion(strip)
	await _frames(3)
	_send_button(strip, true)
	await _frames(2)
	_send_button(strip, false)
	await _frames(4)
	if game.staged_card != card:
		fails.append("tap did not stage %s (staged=%s)" % [
				card.def.display_name, str(game.staged_card)])
		return
	var open_slot := Layout.hand_slot(game.player_hand.find(card), game.player_hand.size())
	if card.base_position.distance_to(open_slot) > 1.0:
		fails.append("staged card left its hand slot (%s, want %s)" % [
				str(card.base_position), str(open_slot)])
	if game.board.highlight_lanes.is_empty():
		fails.append("no lane glow while a creature is staged")
	await _save_screenshot("staged")
	# Wait for the card to settle into its slot before tapping it, so the tap
	# lands on the staged card and not a neighbour still passing over it.
	var staged_settle := 0
	while staged_settle < 180 and card.position.distance_to(card.base_position) > 2.0:
		await get_tree().process_frame
		staged_settle += 1
	var staged_at := card.position + card.size * 0.5
	_send_motion(staged_at)
	await _frames(3)
	_send_button(staged_at, true)
	await _frames(2)
	_send_button(staged_at, false)
	await _frames(4)
	if game.staged_card != null:
		fails.append("tapping the staged card did not send it back")
	elif card.base_position.distance_to(open_slot) > 1.0:
		fails.append("unstaged card did not return to hand position (%s)" % str(card.base_position))
	_send_motion(Vector2(960.0, 650.0))
	await _frames(10)


## Stage a creature with a tap, then tap an empty lane to play it.
func _itest_tap_play(fails: Array) -> void:
	await _itest_open_hand()
	var card := _pick_affordable_creature()
	var lane := _first_empty_player_lane()
	if card == null or lane < 0:
		return
	var settle := 0
	while settle < 180 and card.position.distance_to(card.base_position) > 2.0:
		await get_tree().process_frame
		settle += 1
	var strip := _stack_press(card)
	_send_motion(strip)
	await _frames(3)
	_send_button(strip, true)
	await _frames(2)
	_send_button(strip, false)
	await _frames(8)  # allow staged modes to settle
	if game.staged_card != card:
		fails.append("tap did not stage %s for lane play" % card.def.display_name)
		return
	var lane_at := Layout.lane_rect(Layout.SIDE_PLAYER, lane).get_center()
	_send_motion(lane_at)
	await _frames(3)
	_send_button(lane_at, true)
	await _frames(10)
	_send_button(lane_at, false)
	await _frames(10)
	if game.lanes[lane][Layout.SIDE_PLAYER] != card and _lane_of(Layout.SIDE_PLAYER, card) < 0:
		fails.append("tapping an empty lane did not play the staged creature")
		print("DBG_TAPFAIL staged=%s card_at_lane=%s lane=%d pos=%s card_zone=%s card_pos=%s base=%s drag=%s sel=%s in_hand=%s" % [
				str(game.staged_card), str(game.lanes[lane][Layout.SIDE_PLAYER]), lane, str(lane_at),
				card.zone, str(card.position), str(card.base_position), str(card.dragging),
				str(card.selected), str(game.player_hand.has(card))])
		return
	elif game.staged_card != null:
		fails.append("staged card lingered after playing")
		return


func _itest_step_drag(fails: Array) -> void:
	await _itest_open_hand()
	var card := _pick_affordable_creature()
	if card == null:
		fails.append("no affordable creature in hand")
		return
	var lane := _first_empty_player_lane()
	if lane < 0:
		fails.append("no empty lane")
		return
	var energy_before := game.player_energy
	var settle := 0
	while settle < 180 and card.position.distance_to(card.base_position) > 2.0:
		await get_tree().process_frame
		settle += 1
	var from: Vector2 = _stack_press(card)
	var to: Vector2 = Layout.lane_rect(Layout.SIDE_PLAYER, lane).get_center()
	_send_motion(from)
	await _frames(4)
	_send_button(from, true)
	await _frames(3)
	if not card.dragging:
		fails.append("press did not reach card at %s" % from)
		return
	for step in range(1, 5):
		_send_motion(from.lerp(to, float(step) / 4.0))
		await _frames(2)
	if game.board.highlight_lanes.is_empty():
		fails.append("no lane highlights while dragging")
	_send_button(to, false)
	await _frames(10)
	if card.zone != "board":
		fails.append("drop rejected, zone=%s" % card.zone)
	elif _lane_of(Layout.SIDE_PLAYER, card) < 0:
		fails.append("card not on the board after drop")
	elif game.player_energy >= energy_before:
		fails.append("energy not spent (%d -> %d)" % [energy_before, game.player_energy])
	elif game._reveal_holder == null or not is_instance_valid(game._reveal_holder):
		fails.append("play reveal did not appear after playing a creature")
	if fails.is_empty():
		_save_screenshot("reveal")
	if fails.is_empty():
		var drop_settle := 0
		while drop_settle < 180 and card.position.distance_to(card.base_position) > 2.0:
			await get_tree().process_frame
			drop_settle += 1
		var at: Vector2 = card.base_position + card.size * 0.5
		_send_motion(Vector2(640, 520))
		await _frames(3)
		_send_motion(at)
		var hover_wait := 0
		while game.hovered_card != card and hover_wait < 40:
			_send_motion(at)
			await get_tree().process_frame
			hover_wait += 1
		if game.hovered_card != card:
			fails.append("hover info did not activate for %s" % card.def.display_name)
		elif not game.info_shown:
			fails.append("info panel did not appear on hover")
		else:
			await _save_screenshot("hover")
		_send_motion(Vector2(960.0, 650.0))
		await _frames(6)


func _itest_attack(fails: Array) -> void:
	for attempt in range(4):
		var attacker := _ready_player_creature()
		if attacker == null:
			var develop: Array = []
			if _pick_affordable_creature() != null and _first_empty_player_lane() >= 0:
				await _itest_step_drag(develop)
			var pass_turn := game.turn_number
			if not await _press_end_turn():
				fails.append("End Turn ignored on turn %d" % game.turn_number)
				return
			if not await _wait_turn_change(pass_turn, fails):
				return
			continue
		var hp_before := game.enemy_hp
		var from: Vector2 = attacker.base_position + attacker.size * 0.5
		var to: Vector2 = Layout.hero_rect(Layout.SIDE_ENEMY).get_center()
		_send_motion(from)
		await _frames(4)
		# Tap first: selecting a ready creature must light up its targets.
		_send_button(from, true)
		await _frames(2)
		_send_button(from, false)
		await _frames(4)
		if game.selected_attacker != attacker:
			fails.append("tap did not select the ready attacker (selected=%s)" % str(game.selected_attacker))
			return
		if not game.board.highlight_heroes.has(Layout.SIDE_ENEMY) \
				or game.board.highlight_creatures.size() != _enemy_creature_count():
			fails.append("attack targets did not glow after tap-selecting")
		# Aim at the enemy hero without moving the attacker: the arrow must
		# spring from the creature's slot.
		_send_motion(to)
		await _frames(3)
		var aim_origin = game.arrow_origin()
		if aim_origin == null:
			fails.append("targeting arrow did not appear for a selected attacker")
		elif aim_origin.distance_to(attacker.get_global_rect().get_center()) > 1.0:
			fails.append("targeting arrow did not spring from the attacker")
		else:
			await _save_screenshot("aim")
		_send_motion(from)
		await _frames(2)
		_send_button(from, true)
		await _frames(3)
		if not attacker.dragging:
			fails.append("press did not reach board creature at %s" % from)
			return
		for step in range(1, 5):
			_send_motion(from.lerp(to, float(step) / 4.0))
			await _frames(2)
		if not game.board.highlight_heroes.has(Layout.SIDE_ENEMY):
			fails.append("enemy hero not highlighted while dragging an attacker")
		if not game.board.highlight_creatures.is_empty() and game.board.highlight_creatures.size() != _enemy_creature_count():
			fails.append("wrong creatures highlighted (%d of %d)" % [
					game.board.highlight_creatures.size(), _enemy_creature_count()])
		_send_button(to, false)
		await _frames(3)
		# Capture the clash: a lunge for melee, a bolt for ranged attackers.
		await _save_screenshot("projectile" if attacker.def.ranged() else "clash")
		await _frames(7)
		if game.enemy_hp >= hp_before:
			fails.append("face attack did not damage hero (%d -> %d)" % [hp_before, game.enemy_hp])
		elif is_instance_valid(attacker) and not attacker.attacked:
			fails.append("attacker was not marked as having attacked")
		return
	fails.append("no ready creature to attack with")


func _enemy_creature_count() -> int:
	var count := 0
	for lane in game.lanes:
		if lane[Layout.SIDE_ENEMY]:
			count += 1
	return count


func _ready_player_creature() -> Card:
	for lane in game.lanes:
		var creature = lane[Layout.SIDE_PLAYER]
		if creature and not creature.just_played and not creature.attacked:
			return creature
	return null


func _pick_affordable_creature() -> Card:
	for i in range(game.player_hand.size() - 1, -1, -1):
		var c: Card = game.player_hand[i]
		if c.def.is_creature() and c.def.cost <= game.player_energy:
			return c
	return null


func _first_empty_player_lane() -> int:
	for i in range(Layout.LANE_X.size()):
		if game.lanes[i][Layout.SIDE_PLAYER] == null:
			return i
	return -1


## The lane holding `card` on `side`, or -1. Occupants re-centre and shuffle as
## creatures are played, so a drop can land in a different index than the slot
## the cursor was over; callers assert the card landed, not which slot.
func _lane_of(side: int, card: Card) -> int:
	for i in range(Layout.LANE_X.size()):
		if game.lanes[i][side] == card:
			return i
	return -1


## The player's board creatures in drawn left-to-right order.
func _lane_order() -> Array:
	var order: Array = []
	for i in range(Layout.LANE_X.size()):
		var creature = game.lanes[i][Layout.SIDE_PLAYER]
		if creature:
			order.append(creature)
	return order


func _wait_player_turn(max_frames: int) -> bool:
	var wait := 0
	while wait < max_frames and game.phase != Game.Phase.PLAYER and game.phase != Game.Phase.OVER:
		await get_tree().process_frame
		wait += 1
	return game.phase == Game.Phase.PLAYER


func _wait_turn_change(before: int, fails: Array) -> bool:
	var wait := 0
	while wait < 1200 and game.turn_number <= before and game.phase != Game.Phase.OVER:
		await get_tree().process_frame
		wait += 1
	if game.turn_number > before:
		return true
	if game.phase == Game.Phase.OVER:
		fails.append("match ended (winner=%d)" % game.winner)
	else:
		fails.append("turn did not advance from %d (phase=%d)" % [before, game.phase])
	return false


func _press_end_turn() -> bool:
	var center: Vector2 = Layout.END_TURN_RECT.get_center()
	for attempt in range(3):
		for i in range(3):
			_send_motion(center)
			await _frames(2)
		_send_button(center, true)
		await _frames(2)
		_send_button(center, false)
		var wait := 0
		while wait < 40 and game.phase == Game.Phase.PLAYER:
			await get_tree().process_frame
			wait += 1
		if game.phase != Game.Phase.PLAYER:
			return true
	return false


func _send_motion(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _screen_pos(pos)
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _send_button(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = _screen_pos(pos)
	ev.global_position = ev.position
	Input.parse_input_event(ev)


## Viewport coordinates -> the coordinate space Input events arrive in
## (identity on a real window; headless reports a tiny 64x64 window).
func _screen_pos(pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * pos


func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame


func _save_screenshot(suffix: String = "") -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "user://itest%s.png" % ("" if suffix.is_empty() else "_" + suffix)
	img.save_png(path)
	print("ITEST_SCREENSHOT " + ProjectSettings.globalize_path(path))


func _combat_test() -> void:
	var fails: Array = []
	game.test_mode = true

	for def in CardLibrary.defs().values():
		if def.is_creature() and not def.has_subtype():
			fails.append("creature without a subtype: %s" % def.id)
		if def.art == null:
			fails.append("missing art: %s" % def.id)
		for event in ["play", "deploy", "attack", "hit", "death", "spell"]:
			if def.sound_for(event) == null:
				fails.append("missing %s sound: %s" % [event, def.id])
	for icon_name in ["coins", "mouse", "rat", "target", "skull"]:
		if CardLibrary.icon(icon_name) == null:
			fails.append("missing UI icon: %s" % icon_name)
	if Card.skull_texture() == null:
		fails.append("missing skull badge texture")
	for icon_name in ["crossed-swords", "arrow-cluster"]:
		if CardLibrary.addon_icon(icon_name) == null:
			fails.append("missing addon icon: %s" % icon_name)
	for sfx_name in ["attack", "card_play", "field", "relic", "spell"]:
		if not ResourceLoader.exists("res://assets/cards/sfx/%s.wav" % sfx_name):
			fails.append("missing fallback sound: %s" % sfx_name)

	var hist := Layout.HISTORY_PANEL
	var enemy_row := Layout.hero_rect(Layout.SIDE_ENEMY)
	var player_row := Layout.hero_rect(Layout.SIDE_PLAYER)
	if hist.intersects(Layout.hero_rect(Layout.SIDE_PLAYER)):
		fails.append("history panel overlaps the player hero row")
	if hist.end.x > Layout.lane_rect(Layout.SIDE_PLAYER, 0).position.x:
		fails.append("history panel overlaps the lanes")
	var last_lane := Layout.LANE_X.size() - 1
	if enemy_row.position.x != Layout.lane_rect(Layout.SIDE_ENEMY, 0).position.x \
			or enemy_row.end.x != Layout.lane_rect(Layout.SIDE_ENEMY, last_lane).end.x \
			or player_row.position.x != Layout.lane_rect(Layout.SIDE_PLAYER, 0).position.x \
			or player_row.end.x != Layout.lane_rect(Layout.SIDE_PLAYER, last_lane).end.x:
		fails.append("hero row does not span the card columns: %s" % str(enemy_row))
	if enemy_row.end.y != Layout.ENEMY_LANE_Y:
		fails.append("enemy hero row is not flush with the lanes (end.y=%s)" % str(enemy_row.end.y))
	if player_row.position.y != Layout.PLAYER_LANE_Y + Layout.CARD_SIZE.y:
		fails.append("player hero row is not flush with the lanes (y=%s)" % str(player_row.position.y))
	var enemy_hand_left: float = Layout.VIEW.x - (28.0 * float(Game.MAX_HAND - 1) + 70.0)
	if enemy_row.end.x > enemy_hand_left:
		fails.append("hero row reaches under the enemy hand (%s > %s)" % [
				enemy_row.end.x, enemy_hand_left])
	# The left toolbar (banner, hover info, hint) stays clear of the board.
	if Layout.BANNER_POS.x - 8.0 + Layout.BANNER_MAX_WIDTH + 16.0 > enemy_row.position.x:
		fails.append("banner can spill onto the hero row")
	if Layout.INFO_PANEL.end.x > enemy_row.position.x \
			or Layout.HINT_POS.x + Layout.HINT_SIZE.x > enemy_row.position.x:
		fails.append("left toolbar spills onto the hero row")
	if Rect2(Layout.HINT_POS, Layout.HINT_SIZE).intersects(player_row):
		fails.append("hint overlaps the player hero row")
	if Layout.HINT_POS.x + Layout.HINT_SIZE.x > Layout.hand_slot(0, Game.MAX_HAND).x:
		fails.append("hint overlaps the hand")
	if Rect2(Layout.HINT_POS, Layout.HINT_SIZE).intersects(hist):
		fails.append("hint overlaps the history rail")

	# Player hand is a horizontal fan at bottom; ensure it stays clear of UI.
	# It rests collapsed at the bottom-right and fans open on a tap.
	var energy_zone := Rect2(Layout.ENERGY_POS - Vector2(42.0, 42.0), Vector2(84.0, 84.0))
	if energy_zone.intersects(Layout.END_TURN_RECT):
		fails.append("energy meter overlaps End Turn")
	if energy_zone.intersects(Rect2(Layout.hand_slot(Game.MAX_HAND - 1, Game.MAX_HAND), Layout.CARD_SIZE)):
		fails.append("energy meter overlaps the hand")

	var resting := Layout.collapsed_hand_rect(Game.MAX_HAND)
	if resting.end.x > Layout.VIEW.x or resting.end.y > Layout.VIEW.y:
		fails.append("resting hand leaves the screen: %s" % str(resting))
	if resting.intersects(hist) or resting.intersects(Layout.END_TURN_RECT) or resting.intersects(energy_zone):
		fails.append("resting hand overlaps the right/left UI: %s" % str(resting))
	if resting.intersects(enemy_row) or resting.intersects(Layout.portrait_rect(Layout.SIDE_PLAYER)):
		fails.append("resting hand overlaps the hero area: %s" % str(resting))

	for side in [Layout.SIDE_PLAYER, Layout.SIDE_ENEMY]:
		if energy_zone.intersects(Layout.hero_rect(side)):
			fails.append("energy meter overlaps a hero row")
		if energy_zone.intersects(Layout.lane_rect(side, 4)):
			fails.append("energy meter overlaps the lanes")

	for pile_at in [Layout.ENEMY_DECK_POS, Layout.PLAYER_DECK_POS]:
		var pile := Layout.pile_rect(pile_at, Layout.PILE_MAX_LAYERS)
		if pile.end.x > Layout.VIEW.x or pile.end.y > Layout.VIEW.y or pile.position.x < 0.0:
			fails.append("pile leaves the screen: %s" % str(pile_at))
		if pile.intersects(Layout.END_TURN_RECT) or pile.intersects(energy_zone):
			fails.append("pile overlaps right-side UI: %s" % str(pile_at))
		if pile.intersects(hist):
			fails.append("pile overlaps the history panel: %s" % str(pile_at))
		if pile.intersects(resting) or pile.intersects(player_row) or pile.intersects(enemy_row):
			fails.append("pile overlaps the board UI: %s" % str(pile_at))
		for side in [Layout.SIDE_PLAYER, Layout.SIDE_ENEMY]:
			for i in range(Layout.LANE_X.size()):
				if pile.intersects(Layout.lane_rect(side, i)):
					fails.append("pile overlaps lane %d: %s" % [i, str(pile_at)])
	for side in [Layout.SIDE_PLAYER, Layout.SIDE_ENEMY]:
		for i in range(Layout.LANE_X.size()):
			var lane := Layout.lane_rect(side, i)
			if lane.end.y > Layout.VIEW.y or not Layout.board_region().has_point(lane.get_center()):
				fails.append("lane %d side %d is misplaced: %s" % [i, side, str(lane)])
			if lane.position.x + lane.size.x > Layout.END_TURN_RECT.position.x:
				fails.append("lane %d collides with End Turn" % i)
		for slot_name in ["weapon", "portrait", "ability"]:
			var slot: Rect2
			match slot_name:
				"weapon": slot = Layout.weapon_rect(side)
				"portrait": slot = Layout.portrait_rect(side)
				"ability": slot = Layout.ability_rect(side)
			if not Layout.hero_rect(side).encloses(slot):
				fails.append("%s slot leaves the hero row on side %d" % [slot_name, side])
		# The field socket is pulled out of the hero row into the left margin,
		# beside the action log, so it reads as closer to the history than the
		# hero. It must clear both, as well as the top-left toolbar.
		var field := Layout.env_rect(side)
		if Layout.hero_rect(side).intersects(field):
			fails.append("field slot touches the hero row on side %d" % side)
		if field.end.x > Layout.hero_rect(side).position.x:
			fails.append("field slot is not left of the hero row on side %d" % side)
		if field.intersects(hist):
			fails.append("field slot overlaps the history rail on side %d" % side)
		if field.intersects(Layout.INFO_PANEL) or field.intersects(Rect2(Layout.BANNER_POS, Vector2(Layout.BANNER_MAX_WIDTH, 24.0))):
			fails.append("field slot overlaps the left toolbar on side %d" % side)
		if field.position.x < 0.0 or field.position.y < 0.0 or field.end.y > Layout.VIEW.y:
			fails.append("field slot leaves the screen on side %d: %s" % [side, str(field)])

	# Relics and field cards are played with the same board drop as spells and
	# creatures: anywhere on the play area, the player's hero row, or its slots.
	if not game._board_drop_plays_card(Layout.lane_rect(Layout.SIDE_PLAYER, 3).get_center()):
		fails.append("board drop does not play a relic/field card")
	if not game._board_drop_plays_card(Layout.weapon_rect(Layout.SIDE_PLAYER).get_center()):
		fails.append("relic socket drop does not play a relic/field card")
	if not game._board_drop_plays_card(Layout.env_rect(Layout.SIDE_PLAYER).get_center()):
		fails.append("field socket drop does not play a relic/field card")
	if game._board_drop_plays_card(Vector2(Layout.HAND_CENTER_X, Layout.HAND_Y + Layout.CARD_SIZE.y)):
		fails.append("hand-area drop should not play a relic/field card")

	var warrior := _make_board_card("porcupine_guard", Layout.SIDE_PLAYER, 0)
	var wall := _make_board_card("beaver_bulwark", Layout.SIDE_ENEMY, 0)
	game._resolve_attack(warrior, wall)
	if warrior.hp != 7 - 3 or wall.hp != 5 - 1:
		fails.append("warrior took retaliation (hp=%d, target=%d)" % [warrior.hp, wall.hp])

	var archer := _make_board_card("mouse_scout", Layout.SIDE_PLAYER, 1)
	var guard := _make_board_card("porcupine_guard", Layout.SIDE_ENEMY, 1)
	var archer_hp := archer.hp
	game._resolve_attack(archer, guard)
	if archer.hp != archer_hp or guard.hp != 7 - 2:
		fails.append("archer took retaliation (hp=%d -> %d)" % [archer_hp, archer.hp])

	var melee := _make_board_card("porcupine_guard", Layout.SIDE_PLAYER, 2)
	var enemy_archer := _make_board_card("mouse_scout", Layout.SIDE_ENEMY, 2)
	var melee_hp := melee.hp
	var enemy_archer_hp := enemy_archer.hp
	game._resolve_attack(melee, enemy_archer)
	if melee.hp != melee_hp or enemy_archer.hp != enemy_archer_hp - 1:
		fails.append("attacker took retaliation from an archer (hp=%d -> %d, archer %d -> %d)"
				% [melee_hp, melee.hp, enemy_archer_hp, enemy_archer.hp])

	game._equip_relic(game._create_card("whetted_tail", Layout.SIDE_PLAYER), Layout.SIDE_PLAYER)
	var weapon: Card = game.relics[Layout.SIDE_PLAYER]
	var dur_before := weapon.hp
	var hero_before := game.player_hp
	var target2 := _make_board_card("field_mouse", Layout.SIDE_ENEMY, 2)
	game._resolve_hero_attack(Layout.SIDE_PLAYER, target2)
	if target2.hp != 3 - 2:
		fails.append("relic hit for wrong damage (hp=%d)" % target2.hp)
	if game.player_hp != hero_before - 1:
		fails.append("hero did not take defender damage (%d -> %d)" % [hero_before, game.player_hp])
	if weapon.hp != dur_before - 1:
		fails.append("relic lost no durability (%d -> %d)" % [dur_before, weapon.hp])
	if not game.hero_attacked[Layout.SIDE_PLAYER]:
		fails.append("hero attack flag not set")

	game.hero_attacked[Layout.SIDE_PLAYER] = false
	game._resolve_hero_attack(Layout.SIDE_PLAYER, null)
	if game.enemy_hp != 30 - 2:
		fails.append("relic face hit wrong (%d)" % game.enemy_hp)
	if game.relics[Layout.SIDE_PLAYER] != null:
		fails.append("relic did not break after striking the hero — face attacks must consume durability")

	# Gaining a fresh relic must not refresh the hero's once-per-turn attack.
	game._equip_relic(game._create_card("whetted_tail", Layout.SIDE_PLAYER), Layout.SIDE_PLAYER)
	if not game.hero_attacked[Layout.SIDE_PLAYER]:
		fails.append("equipping a relic cleared the hero's attack flag this turn")
	var enemy_face := game.enemy_hp
	game._resolve_hero_attack(Layout.SIDE_PLAYER, null)
	if game.enemy_hp != enemy_face:
		fails.append("hero attacked twice in a turn after gaining a new relic")
	game._unequip_relic(Layout.SIDE_PLAYER)

	var field_card := game._create_card("bramble_thicket", Layout.SIDE_PLAYER)
	game._play_environment(field_card, Layout.SIDE_PLAYER)
	if warrior.atk != 2:
		fails.append("aura not applied to existing creature (atk=%d)" % warrior.atk)
	game._play_creature(game._create_card("field_mouse", Layout.SIDE_PLAYER), Layout.SIDE_PLAYER, 3)
	var fresh: Card = game.lanes[3][Layout.SIDE_PLAYER]
	if fresh == null or fresh.atk != 2:
		fails.append("aura not applied to creature played later (atk=%s)" % str(fresh.atk if fresh else -1))
	game._remove_environment_aura(Layout.SIDE_PLAYER)
	game.environments[Layout.SIDE_PLAYER] = null
	if warrior.atk != 1:
		fails.append("aura not removed (atk=%d)" % warrior.atk)

	# A kill must fold into the attack row: exactly one entry, marked killed,
	# carrying both creatures' states and a zeroed target hp.
	var entries_before := game.history.entries.size()
	var doomed := _make_board_card("porcupine_guard", Layout.SIDE_ENEMY, 4)
	var finisher := _make_board_card("mouse_scout", Layout.SIDE_PLAYER, 4)
	finisher.atk = 9
	game._resolve_attack(finisher, doomed)
	if game.history.entries.size() != entries_before + 1:
		fails.append("kill appended %d history rows (want 1)" % (
				game.history.entries.size() - entries_before))
	else:
		var kill_row: Dictionary = game.history.entries[game.history.entries.size() - 1]
		if kill_row["kind"] != "attack" or not kill_row.get("killed", false):
			fails.append("kill row is not a killed attack: %s" % str(kill_row))
		if kill_row.get("target_hp", -1) != 0:
			fails.append("kill row target_hp=%s" % str(kill_row.get("target_hp")))
		if kill_row.get("actor_hp", -1) < 0 or kill_row.get("actor_atk", -1) != 9:
			fails.append("kill row missing attacker state: %s" % str(kill_row))

	# Insertion makes room: dropping on an occupied slot shifts the block to its
	# right; when the right side is full the block shifts left instead.
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null
	var i0 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 0)
	var i1 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 1)
	var i2 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 2)
	var slot := game._insert_slot(Layout.SIDE_PLAYER, 1)
	if slot != 1 or game.lanes[1][Layout.SIDE_PLAYER] != null \
			or game.lanes[2][Layout.SIDE_PLAYER] != i1 or game.lanes[3][Layout.SIDE_PLAYER] != i2 \
			or game.lanes[0][Layout.SIDE_PLAYER] != i0:
		fails.append("insert did not push the right block right")
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null
	var j0 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 3)
	var j1 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 4)
	var j2 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 5)
	var j3 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 6)
	var slot2 := game._insert_slot(Layout.SIDE_PLAYER, 3)
	if slot2 != 3 or game.lanes[3][Layout.SIDE_PLAYER] != null \
			or game.lanes[2][Layout.SIDE_PLAYER] != j0 or game.lanes[4][Layout.SIDE_PLAYER] != j1 \
			or game.lanes[5][Layout.SIDE_PLAYER] != j2 or game.lanes[6][Layout.SIDE_PLAYER] != j3:
		fails.append("insert did not push the left block left at the right edge")
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null
	for k in range(Layout.LANE_X.size()):
		_make_board_card("field_mouse", Layout.SIDE_PLAYER, k)
	if game._insert_slot(Layout.SIDE_PLAYER, 2) != -1:
		fails.append("a full board accepted an insertion")

	# The hover preview must forecast the drop exactly: nudging occupants by the
	# preview offsets lands them where _insert_slot + _relayout_board put them,
	# and the placeholder sits on the newcomer's final slot.
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null
	var p0 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 0)
	var p1 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 1)
	var p2 := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 2)
	var preview := game._lane_preview(Layout.SIDE_PLAYER, 1)
	var offsets: Array = preview["offsets"]
	var predicted := [
		p0.base_position.x + offsets[0],
		p1.base_position.x + offsets[1],
		p2.base_position.x + offsets[2],
	]
	var preview_rect: Rect2 = preview["new_rect"]
	if preview_rect.size != Layout.CARD_SIZE * Layout.BOARD_SCALE:
		fails.append("lane placeholder is not card sized (%s)" % str(preview_rect.size))
	game._insert_slot(Layout.SIDE_PLAYER, 1)
	var newcomer := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 1)
	game._relayout_board(Layout.SIDE_PLAYER)
	var landed := [p0.base_position.x, p1.base_position.x, p2.base_position.x]
	if absf(landed[0] - predicted[0]) > 0.01 or absf(landed[1] - predicted[1]) > 0.01 \
			or absf(landed[2] - predicted[2]) > 0.01:
		fails.append("lane preview offsets miss the drop (%s vs %s)" % [str(landed), str(predicted)])
	var inset := (Layout.CARD_SIZE - Layout.CARD_SIZE * Layout.BOARD_SCALE) * 0.5
	if absf(preview_rect.position.x - (newcomer.base_position.x + inset.x)) > 0.01 \
			or absf(preview_rect.position.y - (newcomer.base_position.y + inset.y)) > 0.01:
		fails.append("lane placeholder is not on the newcomer slot (%s vs %s)" % [
				str(preview_rect.position), str(newcomer.base_position + inset)])
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null

	# Pointing at the gap between two drawn creatures inserts the newcomer right
	# there (the row re-centres, so the raw slot grid no longer lines up).
	var da := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 3)
	var db := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 4)
	game._relayout_board(Layout.SIDE_PLAYER)
	var row_y: float = Layout.PLAYER_LANE_Y + Layout.CARD_SIZE.y * 0.5
	var da_x: float = da.base_position.x + Layout.CARD_SIZE.x * 0.5
	var db_x: float = db.base_position.x + Layout.CARD_SIZE.x * 0.5
	var drop_mid := Vector2((da_x + db_x) * 0.5, row_y)
	var gap_slot := game._insert_slot(Layout.SIDE_PLAYER,
			game._lane_at(drop_mid, Layout.SIDE_PLAYER))
	var dc := _make_board_card("field_mouse", Layout.SIDE_PLAYER, gap_slot)
	game._relayout_board(Layout.SIDE_PLAYER)
	if _lane_order() != [da, dc, db]:
		fails.append("drop on the gap did not land between the creatures")
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null
	da = _make_board_card("field_mouse", Layout.SIDE_PLAYER, 3)
	db = _make_board_card("field_mouse", Layout.SIDE_PLAYER, 4)
	game._relayout_board(Layout.SIDE_PLAYER)
	gap_slot = game._insert_slot(Layout.SIDE_PLAYER,
			game._lane_at(Vector2(da_x - 5.0, row_y), Layout.SIDE_PLAYER))
	dc = _make_board_card("field_mouse", Layout.SIDE_PLAYER, gap_slot)
	game._relayout_board(Layout.SIDE_PLAYER)
	if _lane_order() != [dc, da, db]:
		fails.append("drop left of the first creature did not land first")
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null
	da = _make_board_card("field_mouse", Layout.SIDE_PLAYER, 3)
	db = _make_board_card("field_mouse", Layout.SIDE_PLAYER, 4)
	game._relayout_board(Layout.SIDE_PLAYER)
	gap_slot = game._insert_slot(Layout.SIDE_PLAYER,
			game._lane_at(Vector2(db_x + 5.0, row_y), Layout.SIDE_PLAYER))
	dc = _make_board_card("field_mouse", Layout.SIDE_PLAYER, gap_slot)
	game._relayout_board(Layout.SIDE_PLAYER)
	if _lane_order() != [da, db, dc]:
		fails.append("drop right of the last creature did not land last")
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null

	# Hero powers: the player's Fireball deals 1 damage; the Rat Legion's Mend
	# heals its own side but never above the starting maximum.
	for power_side in [Layout.SIDE_PLAYER, Layout.SIDE_ENEMY]:
		var power: HeroPowerDef = CardLibrary.side_hero_power(power_side)
		if power == null:
			fails.append("no hero power for side %d" % power_side)
		elif CardLibrary.icon(power.icon) == null:
			fails.append("missing a hero-power icon for side %d" % power_side)
	game.ability_used = [false, false]
	game.player_energy = 10
	var burn := _make_board_card("porcupine_guard", Layout.SIDE_ENEMY, 6)
	var burn_hp := burn.hp
	game._use_ability(Layout.SIDE_PLAYER, burn, -1)
	if burn.hp != burn_hp - 1 or not game.ability_used[Layout.SIDE_PLAYER]:
		fails.append("Fireball did not deal 1 (hp=%d)" % burn.hp)
	game.ability_used = [false, false]
	game.enemy_energy = 10
	var hurt := _make_board_card("field_mouse", Layout.SIDE_ENEMY, 5)
	hurt.take_damage(2)
	game._use_ability(Layout.SIDE_ENEMY, hurt, -1)
	if hurt.hp != hurt.max_hp:
		fails.append("Mend did not restore the creature (hp=%d/%d)" % [hurt.hp, hurt.max_hp])
	game.ability_used = [false, false]
	game.enemy_hp = game.hero_max_hp - 1
	game._use_ability(Layout.SIDE_ENEMY, null, Layout.SIDE_ENEMY)
	if game.enemy_hp != game.hero_max_hp:
		fails.append("Mend pushed the hero past max (%d)" % game.enemy_hp)

	# Deathrattles: each dying creature fires its last effect.
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null
		lane[Layout.SIDE_ENEMY] = null
	game.relics[Layout.SIDE_PLAYER] = null
	# summon: a fallen Brood Mother leaves a 1/1 Mite behind.
	game._kill(_make_board_card("brood_mother", Layout.SIDE_PLAYER, 2))
	var mite: Card = _find_card_by_id(Layout.SIDE_PLAYER, "mite")
	if mite == null or mite.atk != 1 or mite.hp != 1:
		fails.append("deathrattle summon did not leave a 1/1 Mite")
	# equip_relic: a fallen Blade Tail arms its hero with a 1/1 relic.
	game._kill(_make_board_card("blade_tail", Layout.SIDE_PLAYER, 2))
	var shiv: Card = game.relics[Layout.SIDE_PLAYER]
	if shiv == null or shiv.def.id != "bone_shiv" or shiv.atk != 1 or shiv.hp != 1:
		fails.append("deathrattle did not equip a 1/1 relic")
	# The summoned 1/1 relic must spend its single durability on a face strike.
	game.hero_attacked[Layout.SIDE_PLAYER] = false
	var face_before := game.enemy_hp
	game._resolve_hero_attack(Layout.SIDE_PLAYER, null)
	if game.enemy_hp != face_before - 1 or game.relics[Layout.SIDE_PLAYER] != null:
		fails.append("1/1 summoned relic did not break after one face strike")
	# heal: a fallen Mending Mouse restores 4 to its hero.
	game.player_hp = 20
	game._kill(_make_board_card("mending_mouse", Layout.SIDE_PLAYER, 2))
	if game.player_hp != 24:
		fails.append("deathrattle heal wrong (%d, want 24)" % game.player_hp)
	# draw: a fallen Scholar Rat draws a card.
	game.player_deck.append("field_mouse")
	var hand_before := game.player_hand.size()
	game._kill(_make_board_card("scholar_rat", Layout.SIDE_PLAYER, 2))
	if game.player_hand.size() != hand_before + 1:
		fails.append("deathrattle draw wrong (%d -> %d)" % [hand_before, game.player_hand.size()])
	# damage_random: a fallen Spark Squirrel hits the lone enemy for 2.
	var lone := _make_board_card("porcupine_guard", Layout.SIDE_ENEMY, 3)
	var lone_hp := lone.hp
	game._kill(_make_board_card("spark_squirrel", Layout.SIDE_PLAYER, 2))
	if lone.hp != lone_hp - 2:
		fails.append("deathrattle random damage wrong (%d -> %d)" % [lone_hp, lone.hp])
	for lane in game.lanes:
		lane[Layout.SIDE_PLAYER] = null
		lane[Layout.SIDE_ENEMY] = null
	game.relics[Layout.SIDE_PLAYER] = null

	# A melee trade forecasts both deaths (attacker and target); a ranged	# attacker takes no retaliation, so only the target is flagged.
	var trade_a := _make_board_card("field_mouse", Layout.SIDE_PLAYER, 0)
	var trade_b := _make_board_card("field_mouse", Layout.SIDE_ENEMY, 0)
	trade_a.atk = 1
	trade_a.hp = 1
	trade_b.atk = 1
	trade_b.hp = 1
	var trade := game.highlights.attack_lethal(trade_a, trade_b)
	if not trade["victims"].has(trade_b) or not trade["victims"].has(trade_a):
		fails.append("melee trade did not forecast both deaths")
	var archer_a := _make_board_card("mouse_scout", Layout.SIDE_PLAYER, 1)
	archer_a.atk = 1
	archer_a.hp = 1
	var ranged_trade := game.highlights.attack_lethal(archer_a, trade_b)
	if ranged_trade["victims"].has(archer_a):
		fails.append("ranged attacker forecast to die from retaliation")

	if fails.is_empty():
		print("COMBAT_PASS")
		get_tree().quit(0)
	else:
		for f in fails:
			print("COMBAT_FAIL " + str(f))
		get_tree().quit(1)


func _make_board_card(id: String, side: int, lane: int) -> Card:
	var card := game._create_card(id, side)
	card.zone = "board"
	card.lane_index = lane
	card.face_up = true
	card.visible = true
	card.set_interactive(false)
	card.base_position = Layout.lane_rect(side, lane).position
	card.snap = true
	game.lanes[lane][side] = card
	return card


## The first board card on `side` whose definition id is `id`, or null.
func _find_card_by_id(side: int, id: String) -> Card:
	for lane in game.lanes:
		var c = lane[side]
		if c != null and c.def != null and c.def.id == id:
			return c
	return null
