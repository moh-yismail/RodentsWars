class_name Game
extends Control

signal end_turn_requested

enum Phase { SETUP, PLAYER, RESOLVING, ENEMY, OVER }

const MAX_HAND := 8
const START_HAND := 4

var hero_max_hp: int = 30
var player_hp: int = 30
var enemy_hp: int = 30

var player_max_energy: int = 0
var player_energy: int = 0
var enemy_max_energy: int = 0
var enemy_energy: int = 0

var player_deck: Array = []
var enemy_deck: Array = []
var player_discard_count: int = 0
var enemy_discard_count: int = 0
var player_hand: Array = []
var enemy_hand: Array = []
## The player's hand rests collapsed (enemy-hand style, face up) and fans
## open when a card is tapped.
var hand_open: bool = false

var player_deck_count: int:
	get:
		return player_deck.size()

var enemy_deck_count: int:
	get:
		return enemy_deck.size()

var enemy_hand_count: int:
	get:
		return enemy_hand.size()

var lanes: Array = []
var relics: Array = [null, null]
var environments: Array = [null, null]
var hero_attacked: Array = [false, false]
var ability_used: Array = [false, false]
var pending_ability: bool = false
var hovered_card: Card = null
## Card pulled out of the hand by a tap, waiting for a lane/target.
var staged_card: Card = null
## Ready creature (or equipped relic) chosen by tap, waiting for a target.
var selected_attacker: Card = null
var info_shown: bool = false
## Hover tooltip revealing a hidden count (enemy hand / either deck pile).
## {text: String, pos: Vector2} while the cursor is over one of those zones.
var count_hint: Dictionary = {}
var phase: int = Phase.SETUP
var banner_text: String = ""
var turn_number: int = 0
var winner: int = -1
var history: History = null
var _reveal_holder: Control = null
var _reveal_tween: Tween = null

var fast: bool = false
var test_mode: bool = false
var time_scale: float = 1.0
## Attack clash visuals (lunge / projectile) are skipped in fast simulations.
var animate: bool = true

var board: Board = null
var hud: HUD = null
var cards_root: Node2D = null
var arrow: TargetingArrow = null
var combat: Combat = null
var abilities: Abilities = null
var card_play: CardPlay = null
var controls: PlayerInput = null
var highlights: Highlights = null
var turns: Turns = null
var _lane_nudge: Array = []


func _ready() -> void:
	fast = OS.get_cmdline_user_args().has("--simulate")
	animate = not (fast or OS.get_cmdline_user_args().has("--combat-test"))
	for i in range(Layout.LANE_X.size()):
		lanes.append([null, null])
		_lane_nudge.append(0.0)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	board = Board.new()
	board.name = "Board"
	add_child(board)
	board.setup(self)

	cards_root = Node2D.new()
	cards_root.name = "Cards"
	add_child(cards_root)

	arrow = TargetingArrow.new()
	arrow.name = "TargetingArrow"
	add_child(arrow)
	arrow.setup(self)

	hud = HUD.new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(self)
	hud.end_turn_pressed.connect(_on_end_turn_pressed)
	hud.ability_pressed.connect(_on_ability_pressed)
	hud.restart_pressed.connect(func() -> void: get_tree().reload_current_scene())

	history = History.new()
	history.name = "History"
	add_child(history)

	combat = Combat.new()
	combat.name = "Combat"
	add_child(combat)
	combat.setup(self)

	abilities = Abilities.new()
	abilities.name = "Abilities"
	add_child(abilities)
	abilities.setup(self)

	card_play = CardPlay.new()
	card_play.name = "CardPlay"
	add_child(card_play)
	card_play.setup(self)

	controls = PlayerInput.new()
	controls.name = "PlayerInput"
	add_child(controls)
	controls.setup(self)

	highlights = Highlights.new()
	highlights.name = "Highlights"
	add_child(highlights)
	highlights.setup(self)

	turns = Turns.new()
	turns.name = "Turns"
	add_child(turns)
	turns.setup(self)

	CardLibrary.card_back()
	var tests := GameTests.new()
	tests.name = "Tests"
	add_child(tests)
	tests.setup(self)
	if OS.get_cmdline_user_args().has("--combat-test"):
		tests.run_combat(self)
		return
	if OS.get_cmdline_user_args().has("--itest"):
		test_mode = true
		time_scale = 0.1
		Input.use_accumulated_input = false
		tests.run_input(self)
	turns._run()


