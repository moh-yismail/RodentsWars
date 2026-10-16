class_name Combat
extends Node

## Attack resolution: creature-vs-creature, creature-vs-hero, and
## relic-vs-creature, plus the drop/tap entry points that decide a target.
## Reads and mutates the Game's board state through its back-reference, so the
## turn loop stays in game.gd and only the clash rules live here.

var game: Game = null


func setup(p_game: Game) -> void:
	game = p_game


## Resolve one attack. `target` is a Card, or null to strike the enemy hero.
func resolve_attack(attacker: Card, target) -> void:
	if not is_instance_valid(attacker) or attacker.zone != "board":
		return
	attacker.attacked = true
	attacker.attack_ready = false
	attacker.queue_redraw()
	SFX.play_card(game, attacker, "attack", "attack")
	var clash: Vector2 = Layout.hero_rect(game._other(attacker.side)).get_center()
	var reach: float = attacker.size.y * attacker.zone_scale() * 0.5
	if target != null:
		clash = target.get_global_rect().get_center()
		reach += target.size.y * target.zone_scale() * 0.5
	else:
		reach += Layout.portrait_rect(game._other(attacker.side)).size.y * 0.5
	if attacker.def.ranged():
		game._fire_projectile(attacker.get_global_rect().get_center(), clash,
				game._side_color(attacker.side))
	else:
		game._lunge_card(attacker, clash, reach)
	var victim_def: CardDef = target.def if target != null else null
	var victim_hero := -1 if target != null else game._other(attacker.side)
	var taken := 0
	# Archers neither take nor deal retaliation.
	var retaliates: bool = target != null and not attacker.def.ranged() and not target.def.ranged()
	if retaliates:
		taken = target.atk
	if target == null:
		game._flash(attacker, Color(1, 1, 1, 0.5))
		game.banner_text = "%s hits the Rat Legion for %d" % [
				attacker.def.display_name, attacker.atk]
		game._damage_hero(game._other(attacker.side), attacker.atk)
		game.history.log_attack(attacker.side, attacker.def, null, victim_hero,
				attacker.atk, taken, game._hero_hp(victim_hero), -1,
				maxi(0, attacker.hp), attacker.atk, false)
	else:
		game._flash(attacker, Color(1, 1, 1, 0.45))
		game._flash(target, Color(1, 0.7, 0.7, 0.55))
		if retaliates:
			attacker.take_damage(target.atk)
			SFX.play_card(game, attacker, "hit", "attack")
		target.take_damage(attacker.atk)
		SFX.play_card(game, target, "hit", "attack")
		game.banner_text = "%s attacks %s" % [attacker.def.display_name, target.def.display_name]
		var killed: bool = target.is_dead()
		game.history.log_attack(attacker.side, attacker.def, victim_def, victim_hero,
				attacker.atk, taken, maxi(0, target.hp), target.atk,
				maxi(0, attacker.hp), attacker.atk, killed)
		if killed:
			game._kill(target, false)
		if attacker.is_dead():
			game._kill(attacker)
	game._refresh()


## A board creature was dropped at `drop_pos`: attack the creature or hero there.
func try_player_attack(card: Card, drop_pos: Vector2) -> void:
	if card.just_played or card.attacked:
		game.banner_text = "%s can't attack yet" % card.def.display_name
		game._refresh()
		return
	var target := game._enemy_creature_at(drop_pos)
	if target == null:
		if Layout.hero_rect(Layout.SIDE_ENEMY).has_point(drop_pos):
			resolve_attack(card, null)
		else:
			game.banner_text = "Drop on an enemy creature or on the Rat Legion hero"
			game._refresh()
		return
	resolve_attack(card, target)


## The player's relic was dropped: strike the creature or hero under the drop.
func try_hero_attack(side: int, drop_pos: Vector2) -> void:
	if game.hero_attacked[side]:
		game.banner_text = "Your hero already attacked this turn"
		game._refresh()
		return
	var target := game._enemy_creature_at(drop_pos)
	if target == null:
		if Layout.hero_rect(Layout.SIDE_ENEMY).has_point(drop_pos):
			resolve_hero_attack(side, null)
		else:
			game.banner_text = "Drop the relic on an enemy creature or the Rat Legion hero"
			game._refresh()
		return
	resolve_hero_attack(side, target)


## Resolve one relic strike. `target` is a Card, or null to go face.
func resolve_hero_attack(side: int, target) -> void:
	var weapon: Card = game.relics[side]
	if weapon == null or game.hero_attacked[side]:
		return
	game.hero_attacked[side] = true
	weapon.attack_ready = false
	weapon.queue_redraw()
	SFX.play_card(game, weapon, "attack", "attack")
	var who := "You" if side == Layout.SIDE_PLAYER else "Rat Legion"
	var clash: Vector2 = Layout.hero_rect(game._other(side)).get_center()
	var reach: float = Layout.portrait_rect(side).size.y * 0.5
	if target != null:
		clash = target.get_global_rect().get_center()
		reach += target.size.y * target.zone_scale() * 0.5
	else:
		reach += Layout.portrait_rect(game._other(side)).size.y * 0.5
	if weapon.def.ranged():
		game._fire_projectile(Layout.portrait_rect(side).get_center(), clash, game._side_color(side))
	else:
		game._lunge_hero(side, clash, reach)
	var victim_def: CardDef = target.def if target != null else null
	var victim_hero := -1 if target != null else game._other(side)
	if target == null:
		game._flash(weapon, Color(1, 1, 1, 0.5))
		game.banner_text = "%s strikes the Rat Legion for %d" % [who, weapon.atk]
		game._damage_hero(game._other(side), weapon.atk)
		weapon.take_damage(1)
		game.history.log_attack(side, weapon.def, null, victim_hero, weapon.atk, 0,
				game._hero_hp(victim_hero), -1, maxi(0, weapon.hp), weapon.atk, false)
		if weapon.is_dead():
			game._unequip_relic(side)
	else:
		game._flash(weapon, Color(1, 1, 1, 0.45))
		game._flash(target, Color(1, 0.7, 0.7, 0.55))
		game.banner_text = "%s hits %s for %d" % [who, target.def.display_name, weapon.atk]
		var hero_taken: int = 0 if target.def.ranged() else target.atk
		if not target.def.ranged():
			game._damage_hero(side, target.atk)
		target.take_damage(weapon.atk)
		SFX.play_card(game, target, "hit", "attack")
		weapon.take_damage(1)
		var killed: bool = target.is_dead()
		game.history.log_attack(side, weapon.def, victim_def, victim_hero, weapon.atk,
				hero_taken, maxi(0, target.hp), target.atk,
				maxi(0, weapon.hp), weapon.atk, killed)
		if killed:
			game._kill(target, false)
		if weapon.is_dead():
			game._unequip_relic(side)
	game._check_win()
	game._refresh_interactivity()
	game._refresh()
