class_name PlayerInput
extends Node

## Player input: tap staging, lane/target drop resolution and the
## hand fan. Engine-level _input/_unhandled_input callbacks live here.


var game: Game = null


func setup(p_game: Game) -> void:
	game = p_game


func _unhandled_input(event: InputEvent) -> void:
	if game.phase == Game.Phase.ENEMY or game.phase == Game.Phase.RESOLVING:
		# The opponent's turn: the hand can be folded/unfolded to review it, but
		# no card can be played, dragged or individually interacted with.
		_toggle_hand_for_review(event)
		return
	if game.phase != Game.Phase.PLAYER:
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			if game.pending_ability:
				game._cancel_ability()
			elif game.staged_card != null:
				_unstage_card()
				game.banner_text = ""
				game._refresh()
			elif game.selected_attacker != null:
				_deselect_attacker()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not event.pressed:
		return
	var pos: Vector2 = event.position
	print("DBG_UNH pressed=%s staged=%s sel=%s phase=%d ctl=%s" % [
			str(event.pressed), str(game.staged_card), str(game.selected_attacker), game.phase,
			str(get_viewport().gui_get_hovered_control())])
	var handled := false
	if game.pending_ability:
		var target := game._creature_at(pos)
		var hero_side := -1
		if Layout.hero_rect(Layout.SIDE_ENEMY).has_point(pos):
			hero_side = Layout.SIDE_ENEMY
		elif Layout.hero_rect(Layout.SIDE_PLAYER).has_point(pos):
			hero_side = Layout.SIDE_PLAYER
		if target != null or hero_side >= 0:
			game._use_ability(Layout.SIDE_PLAYER, target, hero_side)
		else:
			game._cancel_ability()
		handled = true
	elif game.staged_card != null:
		print("DBG_TAP_UNH %s staged=%s" % [str(pos), game.staged_card.def.display_name])
		_resolve_staged_tap(pos)
		handled = true
	elif game.selected_attacker != null:
		_resolve_attack_tap(pos)
		handled = true
	elif game.relics[Layout.SIDE_PLAYER] != null \
			and Layout.portrait_rect(Layout.SIDE_PLAYER).has_point(pos):
		_on_hero_pressed()
		handled = true
	elif Layout.ability_rect(Layout.SIDE_PLAYER).has_point(pos):
		# The player's hero power is painted by the board (under the cards) so a
		# fanned hand card resting on top wins the tap; a click here only
		# reaches us when no card consumed it.
		game._on_ability_pressed()
		handled = true
	# An open hand folds away again when the player clicks/acts anywhere off it.
	if game.hand_open and not _hand_contains(pos):
		_collapse_hand()
		handled = true
	if handled:
		get_viewport().set_input_as_handled()


## True when `pos` lies within the on-screen footprint of the player's hand fan.
func _hand_contains(pos: Vector2) -> bool:
	if game.player_hand.is_empty():
		return false
	var region := Rect2(game.player_hand[0].base_position, Layout.CARD_SIZE)
	for card in game.player_hand:
		region = region.merge(Rect2(card.base_position, Layout.CARD_SIZE))
	return region.has_point(pos)


## Fold the fanned hand back to its resting, collapsed strip.
func _collapse_hand() -> void:
	if not game.hand_open:
		return
	game.hand_open = false
	_layout_hand()
	game._refresh()


