@tool
class_name HeroPowerDef
extends Resource

## A single hero power definition. Edit the .tres files in
## res://data/hero_powers/ with the Inspector: each file is one power.
## Add or edit powers by creating/duplicating a .tres file — no code changes
## needed. A deck references its side's power by id (DeckDef.hero_power).

enum Effect { DAMAGE, HEAL }

@export var id: String = ""
@export var display_name: String = ""
## Damage hits any creature or the foe's hero; heal mends a friendly creature
## or its own hero and never past the target's maximum.
@export_enum("Damage", "Heal") var effect: int = Effect.DAMAGE
@export_range(0, 10) var cost: int = 2
## Damage dealt, or health restored, by one use.
@export var value: int = 1
## Icon drawn in the power circle: assets/cards/ui/<icon>.svg.
@export var icon: String = ""
@export_multiline var text: String = ""


func is_damage() -> bool:
	return effect == Effect.DAMAGE


func is_heal() -> bool:
	return effect == Effect.HEAL