func _process(delta: float) -> void:
	highlights._update_hover()
	highlights._update_highlights()
	highlights._update_lane_nudge(delta)
	_update_count_hint()


## Reveal a hidden count (enemy hand or either deck pile) while the cursor is
## over it. Redraws the HUD only when the tooltip changes.
func _update_count_hint() -> void:
	var hint := _count_hint_at(get_global_mouse_position())
	if hint != count_hint:
		count_hint = hint
		if hud != null:
			hud.queue_redraw()


func _count_hint_at(pos: Vector2) -> Dictionary:
	var hand_rect := Layout.enemy_hand_rect(enemy_hand_count)
	if hand_rect.has_point(pos):
		return {"text": "Enemy hand: %d" % enemy_hand_count,
				"pos": Vector2(hand_rect.position.x, hand_rect.position.y + hand_rect.size.y + 6.0)}
	var enemy_pile := Layout.pile_rect(Layout.ENEMY_DECK_POS, enemy_deck_count)
	if enemy_pile.has_point(pos):
		return {"text": "Enemy deck: %d" % enemy_deck_count,
				"pos": Vector2(enemy_pile.position.x - 132.0, enemy_pile.position.y)}
	var player_pile := Layout.pile_rect(Layout.PLAYER_DECK_POS, player_deck_count)
	if player_pile.has_point(pos):
		return {"text": "Player deck: %d" % player_deck_count,
				"pos": Vector2(player_pile.position.x - 132.0, player_pile.position.y)}
	return {}


## Combat lives in combat.gd; these keep the old in-class call sites working.
func _resolve_attack(attacker: Card, target) -> void:
	combat.resolve_attack(attacker, target)


func _try_player_attack(card: Card, drop_pos: Vector2) -> void:
	combat.try_player_attack(card, drop_pos)


func _try_hero_attack(side: int, drop_pos: Vector2) -> void:
	combat.try_hero_attack(side, drop_pos)


func _resolve_hero_attack(side: int, target) -> void:
	combat.resolve_hero_attack(side, target)


## This side's hero power, read from data (res://data/hero_powers/).
func hero_power(side: int) -> HeroPowerDef:
	return CardLibrary.side_hero_power(side)


## Hero powers live in abilities.gd; these wrappers keep existing callers
## (board.gd, HUD signal, input handling, tests) working unchanged.
func _on_ability_pressed() -> void:
	abilities.on_ability_pressed()


func can_use_ability(side: int) -> bool:
	return abilities.can_use_ability(side)


func _use_ability(side: int, target, target_side: int = -1) -> void:
	abilities.use_ability(side, target, target_side)


func _cancel_ability() -> void:
	abilities.cancel_ability()


func _create_card(id: String, side: int) -> Card:
	var card := Card.create(CardLibrary.get_def(id), side)
	card.dropped.connect(_on_card_dropped)
	card.tapped.connect(_on_card_tapped)
	card.snap = true
	cards_root.add_child(card)
	return card


func _refresh_interactivity() -> void:
	var active := phase == Phase.PLAYER and not pending_ability
	var inspect := not pending_ability
	# Hand cards are view-only whenever the player cannot play them: they may be
	# shown (fanned open on the enemy turn) but never hover-lifted, dragged,
	# targeted or taken out of the hand.
	var hand_inspect := inspect and phase == Phase.PLAYER
	for card in player_hand:
		card.attack_ready = false
		card.set_interactive(active)
		card.set_hoverable(hand_inspect)
	for lane in lanes:
		var creature = lane[Layout.SIDE_PLAYER]
		if creature == null:
			continue
		var ready: bool = active and not creature.just_played and not creature.attacked
		creature.attack_ready = ready
		creature.set_interactive(ready)
		creature.set_hoverable(inspect)
	for lane in lanes:
		var enemy_creature = lane[Layout.SIDE_ENEMY]
		if enemy_creature:
			enemy_creature.attack_ready = false
			enemy_creature.set_hoverable(inspect)
			enemy_creature.queue_redraw()
	for card in enemy_hand:
		card.attack_ready = false
		card.set_interactive(false)
		card.set_hoverable(false)
	var weapon: Card = relics[Layout.SIDE_PLAYER]
	if weapon:
		# The hero attacks by tapping the portrait, so the relic stays a
		# hover-only tooltip (its green "ready" border still shows the attack).
		var ready_weapon: bool = active and not hero_attacked[Layout.SIDE_PLAYER]
		weapon.attack_ready = ready_weapon
		weapon.set_interactive(false)
		weapon.set_hoverable(inspect)
	var field: Card = environments[Layout.SIDE_PLAYER]
	if field:
		field.attack_ready = false
		field.set_interactive(false)
		field.set_hoverable(inspect)
	var enemy_weapon: Card = relics[Layout.SIDE_ENEMY]
	if enemy_weapon:
		enemy_weapon.set_hoverable(inspect)
	var enemy_field: Card = environments[Layout.SIDE_ENEMY]
	if enemy_field:
		enemy_field.set_hoverable(inspect)


