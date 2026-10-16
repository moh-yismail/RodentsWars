class_name OpponentAI
extends RefCounted


static func other(side: int) -> int:
	return Layout.SIDE_ENEMY if side == Layout.SIDE_PLAYER else Layout.SIDE_PLAYER


static func hand_of(game: Node, side: int) -> Array:
	return game.get("player_hand") if side == Layout.SIDE_PLAYER else game.get("enemy_hand")


static func energy_of(game: Node, side: int) -> int:
	return game.get("player_energy") if side == Layout.SIDE_PLAYER else game.get("enemy_energy")


static func hp_of(game: Node, side: int) -> int:
	return game.get("player_hp") if side == Layout.SIDE_PLAYER else game.get("enemy_hp")


static func decide(game: Node, side: int) -> Dictionary:
	var lanes: Array = game.get("lanes")
	var energy := energy_of(game, side)

	var best: Dictionary = {}
	for card in hand_of(game, side):
		var def: CardDef = card.def
		if def.cost > energy:
			continue
		var score := 0.0
		var detail := {}
		if def.is_creature():
			var lane := best_lane(lanes, side, def)
			if lane < 0:
				continue
			score = 10.0 + def.attack * 1.5 + def.health * 0.8
			if def.ranged():
				score += 4.0
			detail = {"lane": lane}
			var opposing = lanes[lane][other(side)]
			if opposing == null:
				score += 6.0
			elif opposing.hp <= def.attack:
				score += 8.0
			if opposing != null and opposing.atk >= def.health and not def.ranged() and not opposing.def.ranged():
				score -= 4.0
		elif def.is_relic():
			var current = game.get("relics")[side]
			if current != null and (current.atk > def.attack
					or (current.atk == def.attack and current.hp >= def.health)):
				continue
			score = 9.0 + def.attack * 2.5 + float(def.health)
			if current == null:
				score += 4.0
		elif def.is_environment():
			var fields: Array = game.get("environments")
			if fields[side] != null:
				continue
			var crew := 0
			for crew_lane in lanes:
				if crew_lane[side] != null:
					crew += 1
			if crew == 0:
				continue
			score = 7.0 + float(crew) * float(def.value)
		else:
			var target = choose_target(game, side, def, lanes)
			if def.needs_creature_target() and target == null:
				continue
			if def.target == CardDef.Target.FRIENDLY_CREATURE and target == null:
				continue
			score = spell_score(game, side, def, lanes)
			if score <= 0.0:
				continue
			detail = {"target": target}
		if best.is_empty() or score > best["score"]:
			best = {"card": card, "score": score, "detail": detail}
	return best


static func best_lane(lanes: Array, side: int, def: CardDef) -> int:
	var best_lane := -1
	var best_score := -999.0
	for i in range(lanes.size()):
		if lanes[i][side] != null:
			continue
		var blocker = lanes[i][other(side)]
		var score := float(i) * 0.1
		if blocker == null:
			score += 5.0
		else:
			if def.attack >= blocker.hp:
				score += 7.0
			if blocker.atk >= def.health:
				score -= 4.0
		if score > best_score:
			best_score = score
			best_lane = i
	return best_lane


static func choose_target(game: Node, side: int, def: CardDef, lanes: Array):
	match def.effect:
		"damage":
			return best_damage_target(lanes, side, def.value)
		"buff_atk":
			return best_friend(lanes, side)
	return null


static func best_damage_target(lanes: Array, side: int, amount: int):
	var enemy := other(side)
	var best = null
	var best_score := -999.0
	for lane in lanes:
		var c = lane[enemy]
		if c == null:
			continue
		var score := float(c.atk) * 1.5 + float(c.hp)
		if c.hp <= amount:
			score += 12.0
		if score > best_score:
			best_score = score
			best = c
	return best


static func best_friend(lanes: Array, side: int):
	var best = null
	var best_score := -999.0
	for lane in lanes:
		var c = lane[side]
		if c == null:
			continue
		var score := float(c.atk) + float(c.hp) * 0.5
		if score > best_score:
			best_score = score
			best = c
	return best


static func spell_score(game: Node, side: int, def: CardDef, lanes: Array) -> float:
	var enemy := other(side)
	match def.effect:
		"damage":
			var target = best_damage_target(lanes, side, def.value)
			if target == null:
				return 0.0
			return 9.0 + float(target.hp) * 1.2
		"buff_atk":
			var friend = best_friend(lanes, side)
			if friend == null:
				return 0.0
			return 8.0 + friend.atk * 0.5
		"buff_team":
			var count := 0
			for lane in lanes:
				if lane[side] != null:
					count += 1
			if count < 2:
				return 0.0
			return 7.0 + float(count) * 3.0
		"aoe":
			var hits := 0
			var total_hp := 0
			for lane in lanes:
				var c = lane[enemy]
				if c != null:
					hits += 1
					total_hp += c.hp
			if hits == 0:
				return 0.0
			return 6.0 + float(hits) * 3.0 + float(total_hp) * 0.4
		"heal":
			var hp := hp_of(game, side)
			var max_hp: int = game.get("hero_max_hp")
			if hp > max_hp - def.value - 4:
				return 0.0
			return 7.0 + float(max_hp - hp) * 0.4
		"draw":
			if hand_of(game, side).size() >= 7:
				return 0.0
			return 6.0
	return 0.0


