class_name Turns
extends Node

## The turn loop: setup, player/enemy turns and the fast AI-vs-AI
## autoplay used by simulations.


var game: Game = null


func setup(p_game: Game) -> void:
	game = p_game


func _run() -> void:
	_setup_match()
	while true:
		await _player_turn()
		if game.phase == Game.Phase.OVER:
			break
		await _enemy_turn()
		if game.phase == Game.Phase.OVER:
			break
		if game.turn_number > 200:
			game.banner_text = "Match stalled."
			break
	game._end_match()


func _setup_match() -> void:
	game.relics = [null, null]
	game.environments = [null, null]
	game.hero_attacked = [false, false]
	game.ability_used = [false, false]
	game.pending_ability = false
	game.hand_open = false
	game.player_deck = CardLibrary.player_deck()
	game.enemy_deck = CardLibrary.enemy_deck()
	game.player_deck.shuffle()
	game.enemy_deck.shuffle()
	game._draw_cards(Layout.SIDE_PLAYER, Game.START_HAND)
	game._draw_cards(Layout.SIDE_ENEMY, Game.START_HAND)
	game._refresh()


func _player_turn() -> void:
	game._cancel_modes()
	game.pending_ability = false
	game.turn_number += 1
	game.history.log_turn(game.turn_number)
	game.player_max_energy = mini(10, game.player_max_energy + 1)
	game.player_energy = game.player_max_energy
	game._refresh_ready(Layout.SIDE_PLAYER)
	game._draw_cards(Layout.SIDE_PLAYER, 1)
	game.phase = Game.Phase.PLAYER
	game.banner_text = "Your turn %d — tap a card to stage it, then tap a lane or target" % game.turn_number
	game._refresh_interactivity()
	game._refresh()
	if game.fast:
		await _auto_play(Layout.SIDE_PLAYER)
		await _auto_attack(Layout.SIDE_PLAYER)
		await game._wait(0.1)
	else:
		await game.end_turn_requested


func _on_end_turn_pressed() -> void:
	if game.test_mode:
		print("ITEST_DEBUG end_turn_pressed phase=%d turn=%d" % [game.phase, game.turn_number])
	if game.phase != Game.Phase.PLAYER:
		return
	game._cancel_modes()
	game.end_turn_requested.emit()


func _enemy_turn() -> void:
	game._cancel_modes()
	game.pending_ability = false
	game.phase = Game.Phase.ENEMY
	game.banner_text = "Rat Legion is moving..."
	game.enemy_max_energy = mini(10, game.enemy_max_energy + 1)
	game.enemy_energy = game.enemy_max_energy
	game._refresh_ready(Layout.SIDE_ENEMY)
	game._refresh_interactivity()
	game._refresh()
	await game._wait(0.7)
	game._draw_cards(Layout.SIDE_ENEMY, 1)
	await game._wait(0.5)
	await _auto_play(Layout.SIDE_ENEMY)
	if game.phase == Game.Phase.OVER:
		return
	game.banner_text = "Rat Legion attacks!"
	game._refresh()
	await _auto_attack(Layout.SIDE_ENEMY)


func _auto_play(side: int) -> void:
	var guard := 0
	while guard < 12:
		guard += 1
		var move := OpponentAI.decide(game, side)
		if move.is_empty():
			break
		var card: Card = move["card"]
		var detail: Dictionary = move["detail"]
		if card.def.is_creature():
			game._play_creature(card, side, detail["lane"])
		elif card.def.is_relic():
			game._equip_relic(card, side)
		elif card.def.is_environment():
			game._play_environment(card, side)
		else:
			game._play_spell(card, side, detail.get("target"))
		game.banner_text = "%s played %s" % [("You" if side == Layout.SIDE_PLAYER else "Rat Legion"), card.def.display_name]
		game._refresh()
		await game._wait(0.45)
		if game.phase == Game.Phase.OVER:
			return


func _auto_attack(side: int) -> void:
	game.phase = Game.Phase.RESOLVING
	game._refresh_interactivity()
	game.banner_text = "Your creatures attack!" if side == Layout.SIDE_PLAYER else "Rat Legion attacks!"
	game._refresh()
	var guard := 0
	while guard < 8 and game.phase != Game.Phase.OVER:
		guard += 1
		var plan := OpponentAI.choose_attack(game, side)
		if plan.is_empty():
			break
		var attacker: Card = plan["attacker"]
		var target = plan["target"]
		if target != null and not is_instance_valid(target):
			continue
		await game._wait(0.45)
		game._resolve_attack(attacker, target)
		if game._check_win():
			return
	if game.phase == Game.Phase.OVER:
		return
	if not game.hero_attacked[side]:
		var weapon_plan := OpponentAI.choose_hero_attack(game, side)
		if not weapon_plan.is_empty():
			await game._wait(0.45)
			game._resolve_hero_attack(side, weapon_plan["target"])
			if game._check_win():
				return
	if game.can_use_ability(side):
		var ability_plan := OpponentAI.choose_ability_target(game, side)
		if not ability_plan.is_empty():
			await game._wait(0.35)
			game._use_ability(side, ability_plan["target"], ability_plan["hero_side"])
			if game._check_win():
				return