func _refresh_ready(side: int) -> void:
	hero_attacked[side] = false
	ability_used[side] = false
	if side == Layout.SIDE_PLAYER:
		pending_ability = false
	for lane in lanes:
		var creature = lane[side]
		if creature == null:
			continue
		creature.just_played = false
		creature.attacked = false
		creature.attack_ready = false
		creature.queue_redraw()


func _kill(card: Card, record: bool = true) -> void:
	SFX.play_card(self, card, "death")
	if record:
		history.log_death(card.side, card.def, "died", maxi(0, card.hp), card.atk)
	var origin := card.get_global_rect().get_center()
	var lane_index := card.lane_index
	if card.lane_index >= 0 and lanes[card.lane_index][card.side] == card:
		lanes[card.lane_index][card.side] = null
		_relayout_board(card.side)
	# The deathrattle fires after the lane is cleared so a summon can take its
	# place, but before the card is discarded.
	card_play._deathrattle(card, origin, lane_index)
	_discard_from_side(card.side)
	card.zone = "discard"
	card.lane_index = -1
	var tween := card.create_tween()
	tween.tween_property(card, "modulate", Color(1, 0.8, 0.8, 0.0), 0.35)
	tween.tween_callback(card.queue_free)


func _to_discard(card: Card) -> void:
	_discard_from_side(card.side)
	card.zone = "discard"
	var tween := card.create_tween()
	tween.tween_property(card, "modulate", Color(0.7, 0.7, 0.7, 0.0), 0.3)
	tween.tween_callback(card.queue_free)


func _discard_from_side(side: int) -> void:
	if side == Layout.SIDE_PLAYER:
		player_discard_count += 1
	else:
		enemy_discard_count += 1


func _damage_hero(side: int, amount: int) -> void:
	if amount > 0:
		SFX.play(self, "hero_hurt", -8.0)
	if side == Layout.SIDE_PLAYER:
		player_hp = maxi(0, player_hp - amount)
	else:
		enemy_hp = maxi(0, enemy_hp - amount)
	_refresh()


## Restore hero health, never above the starting maximum.
func _heal_hero(side: int, amount: int) -> void:
	if amount <= 0:
		return
	if side == Layout.SIDE_PLAYER:
		player_hp = mini(hero_max_hp, player_hp + amount)
	else:
		enemy_hp = mini(hero_max_hp, enemy_hp + amount)
	_refresh()


func _check_win() -> bool:
	if phase == Phase.OVER:
		return true
	if player_hp <= 0 or enemy_hp <= 0:
		phase = Phase.OVER
		winner = Layout.SIDE_PLAYER if enemy_hp <= 0 else Layout.SIDE_ENEMY
		_notify_run_loop.call_deferred()
		return true
	return false


func _notify_run_loop() -> void:
	end_turn_requested.emit()


func _end_match() -> void:
	_refresh_interactivity()
	phase = Phase.OVER
	_check_win()
	banner_text = ""
	_refresh()
	var victory := winner == Layout.SIDE_PLAYER
	var title := "VICTORY" if victory else "DEFEAT"
	var body := "The Rat Legion is scattered." if victory else "The Mouse Line has fallen."
	if fast:
		print("SIM_RESULT winner=%s turns=%d" % ["player" if victory else "enemy", turn_number])
		get_tree().quit(0 if turn_number <= 200 else 1)
		return
	hud.show_result(title, body)


func _flash(card: Card, color: Color) -> void:
	if not is_instance_valid(card):
		return
	card.modulate = color
	var tween := card.create_tween()
	tween.tween_property(card, "modulate", Color.WHITE, 0.3)


func _side_color(side: int) -> Color:
	return Color("8fd79b") if side == Layout.SIDE_PLAYER else Color("e2857a")


