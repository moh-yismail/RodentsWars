class_name CardLibrary
extends RefCounted

## Loads card definitions from res://data/cards/**/*.tres (grouped into
## subfolders by kind: creatures/, spells/, relics/, environments/) and deck
## lists from res://data/decks/*.tres. Add or edit cards by creating/
## duplicating a .tres file — no code changes needed.

const CARDS_DIR := "res://data/cards"
const DECKS_DIR := "res://data/decks"
const HERO_POWERS_DIR := "res://data/hero_powers"

static var _defs: Dictionary = {}
static var _decks: Dictionary = {}
static var _powers: Dictionary = {}
static var _icons: Dictionary = {}
static var _back: Texture2D = null


static func defs() -> Dictionary:
	if _defs.is_empty():
		_load_dir(CARDS_DIR, _defs)
	if _defs.is_empty():
		push_error("CardLibrary: no cards found in %s" % CARDS_DIR)
	return _defs


static func get_def(id: String) -> CardDef:
	return defs().get(id)


static func card_ids() -> Array:
	var ids: Array = defs().keys()
	ids.sort()
	return ids


static func player_deck() -> Array:
	return deck("player")


static func enemy_deck() -> Array:
	return deck("enemy")


static func deck_def(id: String) -> DeckDef:
	if _decks.is_empty():
		_load_dir(DECKS_DIR, _decks)
	return _decks.get(id)


static func deck(id: String) -> Array:
	var found := deck_def(id)
	if found == null:
		push_error("CardLibrary: deck '%s' not found in %s" % [id, DECKS_DIR])
		return []
	var out: Array = []
	for card_id in found.cards:
		out.append(card_id)
	return out


static func hero_powers() -> Dictionary:
	if _powers.is_empty():
		_load_dir(HERO_POWERS_DIR, _powers)
	return _powers


static func get_hero_power(id: String) -> HeroPowerDef:
	return hero_powers().get(id)


## The hero power a side gets, read from its deck's `hero_power` id.
static func side_hero_power(side: int) -> HeroPowerDef:
	var deck_id := "player" if side == Layout.SIDE_PLAYER else "enemy"
	var found := deck_def(deck_id)
	if found == null or found.hero_power == "":
		return null
	return get_hero_power(found.hero_power)


## HUD icon lookup: res://assets/cards/ui/<name>.svg with
## res://assets/cards/hero/<name>.svg as the portrait fallback.
static func icon(icon_name: String) -> Texture2D:
	if not _icons.has(icon_name):
		var path := "res://assets/cards/ui/%s.svg" % icon_name
		if not ResourceLoader.exists(path):
			path = "res://assets/cards/hero/%s.svg" % icon_name
		_icons[icon_name] = load(path) if ResourceLoader.exists(path) else null
	return _icons[icon_name]


## Overlay drawn on top of a card: res://assets/cards/addons/<name>.svg
## (subtype badges now; status icons like burn/poison/freeze later).
static func addon_icon(icon_name: String) -> Texture2D:
	if not _icons.has("addon:" + icon_name):
		var path := "res://assets/cards/addons/%s.svg" % icon_name
		_icons["addon:" + icon_name] = load(path) if ResourceLoader.exists(path) else null
	var tex: Texture2D = _icons["addon:" + icon_name]
	return tex if tex else icon(icon_name)


static func card_back() -> Texture2D:
	if _back == null:
		_back = load("res://assets/cards/cardback/card_back.png")
	return _back


static func _load_dir(dir_path: String, into: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_error("CardLibrary: cannot open %s" % dir_path)
		return
	for file_name in dir.get_files():
		if not file_name.ends_with(".tres") or file_name.ends_with(".import"):
			continue
		var res: Resource = load("%s/%s" % [dir_path, file_name])
		if res == null:
			push_error("CardLibrary: failed to load %s/%s" % [dir_path, file_name])
			continue
		var key := ""
		if res is CardDef and (res as CardDef).id != "":
			key = (res as CardDef).id
		elif res is HeroPowerDef and (res as HeroPowerDef).id != "":
			key = (res as HeroPowerDef).id
		elif res is DeckDef and (res as DeckDef).display_name != "":
			key = file_name.get_basename()
		else:
			key = file_name.get_basename()
		into[key] = res
	for sub_dir in dir.get_directories():
		if sub_dir.begins_with("."):
			continue
		_load_dir("%s/%s" % [dir_path, sub_dir], into)