## During the opponent's turn a left click anywhere folds or unfolds the hand
## for review. It never plays, drags or targets an individual card — the hand
## stays non-interactive while the phase is not PLAYER.
func _toggle_hand_for_review(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not event.pressed:
		return
	game.hand_open = not game.hand_open
	_layout_hand()
	game._refresh()
	get_viewport().set_input_as_handled()


## A click anywhere off the play reveal dismisses it early.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		game._dismiss_reveal_at(event.position)


func _on_card_dropped(card: Card, drop_pos: Vector2) -> void:
	if card.side != Layout.SIDE_PLAYER or game.phase != Game.Phase.PLAYER:
		return
	if game.pending_ability:
		return
	if game.selected_attacker != null:
		_deselect_attacker()
	if card.zone == "board":
		game._try_player_attack(card, drop_pos)
		game._check_win()
		game._refresh_interactivity()
		return
	if card.zone != "hand":
		return
	if not game.hand_open:
		# A drag out of the collapsed hand only fans it open; playing needs an
		# open hand.
		game.hand_open = true
		_layout_hand()
		game.banner_text = "Hand opened — tap a card again to play it"
		game._refresh()
		return
	if game.staged_card == card:
		game.staged_card = null
	_layout_hand()
	_resolve_hand_play(card, drop_pos)


## Relics and field cards snap into their own sockets, so — like spells
## (board) and creatures (lanes) — any drop on the main play area, the
## player's hero row, or one of the player's sockets counts as intent to play.
func _board_drop_plays_card(pos: Vector2) -> bool:
	if Layout.board_region().has_point(pos):
		return true
	if Layout.hero_rect(Layout.SIDE_PLAYER).has_point(pos):
		return true
	if Layout.weapon_rect(Layout.SIDE_PLAYER).has_point(pos):
		return true
	return Layout.env_rect(Layout.SIDE_PLAYER).has_point(pos)


## Play `card` from the hand as if it were dropped on `pos`. Returns
## "played", "energy", "occupied" or "invalid"; failures set the banner.
func _resolve_hand_play(card: Card, drop_pos: Vector2) -> String:
	if card.def.cost > game.player_energy:
		game.banner_text = "Not enough energy for %s" % card.def.display_name
		game._refresh()
		return "energy"

	if card.def.is_creature():
		var lane := game._lane_at(drop_pos, Layout.SIDE_PLAYER)
		if lane < 0:
			return "invalid"
		if not game._play_creature(card, Layout.SIDE_PLAYER, lane):
			game.banner_text = "Your side of the field is full"
			game._refresh()
			return "occupied"
		game.banner_text = "%s takes the field" % card.def.display_name
	elif card.def.is_relic():
		if not _board_drop_plays_card(drop_pos):
			game.banner_text = "Drop the relic on the board to equip it"
			game._refresh()
			return "invalid"
		game._equip_relic(card, Layout.SIDE_PLAYER)
		game.banner_text = "%s equipped" % card.def.display_name
	elif card.def.is_environment():
		if not _board_drop_plays_card(drop_pos):
			game.banner_text = "Drop the field card on the board to play it"
			game._refresh()
			return "invalid"
		game._play_environment(card, Layout.SIDE_PLAYER)
		game.banner_text = "%s settles over the field" % card.def.display_name
	else:
		if card.def.needs_creature_target():
			var target := game._creature_at(drop_pos)
			if target == null or not game._valid_target(card, target):
				return "invalid"
			game._play_spell(card, Layout.SIDE_PLAYER, target)
			game.banner_text = "%s targets %s" % [card.def.display_name, target.def.display_name]
		else:
			if not Layout.board_region().has_point(drop_pos):
				return "invalid"
			game._play_spell(card, Layout.SIDE_PLAYER, null)
			game.banner_text = "%s!" % card.def.display_name
	game._check_win()
	game._refresh_interactivity()
	game._refresh()
	return "played"


## Tap flow: a tapped hand card is staged at the bottom centre; a tapped
## board creature (or relic) becomes the selected attacker. Valid lanes and
## targets glow while either mode is active — tap one to fire, tap away or
## the card again to cancel.
func _on_card_tapped(card: Card) -> void:
	if game.pending_ability:
		game._use_ability(Layout.SIDE_PLAYER, card, -1)
		return
	if card.side != Layout.SIDE_PLAYER:
		return
	if game.staged_card != null:
		if card == game.staged_card:
			_unstage_card()
			game.banner_text = "%s returns to your hand" % card.def.display_name
			game._refresh()
			return
		if card.zone == "board":
			# The tap landed on a card, which swallowed the click: treat it
			# as a staged-target tap at the card's centre.
			_resolve_staged_tap(card.get_global_rect().get_center())
			_collapse_hand()
			return
	if game.phase != Game.Phase.PLAYER:
		return
	if card.zone == "hand":
		if not game.hand_open:
			# While the hand rests collapsed a tap only fans it open — cards
			# cannot be played or cast until the hand is open.
			game.hand_open = true
			_layout_hand()
			game.banner_text = "Hand opened — tap a card again to play it"
			game._refresh()
			return
		_stage_card(card)
		return
	if game.selected_attacker == card:
		_deselect_attacker()
		_collapse_hand()
		return
	if card.zone == "board":
		_select_attacker(card)
		_collapse_hand()


func _stage_card(card: Card) -> void:
	_deselect_attacker()
	if game.staged_card != null and game.staged_card != card and is_instance_valid(game.staged_card):
		game.staged_card.selected = false
		game.staged_card.queue_redraw()
	game.staged_card = card
	_layout_hand()
	# The staged card glows in its own hand slot — it no longer lifts to the
	# centre of the board.
	card.selected = true
	card.layer = 25
	card.queue_redraw()
	game.banner_text = _stage_hint(card)
	game._refresh_interactivity()
	game._refresh()


func _stage_hint(card: Card) -> String:
	var who: String = card.def.display_name
	if card.def.is_creature():
		return "Tap a lane to play %s — tap the card to cancel" % who
	if card.def.is_relic():
		return "Tap the board to equip %s — tap the card to cancel" % who
	if card.def.is_environment():
		return "Tap the board to place %s — tap the card to cancel" % who
	if card.def.needs_creature_target():
		return "Tap a glowing target for %s — tap the card to cancel" % who
	return "Tap your board to cast %s — tap the card to cancel" % who


func _unstage_card() -> void:
	if game.staged_card == null:
		return
	if is_instance_valid(game.staged_card):
		game.staged_card.selected = false
		game.staged_card.queue_redraw()
	game.staged_card = null
	_layout_hand()
	game._refresh_interactivity()
	game._refresh()


## The player tapped their own portrait: the hero swings the equipped relic
## (the relic card itself is no longer draggable), so select it as the attacker.
func _on_hero_pressed() -> void:
	var weapon: Card = game.relics[Layout.SIDE_PLAYER]
	if weapon == null or game.phase != Game.Phase.PLAYER:
		return
	_select_attacker(weapon)


func _select_attacker(card: Card) -> void:
	if card.zone == "weapon":
		if game.hero_attacked[Layout.SIDE_PLAYER]:
			game.banner_text = "Your hero already attacked this turn"
			game._refresh()
			return
	elif card.just_played or card.attacked:
		game.banner_text = "%s can't attack yet" % card.def.display_name
		game._refresh()
		return
	_unstage_card()
	if game.selected_attacker != null and game.selected_attacker != card:
		_deselect_attacker()
	game.selected_attacker = card
	card.selected = true
	card.queue_redraw()
	game.banner_text = "Tap a glowing enemy or the Rat Legion hero — tap again to cancel"
	game._refresh()


func _deselect_attacker() -> void:
	if game.selected_attacker == null:
		return
	if is_instance_valid(game.selected_attacker):
		game.selected_attacker.selected = false
		game.selected_attacker.queue_redraw()
	game.selected_attacker = null
	game.banner_text = ""
	game._refresh()


## Staging and attack selection only live for the player's turn.
func _cancel_modes() -> void:
	var relayout := false
	# Drop any in-flight drag so a hand card can never be carried across a turn
	# boundary (into the enemy turn, when it must not be movable).
	for card in game.player_hand:
		if is_instance_valid(card) and card.dragging:
			card.dragging = false
			card.queue_redraw()
	if game.staged_card != null:
		if is_instance_valid(game.staged_card):
			game.staged_card.selected = false
			game.staged_card.queue_redraw()
		game.staged_card = null
		relayout = true
	if relayout:
		_layout_hand()
	if game.selected_attacker != null:
		if is_instance_valid(game.selected_attacker):
			game.selected_attacker.selected = false
			game.selected_attacker.queue_redraw()
		game.selected_attacker = null


## The staged card was tapped at `pos`: play it if the spot is legal,
## otherwise send it back (except energy/occupied, which keep it staged).
func _resolve_staged_tap(pos: Vector2) -> void:
	var card: Card = game.staged_card
	if card == null or not is_instance_valid(card):
		return
	game.staged_card = null
	var outcome := _resolve_hand_play(card, pos)
	print("DBG_RESOLVE %s -> %s" % [str(pos), outcome])
	if outcome == "played":
		card.selected = false
		card.queue_redraw()
		return
	if outcome == "energy" or outcome == "occupied":
		game.staged_card = card
		card.selected = true
		card.layer = 25
		card.queue_redraw()
		return
	card.selected = false
	_layout_hand()
	game.banner_text = "%s returns to your hand" % card.def.display_name
	game._refresh_interactivity()
	game._refresh()


## The selected attacker was tapped at `pos`: fire at the creature or the
## enemy hero under it, or stand down if the tap missed.
func _resolve_attack_tap(pos: Vector2) -> void:
	var attacker: Card = game.selected_attacker
	game.selected_attacker = null
	if is_instance_valid(attacker):
		attacker.selected = false
		attacker.queue_redraw()
	else:
		return
	var target := game._enemy_creature_at(pos)
	if target != null:
		if attacker.zone == "weapon":
			game._resolve_hero_attack(Layout.SIDE_PLAYER, target)
		else:
			game._resolve_attack(attacker, target)
	elif Layout.hero_rect(Layout.SIDE_ENEMY).has_point(pos):
		if attacker.zone == "weapon":
			game._resolve_hero_attack(Layout.SIDE_PLAYER, null)
		else:
			game._resolve_attack(attacker, null)
	else:
		game.banner_text = "Attack cancelled — choose a glowing target"
		game._refresh()
		return
	game._check_win()
	game._refresh_interactivity()
	game._refresh()


func _layout_hand(side: int = Layout.SIDE_PLAYER) -> void:
	if side != Layout.SIDE_PLAYER:
		return
	for i in range(game.player_hand.size()):
		var card: Card = game.player_hand[i]
		card.collapsed = not game.hand_open
		if game.hand_open:
			card.base_position = Layout.hand_slot(i, game.player_hand.size())
		else:
			card.base_position = Layout.hand_slot_collapsed(i, game.player_hand.size())
		card.layer = 10 + i
		card.visible = true
		card.face_up = true
