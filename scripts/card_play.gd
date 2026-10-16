class_name CardPlay
extends Node

## Playing cards: equipping relics, dropping environments, deploying
## creatures, casting spells, drawing, revealing and discarding. Reads
## and mutates the Game's board state through its back-reference.


var game: Game = null


func setup(p_game: Game) -> void:
	game = p_game


func _equip_relic(card: Card, side: int) -> void:
	_pay_cost(card, side)
	_remove_from_hand(card, side)
	var old: Card = game.relics[side]
	if old != null:
		game.relics[side] = null
		game._to_discard(old)
	game.relics[side] = card
	card.zone = "weapon"
	card.lane_index = -1
	card.face_up = true
	card.visible = true
	card.set_interactive(false)
	card.layer = 6
	card.base_position = Layout.weapon_rect(side).get_center() - card.size * 0.5
	card.snap = true
	SFX.play_card(game, card, "play", "relic")
	game.history.log_play(side, card.def, "equipped")
	game._refresh()


func _unequip_relic(side: int) -> void:
	var weapon: Card = game.relics[side]
	game.relics[side] = null
	if weapon != null:
		SFX.play_card(game, weapon, "death")
		game.history.log_death(side, weapon.def, "broke", maxi(0, weapon.hp), weapon.atk)
		game._to_discard(weapon)


func _play_environment(card: Card, side: int) -> void:
	_pay_cost(card, side)
	_remove_from_hand(card, side)
	var old: Card = game.environments[side]
	if old != null:
		_remove_environment_aura(side)
		game.environments[side] = null
		game._to_discard(old)
	game.environments[side] = card
	card.zone = "environment"
	card.lane_index = -1
	card.face_up = true
	card.visible = true
	card.set_interactive(false)
	card.layer = 6
	card.base_position = Layout.env_rect(side).get_center() - card.size * 0.5
	card.snap = true
	_apply_environment_aura(side)
	SFX.play_card(game, card, "play", "field")
	_schedule_deploy_sound(card, "field")
	game.history.log_play(side, card.def)
	game._refresh()


func _apply_environment_aura(side: int) -> void:
	var field: Card = game.environments[side]
	if field == null or field.def.effect != "aura_atk":
		return
	for lane in game.lanes:
		var c = lane[side]
		if c:
			c.atk += field.def.value
			game._flash(c, Color(0.7, 1.0, 0.85, 0.7))


func _remove_environment_aura(side: int) -> void:
	var field: Card = game.environments[side]
	if field == null or field.def.effect != "aura_atk":
		return
	for lane in game.lanes:
		var c = lane[side]
		if c:
			c.atk = maxi(0, c.atk - field.def.value)
			c.queue_redraw()


func _dismiss_reveal_at(pos: Vector2) -> void:
	if game._reveal_holder == null or not is_instance_valid(game._reveal_holder):
		return
	if game._reveal_holder.get_global_rect().has_point(pos):
		return
	_kill_reveal()


func _kill_reveal() -> void:
	if game._reveal_tween != null and game._reveal_tween.is_valid():
		game._reveal_tween.kill()
	if game._reveal_holder != null and is_instance_valid(game._reveal_holder):
		game._reveal_holder.queue_free()
	game._reveal_holder = null


## Hearthstone-style reveal: the just-played creature pops up full size over
## the middle of the board, holds for a beat, then fades away.
func _reveal_card(def: CardDef, side: int) -> void:
	_kill_reveal()
	var holder := Control.new()
	holder.size = Layout.CARD_SIZE
	holder.pivot_offset = Layout.CARD_SIZE * 0.5
	holder.position = Vector2(640.0, 320.0) - Layout.CARD_SIZE * 0.5
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.z_index = 55
	var card := Card.create(def, side)
	card.zone = "reveal"
	card.layer = 5
	card.snap = true
	card.base_position = Vector2.ZERO
	holder.add_child(card)
	game.add_child(holder)
	game._reveal_holder = holder
	holder.scale = Vector2(0.55, 0.55)
	holder.modulate = Color(1, 1, 1, 0)
	game._reveal_tween = create_tween()
	game._reveal_tween.tween_property(holder, "scale", Vector2.ONE,
			0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	game._reveal_tween.parallel().tween_property(holder, "modulate:a", 1.0, 0.12)
	game._reveal_tween.tween_interval(0.75)
	game._reveal_tween.tween_property(holder, "modulate:a", 0.0, 0.3)
	game._reveal_tween.tween_callback(holder.queue_free)


## Play `card` into lane `lane`, shifting existing creatures aside to make
## room. Returns false when that side of the field is already full.
func _play_creature(card: Card, side: int, lane: int) -> bool:
	var slot := game._insert_slot(side, lane)
	if slot < 0:
		return false
	_pay_cost(card, side)
	_remove_from_hand(card, side)
	card.zone = "board"
	card.lane_index = slot
	card.just_played = true
	card.face_up = true
	card.visible = true
	card.set_interactive(false)
	card.layer = 5
	game.lanes[slot][side] = card
	game._relayout_board(side)
	var field: Card = game.environments[side]
	if field != null and field.def.effect == "aura_atk":
		card.atk += field.def.value
		game._flash(card, Color(0.7, 1.0, 0.85, 0.7))
	SFX.play_card(game, card, "play", "card_play")
	_schedule_deploy_sound(card, "card_play")
	game.history.log_play(side, card.def, "played", card.hp, card.atk)
	_reveal_card(card.def, side)
	game._refresh()
	return true


func _play_spell(card: Card, side: int, target: Card) -> void:
	_pay_cost(card, side)
	_remove_from_hand(card, side)
	card.zone = "board"
	card.lane_index = -1
	card.face_up = true
	card.visible = true
	card.set_interactive(false)
	card.base_position = _spell_drop_position(side, target)
	_apply_effect(card, side, target)
	SFX.play_card(game, card, "spell", "spell")
	game.history.log_play(side, card.def)
	game._to_discard(card)
	game._refresh()


## The entry sound plays a beat after the card lands on the battlefield.
func _schedule_deploy_sound(card: Card, fallback: String) -> void:
	get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if is_instance_valid(card) and card.zone != "discard":
				SFX.play_card(game, card, "deploy", fallback))


