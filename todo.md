# todo

- [X] fix creature attack:
  * [X] fix the target by make pointer arrow
  * [X] when we release it the creature card move or for archer create projectile to attach and collide and hit
  * [X] add effect when creature collide with target this affect will be change based on the effect when user make damage 
- [] at deck hover show how many cards still
- [X] show hero health as creature heath not /30 just number and color based on health percentage from green to red and if above make it blue and if he has relic or he has attack show his attack
- [X] make hero in center and bigger (rounded-triangle portrait crest, smaller hero power and relic)
- [X] move the environment/field slot out of the hero row into the left margin, beside the history rail
- [X] add effect for creature, when they get played/die/endgame/start game/ spell casted/ other creature affect as play/die/....
- [X] when we target creature that will be get killed even the attacker or defender show skull at the creature who will die, even spell target or any target
- [X] add draw animation
- [X] show health as a blood drop (hero and creatures)
- [X] show attack as a sword (warrior) and a bow (archer), each with a buff/nerf gem
- [X] restyle the hero portrait as a Hearthstone arch (tombstone) frame, replacing the triangle crest
- [X] show card cost as a coin stack with the cost number in the middle
- [X] render card cost in a bold rounded font, `#354550` with a light border
- [X] use the coin-stack art for the player energy HUD image above the `n/max` readout
- [X] archers neither take nor deal retaliation damage (both when attacking and when attacked)
- [X] remove the warrior/archer word badge and the subtype symbol between health and attack from creature cards
- [X] play relic and environment cards by dropping them on the board (like spells and creatures), not only on the hero row
- [X] player hero power is Fireball (`fire-ball.svg`, 1 damage); enemy hero power is Mend (`Heart-Cross.svg`, heals without exceeding max HP)
- [X] hero powers are data-driven (`data/hero_powers/*.tres`, HeroPowerDef), referenced by each deck's `hero_power` id — no hard-coded power values
- [X] split `scripts/game.gd` QA harness into `scripts/game_tests.gd`
- [X] split combat rules into `scripts/combat.gd` and hero powers into `scripts/abilities.gd`
- [X] split the remaining `scripts/game.gd` into `scripts/card_play.gd`, `scripts/player_input.gd`, `scripts/highlights.gd` and `scripts/turns.gd` (facades kept on Game)
- [ ] add taunt and shielded creature
- [ ] fix the hero area
**** main menue
- [ ] add main menu that have for now play, decks, settings
- [ ] start with deck scenes where user can create decks and remove and add/remove from them and choose the main deck to paly with