## Melee clash: the attacker slides until it reaches its victim, then snaps back
## to its slot. The card's real position (and base_position) never change.
func _lunge_card(card: Card, target_pos: Vector2, reach: float = 0.0) -> void:
	if not animate or not is_instance_valid(card):
		return
	var start := card.base_position + card.size * 0.5
	var delta := _clash_delta(start, target_pos, reach)
	if delta.length() < 4.0:
		return
	var tween := card.create_tween()
	tween.tween_property(card, "lunge_offset", delta, 0.12) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "lunge_offset", Vector2.ZERO, 0.16) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Melee relic clash: the hero portrait lunges until it reaches the target and
## returns to its slot.
func _lunge_hero(side: int, target_pos: Vector2, reach: float = 0.0) -> void:
	if not animate or board == null:
		return
	var start := Layout.portrait_rect(side).get_center()
	var delta := _clash_delta(start, target_pos, reach)
	if delta.length() < 4.0:
		return
	var tween := create_tween()
	tween.tween_method(_set_hero_lunge.bind(side), Vector2.ZERO, delta, 0.12) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_hero_lunge.bind(side), delta, Vector2.ZERO, 0.16) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Travel vector that carries the attacker's leading edge up to the target's:
## the distance to the target's centre minus both bodies' half-depths (reach),
## so a melee clash actually lands on its victim instead of stopping halfway.
func _clash_delta(start: Vector2, target_pos: Vector2, reach: float) -> Vector2:
	var to_target := target_pos - start
	var dist := to_target.length()
	if dist < 1.0:
		return Vector2.ZERO
	return to_target / dist * maxf(0.0, dist - reach)


func _set_hero_lunge(value: Vector2, side: int) -> void:
	board.hero_lunge[side] = value
	board.sync_hero_art()
	board.queue_redraw()


## Ranged clash: an archer stays put and fires a bolt that streaks to target.
func _fire_projectile(from: Vector2, to: Vector2, color: Color) -> void:
	if not animate or cards_root == null:
		return
	var bolt := Projectile.new()
	cards_root.add_child(bolt)
	bolt.launch(from, to, color)


func _wait(seconds: float) -> void:
	if fast:
		await get_tree().process_frame
		return
	await get_tree().create_timer(seconds * time_scale).timeout


func _other(side: int) -> int:
	return Layout.SIDE_ENEMY if side == Layout.SIDE_PLAYER else Layout.SIDE_PLAYER


func _hero_hp(side: int) -> int:
	return enemy_hp if side == Layout.SIDE_ENEMY else player_hp


## The insertion slot a drop at `pos` resolves to on `side`'s lane row, or -1
## when `pos` is off the row. Occupied rows map by where the cursor sits among
## the creatures as they are actually drawn (they re-centre, so the raw grid no
## longer lines up): pointing at the gap between two creatures inserts the new
## one right there. An empty row maps to the nearest grid slot.
func _lane_at(pos: Vector2, side: int) -> int:
	var row := Layout.lane_rect(side, 0)
	if pos.y < row.position.y - 24.0 or pos.y > row.end.y + 24.0:
		return -1
	var left: float = Layout.LANE_X[0] - Layout.CARD_SIZE.x * 0.5
	var right: float = Layout.LANE_X[Layout.LANE_X.size() - 1] + Layout.CARD_SIZE.x * 1.5
	if pos.x < left or pos.x > right:
		return -1
	var occupied: Array = []
	for i in range(Layout.LANE_X.size()):
		if lanes[i][side] != null:
			occupied.append(i)
	if occupied.is_empty():
		var best := 0
		var best_dist := INF
		for i in range(Layout.LANE_X.size()):
			var center: float = Layout.LANE_X[i] + Layout.CARD_SIZE.x * 0.5
			var dist := absf(pos.x - center)
			if dist < best_dist:
				best_dist = dist
				best = i
		return best
	# Order position the newcomer takes: it goes after every creature whose drawn
	# centre lies left of the cursor, i.e. exactly where the cursor points.
	var order := 0
	for i in occupied:
		var center: float = lanes[i][side].base_position.x + Layout.CARD_SIZE.x * 0.5
		if pos.x > center:
			order += 1
	return _insert_slot_for_order(side, occupied, order)


## The slot to hand _insert_slot so the newcomer lands at `order` among the
## occupants, keeping `_lane_preview` and the drop in agreement.
func _insert_slot_for_order(side: int, occupied: Array, order: int) -> int:
	var count := Layout.LANE_X.size()
	if order <= 0:
		# Before the first creature: use a free slot to its left when there is
		# one, otherwise shove it and the block right.
		var first: int = occupied[0]
		if first > 0 and lanes[first - 1][side] == null:
			return first - 1
		return first
	if order >= occupied.size():
		# After the last creature: a free slot to its right if possible, else
		# push the block left and take the rightmost slot.
		var last: int = occupied[occupied.size() - 1]
		for j in range(last + 1, count):
			if lanes[j][side] == null:
				return j
		return last
	var before: int = occupied[order - 1]
	var after: int = occupied[order]
	if after > before + 1:
		return before + 1
	# Adjacent: push right into a free slot past `after`, else shove `before`
	# left so the newcomer slips into its old slot.
	for j in range(after + 1, count):
		if lanes[j][side] == null:
			return after
	return before