func _spell_drop_position(side: int, target: Card) -> Vector2:
	if target != null:
		return target.base_position
	var rect := Layout.lane_rect(side, 1)
	return rect.position + Vector2(0, -20)


func _apply_effect(card: Card, side: int, target: Card) -> void:
	var def := card.def
	match def.effect:
		"damage":
			if target:
				target.take_damage(def.value)
				game._flash(target, Color(1, 0.55, 0.4, 0.8))
				if target.is_dead():
					game._kill(target)
		"aoe":
			var enemy_side := game._other(side)
			for lane in game.lanes:
				var c: Card = lane[enemy_side]
				if c:
					c.take_damage(def.value)
					game._flash(c, Color(1, 0.55, 0.4, 0.7))
			for lane in game.lanes:
				var c: Card = lane[enemy_side]
				if c and c.is_dead():
					game._kill(c)
		"buff_atk":
			if target:
				target.atk += def.value
				game._flash(target, Color(1, 1, 0.6, 0.7))
		"buff_team":
			for lane in game.lanes:
				var c: Card = lane[side]
				if c:
					c.atk += def.value
					c.hp += def.value
					c.max_hp += def.value
					game._flash(c, Color(1, 1, 0.6, 0.7))
		"heal":
			if side == Layout.SIDE_PLAYER:
				game.player_hp = mini(game.hero_max_hp, game.player_hp + def.value)
			else:
				game.enemy_hp = mini(game.hero_max_hp, game.enemy_hp + def.value)
		"draw":
			_draw_cards(side, def.value)
	game._check_win()


## A dying creature's last effect, fired by Game._kill just after its lane is
## cleared (so a "summon" token can take its place). `origin` is where the
## creature stood, used to launch a projectile for "damage_random".
func _deathrattle(card: Card, origin: Vector2, lane_index: int) -> void:
	var def := card.def
	if def == null or def.deathrattle == "none":
		return
	var side := card.side
	match def.deathrattle:
		"heal":
			game._heal_hero(side, def.deathrattle_value)
			game.banner_text = "%s deathrattle: restore %d" % [def.display_name, def.deathrattle_value]
		"damage_random":
			game.banner_text = "%s deathrattle: random damage" % def.display_name
			_damage_random(side, origin, def.deathrattle_value)
		"draw":
			game.banner_text = "%s deathrattle: draw" % def.display_name
			_draw_cards(side, maxi(1, def.deathrattle_value))
		"summon":
			game.banner_text = "%s deathrattle: summon" % def.display_name
			_summon(def.deathrattle_card, side, lane_index)
		"equip_relic":
			game.banner_text = "%s deathrattle: equip" % def.display_name
			_equip_relic(game._create_card(def.deathrattle_card, side), side)
	game._check_win()


## Deal `amount` to a random enemy creature (firing a projectile from `origin`),
## or to the enemy hero when the board is empty.
func _damage_random(side: int, origin: Vector2, amount: int) -> void:
	var foes: Array = []
	for lane in game.lanes:
		var c: Card = lane[game._other(side)]
		if c:
			foes.append(c)
	var color := game._side_color(side)
	if foes.is_empty():
		game._fire_projectile(origin, Layout.hero_rect(game._other(side)).get_center(), color)
		game._damage_hero(game._other(side), amount)
		return
	var victim: Card = foes[randi() % foes.size()]
	game._fire_projectile(origin, victim.get_global_rect().get_center(), color)
	game._flash(victim, Color(1, 0.55, 0.4, 0.8))
	victim.take_damage(amount)
	if victim.is_dead():
		game._kill(victim, false)


