class_name Layout
extends Object

## All screen geometry lives here. Heroes sit top/bottom centre (Hearthstone
## style), seven slots run down the middle, the hand is a horizontal fan
## at the bottom (Hearthstone style).

const VIEW := Vector2(1280.0, 720.0)
const CARD_SIZE := Vector2(118.0, 168.0)
const PILE_SIZE := Vector2(70.0, 98.0)

const LANE_COUNT := 7
## Seven slots form a Hearthstone-style field centred on the screen (x266-1014,
## symmetric 266px margins) so the creatures sit in the middle of the board.
const LANE_X := [266.0, 371.0, 476.0, 581.0, 686.0, 791.0, 896.0]
const LANE_SPACING := 105.0
## The line the occupied formation re-balances around: odd counts put the
## middle card here, even counts centre the gap between the two middle cards.
const BOARD_CENTER_X := 640.0
const ENEMY_LANE_Y := 168.0
const PLAYER_LANE_Y := 356.0

## Board creatures are drawn smaller than hand cards so a full seven-card
## formation stays legible. Base positions stay on the full CARD_SIZE grid;
## scaling is about each card's centre.
const BOARD_SCALE := 0.72

## Hero rows span the seven card columns (x266-1014) and sit flush against the
## lane rows, so the hero band lines up with the card grid. Hearthstone-style,
## the big framed portrait sits centred on the board with the field socket at
## the outer-left edge, the relic socket to its left and the hero power as a
## circle to its right.
const ENEMY_HERO_POS := Vector2(266.0, 0.0)
const PLAYER_HERO_POS := Vector2(266.0, 524.0)
const ENEMY_HERO_SIZE := Vector2(748.0, 168.0)
const PLAYER_HERO_SIZE := Vector2(748.0, 168.0)

## Framed hero portrait, centred between the card columns. Narrow and tall so
## the straight sides dominate and the pointed head sits high.
const PORTRAIT_SIZE := Vector2(168.0, 168.0)
const PORTRAIT_CENTER_X := 640.0
## Relic socket tucked against the portrait's left edge; the relic card draws
## inside it.
const WEAPON_SIZE := Vector2(72.0, 72.0)
const WEAPON_CENTER_X := 510.0
## Field socket: pulled out of the hero row to the left, into the margin beside
## the history rail, so it sits closer to the action log than to the hero.
const ENV_SIZE := Vector2(84.0, 92.0)
const ENV_CENTER_X := 140.0
## Hero power: a circle hugging the portrait's right edge.
const ABILITY_DIAMETER := 92.0
const ABILITY_CENTER_X := 780.0

## Draw decks hug the right edge, pulled in toward the middle so the End Turn
## button (y300-356) sits exactly centred between them with an equal gap above
## and below. Discards are not shown.
const PILE_GAP := 56.0
const ENEMY_DECK_POS := Vector2(1194.0, 146.0)
const PLAYER_DECK_POS := Vector2(1194.0, 412.0)
## Each deck is a stack of card backs; each lower card peeks out to the left
## by this many pixels so the pile reads as a row of card edges (|||||).
const PILE_EDGE := 3.0
const PILE_MAX_LAYERS := 8

## Enemy hand: a row of card backs along the top edge, right-aligned. Drawn by
## the board; the rect is also hit-tested to reveal the hidden card count.
const ENEMY_HAND_CARD := Vector2(70.0, 100.0)
const ENEMY_HAND_SPACING := 28.0
const ENEMY_HAND_RIGHT := 1264.0
const ENEMY_HAND_Y := 6.0

## The hand is a horizontal fan at the bottom (Hearthstone style), face-up.
## It rests collapsed, looking like the enemy hand (small, overlapping, face
## up); tapping a card opens it into the fan below.
const HAND_Y := 552.0
const HAND_CENTER_X := 640.0
const HAND_SPAN := 620.0
const HAND_MAX_SPACING := 86.0

## Resting (collapsed) hand: cards shrink to this scale and overlap at the
## bottom-right, like the opponent's hand. Spacing exceeds half the visible
## card width so every card's centre stays clear of its neighbour and remains
## clickable.
const HAND_COLLAPSED_SCALE := 0.6
const HAND_COLLAPSED_SPACING := 40.0
const HAND_COLLAPSED_TOP := 606.0
const HAND_COLLAPSED_RIGHT := 1264.0

## End Turn and the energy meter are pushed to the right so the board can use
## the full width; the button's right edge lines up with the draw piles.
const END_TURN_RECT := Rect2(1104.0, 300.0, 160.0, 56.0)
const ENERGY_POS := Vector2(1120.0, 420.0)
## Banner sits in the enemy hero row's empty left margin, clear of the relic
## slot (x210) and above the enemy lane cards.
const BANNER_POS := Vector2(20.0, 26.0)
const BANNER_MAX_WIDTH := 220.0
## Hint moved to the bottom-left, clear of the board and the fanned hand.
const HINT_POS := Vector2(12.0, 560.0)
const HINT_SIZE := Vector2(230.0, 120.0)

## Left toolbar column, narrower than before to give the board more room.
const INFO_PANEL := Rect2(8.0, 8.0, 224.0, 150.0)
## The action log is a narrow rail sized to one action image (THUMB + padding),
## running down the left edge below the info/hint zone.
const HISTORY_PANEL := Rect2(8.0, 166.0, 42.0, 382.0)

## Each side's hero power lives in data (res://data/hero_powers/) and is read
## with CardLibrary.side_hero_power(side); only its geometry is here.

