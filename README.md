# Rodents Wars

A lane-based collectible-card duel vs an AI opponent, built in Godot 4 with nothing but
code: the cards, board, hero panels and effects are all drawn at runtime (`_draw`), with
only icons, card backs, table texture and sounds loaded from assets — every
card owns a folder in `assets/cards/` with its icon and its six sounds.

## Run it

Open the project in Godot 4.7+ (`project.godot`) and press **F5**, or:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path /Users/mohmoh/proj/RodentsWars
```

Command-line checks:

```sh
# AI vs AI smoke test, quits when a winner exists (prints SIM_RESULT, exit 0)
Godot --headless --path . -- --simulate

# Rule test: subtypes, relic combat, field aura (prints COMBAT_PASS, exit 0/1)
Godot --headless --path . -- --combat-test

# Scripted input test: drags a card into a lane, checks highlights,
# presses End Turn, attacks the enemy hero, saves a screenshot, exits 0/1
Godot --path . -- --itest
```

## How to play

- **7 creature slots.** The board holds up to seven creatures per side; there are no
  empty-slot placeholders, the formation is just the cards you have in play.
- **Heroes face off top and bottom.** Both heroes have 30 HP; reduce the enemy to 0 to win.
  Each hero row spans the seven card columns, sitting flush against the lane rows. Hearthstone
  style, a big **arched (tombstone) hero portrait** (hero art, a nameplate ribbon and a
  blood-drop health gem in the lower-right corner) sits centred on the board, the **relic
  slot** to its left and the **hero power** as a circle on its right. The **field slot** is
  pulled out of the row into the left margin, beside the action log, so it reads as closer to
  the history than to the hero.
- **Energy** starts at 1 and grows by 1 per turn, up to 10. Both sides draw from a 26-card deck.
- **Drag a creature** from your hand onto your side of the board (the slots light up green).
  Dropping onto an occupied slot inserts the creature there: the creatures to its right
  shift right to make room, or shift left when the right side is full. A new creature
  can't attack until your next turn.
- **Hand:** your hand rests collapsed at the bottom-right — small, overlapping,
  face-up card edges like the opponent's hand. **Tap a card** to fan the hand open
  (Hearthstone style); the first tap only opens the hand. **Tap again** to stage the
  card: it glows in its own slot and you tap a lane/target to play it. Cards can't be
  played, cast or dragged while the hand is collapsed — the resting cards only open the
  hand. The hand folds back down when you tap anywhere off it, or when your turn ends.
- **Attack manually:** tap a ready (green) creature to light up its targets, then
  click a target, or drag from the creature onto one. Attacks and targeted casts
  show a Hearthstone-style **aiming arrow** that springs from the source and follows
  the cursor — the creature, relic or spell never leaves its slot. Damage is
  simultaneous unless either side is an **archer**.
- **Subtypes.** Every creature is a **warrior** or **archer**, shown by its weapon
  icon (sword or bow — no separate badge on the card):
  - **warrior** — fights in melee: attacks exchange damage both ways.
  - **archer** — fights at range: it never takes retaliation when it attacks,
    and never deals retaliation when it is attacked.
- **Stat icons.** A creature's **health is a blood drop** (green at base, red when damaged,
  blue when buffed above base); its **attack is a sword** for warriors and a **bow** for
  archers (relics use the sword). Both weapons carry a gem in the middle — blue when buffed,
  red when nerfed. The hero's health is shown the same way, as a drop. A card's **cost**
  is a **coin stack** showing the cost as a bold rounded numeral (dark slate `#354550`
  with a light border), and the player's **energy** HUD above its `n/max` readout uses
  the same coin-stack art.
- **Relics** (equip): drag a relic onto the board (or your hero) to equip it — it then
  snaps into your relic socket. Your hero then attacks by
  tapping the equipped relic and clicking a target (the aiming arrow springs from the
  relic) — your hero deals the relic's attack, takes the defender's
  attack back, and the relic loses 1 durability per strike. One attack per turn.
- **Environments** (field): drag a field card onto the board — it snaps into your field
  socket. It stays in play and
  buffs your creatures (`+N attack`) — including ones played later. Only one field card
  per side; playing a new one replaces the old one.
