class_name Highlights
extends Node

## Per-frame highlights: hover info, lit lanes/targets/heroes, lethal
## markers and the aiming arrow geometry.


var game: Game = null


func setup(p_game: Game) -> void:
	game = p_game


## The card the aiming arrow springs from, or null when nothing is aiming.
func targeting_source() -> Card:
	var dragged := game._dragging_card()
	if dragged != null and game._is_targeting_card(dragged):
		return dragged
	if game.selected_attacker != null and is_instance_valid(game.selected_attacker):
		return game.selected_attacker
	if game.staged_card != null and is_instance_valid(game.staged_card) \
			and game._is_targeting_card(game.staged_card):
		return game.staged_card
	return null


## Where the arrow starts, in board coordinates (hero power aims from its slot).
## Returns null when no arrow should be drawn.
func arrow_origin():
	var source := targeting_source()
	if source != null and is_instance_valid(source):
		# The hero attacks through the portrait, so a selected relic aims from
		# the hero, not from the relic card sitting in its socket.
		if source.zone == "weapon":
			return Layout.portrait_rect(source.side).get_center()
		return source.get_global_rect().get_center()
	if game.pending_ability:
		return Layout.ability_rect(Layout.SIDE_PLAYER).get_center()
	return null


## The point the arrow head should reach: snaps to a legal target under `pos`.
func arrow_aim(pos: Vector2) -> Vector2:
	var source := targeting_source()
	if source == null:
		var creature := game._creature_at(pos)
		if creature != null:
			return creature.get_global_rect().get_center()
		for side in [Layout.SIDE_ENEMY, Layout.SIDE_PLAYER]:
			if Layout.hero_rect(side).has_point(pos):
				return Layout.hero_rect(side).get_center()
		return pos
	if source.zone == "board" or source.zone == "weapon":
		var victim := game._enemy_creature_at(pos)
		if victim != null:
			return victim.get_global_rect().get_center()
		if Layout.hero_rect(Layout.SIDE_ENEMY).has_point(pos):
			return Layout.hero_rect(Layout.SIDE_ENEMY).get_center()
		return pos
	var spell_target := game._creature_at(pos)
	if spell_target != null and game._valid_target(source, spell_target):
		return spell_target.get_global_rect().get_center()
	return pos


func _hover_candidates() -> Array:
	var out: Array = []
	out.append_array(game.player_hand)
	out.append_array(game.enemy_hand)
	for lane in game.lanes:
		for c in lane:
			if c:
				out.append(c)
	for side in [Layout.SIDE_PLAYER, Layout.SIDE_ENEMY]:
		var weapon: Card = game.relics[side]
		if weapon:
			out.append(weapon)
		var field: Card = game.environments[side]
		if field:
			out.append(field)
	return out


func _update_hover() -> void:
	var found: Card = null
	var best := 0.15
	for card in _hover_candidates():
		if not is_instance_valid(card) or not card.face_up:
			continue
		var amount: float = card.hover_amount()
		if amount > best:
			best = amount
			found = card
	if found != game.hovered_card:
		game.hovered_card = found
		game.info_shown = found != null
		game.hud.set_hint_visible(not game.info_shown)
		game.board.info_shown = game.info_shown
		game.hud.queue_redraw()
		game.board.queue_redraw()


## While a creature card (dragged or staged) hovers a lane of ours, preview the
## insertion: slide the current occupants aside to open a gap and show a
## placeholder at the slot the newcomer will take. The row re-centres on the
## drop, so this mirrors _lane_preview exactly rather than a fixed push.
func _update_lane_nudge(delta: float) -> void:
	var focus := _nudge_focus()
	var wanted: Array = []
	var new_rect := Rect2()
	var active := false
	if focus != null:
		var k := game._lane_at(game.get_global_mouse_position(), Layout.SIDE_PLAYER)
		if k >= 0:
			var preview := game._lane_preview(Layout.SIDE_PLAYER, k)
			wanted = preview["offsets"]
			new_rect = preview["new_rect"]
			active = new_rect.size.x > 0.0
	if wanted.is_empty():
		for i in range(Layout.LANE_X.size()):
			wanted.append(0.0)
	for i in range(Layout.LANE_X.size()):
		if focus == null:
			# Snapped back once the card is released, so the freshly placed
			# creature never inherits a stale offset from its slot.
			game._lane_nudge[i] = 0.0
		else:
			game._lane_nudge[i] = lerpf(game._lane_nudge[i], wanted[i], minf(1.0, delta * 12.0))
			if absf(game._lane_nudge[i] - wanted[i]) < 0.05:
				game._lane_nudge[i] = wanted[i]
		var creature = game.lanes[i][Layout.SIDE_PLAYER]
		if creature:
			creature.nudge_x = game._lane_nudge[i]
	game.board.set_lane_preview(active, new_rect)


## The creature whose lane insertion is being previewed: a hand creature being
## dragged or staged by the player, or null when nothing is being placed.
func _nudge_focus() -> Card:
	var focus := game._dragging_card()
	if focus == null:
		focus = game.staged_card
	if focus == null or not is_instance_valid(focus):
		return null
	if focus.zone != "hand" or focus.side != Layout.SIDE_PLAYER or not game.hand_open:
		return null
	if not focus.def.is_creature():
		return null
	if not game._side_has_space(Layout.SIDE_PLAYER):
		return null
	return focus