const SIDE_PLAYER := 0
const SIDE_ENEMY := 1


static func lane_rect(side: int, index: int) -> Rect2:
	return Rect2(LANE_X[index], ENEMY_LANE_Y if side == SIDE_ENEMY else PLAYER_LANE_Y,
			CARD_SIZE.x, CARD_SIZE.y)


## The on-screen rect a board card actually occupies (its scaled footprint,
## centred on the slot), used for slot highlights and hit-testing.
static func lane_visual_rect(side: int, index: int) -> Rect2:
	var visual := CARD_SIZE * BOARD_SCALE
	return Rect2(lane_rect(side, index).get_center() - visual * 0.5, visual)


static func hero_rect(side: int) -> Rect2:
	if side == SIDE_ENEMY:
		return Rect2(ENEMY_HERO_POS, ENEMY_HERO_SIZE)
	return Rect2(PLAYER_HERO_POS, PLAYER_HERO_SIZE)


static func weapon_rect(side: int) -> Rect2:
	var band := hero_rect(side)
	return Rect2(Vector2(WEAPON_CENTER_X - WEAPON_SIZE.x * 0.5,
			band.position.y + (band.size.y - WEAPON_SIZE.y) * 0.5), WEAPON_SIZE)


static func portrait_rect(side: int) -> Rect2:
	var band := hero_rect(side)
	return Rect2(Vector2(PORTRAIT_CENTER_X - PORTRAIT_SIZE.x * 0.5,
			band.position.y + (band.size.y - PORTRAIT_SIZE.y) * 0.5), PORTRAIT_SIZE)


static func env_rect(side: int) -> Rect2:
	var center_y: float = side_zone(side).get_center().y
	return Rect2(Vector2(ENV_CENTER_X - ENV_SIZE.x * 0.5, center_y - ENV_SIZE.y * 0.5), ENV_SIZE)


static func ability_rect(side: int) -> Rect2:
	var band := hero_rect(side)
	var d := ABILITY_DIAMETER
	return Rect2(Vector2(ABILITY_CENTER_X - d * 0.5,
			band.position.y + (band.size.y - d) * 0.5), Vector2(d, d))


static func board_region() -> Rect2:
	return Rect2(260.0, 100.0, 760.0, 366.0)


## The whole play band for one side: all seven lanes wide, the lane row tall.
## Used for the Hearthstone-style side-edge glow shown while placing a card.
static func side_zone(side: int) -> Rect2:
	var x1: float = LANE_X[LANE_X.size() - 1] + CARD_SIZE.x
	var y := ENEMY_LANE_Y if side == SIDE_ENEMY else PLAYER_LANE_Y
	return Rect2(LANE_X[0], y, x1 - LANE_X[0], CARD_SIZE.y)


## Bounding rect of a stacked deck: the card face at `at` plus the left edges
## of the cards stacked behind it.
static func pile_rect(at: Vector2, count: int) -> Rect2:
	var layers := clampi(count, 1, PILE_MAX_LAYERS)
	var extra := PILE_EDGE * float(layers - 1)
	return Rect2(at - Vector2(extra, 0.0), PILE_SIZE + Vector2(extra, 0.0))


## Bounding rect of the enemy hand's row of card backs (empty when no cards).
static func enemy_hand_rect(count: int) -> Rect2:
	if count <= 0:
		return Rect2()
	var total := ENEMY_HAND_SPACING * float(count - 1) + ENEMY_HAND_CARD.x
	return Rect2(Vector2(ENEMY_HAND_RIGHT - total, ENEMY_HAND_Y),
			Vector2(total, ENEMY_HAND_CARD.y))


static func hand_slot(index: int, count: int) -> Vector2:
	if count <= 1:
		return Vector2(HAND_CENTER_X - CARD_SIZE.x * 0.5, HAND_Y)
	var spacing: float = HAND_SPAN / float(count - 1)
	spacing = minf(spacing, HAND_MAX_SPACING)
	var span: float = spacing * float(count - 1)
	var left: float = HAND_CENTER_X - span * 0.5 - CARD_SIZE.x * 0.5
	return Vector2(left + spacing * float(index), HAND_Y)


## Resting hand slot: the card node's top-left with the card drawn at
## HAND_COLLAPSED_SCALE, right-aligned to HAND_COLLAPSED_RIGHT and overlapped
## by its neighbours. Still returns the node top-left (scaling is about the
## pivot).
static func hand_slot_collapsed(index: int, count: int) -> Vector2:
	var visual := CARD_SIZE * HAND_COLLAPSED_SCALE
	var span: float = HAND_COLLAPSED_SPACING * float(maxi(count - 1, 0))
	var left: float = HAND_COLLAPSED_RIGHT - span - visual.x
	var center := Vector2(left + visual.x * 0.5 + HAND_COLLAPSED_SPACING * float(index),
			HAND_COLLAPSED_TOP + visual.y * 0.5)
	return center - CARD_SIZE * 0.5


## Bounding rect of the resting hand when it holds `count` cards.
static func collapsed_hand_rect(count: int) -> Rect2:
	var visual := CARD_SIZE * HAND_COLLAPSED_SCALE
	var span: float = HAND_COLLAPSED_SPACING * float(maxi(count - 1, 0))
	var width: float = span + visual.x
	return Rect2(HAND_COLLAPSED_RIGHT - width, HAND_COLLAPSED_TOP, width, visual.y)
