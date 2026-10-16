@tool
class_name DeckDef
extends Resource

## A deck list: card ids, in any order (duplicates allowed).
## Edit with the Inspector, or any text editor.

@export var display_name: String = ""
## Id of this side's hero power (res://data/hero_powers/<id>.tres).
@export var hero_power: String = ""
@export var cards: Array[String] = []