func _update_highlights() -> void:
	var lit_lanes: Array = []
	var lit_creatures: Array = []
	var lit_heroes: Array = []
	var lit_slots: Array = []
	var lethal: Array = []
	var lethal_heroes: Array = []
	if game.phase == Game.Phase.PLAYER:
		if game.pending_ability:
			var player_power := game.hero_power(Layout.SIDE_PLAYER)
			var ability_dmg: int = player_power.value if player_power != null else 0
			for lane in game.lanes:
				for c in lane:
					if c:
						lit_creatures.append(c)
			lit_heroes = [Layout.SIDE_ENEMY, Layout.SIDE_PLAYER]
			# The power strikes one target, so only skull the creature or hero
			# the arrow is actually on (and only a damage power, not a heal).
			if player_power != null and not player_power.is_heal():
				var aim := game.get_global_mouse_position()
				var ability_target := game._creature_at(aim)
				if ability_target != null:
					if ability_target.hp <= ability_dmg:
						lethal.append(ability_target)
				else:
					for side in lit_heroes:
						if Layout.hero_rect(side).has_point(aim) \
								and game._hero_hp(side) <= ability_dmg:
							lethal_heroes.append(side)
		else:
			var focus := game._dragging_card()
			if focus == null:
				focus = game.staged_card
			if focus == null:
				focus = game.selected_attacker
			if focus != null and (focus.zone == "board" or focus.zone == "weapon"):
				var can_hit: bool = (not focus.just_played and not focus.attacked) \
						if focus.zone == "board" else not game.hero_attacked[Layout.SIDE_PLAYER]
				if can_hit:
					for lane in game.lanes:
						var enemy_creature = lane[Layout.SIDE_ENEMY]
						if enemy_creature:
							lit_creatures.append(enemy_creature)
					lit_heroes = [Layout.SIDE_ENEMY]
					# Only skull the creature the arrow is on, plus our own
					# side when a melee trade would kill it back.
					var aim := game.get_global_mouse_position()
					var victim := game._enemy_creature_at(aim)
					if victim != null:
						var trade := attack_lethal(focus, victim)
						lethal.append_array(trade["victims"])
						lethal_heroes.append_array(trade["heroes"])
					elif Layout.hero_rect(Layout.SIDE_ENEMY).has_point(aim):
						if game._hero_hp(Layout.SIDE_ENEMY) <= focus.atk:
							lethal_heroes.append(Layout.SIDE_ENEMY)
			elif focus != null and focus.def.cost <= game.player_energy:
				if focus.def.is_creature():
					if game._side_has_space(Layout.SIDE_PLAYER):
						lit_lanes.append(Layout.SIDE_PLAYER)
				elif focus.def.is_relic():
					lit_slots = ["weapon%d" % Layout.SIDE_PLAYER]
					lit_heroes = [Layout.SIDE_PLAYER]
				elif focus.def.is_environment():
					lit_slots = ["env%d" % Layout.SIDE_PLAYER]
					lit_heroes = [Layout.SIDE_PLAYER]
				elif focus.def.needs_creature_target():
					for lane in game.lanes:
						for c in lane:
							if c and game._valid_target(focus, c):
								lit_creatures.append(c)
					# Only skull the creature the arrow is on.
					if focus.def.effect == "damage":
						var spell_target := game._creature_at(game.get_global_mouse_position())
						if spell_target != null and game._valid_target(focus, spell_target) \
								and spell_target.hp <= focus.def.value:
							lethal.append(spell_target)
				else:
					for side in [Layout.SIDE_ENEMY, Layout.SIDE_PLAYER]:
						lit_lanes.append(side)
					if focus.def.effect == "aoe":
						var enemy_side := game._other(focus.side)
						for lane in game.lanes:
							var ec = lane[enemy_side]
							if ec and ec.hp <= focus.def.value:
								lethal.append(ec)
	game.board.set_highlights(lit_lanes, lit_creatures, lit_heroes, lit_slots)
	_set_creature_targets(lit_creatures)
	_set_lethal_targets(lethal, lethal_heroes)
	# Lit highlights breathe (pulse), so keep the board repainting while any
	# of them are showing.
	if not lit_lanes.is_empty() or not lit_creatures.is_empty() \
			or not lit_heroes.is_empty() or not lit_slots.is_empty():
		game.board.queue_redraw()


## The cards and hero sides that die when `focus` (a board creature or an
## equipped relic) attacks `victim`: the victim itself, plus the attacker or
## its hero when a melee trade kills it back. Ranged attackers never trade.
func attack_lethal(focus: Card, victim: Card) -> Dictionary:
	var victims: Array = []
	var heroes: Array = []
	if victim != null:
		if victim.hp <= focus.atk:
			victims.append(victim)
		if focus.zone == "board" and not focus.def.ranged() \
				and not victim.def.ranged() and focus.hp <= victim.atk:
			victims.append(focus)
		elif focus.zone == "weapon" and not victim.def.ranged() \
				and game._hero_hp(Layout.SIDE_PLAYER) <= victim.atk:
			heroes.append(Layout.SIDE_PLAYER)
	return {"victims": victims, "heroes": heroes}


## Flag the cards (and hero sides) the pending action would kill outright so
## they draw a skull; everything else clears its marker.
func _set_lethal_targets(lethal: Array, lethal_heroes: Array) -> void:
	for lane in game.lanes:
		for c in lane:
			if c == null:
				continue
			var wanted: bool = lethal.has(c)
			if c.lethal_target != wanted:
				c.lethal_target = wanted
				c.queue_redraw()
	if game.board.lethal_heroes != lethal_heroes:
		game.board.lethal_heroes = lethal_heroes
		game.board.queue_redraw()


func _set_creature_targets(list: Array) -> void:
	for lane in game.lanes:
		for c in lane:
			if c == null:
				continue
			var wanted: bool = list.has(c)
			if c.targetable != wanted:
				c.targetable = wanted
				c.queue_redraw()