static func choose_attack(game: Node, side: int) -> Dictionary:
	var lanes: Array = game.get("lanes")
	var foe := other(side)
	var foe_hp := hp_of(game, foe)
	var best := {}
	var best_score := -9999.0
	for lane in lanes:
		var attacker = lane[side]
		if attacker == null or attacker.just_played or attacker.attacked:
			continue
		var target = null
		var score := 50.0
		if attacker.atk >= foe_hp:
			score = 1000.0
		else:
			for foe_lane in lanes:
				var defender = foe_lane[foe]
				if defender == null:
					continue
				var kills: bool = attacker.atk >= defender.hp
				var dies: bool = defender.atk >= attacker.hp and not attacker.def.ranged() and not defender.def.ranged()
				var trade := 30.0 + float(attacker.atk)
				if kills and not dies:
					trade = 100.0 + float(defender.atk)
				elif kills and dies:
					trade = 60.0 + float(defender.atk)
				elif dies:
					trade = -500.0
				if trade > score:
					score = trade
					target = defender
		if score > best_score:
			best_score = score
			best = {"attacker": attacker, "target": target}
	return best


static func choose_hero_attack(game: Node, side: int) -> Dictionary:
	var lanes: Array = game.get("lanes")
	var weapon = game.get("relics")[side]
	if weapon == null or game.get("hero_attacked")[side]:
		return {}
	var foe := other(side)
	if weapon.atk >= hp_of(game, foe):
		return {"target": null}
	var best := {"target": null}
	var best_score := 45.0
	for foe_lane in lanes:
		var defender = foe_lane[foe]
		if defender == null:
			continue
		var score := 40.0 + float(weapon.atk) - float(defender.atk) * 1.5
		if weapon.atk >= defender.hp:
			score += 70.0 + float(defender.atk)
		if score > best_score:
			best_score = score
			best = {"target": defender}
	return best


static func choose_ability_target(game: Node, side: int) -> Dictionary:
	var power: HeroPowerDef = CardLibrary.side_hero_power(side)
	if power == null:
		return {}
	if power.is_heal():
		return _choose_heal_target(game, side)
	return _choose_damage_target(game, side)


## Fireball: finish a kill on the weakest enemy, else hit the biggest threat,
## else go face.
static func _choose_damage_target(game: Node, side: int) -> Dictionary:
	var lanes: Array = game.get("lanes")
	var enemy := other(side)
	var power: HeroPowerDef = CardLibrary.side_hero_power(side)
	var damage: int = power.value if power != null else 0
	for lane in lanes:
		var c = lane[enemy]
		if c != null and c.hp <= damage:
			return {"target": c, "hero_side": -1}
	if hp_of(game, enemy) <= damage:
		return {"target": null, "hero_side": enemy}
	var best = null
	var best_score := 8.0
	for lane in lanes:
		var c = lane[enemy]
		if c == null:
			continue
		var score := float(c.atk) * 1.5 + float(c.hp)
		if score > best_score:
			best_score = score
			best = c
	if best != null:
		return {"target": best, "hero_side": -1}
	return {"target": null, "hero_side": enemy}


## Heart Cross: mend the most valuable wounded ally, else the hero. Returns an
## empty plan when nothing is hurt so the power is never wasted on a full board.
static func _choose_heal_target(game: Node, side: int) -> Dictionary:
	var lanes: Array = game.get("lanes")
	var power: HeroPowerDef = CardLibrary.side_hero_power(side)
	var heal: int = power.value if power != null else 0
	var best = null
	var best_score := 0.0
	for lane in lanes:
		var c = lane[side]
		if c == null:
			continue
		var missing: int = c.max_hp - c.hp
		if missing <= 0:
			continue
		var score := float(mini(missing, heal)) * 2.0 + float(c.atk)
		if c.atk >= 4:
			score += 2.0
		if score > best_score:
			best_score = score
			best = c
	if best != null:
		return {"target": best, "hero_side": -1}
	var max_hp: int = game.get("hero_max_hp")
	if hp_of(game, side) < max_hp:
		return {"target": null, "hero_side": side}
	return {}