- **Hero powers (2 energy, once per turn).** Like cards, each power is a data file
  (`data/hero_powers/<id>.tres`, referenced by its deck's `hero_power` id). The player's is
  **Fireball** — click it, then
  click any target (creature or hero) to deal 1 damage. The Rat Legion's is **Mend** — it
  heals a wounded ally (creature or hero) by 2, never above its maximum. Click away or press
  Esc to cancel.
- **Spells** resolve immediately on the highlighted target.
- **End Turn** passes to the Rat Legion, which plays, attacks, equips and uses its hero power.
- **Play reveal:** the creature just played (by either side) pops up full size over the
  middle of the board — Hearthstone style — holds for a beat, then fades away. Clicking
  anywhere off the popup dismisses it immediately.
- **Board look:** a creature in a lane drops the card frame — art, type badge and
  hp/atk only. Hover it and the whole card pops back in place (bigger, lifted),
  name, cost and rules text included.
- **History log** (whole left column): a standalone `scripts/history.gd` component showing
  **one action per line** — the acting card's art with a swords badge (attack), red X
  (death) or Fireball/Mend chip (hero power), separated by subtle "— Turn N —" dividers. Every
  creature row carries its **health and attack state** on the right (attack rows show
  attacker `→` target). A kill folds into a **single row** — no duplicate death line —
   and the killed creature's thumbnail gets a red X. Hover (or hold) a line to open a
   detail dialog: the full text summary plus the actor card, an arrow to whatever it
    affected, damage badges, and hp/atk state lines under both thumbnails. Clicking
    anywhere off the rail and its popup closes it. The two draw
    decks sit unlabeled at the right edge — enemy top-right, player bottom-right — as
    stacked card backs, one edge per remaining card.
- Hand size caps at 8 (overdraw burns the card); an empty deck deals 1 damage per draw.

Victory/defeat shows a Play Again overlay. Every card has its own six sounds
(play, deploy, attack, hit, death, spell) referenced from its `.tres` file, so
playing, entering the battlefield, fighting, dying and spell casts all sound
card-specific; hero-power and hero-damage use shared sounds. `--simulate` is
silent.

## Project layout

```
project.godot          main scene + 1280x720 canvas_items stretch
scenes/main.tscn       root Control wired to scripts/game.gd
scripts/game.gd        game state, geometry/primitives, QA mode entry points, facades
scripts/turns.gd       turn loop: setup, player/enemy turns, AI autoplay
scripts/card_play.gd   playing cards: relics, environments, creatures, spells, draw/reveal
scripts/player_input.gd _input/_unhandled_input, tap staging, drop resolution, hand fan
scripts/highlights.gd  per-frame hover, lit lanes/targets, lethal markers, aim arrow
scripts/combat.gd      attack resolution (creature vs creature/hero, relic strikes)
scripts/abilities.gd   hero-power activation, targeting, damage/heal effects
scripts/game_tests.gd  development-only QA harness (combat + input tests)
scripts/card.gd        Card visual: frame, art, subtype badge, minimal board look, hover, drag/drop
scripts/board.gd       table, lanes, hero rows (relic/portrait/field/power), piles, highlights
scripts/ai.gd          OpponentAI (parameterised by side, so the same brain plays both)
scripts/hud.gd         End Turn button, hero power button, hint line, result overlay
scripts/card_def.gd    CardDef resource (kind + subtype + effect)
scripts/hero_power_def.gd HeroPowerDef resource (damage/heal, cost, value, icon)
scripts/card_library.gd scans data/ at runtime and builds the decks + hero powers
scripts/deck_def.gd    DeckDef resource (card ids + `hero_power` id)
scripts/sfx.gd         one-shot sound playback
scripts/layout.gd      all layout constants
data/cards/creatures/   creature .tres files (one file per card)
data/cards/spells/      spell .tres files
data/cards/relics/      relic (weapon) .tres files
data/cards/environments/ field (aura) .tres files
                         add a card by adding a file — subfolders are scanned
data/hero_powers/       hero-power .tres files (one per power)
                         a deck picks its power by id in data/decks/*.tres
                         recursively
tools/generate_card_sfx.py  regenerates every card's six sounds from its id
data/decks/*.tres      the two decks (lists of card ids)
assets/cards/<kind>/    per card (same grouping as data/cards/):
  <id>/icon.svg + play/deploy/attack/hit/death/spell.wav
assets/cards/hero/      hero portraits (mouse, rat) + hero sounds
assets/cards/ui/        HUD icons (coins (cost coin), resource_coin (energy HUD coin), blood_drop health icon, sword/bow attack icons)
assets/cards/addons/    icons overlaid on cards: subtype badges now,
                        status icons (burn/poisoned/freeze) when states land
assets/cards/sfx/       generic card fallback sounds
assets/cards/cardback/  card backs
assets/textures/       table texture
assets/licenses/       license texts
```

QA modes: `--simulate` (AI vs AI), `--combat-test` (rules assertions), `--itest`
(scripted mouse input + screenshot).

## Credits and licenses

- **Card icons** — one copy per card in `assets/cards/<id>/icon.svg` —
  [game-icons.net](https://game-icons.net), various authors (Lorc,
  Delapouite, John Colburn, Felbrigg, John Redman, Carl Olsen, Sbed, PriorBlue,
  Willdabeast, Viscious Speed, Lord Berandas, Irongamer, HeavenlyDog, Lucas, Faithtoken,
  Skoll), **CC BY 3.0**. Full list: `assets/licenses/game-icons-license.txt`.
  Icons are tinted at draw time to match card colours.
- **Card backs** (`assets/cards/cardback/back_blue.png`, `back_red.png`) — Card Pack by Andrew
  Tidey (Sylly), **CC0**: `assets/licenses/sylly-cards.txt`.
- **Table texture** (`assets/textures/wood.png`) — "Wood01" seamless wood texture by
  GGBotNet, OpenGameArt, **CC0**.
- **Sounds** (`assets/cards/<id>/*.wav`, `assets/cards/*.wav`) — synthesised for this
  project by `tools/generate_card_sfx.py`, free to use.
- **Kenney Playing Cards Pack** — **CC0**, downloaded as a style reference (no Kenney art
  ships in this project): `assets/licenses/kenney-playing-cards.txt`.

Game code in `scripts/` is free to use for any purpose.