## True when `side` has at least one free slot, so a creature can be inserted
## somewhere by shifting the others.
func _side_has_space(side: int) -> bool:
	for lane in lanes:
		if lane[side] == null:
			return true
	return false


## Slide the creature in `from` into the empty `to` slot.
func _move_lane(side: int, from: int, to: int) -> void:
	var card: Card = lanes[from][side]
	lanes[to][side] = card
	lanes[from][side] = null
	if card:
		card.lane_index = to
		card.base_position = Layout.lane_rect(side, to).position


## Re-balance the creatures on one side around the board centre (Hearthstone
## style): an odd count puts the middle card on the centre line, an even count
## centres the gap between the two middle cards. Slot order is kept.
func _relayout_board(side: int) -> void:
	var occupied: Array = []
	for i in range(Layout.LANE_X.size()):
		if lanes[i][side] != null:
			occupied.append(i)
	if occupied.is_empty():
		return
	var y := Layout.ENEMY_LANE_Y if side == Layout.SIDE_ENEMY else Layout.PLAYER_LANE_Y
	var count := occupied.size()
	for order in count:
		var center_x := Layout.BOARD_CENTER_X \
				+ (float(order) - float(count - 1) * 0.5) * Layout.LANE_SPACING
		lanes[occupied[order]][side].base_position = Vector2(
				center_x - Layout.CARD_SIZE.x * 0.5, y)


## Make room at slot `k` and return the slot the new creature should occupy
## (always `k`), or -1 when that side is full. Occupants are pushed right; if
## the right side has no gap, the block is pushed left instead.
func _insert_slot(side: int, k: int) -> int:
	var count := Layout.LANE_X.size()
	k = clampi(k, 0, count - 1)
	if lanes[k][side] == null:
		return k
	for j in range(k + 1, count):
		if lanes[j][side] == null:
			for m in range(j, k, -1):
				_move_lane(side, m - 1, m)
			return k
	for j in range(k - 1, -1, -1):
		if lanes[j][side] == null:
			for m in range(j, k):
				_move_lane(side, m + 1, m)
			return k
	return -1


## Preview of inserting a fresh creature into slot `k` of `side` right now, as
## the drop would resolve: the x-offset each current occupant slides by (0 when
## unmoved) to mirror _insert_slot's shuffle plus the re-centred formation, and
## the board-space rect the newcomer would fill. Lets the row open a gap and
## show a placeholder under the cursor before the drop is released. Offsets are
## all zero and the rect empty when the side has no room.
func _lane_preview(side: int, k: int) -> Dictionary:
	var count := Layout.LANE_X.size()
	var offsets: Array = []
	for i in range(count):
		offsets.append(0.0)
	var empty := {"offsets": offsets, "new_rect": Rect2()}
	if k < 0 or k >= count:
		return empty
	# Label each slot with what sits there now: its own index, or -1 empty;
	# -2 marks the incoming card.
	var slot_of: Array = []
	for i in range(count):
		slot_of.append(i if lanes[i][side] != null else -1)
	if slot_of[k] == -1:
		slot_of[k] = -2
	else:
		var right := -1
		for j in range(k + 1, count):
			if slot_of[j] == -1:
				right = j
				break
		var left := -1
		if right < 0:
			for j in range(k - 1, -1, -1):
				if slot_of[j] == -1:
					left = j
					break
		if right >= 0:
			for m in range(right, k, -1):
				slot_of[m] = slot_of[m - 1]
			slot_of[k] = -2
		elif left >= 0:
			for m in range(left, k):
				slot_of[m] = slot_of[m + 1]
			slot_of[k] = -2
		else:
			return {"offsets": offsets, "new_rect": Rect2()}
	var final_slots: Array = []
	for i in range(count):
		if slot_of[i] != -1:
			final_slots.append(i)
	var n := final_slots.size()
	var y := Layout.ENEMY_LANE_Y if side == Layout.SIDE_ENEMY else Layout.PLAYER_LANE_Y
	var inset := (Layout.CARD_SIZE - Layout.CARD_SIZE * Layout.BOARD_SCALE) * 0.5
	var new_rect := Rect2()
	for order in n:
		var s: int = final_slots[order]
		var center_x := Layout.BOARD_CENTER_X \
				+ (float(order) - float(n - 1) * 0.5) * Layout.LANE_SPACING
		var base := Vector2(center_x - Layout.CARD_SIZE.x * 0.5, y)
		if slot_of[s] == -2:
			new_rect = Rect2(base + inset, Layout.CARD_SIZE * Layout.BOARD_SCALE)
		else:
			var occupant: Card = lanes[slot_of[s]][side]
			offsets[slot_of[s]] = base.x - occupant.base_position.x
	return {"offsets": offsets, "new_rect": new_rect}


