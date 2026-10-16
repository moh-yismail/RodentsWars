class_name Abilities
extends Node

## Per-side hero powers: activation, targeting and the damage/heal effects.
## The power itself (name, icon, cost, value, effect) lives in data
## (res://data/hero_powers/*.tres); only the rules that consume it are here.

var game: Game = null


func setup(p_game: Game) -> void:
	game = p_game


func can_use_ability(side: int) -> bool:
	if game.ability_used[side] or game.phase == Game.Phase.SETUP or game.phase == Game.Phase.OVER:
		return false
	var power: HeroPowerDef = game.hero_power(side)
	if power == null:
		return false
	var energy: int = game.player_energy if side == Layout.SIDE_PLAYER else game.enemy_energy
	if energy < power.cost:
		return false
	if side == Layout.SIDE_PLAYER:
		return game.phase == Game.Phase.PLAYER or game.fast
	return game.phase != Game.Phase.PLAYER


## The player tapped the hero-power circle: arm targeting (or disarm it).
func on_ability_pressed() -> void:
	if game.phase != Game.Phase.PLAYER:
		return
	var power: HeroPowerDef = game.hero_power(Layout.SIDE_PLAYER)
	if power == null:
		return
	if not can_use_ability(Layout.SIDE_PLAYER):
		game.banner_text = "Not enough energy for %s" % power.display_name
		game._refresh()
		return
	game.pending_ability = not game.pending_ability
	if game.pending_ability:
		game._cancel_modes()
		game.banner_text = "Choose a target for %s — click away or Esc to cancel" % power.display_name
	else:
		game.banner_text = ""
	game._refresh_interactivity()
	game._refresh()


func cancel_ability() -> void:
	game.pending_ability = false
	game.banner_text = ""
	game._refresh_interactivity()
	game._refresh()


func use_ability(side: int, target, target_side: int = -1) -> void:
	game.pending_ability = false
	game.ability_used[side] = true
	var power: HeroPowerDef = game.hero_power(side)
	var cost: int = power.cost if power != null else 0
	if side == Layout.SIDE_PLAYER:
		game.player_energy -= cost
	else:
		game.enemy_energy -= cost
	SFX.play(game, "ability")
	if power != null and power.is_heal():
		_use_heal_ability(side, target, target_side)
	else:
		_use_damage_ability(side, target, target_side)
	game._check_win()
	game._refresh_interactivity()
	game._refresh()


## Damage power: deal the power's value to a creature or hero.
func _use_damage_ability(side: int, target, target_side: int) -> void:
	var who := "You" if side == Layout.SIDE_PLAYER else "Rat Legion"
	var power: HeroPowerDef = game.hero_power(side)
	var name := power.display_name if power != null else "Power"
	var dmg: int = power.value if power != null else 0
	var victim_def: CardDef = target.def if target != null and is_instance_valid(target) else null
	if target != null and is_instance_valid(target):
		target.take_damage(dmg)
		SFX.play_card(game, target, "hit", "attack")
		game._flash(target, Color(1, 0.75, 0.5, 0.8))
		game.banner_text = "%s uses %s on %s for %d" % [who, name, target.def.display_name, dmg]
		var killed: bool = target.is_dead()
		game.history.log_ability(side, victim_def, -1, dmg, maxi(0, target.hp), target.atk,
				killed, target.side)
		if killed:
			game._kill(target, false)
	else:
		game._damage_hero(target_side, dmg)
		game.banner_text = "%s uses %s for %d damage" % [who, name, dmg]
		game.history.log_ability(side, null, target_side, dmg, game._hero_hp(target_side), -1)


## Heal power: restore the power's value to a friendly creature or hero,
## never past its max.
func _use_heal_ability(side: int, target, target_side: int) -> void:
	var who := "You" if side == Layout.SIDE_PLAYER else "Rat Legion"
	var power: HeroPowerDef = game.hero_power(side)
	var name := power.display_name if power != null else "Power"
	var amount: int = power.value if power != null else 0
	if target != null and is_instance_valid(target):
		var before: int = target.hp
		target.hp = mini(target.max_hp, target.hp + amount)
		target.queue_redraw()
		var healed: int = target.hp - before
		SFX.play_card(game, target, "heal", "spell")
		game._flash(target, Color(0.55, 1.0, 0.6, 0.5))
		game.banner_text = "%s uses %s on %s for %d" % [who, name, target.def.display_name, healed]
		game.history.log_ability(side, target.def, -1, healed, target.hp, target.atk,
				false, target.side, true)
	else:
		var before_hp: int = game._hero_hp(target_side)
		game._heal_hero(target_side, amount)
		var healed_hp: int = game._hero_hp(target_side) - before_hp
		game.banner_text = "%s uses %s for %d healing" % [who, name, healed_hp]
		game.history.log_ability(side, null, target_side, healed_hp, game._hero_hp(target_side),
				-1, false, -1, true)
	game._check_win()
	game._refresh_interactivity()
	game._refresh()