## Bring `id` onto `side`'s board at `lane_index` (or the middle when it died
## off-lane), paying no cost and skipping the play reveal. Used by "summon".
func _summon(id: String, side: int, lane_index: int) -> void:
	if id == "" or CardLibrary.get_def(id) == null:
		return
	var lane := lane_index if lane_index >= 0 else Layout.LANE_X.size() / 2
	var slot := game._insert_slot(side, lane)
	if slot < 0:
		return
	var card := game._create_card(id, side)
	card.zone = "board"
	card.lane_index = slot
	card.just_played = true
	card.face_up = true
	card.visible = true
	card.set_interactive(false)
	card.layer = 5
	card.snap = true
	game.lanes[slot][side] = card
	game._relayout_board(side)
	game._flash(card, Color(0.7, 1.0, 0.85, 0.7))
	game.history.log_play(side, card.def, "summoned", card.hp, card.atk)
	game._refresh()


func _pay_cost(card: Card, side: int) -> void:
	if side == Layout.SIDE_PLAYER:
		game.player_energy = maxi(0, game.player_energy - card.def.cost)
	else:
		game.enemy_energy = maxi(0, game.enemy_energy - card.def.cost)


func _remove_from_hand(card: Card, side: int) -> void:
	var hand := game.player_hand if side == Layout.SIDE_PLAYER else game.enemy_hand
	hand.erase(card)
	if side == Layout.SIDE_PLAYER:
		game._layout_hand()
	else:
		# Enemy hand cards are faded to alpha 0 while hidden, so playing one
		# must restore its opacity or it lands on the board invisible.
		card.modulate = Color.WHITE


func _draw_cards(side: int, count: int) -> void:
	var drawn: Array = []
	for i in range(count):
		var hand := game.player_hand if side == Layout.SIDE_PLAYER else game.enemy_hand
		var deck := game.player_deck if side == Layout.SIDE_PLAYER else game.enemy_deck
		if hand.size() >= Game.MAX_HAND:
			if deck.is_empty():
				break
			deck.pop_back()
			game._discard_from_side(side)
			game.banner_text = "Hand full — a card is lost"
			continue
		if deck.is_empty():
			game._damage_hero(side, 1)
			game.banner_text = "Empty deck — 1 damage"
			continue
		var id: String = deck.pop_back()
		var card := game._create_card(id, side)
		if side == Layout.SIDE_ENEMY:
			card.face_up = false
			card.visible = false
		hand.append(card)
		drawn.append(card)
	if drawn.is_empty():
		game._layout_hand(side)
		game._refresh()
		return
	# Animate cards flying from deck to hand positions. Collect final slots first.
	var deck_pos := Layout.PLAYER_DECK_POS if side == Layout.SIDE_PLAYER else Layout.ENEMY_DECK_POS
	for j in range(drawn.size()):
		var card: Card = drawn[j]
		card.snap = false
		card.base_position = deck_pos - Layout.CARD_SIZE * 0.5
		card.position = card.base_position
		card.layer = 60 + j
		card.visible = true
		if side == Layout.SIDE_ENEMY:
			card.face_up = false
	game._layout_hand(side)
	if game.fast or game.test_mode:
		for j in range(drawn.size()):
			drawn[j].snap = true
			drawn[j].position = drawn[j].base_position
		game._layout_hand(side)
		game._refresh()
		return
	await get_tree().process_frame
	var mid := (deck_pos + Layout.hand_slot_collapsed(2, 5)) * 0.5
	if side == Layout.SIDE_PLAYER:
		mid.y = (Layout.PLAYER_DECK_POS.y + Layout.HAND_COLLAPSED_TOP) * 0.5
	else:
		mid = (deck_pos + Vector2(640.0, 40.0)) * 0.5
	mid.y = 40.0
	for j in range(drawn.size()):
		var card: Card = drawn[j]
		var tween := card.create_tween()
		tween.tween_property(card, "position", mid, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if side == Layout.SIDE_ENEMY:
			var rot_tween := card.create_tween()
			rot_tween.tween_property(card, "rotation_degrees", 0.0, 0.15)
		if side == Layout.SIDE_ENEMY:
			var reveal_tween := card.create_tween()
			reveal_tween.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 0.0), 0.1)
		await get_tree().create_timer(0.12).timeout
	var delay := 0.0
	for j in range(drawn.size()):
		var card: Card = drawn[j]
		var tween := card.create_tween()
		var target := card.base_position
		var dur := 0.22
		tween.tween_property(card, "position", target, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(card.snap_card)
		if side == Layout.SIDE_ENEMY:
			card.face_up = true
		await get_tree().create_timer(0.08).timeout
	game._layout_hand(side)
	game._refresh()