## Board cards are scaled down, so their on-screen footprint differs from
## get_global_rect() (which reports the unscaled size). Use this for picking.
func _card_rect(c: Card) -> Rect2:
	var visual := c.size * c.scale
	return Rect2(c.position + c.size * 0.5 - visual * 0.5, visual)


func _creature_at(pos: Vector2) -> Card:
	for lane in lanes:
		for c in lane:
			if c and _card_rect(c).grow(8.0).has_point(pos):
				return c
	return null


func _enemy_creature_at(pos: Vector2) -> Card:
	for lane in lanes:
		var c = lane[Layout.SIDE_ENEMY]
		if c and _card_rect(c).grow(8.0).has_point(pos):
			return c
	return null


func _valid_target(card: Card, target: Card) -> bool:
	match card.def.target:
		CardDef.Target.ANY_CREATURE:
			return true
		CardDef.Target.FRIENDLY_CREATURE:
			return target.side == card.side
		CardDef.Target.ENEMY_CREATURE:
			return target.side != card.side
	return false


func _dragging_card() -> Card:
	for card in player_hand:
		if card.dragging:
			return card
	for lane in lanes:
		var creature = lane[Layout.SIDE_PLAYER]
		if creature and creature.dragging:
			return creature
	var weapon: Card = relics[Layout.SIDE_PLAYER]
	if weapon and weapon.dragging:
		return weapon
	return null


## True while `card` is aiming at a target rather than being placed: a ready
## board creature or relic attacks, and a targeted spell is cast. Those show
## the aiming arrow and never move with the cursor.
func _is_targeting_card(card: Card) -> bool:
	if card.zone == "board" or card.zone == "weapon":
		return true
	return card.zone == "hand" and card.def.needs_creature_target()


func _refresh() -> void:
	# refresh() also redraws the hero overlay node, where the health gem lives;
	# queue_redraw() alone would leave the hero's HP display stale.
	board.refresh()
	hud.set_end_turn_enabled(phase == Phase.PLAYER)
	hud.set_ability_enabled(can_use_ability(Layout.SIDE_PLAYER))


## Extracted-system facades (see card_play.gd, player_input.gd,
## highlights.gd, turns.gd).


func _equip_relic(card: Card, side: int) -> void:
	card_play._equip_relic(card, side)


func _unequip_relic(side: int) -> void:
	card_play._unequip_relic(side)


func _play_environment(card: Card, side: int) -> void:
	card_play._play_environment(card, side)


func _remove_environment_aura(side: int) -> void:
	card_play._remove_environment_aura(side)


func _play_creature(card: Card, side: int, lane: int) -> bool:
	return card_play._play_creature(card, side, lane)


func _play_spell(card: Card, side: int, target: Card) -> void:
	card_play._play_spell(card, side, target)


func _draw_cards(side: int, count: int) -> void:
	await card_play._draw_cards(side, count)


func _dismiss_reveal_at(pos: Vector2) -> void:
	card_play._dismiss_reveal_at(pos)


func _on_card_dropped(card: Card, drop_pos: Vector2) -> void:
	controls._on_card_dropped(card, drop_pos)


func _on_card_tapped(card: Card) -> void:
	controls._on_card_tapped(card)


func _board_drop_plays_card(pos: Vector2) -> bool:
	return controls._board_drop_plays_card(pos)


func _cancel_modes() -> void:
	controls._cancel_modes()


func _layout_hand(side: int = Layout.SIDE_PLAYER) -> void:
	controls._layout_hand(side)


func arrow_origin():
	return highlights.arrow_origin()


func arrow_aim(pos: Vector2) -> Vector2:
	return highlights.arrow_aim(pos)


func _on_end_turn_pressed() -> void:
	turns._on_end_turn_pressed()
