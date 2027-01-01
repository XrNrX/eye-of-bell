# Combat design

The combat rules, including critical hits and critical fails, live on one page, so there is a single copy to keep up to date:

https://claude.ai/artifact/BGAw8C4bkJfdBrSScE49yY

See the "Critical hits and fails" and "Hits from behind and the sides" sections. The maths is in `scripts/combat_rules.gd`, the tunable feedback in `data/combat_feel.tres` and the lines in `data/banter.json`.

## Equipment rules

- **Mages can't wear armour, only robes. This is intentional.** It is set per item with `ItemDef.cant_use` (a list of class ids): Leather Armour lists "mage", so any armour added later must list it too unless it is cloth made for casters. **The Wool Robes** (`data/items/threadbare_robes.tres`, found in room 5 on floor 1: +1 defence, a light armour against the leather's +3) list "fighter" and "thief" instead, so the Mage and the Cleric may wear them and the fighters may not. The inventory slots and portrait-click equipping both refuse with "The mage can't wear that." (and likewise for the fighter and the robes.)
- **Armour, light to heavy** (first-try numbers; see "Where the gear lies"). Being slower (`ItemDef.wait_more`, `Party.burden`) makes every wait of the wearer longer: blows, shots, throws and spells.

| Armour | Defence | Who | |
|---|---|---|---|
| Wool Robes | +1 | Mage, Necromancer, Cleric, Druid | |
| Warded Robes | +2 | the same | Mana comes back a tenth faster |
| Leather Armour | +3 | all but the Mage, Necromancer and Monk | |
| Studded Leather | +4 | the same | |
| Chainmail | +5 | Fighter, Barbarian, Paladin, Cleric | Acts 5% slower |
| Plate Armour | +6 | Fighter, Paladin | Acts 15% slower |

- **Shared weapons** (gear plan step 5; first-try numbers). A two-handed weapon needs the other hand empty (no shield, torch or quiver) and either hand's button swings it.

| Weapon | Damage | Who | |
|---|---|---|---|
| Spear | 3-8 | all but the Mage, Necromancer and Monk | Strikes from the middle row too |
| Greatsword | 7-14, +1 attack | Fighter, Barbarian, Paladin, Spellsword | Two hands, 15% slower |
| Great Axe | 6-13 | Fighter, Barbarian | Two hands, 20% slower; half of each blow hits a monster beside the one struck |
| Rapier | 3-7, +2 attack | Fighter, Thief, Ranger, Bard, Spellsword | A finesse weapon, +4% crit |
| Throwing Axe | 2-6, thrown 3-8 | Fighter, Barbarian, Paladin, Thief, Ranger | Stacks to 3 |
| Crossbow | shot 7-14, +2 attack | Fighter, Paladin, Cleric, Thief, Ranger, Bard, Spellsword | Bolts from the pack; 50% slower |
| Quarterstaff | 2-6 | Mage, Druid, Necromancer | Strikes from the middle row too |

- **Shields** are held in a hand: the Buckler +1 (Thief, Ranger, Bard), the Shield +2 (Fighter, Paladin) and the Tower Shield +3 (the same two; everything they do takes 10% longer, on top of any plate).
- **Where the gear lies** (gear plan step 6). Floor 1 and the Demo Level have the shared arms, armour and helmets lying in the open; Plate Armour and the Great Axe are on the Demo Level only. Some tiles depend on the party (`"suits"` on a level's `ITEMS` entry, `Party.suited_gear`), so nobody finds a big weapon no one can lift. Each level also keeps **one class item for each of the four heroes**: on floor 1 behind the cracked wall (front), the thick corrupted wall (healer), the locked closet (sneak) and the back of the cave (caster); on the Demo Level in the four locked vault rooms.
- **Worn gear.** Besides armour and head a hero has legs, feet, gloves, cloak, neck and two rings. **Only leggings are armour** (a point of defence is 5% off every monster's hit chance); the rest give one small thing each, taken from the perks' own effects. A ring goes on the first bare finger, else in the first ring's place; two of the same ring count once. The classes that refuse armour (Monk, Mage, Necromancer) may wear all but the leggings; a Druid's shape puts nothing on. Two for each place. Ten lie on floor 1 and thirteen on the Demo Level, the better ones further in; Chain Leggings turn into leather ones, and Iron Gauntlets into nothing, for a party with nobody to wear them. The Hobnailed Boots are in the test room only, since nothing on either level drags the party yet:

  | Item | Place | Gives |
  |---|---|---|
  | Leather Leggings | legs | +1 defence (not Monk, Mage, Necromancer) |
  | Chain Leggings | legs | +2 defence, its wearer 5% slower (Fighter, Barbarian, Paladin, Cleric) |
  | Leather Boots | feet | a web holds the party half as long (best of the living, never added up) |
  | Hobnailed Boots | feet | no tentacle drags the party while their wearer lives |
  | Leather Gloves | hands | +5% to hit with throws and shots |
  | Iron Gauntlets | hands | a landed blow has a 10% chance to halve the next wait (as Chain Leggings) |
  | Travel Cloak | back | fire, acid and gas hurt half as much, at least 1 (never more than 75% off) |
  | Rat Fur Cloak | back | no sickness from food or bites |
  | Tooth Necklace | neck | food works a quarter faster |
  | Quartz Pendant | neck | spells hurt a tenth more |
  | Iron Ring | ring | one blow in twenty misses |
  | Moonstone Ring | ring | mana back 15% faster |
  | Bone Ring | ring | +15% damage to the undead |
  | Copper Ring | ring | the wearer's healing 15% stronger |

- **The backpack** holds 24 things; the Monk's 8.
- **The head** (its own slot): Leather Cap +1 (whoever may wear leather), Iron Helm +2 (Fighter, Barbarian, Paladin) and the Hood, +0, for anyone, the Monk too: fighting in the dark costs its wearer 5 points of aim, not 10 (`dark_aim`).
- Shift-click on armour on the floor leaves alone anyone who wears a class item (Bearskin, Shadow Cloak) or Warded Robes.
- **Only a caster holds a spellbook or holy symbol.** A FOCUS goes in a hand only if its `magic` matches the hero's `CharacterDef.magic` (the spellbook the Mage, the holy symbol the Cleric; `Party.can_equip`). The Fighter and the Thief can carry one in a backpack but not hold it: "Brannoc can't make use of the spellbook." The inventory hands, the party panel's hands and the loot pop-up ("can't use") all follow it.
- Armour or a weapon on the cursor, clicked onto a portrait, equips it (armour slot, or the main hand). Shift-click on floor armour equips it on the hero who gains the most defence.

## Monster pacing: the step-back dance

The aim is the Eye of the Beholder dance: step back or sidestep and get a free swing or a breather, instead of monsters closing the gap at once and surrounding the party. Code: `scripts/monster_behaviours/walker.gd` ("Moving" and `_fight`). Numbers: each monster's `MonsterDef` ("Movement and pacing" group in `data/monsters/*.tres`) and the shared `data/monster_ai.tres`. Tune by feel in the test room's **Monster pacing** station (T to teleport; ; (semicolon) spawns a pack, O picks a value, [ and ] lower or raise it on every kind at once, Y resets; the H overlay shows the table; nothing is saved, so copy what feels right into the `.tres` files).

**What was wrong (2026-11-13):** monsters stepped every 0.8 s (slimes 1.0 to 1.14 s) on a free-running timer at a random phase, so after the party stepped back the next move came 0 to 0.8 s later, about 0.4 s on average, with no reaction beat. Adjacency counted from the *start* of their 0.3 s step, so the wind-up was already running while they slid in (the guard began its swing 0.18 s after it arrived). Chasing was greedy per axis: a monster blocked by another sidestepped onto the diagonal and then into the tile beside the party, so every extra monster took another side.

| | Step interval | Reaction delay | Arrival recovery | Wind-up | Flank after |
|---|---|---|---|---|---|
| Party (for comparison) | 0.2 s a tile | | | | |
| Skeleton | 1.2 s | 0.5 s | 0.5 s | 0.5 × 2.0 s = 1.0 s | 3.0 s |
| Skeleton guard | 1.1 s | 0.4 s | 0.5 s | 0.5 × 1.8 s = 0.9 s | 2.5 s |
| Slime | 1.6 s | 0.6 s | 0.6 s | 0.5 × 2.5 s = 1.25 s | 3.5 s |
| Acid slime | 1.5 s | 0.6 s | 0.6 s | 0.5 × 2.2 s = 1.1 s | 3.5 s |
| Plague rat | 0.7 s | 0.3 s | 0.3 s | 0.4 × 1.4 s = 0.56 s | 2.0 s |

Shared (`data/monster_ai.tres`): `max_flankers` 1, `step_seconds` 0.3 (the step animation), `wander_pause` 0.3, `path_radius` 12.

**The rules and why:**
- **Own clock only** (`step_interval`). Nothing the party does resets or speeds up a monster's next move. At 1.1 to 1.6 s against the party's 0.2 s a tile, a party that keeps moving gets away (5 to 8 times faster); a party that stands and fights is caught. No rat exists yet; when it does, give it about 0.7 s so it is the one thing that keeps up.
- **Reaction delay** (`reaction_delay`). When the party steps out of a monster's reach, its next move is pushed to at least this far off (never brought forward). It is the beat that makes a step back pay: the monster is seen to notice, then follow.
- **Arrival recovery** (`arrival_recovery`). A monster that steps up next to the party can't start attacking until this long after its step animation *ends*; then the usual wind-up (`wind_up` × `attack_interval`) runs, with the swing animation leading the blow as before. It can never step and strike in the same moment (smoke test: "a monster can't step and attack in the same tick"). The party walking up to a monster gets only the wind-up: that was the party's choice.
- **The dance, in numbers (skeleton):** step back (0.2 s); 0.5 s later it moves; 0.3 s slide; 0.5 s recovery; 1.0 s wind-up. Its blow comes about 2.3 s after the step back, longer than any hero's swing (1.4 to 1.7 s), so stepping back, swinging as it arrives and stepping back again before it strikes works, and walking away at a steady pace leaves it behind. If that proves too safe, shorten `reaction_delay` or `arrival_recovery` first.
- **Queueing, not surrounding.** Only one monster heads for the party at a time: once a monster stands next to the party, the others may not step onto any other tile beside it; they queue as close as they can behind the ones already there (breadth-first paths, so in a corridor they line up, in a room they wait on the diagonals). Of two equally near free tiles, the one in front of the party wins.
- **Flanking is possible, not automatic.** A monster held back for `flank_after` seconds may take a flank pass (at most `max_flankers`, 1, at once) and go round to any free side of the party; the pass is handed back when it can't find a way, loses sight of the party, or becomes the only monster there. A monster that reaches the party from behind or the side first (the party turned its back, or walked into it) attacks from there: that is the party's doing, and the side rules ("Hits from behind and the sides" on the blueprint page) still punish it.

## Status effects and Hold Monster

**Status effects** (`scripts/status_def.gd`, one `.tres` per status in `data/statuses/`; carried by `scripts/monster.gd`, "Status effects"). A monster can carry timed statuses: `Monster.add_status(def, seconds, source)` (the hero_index who put it on, -1 for nobody; putting it on again keeps the longer time), `remove_status(id)`, `has_status(id)`, `status_left(id)`, `is_helpless()`. Every rule is a field of the `StatusDef`, so a new status is a new `.tres`, not new code:

| Field | What it does | Held |
|---|---|---|
| `stops_moving` | no steps; the move clock pauses | yes |
| `stops_attacking` | no blows or wind-up; the attack clock pauses, a swing in progress is cancelled and starts again from the top when it is free | yes |
| `freezes_animation` | the sprite holds the frame it was showing | yes |
| `move_time_scale`, `attack_time_scale` | slower moves or attacks (2.0 = half speed): `slowed` | 1.0 |
| `damage_per_second` | HP lost per second in whole points, the source hero named as the killer: for "poisoned" later | 0 |
| `helpless` | heroes' blows get their `CharacterDef.helpless_crit` | yes |
| `tint`, `icon` | a faint colour on the sprite; an icon beside the health bar (and the bar stays up while it lasts) | pale blue; a padlock |
| `fx_spell`, `fx_start`, `fx_loop`, `fx_end`, `fx_tint`, `fx_light_*` | flipbooks played once as it starts, looped while it lasts and once as it ends, with a steady light | Hold Monster's runes |
| `resist_message`, `immune_message` | the log lines (how likely it lands and for how long is the tier table's row for its id, below) | "The {monster} shrugs off the spell." |
| `started_event`, `ended_event` | the GameEvents signals | `monster_held(monster, source)`, `monster_released(monster)` |

A monster that dies while held is not "released" (no signal, no shatter). Statuses and their time left are saved with each monster (`statuses` in the save; an older save has none), and loading puts them back quietly: no signal, no binding again.

**Hold Monster** (`data/spells/hold_monster.tres`, the Mage's fourth spell in the spellbook):

| | Value | Why |
|---|---|---|
| Target | the monster in the tile directly in front (`SpellDef.reach` 1) | a close-quarters escape or set-up, not a sniping tool |
| Hold | 5 s (`status_seconds`) | long enough for two or three blows, or to walk out of a corner |
| Mana | 5 of the Mage's 12 | two casts empty him; competes with Fireball (6) and Shield (4) |
| Recast wait | 12 s (`SpellDef.recast_seconds`, per hero; the spell list shows the seconds left) | it can't be chained: at most 5 s held in every 12, so a fight is never frozen |
| Lands | by the monster's tier (see Monster tiers): 90% on fodder (skeletons, slimes), 65% on the skeleton guard, 35% and 15% on tiers 3 and 4, which are held for half the time | tier 1: a spell almost always works; tier 4: a gamble |
| Slimes | held, but for 75% of the time: "The slime quivers against the runes." (`MonsterDef.status_overrides`) | they wobble free |
| Wall monsters | immune | |

- Nothing in front, or a monster it can never affect (a wall monster, or an override with chance 0): refused, costs nothing, like every spell that can't take effect.
- A resisted cast is still a cast: mana, the action cooldown and the recast wait are spent. "Fennick casts Hold Monster. The skeleton shrugs off the spell." The runes form and shatter at once.
- Casting it starts a fight (the fight tracker counts it as a blow).
- **Helpless:** blows on a held monster get the hero's `helpless_crit` on top of their crit chance: Thief +25, Fighter +10, Cleric and Mage +8, capped at 60% (`CombatRules.HELPLESS_CRIT_CAP`; the normal cap is 40). A Thief with a dagger goes from 22% to 47%: the stab in the back. It applies to melee, thrown and fired weapons; spells don't get it.
- **Look** (arcane: cold pale blue, per `docs/art_style.md`): PixelLab VFX flipbooks drawn in greys and tinted blue in the game (`art/spells/hold_monster/`: `bind`, `held`, `shatter`), drawn just in front of the monster towards the camera; a soft steady blue light on it; the sprite frozen and tinted pale blue; a padlock beside its health bar. Placement and size are in the "Status effects on monsters" group of `data/spell_effects.tres`. Reduce flashing dims the light.
- **Banter** (`data/banter.json`): `monster_held` (the Mage, the first time only: "It worked! It actually... ahem. As expected."), `hit_held` (the Thief stabbing a held monster: "Hold still. Good lad."), `status_resisted` and `monster_released`.
- Every status source puts a status on through `Monster.try_status(status, seconds, source)`, which reads the tier table: the spell now, a bear trap or anything else later.
- **Test room:** the "Held monster" station (a skeleton, a skeleton guard and a slime); 9 holds the monster in front without a roll or mana, 0 frees every held monster.

**Slowed** (`data/statuses/slowed.tres`, C.2): steps and blows at half speed. Tier row 100 / 100 / 60 / 30%, tiers 3 and 4 for half the time. The Ranger's Hamstring and the Spellsword's frost use it.

## Class abilities (C.2)

- A class's own abilities are `SpellDef` files listed on it (`CharacterDef.abilities`), cast from the round mark beside the hero's name, which takes the place of the little scroll there (the name still opens the sheet). They need nothing in a hand. The Cleric and Mage keep the holy symbol and the spellbook.
- They follow the spell rules: mana, the hero's one action wait, the recast wait, tiers and resists, nothing spent when it cannot take effect.
- **Uses per rest** (`SpellDef.uses_per_rest`): that many times between camps, shown as "x3" in the list, then "REST". Saved. Making camp gives them back.
- **Refusals:** a class may refuse to use potions or scrolls on themselves (`CharacterDef.refuses`: the Barbarian both; food is fine, and someone else can still heal them), or never hold a weapon (`no_weapons`) or wear armour or a shield (`no_armour`): the Monk, who may hold a torch.
- **Dodge** (`CharacterDef.dodge`, the Monk's 0.15): a blow that would have landed misses that often. Nimble adds to it.

### The flinch rule

When a perk makes a monster flinch (`Monster.flinch`), it does what a torch does to one that fears fire: it loses the blow it was winding up, its next comes later, and it gives a tile if it can. Tiers 1 and 2 only; tiers 3 and 4, bosses and wall monsters stand their ground. The Barbarian's Roar uses it.

## The Barbarian (C.7)

- **Rage** (`CharacterDef.rages`; `Party` "Rage"): a bar from 0 to 100 where a caster's mana bar is, dark blood red. **HP lost fills it by share**: half his full HP fills it, whatever took the HP. **Each kill of his adds 10.** Out of a fight it drains 5 a second.
- **At 100 it catches and burns for 10 seconds**: his melee blows do half as much damage again (worked out after a crit, before fire; not throws or shots), nothing more goes into the bar, and the bar turns gold and shows the time left, with a red ring round his portrait. Then it is empty.
- **The grab:** while he rages no tentacle drags the party (it is still held), and the rage catching breaks a grip at once.
- **Making camp empties it; so does his death.** The bar and a burning rage are saved.
- **He uses no potions or scrolls** on himself. Food, the healer's spells and a Scroll of Resurrection read over him all work.
- Bare hands 2-7; he starts with nothing and may hold any weapon, but no shield and no robes.

| Level | Perk | Rule |
|---|---|---|
| 3 | Blood up | Every fight starts with half a rage bar. |
| 5 | Unstoppable | Rage lasts 15 s. |
| 5 | Wide swing | A raging blow also does half to one monster beside the target. |
| 9 | Thick hide | Every monster's blow does 15% less (rounded, at least 1). |
| 9 | Red feast | Each kill heals a twentieth of full HP. |
| 13 | Bad temper | Everything that fills the bar fills it half as much again. |
| 13 | Roar | When rage catches, monsters on the four tiles beside the party flinch (tiers 1 and 2). |
| 17 | Too angry to die | While raging, nothing takes the last hit point. |
| 17 | Berserk | Raging blows do double. |

## The Bard (C.8)

- **Songs** (`SpellDef.song`, `song_strength`; `Party` "Songs"): three abilities, one at a time, chosen from the round mark beside his name. Starting one costs 1 mana and his action wait; it then drains 1 mana every 3 seconds. Choosing the one that is on stops it, which is free. Another one takes its place.
- **They help everybody but him** (or Patience would keep his songs going for ever):

| Song | Effect on the other heroes |
|---|---|
| Marching song | Every action wait is 15% shorter |
| Supper song | Food heals half as fast again (the same amount in all) |
| Patience song | Mana returns half as fast again |

- **Charisma** is his mana and his songs' strength: +1 mana, +1 mana, songs 5% stronger, in turn. Strength multiplies the numbers above (10% stronger: 16.5% off the wait).
- **A song ends** when his mana runs out, he dies, the party makes camp or a tentacle grabs the party (none can start in a grip). Songs are saved.

| Level | Perk | Rule |
|---|---|---|
| 3 | Encore | Songs drain a quarter slower: 1 mana every 4 s. |
| 5 | Crescendo | Songs work a quarter better (added to Charisma's share). |
| 5 | Rousing chorus | While he plays, the whole party has +5% to hit. |
| 9 | Sour note | Once a fight, starting a song makes monsters beside the party flinch (tiers 1 and 2). |
| 9 | Hearty supper | The supper song also heals the others 1% of full HP every 5 s. |
| 13 | Understudy | A quarter of the blows that would hit him miss. |
| 13 | Deep lungs | His mana returns a quarter faster. |
| 17 | Medley | Two songs at once, each draining mana; a third takes the oldest's place. |
| 17 | Finale | When a song of 20 s or more ends, the whole party has +10 crit for 8 s. |

- **No song lasts for ever.** With Encore and Deep lungs a song drains 0.25 mana a second and he regains 0.21: 19 mana lasts about seven and a half minutes (measured in the smoke test).

## The Ranger (C.9)

- **Tracking** (`CharacterDef.tracks`; `Party` "Tracking"): he smells any monster within 2 steps along open tiles, the first step being the tile ahead. So it reaches round the next corner, never through a wall or a shut door, and never behind or beside him. A small paw shows at the top of the view while he smells one, and the log says so once for each monster (saved). Light makes no difference. It cannot give an ambush away: its monsters are not there until it springs.
- **Launchers:** with a bow or slingshot he has +2 attack (`launcher_attack`) and his shots do +1 damage, low and high, every 2nd level (`shot_growth`: 5-11 with a bow at level 5, 13-19 at 20). Half his misses lie where they came down, to be picked up (`ammo_back`). Everyone else's shots are lost, as ever.
- **Eats anything** (`iron_stomach`): raw and mouldy food never makes him sick. A bite still can.

| Level | Perk | Rule |
|---|---|---|
| 3 | Keen nose | Smells monsters 3 tiles off, and to each side (a turned paw on that side). |
| 5 | Volley | Every third shot costs nothing. |
| 5 | Long eye | Shots fly 6 tiles, not 4. |
| 9 | Hamstring | A critical shot slows the monster for 4 s (by tier, as Slowed). |
| 9 | First arrow | A shot at an unhurt monster does half as much again. |
| 13 | Camp cook | Food heals everybody half as much again, while he lives. |
| 13 | Waste nothing | Every arrow and stone can be picked up again, hit or miss. |
| 17 | Bodkin | Shots ignore 4 points of defence. |
| 17 | Two strings | One shot in four sends a second after it. |

- **No arrows from nothing:** a shot that cost no ammunition (Volley's third, Two strings' second) is never left on the floor.

## The Necromancer (C.10)

- **Raise Dead** (6 mana): the corpse on the tile in front gets up as a minion (see "Minions and the third row"): half its HP, 90 seconds, at most two. No corpse, or no room: refused, nothing spent. Never a hero.
- **Life Drain** (4 mana, up to 4 tiles, never misses): 3-7 damage (Intelligence adds to it), and he heals half, rounded up. The undead give nothing back.
- **Bone Armour** (3 mana, uses up the corpse in front, on any hero): +3 defence for 40 s. It never adds to Shield: the larger of the two counts (`SpellDef.buff_group`).
- **The Light will not have him** (`CharacterDef.no_holy_healing`): Heal on him is refused and costs nothing; Bless and Shared grace pass him by. Potions, food, rest, Miracle and the Scroll of Resurrection work.
- A minion's watch halves the chance of a broken rest ("Making camp", "Broken rests").

| Level | Perk | Rule |
|---|---|---|
| 3 | Dear departed | A raised minion has all its HP, not half. |
| 5 | Long goodbye | Minions last twice as long. |
| 5 | Second helping | Life Drain heals for all it takes. |
| 9 | Good posture | Minions do a quarter more damage. |
| 9 | Keepsakes | Corpses last twice as long. Raise Dead costs 2 less. |
| 13 | Marrow | Bone Armour lasts twice as long. |
| 13 | Parting gift | A minion that falls does 10 (+1 a level of his above 13) to every monster beside the party. |
| 17 | One of the family | A minion struck down gets up once, at half its HP. Not one whose time runs out. |
| 17 | Shared cup | Life Drain also takes half from a second monster within 2 tiles of the first, and heals from that too. |

- The minion perks work while he lives; a minion already standing stays if he dies.

## The Monk (C.12)

- **Bare hands only** (`no_weapons`, `no_armour`): no weapon, shield, armour or robes. He may hold a torch or candle. His fists rise with his level: 2-7 at level 1, 3-9 at 5, 7-17 at 20. Fists draw no blood.
- **Dodge:** 15% of the blows that would have landed on him miss ("Tam sways aside."). **Never while tentacles hold the party.**
- **Counter** (`CharacterDef.counters`): from the front row, when the monster whose blow he dodged stands on the tile in front, he strikes back at once: his fists' damage, a normal hit roll, crits as usual. It costs none of his wait and is never fumbled. Not from the middle row, not at a caster or a halberdier two tiles off, not at what is behind or beside him.
- **A light pack** (`CharacterDef.pack_size` 8): eight backpack slots, not twenty-four. Take all passes him by, and keys and stowed things go to him only when nobody else has room. The loot pop-up lists him as "LIGHT PACK": one thing can still be sent to him.

| Level | Perk | Rule |
|---|---|---|
| 3 | Still water | Dodges one blow in four (25%). |
| 5 | Open hand | A counter that lands makes the monster flinch (tiers 1 and 2). |
| 5 | Quiet breath | Out of a fight he heals 2% of full HP every 5 s. |
| 9 | Iron fist | Fists ignore 3 points of a monster's defence, never more than it has. |
| 9 | Two hands | One landed blow in five is followed by another, with its own hit roll. |
| 13 | Reed | Blows that land do a fifth less. |
| 13 | Echo | Counters do half as much damage again. |
| 17 | Pressure point | A critical hit with a bare hand may hold the monster for 2 s: Hold Monster's odds by tier, half the time at tiers 3 and 4. |
| 17 | No mind | Dodges one more blow in ten (35%). |

- Grudge will refuse him, and he it, once Grudge exists (7g.2).

## The Spellsword (C.13)

- A caster by role who belongs in the front row. **Enchant** is his three abilities (`SpellDef.enchantment`): 3 mana, on the melee weapon in his hand (no fists, bows or torches), for his next **4 landed blows or 20 seconds**, whichever ends first. One at a time: a new one takes the old one's place, the same one starts afresh.
- **Fire:** 2-4 more damage. It counts as a torch's flame: a monster that fears fire recoils, a doused one takes the +6 and burns, a slick in front lights. The blade is a small light (0.6, three tiles), so no -10 in the dark.
- **Frost:** the monster is slowed for 4 s (the tier table's `slowed` row; held wins while both last).
- **Shock:** a 25% chance (10% at tiers 3 and 4) that the monster loses its next blow: its attack timer starts again. Nothing on a held monster.
- **Intelligence:** his spell damage bonus is added once to every enchanted blow, whichever the kind, after a crit's doubling.
- **Oil** does not add to Fire: the oiled hits are kept until the fire is gone. **A curse zone** puts Fire out and refuses it, at no cost; Frost and Shock work there.
- It ends with his death and when the party makes camp. Saved.

| Level | Perk | Rule |
|---|---|---|
| 3 | Spellstrike | Learns Magic Missile: cast from his abilities, no book. |
| 5 | Long edge | Enchantments last 8 blows or 40 s. |
| 5 | Crib notes | Enchanting starts no wait and costs 2 mana, not 3. |
| 9 | Live wire | A landed Shock blow also does half as much to one monster beside the target. |
| 9 | Black ice | +15 crit against a slowed monster, whoever slowed it (the 40% cap holds). |
| 13 | Wildfire | Fire leaves the monster burning for 4 s (2 a second). |
| 13 | Old drill | +2 defence while the blade is enchanted. |
| 17 | Twin edge | Two enchantments at once; a third takes the oldest one's place. |
| 17 | Full marks | Each landed enchanted blow gives back 1 mana. |

- With Full marks a blade can pay for itself (four landed blows give back 4 mana, one more than it cost). As planned, and only at level 17.

## The Druid (C.14)

- A healer in the Cleric's place. Her magic is divine but the land's, not the Light's (`CharacterDef.of_the_land`): no holy symbol, no praying, no Turn Undead, never shaken; the Scroll of Resurrection raises her with half her HP like anyone.
- **Poultice** (4 mana, one hero): 12 HP over 12 s, plus Wisdom's healing, **on its own track beside a meal**. A second one starts it again. Refused on a hero at full HP, unless Bitter root or Thornskin gives it another use. Not holy, so the Necromancer can have one; a minion cannot. Making camp gives the rest of it at once.
- **Reclaim** (5 mana): on the corrupted wall in front, exactly what a Bless does (one for a thin wall, two for a thick one); otherwise, in or beside a curse zone, the 20 s pocket in which flames burn. With neither, refused at no cost. No buff.
- **Bear and Wolf** (3 mana, 30 s): the shape's attack, defence, damage and speed stand in for hers. HP, mana, scores (Strength's damage) and buffs stay; weapon, armour and shield count for nothing.

| Shape | Attack | Defence | Damage | Speed | Also |
|---|---|---|---|---|---|
| Bear | 4 | 6 | 3-9 | 2 (1.70 s) | |
| Wolf | 4 | 3 | 2-6 | 5 (1.25 s) | smells monsters 2 tiles off, no -10 in the dark |

- **They grow:** +1 attack at levels 2, 6, 10...; +1 defence and +1 to both ends of the damage at 4, 8, 12...
- **In a shape** she has only paws: no casting, items, food, quick slots or changing what she holds (making camp and the Hearth Coal still work). A light in her hand is out, keeps its time and lights again when she changes back. **Change back** is free.
- She cannot change either way while tentacles hold the party (a shape whose time runs out waits until they let go), or during a rest. Death and a camp end a shape. Shape, poultice and time left are saved.

| Level | Perk | Rule |
|---|---|---|
| 3 | Deep roots | Poultices heal half as much again. |
| 5 | Old growth | A shape lasts twice as long. |
| 5 | Bitter root | A poultice heals 4 at once, cures sickness and keeps it away for 60 s. |
| 9 | Thick fur | As a bear, blows on her do a fifth less. |
| 9 | Long teeth | +15 crit as a wolf (the 40% cap holds). |
| 13 | Thornskin | A landed blow on a hero wearing a poultice does 4 to the striker, +1 every fourth level above 13. |
| 13 | Second skin | Changing shape costs no mana and starts no wait. |
| 17 | Overgrowth | A poultice also goes on the most hurt other hero. |
| 17 | Wild heart | In a shape, a quarter of the damage she deals heals her, rounded up. |

## The Paladin (C.15)

- A healer in the Cleric's place who belongs in the front row. No Heal, no Bless, no holy symbol; he can carry a shield.
- **Lay on Hands** (no mana, one hero, himself too): heals 12, +2 for each level above 1, plus Wisdom's healing. **Once between camps.** Refused on the healthy, on the Necromancer and on minions, and then the use is kept.
- **The aura:** while he lives and his Vow holds, every hero has +1 defence. It adds to Shield. Minions get none.
- **Judgement** (2 mana): his next landed melee blow within 10 s does +4 to 8 against the undead and the cursed, +1 to 2 against anything else, and +1 for every second level. A miss does not use it up. Refused at no cost while one is ready.
- **The holy flash** of that blow also burns every minion in the party for 3.
- **On the ground** Judgement costs 5 mana, a Bless's price: on a corrupted wall in front it does what a Bless does; in or beside a curse zone, with no monster in front, it opens the 20 s pocket in which flames burn.
- **The Vow** breaks when a fight ends with a monster that struck or was struck in it still alive, or when the party takes the stairs in such a fight. He loses the aura until a fight is won: one that ends with all of them dead. A monster that was only seen does not count; a held or trapped one that was struck does. A rest does not mend it. The mark on his portrait loses its gold while it is broken.
- A rest ends a ready Judgement and gives Lay on Hands back. The Vow and Judgement are saved.

| Level | Perk | Rule |
|---|---|---|
| 3 | Steadfast | Lay on Hands twice between camps. |
| 5 | Beacon | The aura is +2. |
| 5 | Zeal | Judgement lasts for two landed blows. |
| 9 | Stand between | He takes half (rounded down) of any monster's blow on a hero under a quarter of their HP. |
| 9 | Open hands | Lay on Hands heals half as much again. |
| 13 | Clear conscience | +10% to hit while the Vow holds. |
| 13 | Make amends | A broken Vow mends itself after 60 s. |
| 17 | In your place | Once between camps, a blow that would kill another hero lands on him instead, all of it. |
| 17 | Dawn | Judgement's bonus also strikes every other undead or cursed monster in sight within 2 tiles, each its own roll. |

## Class items

Strong finds, one kind for each class; nobody else can use them (`cant_use`). First-try numbers. What one gives is `ItemDef.gives`: the same keys as a perk's effects, added to the hero's perks while it is held or worn (`Party.gear_value`, inside `perk_value`). Two of the same count once. All twelve exist and are placed by who is in the party ("Where the gear lies" above); the Bard's plain lute is starting gear.

| Item | For | What it does |
|---|---|---|
| Lute | Bard (starts with it, in the second hand) | Strum: 1-3 |
| Magic Lute | Bard | Strum: 2-4 (3-5 with its own lift to his songs). Songs a quarter stronger, and a quarter less mana to keep up |
| Bone Sceptre (a charm) | Necromancer | Minions stand 135 s, not 90, and hit a quarter harder; Life Drain heals him for three quarters of what it takes, not half |
| Bearskin (armour) | Barbarian | +3 defence; everything that fills the rage bar fills it 30% more |
| Hand Wraps (a charm) | Monk | Fists hit for 1 more; counters do a quarter more |
| Captain's Shield | Fighter | +3 defence (the plain Shield has 2); 15% of the blows that land are stopped whole |
| Blessed Censer (a talisman) | Cleric | A Heal also gives a third of itself to the most hurt of the other heroes |
| Antler Staff (a charm) | Druid | Poultices heal a quarter more; shapes last half as long again |
| Oathblade (4-9, +1 attack) | Paladin | Judgement does 3 more while the Vow holds |
| Shadow Cloak (armour) | Thief | +2 defence; a monster with two heroes to choose from picks its wearer half as often |
| Long Bow (5-12, +1 attack) | Ranger | Shoots two tiles further (6), with a quarter longer wait after a shot |
| Wizard's Staff | Mage | Spells do a fifth more damage; its spark does 1-3 to the first monster within 4 tiles, for no mana |
| Runed Blade (4-9, +1 attack) | Spellsword | Enchantments last 6 blows and 30 s, not 4 and 20 |

- **A strum** (`ItemDef.Type.INSTRUMENT`, `strum_min/max`, `Party._strum`) hurts the monster on the tile in front, from either row. It never misses and never crits, costs no mana, takes the usual wait and stops no song. Armour does not turn it (it is sound, not a blow). It grows by 1 every fourth level, then by the strength of the player's songs. Nobody in front: nothing happens and nothing is spent. The songs themselves need no lute.
- **The shield's block** is rolled after a dodge, on blows from monsters only (not acid, gas or the giant hand's squeeze), and not by a hero in the hand's fist.
- **The Wizard's Staff** takes the hand a dagger or torch would. The spark follows a strum's rules, only further.
- A **talisman** is held only for what it gives: the hand still strikes, and it has no quality.
- **The Antler Staff** counts when she changes: what she holds gives nothing in a shape, but the shape already has its time.
- The three charms, the two swords and the Long Bow or Enchanted like any other; the finer of two charms held is the one whose quality counts. The rest have no quality.

## Fallen adventurers

Bodies of those who came before, slumped against a wall. Called remains; corpses are slain monsters. They block nothing.

- **Searching** is F facing the body's tile, or a click with an empty cursor. Once, and not in a fight. The party's sneak does it if they live, else the first living hero. 5 XP whatever comes of it. Afterwards the body looks turned over and both maps mark it with a cross; one not searched is never on the map.
- **What it holds** is set by the level, or left to chance: 55% something, 25% nothing, 12% a bite, 8% it sits up.
- **Something**: laid on its tile, taken like anything else. By chance it is one of: stale bread, dried meat, candles, 4-8 arrows, 4-8 stones, a healing or mana potion, oil, a dagger, a leather cap, a bedroll or a copper ring (commonest first).
- **A note**: a piece of parchment to read, again if wanted. Never by chance.
- **A bite**: a bear trap shuts on the searcher for 1-3, and is then theirs to take.
- **It sits up**: an ordinary skeleton on the body's tile, with a full wait before its first blow. Chance never does this within 4 tiles of an ambush, and no level should.

Any of them but "something" may have items as well.

**Floor 1 has six:** the long first corridor (8,13), a bedroll; beside the cracked wall (2,7), nothing; the nook (16,5), a candle and Bellius's note, which is true (that wall takes two Blesses); the east room (20,17), left to chance; the dark east corridor (14,15), a bite and a flask of oil; the rats' cave (7,19), it sits up. Numbers: `scripts/remains_field.gd`.

## Corpses (C.4)

- A slain skeleton, skeleton guard, zombie, goblin, halberdier, red shaman, horned knight, bone spider or plague rat leaves a corpse on its tile (`MonsterDef.leaves_corpse`) for **45 seconds**. Slimes, the slug, the horror, the skull slug and minions leave none. **Tier 3 and above crumble at once.**
- It blocks nothing, is on no map and is not saved. Several can lie on one tile; the newest is used first. A whole rest clears them, a rest cut short does not.
- The Necromancer uses them up (Raise Dead, Bone Armour).
- `MonsterDef.cursed` marks what the curse made (slimes, the slug, the horror, the Warden), as `undead` marks the skeletons and the zombie. The Paladin's Judgement reads both.

## Minions and the third row (C.5)

- A minion is a corpse on its feet, on the party's side: a member without a class. At most two, in the spare positions (4 and 5). The Necromancer raises them (Raise Dead); in the test room so does F2.
- It has **half the HP** the monster had at the party's level (rounded up), and that monster's attack, defence, damage, crit chance and blow timing.
- **It strikes by itself, only from the front row**, at whatever stands in front. With nothing there it holds its wind-up, so its first blow at a newcomer is not instant. It takes no -10 in the dark. Its kills pay the party's XP.
- It is dragged like a hero. The hero it swaps with stands in the third row, who can throw, shoot and cast but never swing.
- It carries nothing and nothing helps it: Heal and Shield are refused and cost nothing, and Bless, potions and food pass it by. Whatever strikes the whole party (gas, burning oil, acid) strikes it too. It cannot be made sick.
- **It falls apart** after 90 seconds, at 0 HP, when the party wakes from any rest (even one cut short; its time stands still meanwhile), or when the party leaves the level (a Hearth Coal's trip counts). A hero in the third row then steps up into its place.
- **Three rows:** front 0 and 1, middle 2 and 3, back 4 and 5. A blow from behind lands on the rearmost row that holds anyone; one from the side on that whole column. Who can swing is unchanged.
- The party is wiped when the heroes are, whoever else is standing. Minions are saved: kind, name, HP, time left and place.

## Mana

Mana comes back at **1 point per 6 seconds** (`Party.MANA_REGEN_TIME`), always, in or out of a fight. It was 1 per 2.5 s until 14 Nov 2026.
At that rate the Cleric healed about 7 HP every 10 seconds for ever, so potions, food and (later) a campfire all lost to standing still.
Now a Heal (4 mana) takes 24 s to come back, a Fireball (6) 36 s, a full Cleric (10) a minute and a full Mage (12) 72 s. Waiting is
still allowed; it costs torchlight. No spell's cost changed. To be judged in play: the Mage gets two Fireballs a fight, not three; if he
feels weak, raise his mana from 12 to 14 before touching the rate. Reasons and the wider budget: `docs/design/expansion_design.md` section 2.

## The Cursed Warden (floor 1's mini-boss)

`data/monsters/warden.tres`, at (20,22): the one-tile corridor before the stairs, behind the locked door. Tier 3, a boss bar with his name.

| HP | Attack | Defence | Damage | A blow every | A step every | Sight |
|---|---|---|---|---|---|---|
| 80 | 5 | 4 | 3-9 | 2.0 s | 1.3 s | 8 tiles |

- **The budget (tier 3):** a fight of 12 to 18 s that costs a quarter to a third of the party's HP. A party with a long sword, a mace, darts and Magic Missile does about 5 to 8 damage a second, so 80 HP is about 14 s; he does about 1.7 to 2.0 a second to the front row. The parked version had 40 HP, which a level 3 party kills in six seconds.
- **Hold Monster:** 35%, for 2.5 s (the tier table).
- **Bear trap:** always holds him, for 1.5 s, but **only once a fight** (`MonsterTiers.trap_once_from_tier` 3; `trap_field.gd` forgets when `GameEvents.fight_ended` fires). A second trap in the same fight bites for its damage and he tears free. So two traps in his corridor are not a stun lock.
- **Banter:** `boss_seen` the first time he sees the party (Thief: "He's bigger than the others." Fighter: "Good."), and a line when he falls (Cleric: "I softened him up." Fighter: "With what?"). Both once a run.
- **Art:** the user's PixelLab "hardcore warden" (21 Nov 2026): a horned warden in spiked red and black plate with a tall axe and chains, animated with PixelLab clips (idle 5, attack 6, walk 8 frames) and a hurt made in code (a lean back and a flash), 128x128 frames (`tools/art/gen_warden_hd.py`). The axe's slam is attack frame 3 (`attack_hit_frame` 3). The old single-pose placeholder (`gen_warden.py`) is no longer built.
- **Not built yet:** he does not carry the Unquenchable (7g), and his hall's sconces are not special (7l.2).

## The Red Shaman and ranged attacks

A monster with `MonsterDef.ranged_range` above 1 casts at the party from up to that many tiles away along a clear straight line (the same row or column, nothing in the way). The first caster is
the Red Shaman (`data/monsters/red_shaman.tres`, a goblin in a red hood with a skull staff): tier 2, 13 HP, attack 4, defence 1, damage 3-6, a bolt every 2.4 s (raised from 9 HP, attack 3, damage 2-5 on 11 Dec, when he was weaker than the tier 1 Skeleton and Acid Slime), notices the party from 6 tiles.

- **Behaviour:** it walks toward a firing line (in line with the party, 2 to 4 tiles away, in sight) rather than the party's side, stops there and casts; at point blank it casts too. Anything in the way
  (a wall, a closed door) means no shot; a portcullis does not block it.
- **The bolt:** a crimson orb leaves on the cast animation's hit frame (`attack_hit_frame` 3) and flies 0.07 s a tile; the damage lands when it arrives, rolled like any monster blow (hit chance, crits,
  hit direction, the red flash and a bolt-burst `hit_effect` across the view). A shaman killed while the bolt is in the air takes it with him.
- **Where:** floor 1, at (18,14) in the long corridor south of door (18,10), four tiles from the door; also the test room arena.
- **Not built:** he has no drop and no banter, and keeps no distance (he does not back off from a party that closes in).
- Art: PixelLab (see `docs/asset_log.md` "The Red Shaman").

## Reach: the Goblin Halberdier

A monster with `MonsterDef.ranged_range` of 2 and no `bolt_effect` has a **polearm's reach**: it can strike from the next tile or from exactly two tiles away on the party's row or column with a clear line (a wall or closed door stops it; a portcullis does not). The Goblin Halberdier (`data/monsters/halberdier.tres`) is the first: tier 2, 13 HP (11 until 11 Dec, when the tier 1 Skeleton had more), attack 4, defence 3, damage 2-5, a stab every 2.0 s.

- **Behaviour:** he heads for a tile two away in line with the party and stops there, stabbing; he does not close in while he can strike. A hero in the front row cannot hit back at two tiles (melee reaches one): the answer is to close in, throw something, shoot or cast.
- **The blow:** nothing flies; the damage lands a moment after the stab (0.05 s a tile), rolled like any monster blow, with the usual flash, direction and hit effect.
- **Not built:** he does not keep his distance: a party that closes to the next tile is stabbed from there too.

## The Bone Spider's web

A monster with `MonsterDef.web_range` above 1 (the Bone Spider, `data/monsters/spider.tres`: range 4) can spit a web. It does so instead of closing in whenever it has a clear straight line (the same row or column, nothing in the way) to the party from 2 to 4 tiles away and its web is ready:
the first web at first sight, then one every 10 seconds (`web_interval`), never while the party is already stuck in one, and never while the spider is held.

- **Spitting:** the spider plays its attack animation and the web leaves on that animation's impact frame, flying 0.09 s a tile. A spider that dies, or a party that steps out of line, before it leaves means no web; a spider that dies while it flies takes it with it.
- **Landing:** the party is pinned for `web_seconds` (3 s): **no stepping, forward, back or sideways** ("You are stuck fast in the web."), but turning, attacking, throwing and casting work as usual. A web already on the party is not lengthened and does not restart. It is not saved; a camp cannot be made while stuck, and a web never lands on a party that is camping.
- **Feedback:** "Webbing pins the party in place." and later "The webbing tears loose.", the sounds `web_spit` and `web_stick`, and a web laid over the 3D view that blinks off just before it ends (steady and then gone with Reduce flashing).
- **Why it matters:** it takes away the step-back dance: the spider webs you down a corridor and closes while you cannot back off. A bear trap set in front of you still works on it.
- **Not built:** no banter for it yet, no way to cut free early (fire or a weapon), and only the spider uses it.

## The tentacle grab

A monster with `MonsterDef.grab_range` above 1 (the tentacled horror, `data/monsters/horror.tres`: range 3; a floor 2 boss candidate, not placed on a level yet, and with no stats of its own yet) can grab. It does so instead of closing in whenever it has a clear straight line to the party from 2 to 3 tiles away, **every tile between is one the party could be dragged onto** (no monster, wall, closed door, brazier, altar, campfire or seal), and its grab is ready: the first at first sight, then one every 12 seconds (`grab_interval`). Never while the party is already held, webbed or camping, and never while the monster is held.

- **The reach:** it plays its grab animation; on the grab frame (`grab_hit_frame`) the tentacles take hold, if the line is still clear. A party that stepped out of line, or a monster that died or was held meanwhile, is not grabbed.
- **The haul:** the party is dragged along the line to the tile in front of the monster, `grab_pull_seconds` (0.16 s) a tile. Every tile counts as a step taken: plates, the party's own armed traps, the map and `party_moved` all react; a step or turn under way is cut short.
- **The crush:** one living front-row hero takes `grab_damage_min`-`grab_damage_max` (1-3), through `Party.hurt` (source `monster`).
- **The hold:** `grab_seconds` (3 s) from the end of the haul, as the web: no stepping ("The tentacles hold you fast."), but turning, attacking, throwing and casting work. Meanwhile it stands next to the party and attacks as usual.
- **Letting go:** when the time is up; when the party has done `grab_break_damage` (8) to it since it took hold ("The tentacles recoil and let go."); when it dies; when it is held (Hold Monster, a bear trap). `GameEvents.party_grabbed(monster)` and `grab_ended(reason)` (`time`, `broken`, `dead`, `slack`). Not saved.
- **Feedback:** "Tentacles seize the party and drag it in.", the sounds `drain_slither` (the reach) and `drain_slurp` (the hold), and tentacles laid over the 3D view that blink off just before the hold ends (the web's overlay with another picture).
- **Why it matters:** the step-back dance and keeping a monster at reach both fail: he pulls you into his maw. A party can stand out of his line, keep something between, or hit him hard to break free.
- **Not built:** no banter, no other monster uses it, his stats.

## Ambushes

**Agreed 26 Dec 2026. Built so far: the data, the triggers and the sequence (7d.2), with the test room's corridor as its first ambush; the hand and the tentacles (7d.3), in the test room only; the lock-ins (7d.4); the clues (7d.5); the double tap (7d.5b); floor 1's two (7d.6).** The dungeon fights back, twice on floor 1: build-up, silence, burst, then a fight the party cannot walk away from.

- **An ambush is data:** an id, what arms it (nothing, or picking up an item), its trigger tiles, its monsters, its lock-in, its clues and its timings. Its state is one run flag, `ambush.<id>`: `armed`, `sprung` or `done`. It fires once, and pays 60 XP when its last monster dies.
- **The sequence.** Build-up, 1.8 s: input is ignored, the party's light and the sconces within 3 tiles sink to 30%, the music fades, something scrapes. Burst: the wall breaks, with a sting, a shake and a flash. Snap: the party is turned to face it in 0.15 s. Then the fight.
- **In the dark** there is no light to sink, so the gloom pulses green instead.
- **Never in the middle of another fight.** If the party steps on a trigger while fighting, the ambush stays armed, and springs the next time they step on one in peace.
- **Budget:** a healthy party loses at most 25% of its HP to an ambush.

**Floor 1's two**

- **The giant hand** is in the wall between the two ways into room 5, (7,10). It sleeps until the key at (10,10) is taken, then comes out into whichever way the party leaves by. The claw marks are on both faces, to be walked past going in.
- **The double tap** guards room 2, which has one way in for a party that has not been further: a skull leaps out at (18,12) in the corridor south of its door, then three tentacles come up on the second step inside, unannounced, with the two doors and the gate sealed. Nothing else stands in the room (the Troll stands in the passage from room 4 to the cave).
- The two set-ups have their own lines, so the Cleric is right about the hand, wrong about the skull, and right again.

**The two monsters** (level 1 numbers; they grow with the party like every monster)

| Monster | Tier | HP | Attack | Defence | Damage | Every | Party HP lost |
|---|---|---|---|---|---|---|---|
| Giant hand | 2 | 36 | never misses | 2 | squeeze 3 | 1.5 s, the first as it grabs | about 11 |
| Tentacle (three at once) | 1 | 12 each | 3 | 1 | 1-4 | 2.0 s | about 8 to 11 |

- **The giant hand** lives in a wall tile, never moves, and is immune to every status, flinch and shock. Hold Monster on it costs nothing and says why. It grabs one living front-row hero, who cannot act. After 10 damage since the grab it lets go, and grabs again 2 s later, another hero if it can.
- **The grab's limit.** A hero who had half their HP or more when grabbed cannot be squeezed below 1 HP. One grabbed below half can die. A squeeze is not a blow, so it cannot be dodged or missed.
- **While it holds a hero** they cannot swing, throw, cast, sing, use an item, dodge or change places, and the party can neither step nor turn. A Barbarian who flies into a rage in its fist tears free. If the whole front row has fallen it takes whoever is left. The last one left standing can still fight in its fist. Whom it holds is not saved: a loaded hand grabs again.
- **Reaching a wall monster:** shots, throws and spells aimed at its wall from in front hit it, and what was thrown or shot falls on the party's side.
- **Tentacles** are ordinary monsters that cannot move. Three come up on free tiles beside the party: in front, left and right. Each hits the side it stands on, and the party must turn to kill it. They can be held.
- **Fighting back** needs no new rule: after the snap the hand is the tile in front.

**Lock-ins**

- **Grab hold** (the hand): until it is dead the party can neither step nor turn ("You are held fast!"), even while it is between grabs. No other monster is ever placed near it, because the party cannot turn to face one.
- **Rooted** (tentacles): the party can turn, but not step while a living tentacle that is not held stands beside it.
- **Trap shut** (a room): every way out closes and holds until the ambush's monsters are dead. If the party was in the doorway and steps out, the seal comes off and goes back on when they return. It uses the curse seal that exists (`Dungeon.seal_area`). No camp, bedroll or Hearth Coal while shut in. The inventory, the map and the loot pop-up still open.

**Being fair**

- **Clues:** at least two for each ambush, one of which needs no light. Claw scratches, bones and drag marks need a torch; a faint green glow in the mortar and a scrape heard from 2 tiles away do not. The scrape comes at most once every 20 s; the glow dies when the ambush springs, the marks stay. A level warns in the log about an ambush without its two clues. Ambushes are never drawn on the map.
- **The double tap,** once a floor: a fake-out with the full build-up and a harmless bang, relief, then the real ambush a few tiles on with no build-up at all. It keeps its two clues.
  - The bang is one of three: a skull leaps from a wall niche at the party and lies there for good, a shrieking bat bursts out over their heads, or a section of wall comes down with nothing behind it. It has the real thing's sting, shake, flash and turn. No monsters, no XP, and saving works again at once.
  - Relief comes 1.2 s later: the log says what it was, and somebody breathes out. If the real one springs first, relief is cut off.
  - The real one sleeps until the fake-out has gone off, so a party that comes another way never meets half a trick. How soon it follows is where its trigger tiles are. Its battle cry is always the told-you-so.
- **Banter:** one exchange before, silence through the burst and the fight except one battle cry, one remark after.
- **Saving** is refused only during the build-up. A save made mid-ambush brings back its monsters and lock-in, with no second scare.
- **Reduce flashing:** no flash and no shake; the light sinks steadily and the sound does the work.
- **Numbers:** `data/ambush.tres`; the data format is at the top of `scripts/ambush_field.gd`. In the test room F11 springs the nearest ambush.

## The Iron Gauntlet

Test room only so far; first-try numbers. Tier 3, 60 HP, attack 5, defence 4, damage 4-6. It lives in a wall behind a tunnel, like the Giant Hand ("Ambushes"), and follows that hand's rules for the grab. What is its own:

- **It waits unseen** (no name bar, only a faint green light) until the party is in a clear straight line from its tunnel, at most two tiles from the tile in front of it, or it is hurt. Then it reaches out. With nobody in line for 4 s it pulls back in.
- **It beckons** a party it can see but not reach, as it comes out and every 6 s. Only a show.
- **The grab:** one front-row hero, 4-6 at once and every 1.5 s. 14 damage since the grab opens the fist (the Giant Hand's is 10). A hero with half their HP or more when it closed is never squeezed below 1.
- **The smash:** its next move after letting go. It rears up for 0.75 s, then strikes everybody in the front row, each with a hit roll of their own, for its full damage. A blow does not stop it; stepping back does. Then it waits 2 s and grabs again.
- It cannot be held, trapped or made to flinch. It is cursed (Judgement) and does not bleed.

## The Skull Slug

`data/monsters/skullslug.tres`, tier 3 (first-try numbers, test room only): 46 HP, attack 5, defence 2, damage 5-10, a blow every 3.0 s, a step every 2.0 s, sight 5, crit 5. It bleeds no red and leaves no corpse.

- **The burrow** (`MonsterDef.burrow_range` 2, `scripts/monster_behaviours/burrower.gd`): it waits under the floor with only its hole showing. It bursts out when the party is within 2 tiles with a clear line, or when it is hurt. Until it is up (1.2 s) it neither moves nor strikes. It does not go down again.
- **The hard skull** (`MonsterDef.armour` 2): a landed weapon blow (swing, throw, shot or fist) does 2 less, never under 1. Crushing weapons (mace, war hammer, flail, sling stones), spells, fire and poison do all of theirs. The log says so the first time each way.
- **The tail** (`lash_every` 3, `lash_share` 0.6): every third blow sweeps every hero it can reach, each with a hit roll of their own, for 60% of its damage.
- **The roar**: as the Troll's (range 4, every 16 s, no damage).
- **The death** (5.6 s, a show only: the acid hurts nobody and its tile is free at once): it vomits acid, crashes down into it with a thud and a shake (`death_hit_frame`), and is eaten away to the skull. The acid glows (`death_glow`), but nobody fights by its light.

## Blood on hits

A landed weapon blow on a monster that bleeds draws blood. It is feedback only: no rule or number of the fight changes.

- **Who bleeds** (`MonsterDef.bleeds`): the goblin, the goblin halberdier, the red shaman, the horned knight, the troll, the plague rat, the bone spider, the tentacled horror and the Cursed Warden. Skeletons, slimes, the swarm slimes and the zombie do not.
- **What the weapon draws** (`ItemDef.blood`; a launcher's shot uses its ammo's kind):
  - **cut** (the short sword, long sword, Azure Brand, dagger, darts, arrows): a splat on the floor under the monster and one on the nearest wall (the wall straight behind it, away from the party, first; then the walls beside it; none on open floor). A crit or a kill leaves a bigger splat and a pool. The marks are decals like the Fireball's scorch marks: solid for most of their 45 seconds, then they dissolve in four dithered steps; no more than 40 at once, the oldest going first; not saved.
  - **crush** (the mace, the war hammer, the flail, sling stones): red splashed over the 3D view, held a moment (longer on a crit or a kill), then it blinks off in steps. With Reduce flashing the splats are smaller, kept to the corners of the view, and it goes without blinking.
  - **none**: fists, torches, the shield, everything else, and every spell.
- Numbers: the "Blood" group of `data/combat_feel.tres`.

## Monster tiers

Every monster has a tier (`MonsterDef.tier`), and every status effect reads one table by it: `data/tiers.tres` (`scripts/monster_tiers.gd`). **Rule of thumb: on tier 1 a spell almost always works; on tier 4 it is a gamble.**

| Tier | Meaning | Monsters |
|---|---|---|
| 1 | fodder | Skeleton, Slime, Acid Slime, Plague Rat, Goblin (and the tentacle, 7d) |
| 2 | tough | Skeleton Guard, Zombie, Red Shaman, Goblin Halberdier, Horned Knight, Bone Spider, Giant Slug (and the giant hand, 7d) |
| 3 | elite or mini-boss | The Cursed Warden, the Troll |
| 4 | boss | none yet |

The table, one row per status (chance to land, and the share of the status's time it lasts):

| Status | Tier 1 | Tier 2 | Tier 3 | Tier 4 |
|---|---|---|---|---|
| held | 90%, full | 65%, full | 35%, half | 15%, half |
| trap (a bear trap's hold) | 100%, full | 100%, full | 100%, half | 100%, half |

- **Rows:** `rows["held"] = {"chance": [90, 65, 35, 15], "duration": [1.0, 1.0, 0.5, 0.5]}`. A new status (slowed, poisoned, a bear trap's snare) needs only a new row; a status with no row always lands in full.
- **Special cases:** `MonsterDef.status_overrides`, per status id: any of `chance`, `duration` and `message`. The slimes use `{"held": {"duration": 0.75, "message": "The {monster} quivers against the runes."}}`. `chance` 0 makes a monster immune.
- **Wall monsters** are immune to every status.
- **One way in:** `Monster.try_status(status, seconds, source, row)` rolls the table with the combat dice and returns `landed`, `resisted` or `immune` with the time it got; `row` lets a source use its own row (the bear trap's `trap` row). A resisted try by a spell plays the status's ending effect. Hold Monster and the bear trap both call it.
- The `boss` flag no longer changes a status (tier 4 does that); it still gives the wide named health bar.
- The test room's spawn list (V) shows each monster's tier ("SKELETON  T1").
- Hold Monster stays at 5 mana and a 12 s recast wait for now, to be judged in play now that fodder is held 90% of the time.

## Bear trap

**Rusty Bear Trap** (`data/items/bear_trap.tres`, item type TRAP, stacks to 2; `scripts/trap_field.gd`, the node "Traps" in the
dungeon). Every number is on the item ("Trap" group) and the tier table's `trap` row.

| | Value | Notes |
|---|---|---|
| Setting | 1.5 s (`set_seconds`) | Click the trap in a hand or a quick slot, or drop it from the cursor onto the tile in front (then the living hero who sets traps fastest does it: the Thief): it is set on the tile in front. The hero is busy for that long (their action cooldown); the Thief takes half (`CharacterDef.trap_set_time` 0.5). If the party moves or turns away, or the tile stops being free, the trap is left lying there unset |
| Where | an empty floor tile | Not a wall or door, the stairs, a pressure plate, an altar, a monster, a tile with items on it, or another trap. Refused with a line, nothing spent. A trap put on a pressure plate from the cursor is not refused: it lies there closed and its weight holds the plate |
| Weight | 3 on a pressure plate | Enough on its own for an ordinary plate (see "Pressure plates") |
| Armed | lies open on the floor | `ItemDef.armed_icon`, unshaded and tipped slightly up so it reads from eye height. The party steps over it safely ("Brannoc steps carefully over the trap."). Clicking it in front with an empty hand picks it back up, disarmed |
| Snap | the first monster to finish a step onto it | 1-3 damage (`trap_damage`, the setter named as the killer), then held for 3 s (`trap_status` held, `trap_seconds`) through `Monster.try_status` on the tier table's `trap` row: nothing gets past it (100% at every tier, changed from 95/83/68/58% on 14 Nov 2026; tiers 3-4 are held half the time). A monster of tier 3 or more is held only once a fight; a second trap bites and it tears free. "The trap snaps shut on the skeleton." Starts a fight |
| Slimes | ooze through | Their `status_overrides.trap` is chance 0: no damage, no hold, the trap stays armed. "The slime oozes through the trap." |
| Wall monsters | never trigger it | They never step, and are immune anyway |
| After | closed on the tile | It lies there as an ordinary item (its floor icon is the closed trap) to pick up and set again, unless its spring snaps (`break_chance` 10%): "The trap's spring snaps." and it is gone |

- **Why these numbers:** the trap is a cheap, slow, one-tile ambush. Setting it costs a hero's action for 1.5 s, so it is set before a fight, not in one; the Thief, the party's trapper, does it in 0.75 s. It holds for 3 s, less than Hold Monster's 5 s, but it costs no mana and has no recast wait, and nothing resists it (it is a steel jaw, not a spell). The 10% chance to break keeps two traps from lasting a whole floor.
- **News:** `GameEvents.trap_triggered(trap, monster)` (the trap's ItemDef). Not sent when a slime oozes through.
- **Saving:** armed traps, their tiles and who set them are saved under `dungeon.armed_traps` (one being set is saved as set); a closed trap is a floor item, saved with the piles. An older save has none.
- **Look:** PixelLab art: the inventory and closed-floor icon, a 32x32 hand icon, the open trap (`art/items/bear_trap*.png`), and a VFX snap of iron jaws biting shut with sparks and a spatter (`art/spells/bear_trap/snap_sheet.png`, drawn normally, not added, because the jaws are dark iron), with a small screen shake. Sounds `trap_set` and `trap_snap` (`gen_sounds.py`).
- **Banter:** `trap_triggered` when it holds (Fighter: "Ha. Stay.", Cleric: "Crude. But effective."), `trap_broke` (Thief: "Typical.").
- **Where:** floor 1 has two: beside the long corridor near the start, whose skeleton chases you (7,11), and on a body in the east corridor (14,15), which bites with it. The test room has one on the item table and the Traps station (one armed, one to pick up, and a skeleton to lure onto it).
- **Not built:** traps that catch the party (hidden traps, detecting, disarming); monsters do not avoid armed traps.

## Secret doors

Some skull arches are doors. Touch the skull (F, or a click with an empty hand): it turns, and the whole slab grinds down into the floor in about three seconds. It stays solid until it is down, never closes again, and is worth 40 XP as a secret found.

- **It is fair.** An honest skull looks at you; a secret one looks aside. Its candle flame leans in a draught, and there is grit and scratches on the floor below. An honest skull says "An old skull. It does not move."
- Floor 1 has one, in the dark part of the east corridor at (16,15): a closet with a Quartz Pendant, a Mana Potion and a Healing Potion.
- A skull that has already leapt out at the party (the double tap) leaves an empty niche.

## Skulls that give, and one that bites

Some skull arches hold something (test room only so far). A level fixes what each one is, never a dice roll, and each can be read before it is touched. F or an empty-handed click, as for a secret door; each gives once.

| Skull | How it looks | Touched |
|---|---|---|
| Ordinary | looks at you, steady flame | "An old skull. It does not move." |
| Jewelled | stones gleam in its eyes | gives a jewel |
| Lamp | no candle, its own eyes glow | comes away as the Skull Lamp |
| Exploding | stones in its eyes too, but the skull is cracked, the arch black with soot, and its candle spits and hisses | rattles 1.3 s, then blows up and drops its jewel |

- **The blast** does 2 to 5 fire to each of the front row if the party is still on that tile, and never takes a hero's last HP. A step back is enough. A monster standing there takes double. It breaks a cracked wall beside the tile, and lights sconces, braziers and oil as a Fireball does. With its candle out (cursed air) nothing sets it off, and the jewel comes free.
- **Jewels** (Blood, Ember and Pale Stone) are used like a potion: the first weapon, book, symbol or charm in that hero's hands becomes an enchanted one, for good. Blood is thirsty, Ember is burning, Pale is chilling; on a book or symbol any stone is thrifty, on a charm keen. A rusted one is cleaned by it. An enchanted, cursed or legendary item takes none, and the stone is kept.
- **The Skull Lamp** is a candle's light that never burns out. It takes a hand, and cursed air still puts it out until the party leaves.
- Placing them: at most one lamp a floor, and never an exploding skull without its soot.

## Weapon quality

Called quality because monsters already have tiers. It belongs to the one item, not to a file (`scripts/quality.gd`), and it moves **damage only**: never attack speed, to hit, or who can use the thing. Old saves load as Plain.

| Quality | Damage | Named |
|---|---|---|
| Rusted | 15% less | "Rusted Mace"; "Worn Bow" for wood, leather and paper |
| Plain | as listed | "Mace" |
| Fine | 10% more | "Fine Mace" |
| Enchanted | 10% more and one effect | "Keen Mace" |
| Cursed (on any of them) | one step more (Fine and Enchanted: 20%) and one drawback | "Cursed Fine Mace" |
| Legendary | made by hand, never rolls a quality | |

- **Rounding.** The share is taken of the average of the whole blow, Strength included, to the nearest half point and never less than half. Half a point is 1 on the maximum; a whole one is 1 on each end. So no step ever does nothing. Mace 4-10: Rusted 3-9, Fine 4-11, Cursed Fine 5-12.
- **Enchantments.** Burning: one landed blow in five does half as much again, as fire (not in cursed air, never on top of other fire). Keen: +10 crit, and the cap is 50 instead of 40. Chilling: one in five slows for 3 s, by the monster's tier. Thirsty: one in three gives back a tenth of the blow, at least 1 HP.
- **Drawbacks**, always in the tooltip; a cursed thing can be put down at any time. Baleful: -2 defence while it is in the hand. Grasping: a kill costs the holder a twentieth of full HP, never the last point. Stifling: healing on the holder is a quarter less, except a rest and being raised.
- **Casters and the Monk.** A spellbook's quality counts for Magic Missile, Fireball and Chain Lightning, a holy symbol's for Heal; an enchanted one is Thrifty (one cast in five costs no mana). The **Charm** is held by the Monk (fists and counters), the Druid (poultices, and the bear's and wolf's blows: the one held thing that counts in a shape) and the Necromancer (Life Drain and his minions' blows). It is only ever Fine or better, and Keen when enchanted. A hand that holds one still strikes.
- **The Azure Brand** (legendary) is a long sword a fifth stronger (5-11 before Strength, +1 to hit) whose flame adds a tenth of each blow as fire, at least 1.
- Darts, arrows and stones have no quality.
- **Where.** Floor 1, by hand: 3 Rusted, 3 Plain, 2 Fine, 1 Enchanted (a Burning Flail), none cursed; and in the north-east room one Fine book, symbol or charm, for the caster or Monk whose own is poorest (nothing if the party has none). Starting gear is Plain. Later floors (not built): Rusted / Plain / Fine / Enchanted 20/40/30/10 on floor 2, 10/35/35/20 on 3, 5/25/40/30 on 4, 0/15/45/40 on 5; cursed 1 in 10, 7, 5 and 5. The Demo Level is all Plain.
- The equip arrows (Shift with the item on the cursor) count quality, scores and level, in halves, and judge a bow by its shot.

## Pressure plates

A plate is held while the party or a monster stands on it, or while the items lying on it weigh at least what it needs (3 unless the level says otherwise). An item weighs 1; leather armour 2, a bear trap 3, the war hammer 4; a stack weighs its count times that. A held plate sinks with a click and keeps its door open.

## The plague rat

`data/monsters/plague_rat.tres`, tier 1: 5 HP, attack 2, defence 1, damage 1-3, a blow every 1.4 s, a step every 0.7 s (the fastest thing on the floor), sight 4, fears fire (a torch's hit makes it recoil, like the slimes). Caught by a bear trap and held like anything else (it does not ooze). Three nest in the cave at (8,17), (7,18) and (8,18).

- **The bite:** a landed blow has a 20% chance of the food sickness: 6 HP over 6 s, never kills (`MonsterDef.sick_chance`, `sick_damage`, `sick_seconds`; rolled in `Party.take_hit_from`, and only for a monster that has a chance, so every other fight's dice are untouched). The log adds "The bite festers: {name} feels sick."
- **What it leaves:** raw rat meat 40% of the time (`data/items/raw_rat_meat.tres`): 6 HP over 6 s, and 50% of the food sickness. Cooking it (12 HP over 6 s, no sickness) belongs to resting (7h), which does not exist yet.
- **Art:** PixelLab picture, four animations and its own hit effect (`rat_bite`); see `docs/asset_log.md`.

## Monster hit effects

When a monster's blow lands, its own effect plays across the 3D view with the red flash, so you feel what hit you (feedback only, no rule changes). Each monster names one (`MonsterDef.hit_effect`, a PixelLab VFX sheet in `art/spells/hit_fx/`); a monster with none gets the red flash alone.

| Monster | Effect |
|---|---|
| Skeleton (unarmed) | `skeleton_claws`: three bloody claw rakes |
| Skeleton Guard (axe) | `guard_axe`: a heavy crescent axe swing with sparks |
| Slime | `slime_splat`: a wet glob slapping across and dripping off |
| Acid Slime | `acid_splat`: the same in its sicklier acid green, the other way round |
| Plague Rat | `rat_bite`: two rows of fangs snapping shut, with a few drops |
| Tentacled Horror | `horror_lash`: a thick green tentacle whips across and bursts into a spray of blood. A crit of his also splashes blood over the whole view (`MonsterDef.crit_splash`: the crushing-blow splash of "Blood on hits", held as for a big blow) |

- **Placement:** centred for a blow from the front, towards that edge for the left or right (mirrored for the right), low for behind, matching the direction glow.
- **Crits** play 35% bigger and hold their strongest frame 0.12 s longer. **Misses** play nothing, so a landed hit always reads.
- **Reduce flashing:** 75% size, 1.5 times as fast.
- **Code:** `scripts/hit_overlay.gd` (node `HitOverlay` in `main.tscn`, canvas layer 2, above the view and under the frame), fed by `Party.monster_struck(monster, side, damage, crit)`. Numbers in the "Hit effects" group of `data/combat_feel.tres`. Frames step, no alpha fades.
- **Test room:** the minus key plays the next monster kind's effect, cycling front, left, right and behind, without damage.

## Light and darkness

Light is something the party carries (roadmap 7l.1). The always-on light that followed the party is gone: a torch or a candle takes up
a hero's hand, so lighting the way costs a weapon, a focus or a backup, and who carries it is a choice. Every number is in
`data/light.tres` (`scripts/light_config.gd`) or on the light's own item (`ItemDef` "Light" group).

**The dark.** A faint cold ambient, "eyes adjusted" (`ambient_color` (0.17, 0.18, 0.25), picked from before-and-after shots on
14 Nov 2026): the nearest walls and a silhouette can be made out, nothing more. Everything else is the wall torches and what the party
holds. Monsters, floor items, armed traps and levers are tinted by the light that reaches them (`sprite_lighting.gd`: each light in
range whose tile can see theirs adds its colour x energy x (1 - distance / range) ^ falloff), never below `sprite_min_light` 0.35, a
cold dim silhouette that still reads (the art style's readability rule). They stay unshaded sprites: Godot lights a billboard sprite from
behind, so a lit sprite in front of a torch-bearing party came out a silhouette lit by the wall torch beyond it.

| | Torch | Candle | Notes |
|---|---|---|---|
| Light | energy 1.6, range 9, falloff 1.5, the old party light's colour | energy 0.8, range 5, warmer | The party's light (`party_light.gd`, the Player's `Torch` node) shines as the brightest one held |
| Burns | 240 s (`burn_seconds`) | 600 s | Only while lit: held in a living hero's hand, or burning on the floor. The time left is on the stack (`ItemStack.burn_left`), so a light put away keeps it |
| Stack | 3 | 5 | Fresh ones only: a used light never stacks with fresh ones |
| Hand action | a weak swing: 1-2, -1 attack, +1-2 fire on a hit | a weak swing: 1, -2 attack | From the front row; the back row "can't reach" |

- **Wall sconces** (roadmap 7l.2; `DungeonMap.TORCHES` entries are `Vector4i(x, z, side, state)`, run state `sconce_state` / `sconce_seconds` /
  `sconce_seen`, saved under the dungeon's `sconces`): every wall torch is **lit**, **unlit with a torch** or an **empty bracket**. Floor 1 has 8,
  7 and 10 (the lists in `docs/design/expansion_design.md` section 2), the test room's light room two of each dark kind and a lit one.
  *Light an unlit one:* right-click it (the wall in front) with a lit torch or candle in a hero's hand ("Brother Felix lights the sconce."), or
  cast a Fireball at it (aimed down a corridor that ends in an unlit sconce, or any blast within a tile of one). It stays lit and nothing is used up.
  *Take the torch* (lit or unlit): left-click with an empty cursor. You get a torch with the time it has left (120 s, `LightConfig.sconce_torch_seconds`,
  for one the level started with) and the bracket is empty, its stretch dark. *Hang a torch:* left-click an empty bracket with a torch on the cursor
  (`ItemDef.fits_sconce`, the torch only): it lights that stretch for good, keeps the time it had (a fresh torch 240 s) and **loses none while it hangs
  there**; taken out it has that same time. **Torches are never made:** a sconce holds one real torch or none, taking it empties the bracket, and lighting
  one needs a flame it does not use up, so light, take, hang, take is a closed loop (smoke checks add up every torch-second in the game). The map shows a
  sconce once the party has seen it (a clear line within `sconce_see_range` 6), gold if lit, grey if unlit, dark if bare. A thrown torch lighting one
  A lit torch thrown so that it lands beside one lights it the same way (7l.4: `LightField` keeps the landed torch burning, `Dungeon.ignite_near`).
- **Curse zones** (roadmap 7l.3; `DungeonMap.CURSE_ZONES` = `{"id", "tiles"}`, the node `scripts/curse_zones.gd`, numbers in `data/light.tres` "Curse
  zones"): a place where flames die. In one (outside a Bless's pocket): a **held torch or candle sputters for a second** (the light flickers hard) **and goes
  out**, burning no time, and relights the moment the party leaves; put away and taken up again inside, it sputters again. A **sconce will not light** (right
  click: "The air here hates fire."; a torch hung in a bare bracket there stays unlit; a lit one goes out; **this reaches 2 tiles past the zone's tiles** (`sconce_reach`, as far as the haze looks), so the wall torches along its edge go dark too, and so does every other light fixed in the world there: the candle in a wall niche (its picture swaps to `art/decals/niche_out.png`, a flame-less one made by `tools/art/gen_niche_out.py`, and its light is hidden) and a burning torch lying on the floor: `DungeonMap.curse_zone_near`, `Dungeon.sconce_blocked` / `light_blocked`; **held flames** still only die on the zone's own tiles, so the party can walk up to the haze with its torch), a **burning torch lying or thrown there goes out**
  (`LightField.drop` fizzles it, cold, with its time) and **oil** and braziers (not built) ask `Dungeon.flame_blocked(cell)`. `ItemDef.curse_proof` (the
  Unquenchable, not built) and spell light are untouched. **Bless makes a pocket:** `SpellDef.pocket_seconds` 20, the tile the party stood on and the tiles
  beside it (`zone_pocket_radius` 1): flames light and live there; when it ends whatever still burns inside goes out. **Nothing is said until a flame dies**,
  then "The air here hates fire." (and a banter remark, event `flames_snuffed`). **The look is "it eats light", not poison gas** (`docs/art_style.md`: curse green, but darker and murkier): a murky **fog**
  (PixelLab VFX, `art/spells/curse/fog_sheet.png`, normal blending so it darkens the floor, unshaded, two patches a tile, a little wider than the tile) that
  **creeps in from the zone's edges** (`fog_creep_seconds` 6: the tiles beside open floor fill first, the middle last), swells round the party while a held
  flame sputters, and a flame that dies in the world leaves a **wisp** curling up (`art/spells/curse/wisp_sheet.png`, `wisp_seconds`). A flame in a hand
  **bends and gutters** (drops out now and then) with a wisp curling round it during its second (`party_hud._gutter_flame`). **The edge glow**
  (`curse_vignette.gd`, `shaders/curse_vignette.gdshader`, over the view, under the frame): a slow yellow-green vignette in stepped, dithered bands (never
  a smooth ramp, never red or sharp, so never the damage flash) that creeps in over `vignette_in_seconds` 3.5 while the party stands in a zone, starts at
  `vignette_min` and **thickens the longer it stays dark** (full after `vignette_full_seconds` 40), and breathes gently (`vignette_pulse`, `_hz`).
  **A Bless's pocket**: the fog shrinks and slides off the pocket's tiles in `fog_recoil_seconds` 0.7, the glow pulls back in `vignette_pull_seconds`, and
  for the last `pocket_warn_seconds` 4 both creep back as a warning (the glow to `vignette_warn` 0.5), the fog fully a couple of seconds after. **Reduce flashing**:
  one still fog frame, no flicker, and a steady vignette with no breathing. Every strength, colour and time is in the "Curse zones" group of `data/light.tres`. A puzzle effect `clear_curse_zone` lifts a zone
  for good (the run flag `curse_zone.<id>.cleared`, saved). `GameEvents.entered_curse_zone` / `left_curse_zone` (banter lines for both). **Nothing above tier 1
  may be placed in a zone:** the builder warns when the level loads (`DungeonMap.zone_tier_violations`). Floor 1 has the cave's (over x 6-10, y 15-19
  and lifting when its three rats die; a zone's reach (2 tiles) stops at walls); the test room's light room has one over its east end and the backslash key lifts it or puts it back.
- **Fighting in the dark** (roadmap 7l.6): a hero's weapon blow (swing, throw, shot) has -10 percentage points to hit when no light reaches the party's tile beyond the ambient (`Party.tile_is_lit`: the party's own light, a wall torch or floor flame with a clear line, a spell's glow). Spells and monsters are unaffected.
- **Throwing a torch** (roadmap 7l.4; `ItemDef` torch `throw_damage_min/max` 1-3): **shift+click the hand** that holds a lit torch (`Party.act(slot, hand, true)`:
  a plain click still swings it, and shift+click also throws a dagger from the front row; a quick slot still swaps a light into a hand). It flies up to 4 tiles
  (`MISSILE_RANGE`, the thrown-weapon code `_do_throw`) with its light (a light rides the flying sprite, `Dungeon.show_throw`), the usual hit roll,
  and on a hit does 1-3 **fire** (a crit may double it; `result.fire`: a doused monster takes the +6 and burns), and a monster that `fears_fire`
  recoils from it. It then **burns where it lands** (`LightField.drop`, the same node that keeps a slipped torch burning: it keeps the burn time it had,
  never merges into a pile, lights a slick it lands on, and is put out at once by a curse zone, or its 2-tile reach, and can then be picked up cold).
  Monsters that fear fire will not step onto its tile (`Dungeon.fire_at`). **Picking it up sends it home** to the hand it left like any thrown piece
  (`ItemStack.origin`, `Party.return_to_origin`: a lit torch in a hand is lit). **A candle cannot be thrown** (no throw damage). A torch snuffed in a
  curse zone is thrown cold.
- **Holding:** a light works only in a hand, and it takes that hand. Several held: the brightest counts, plus 10% of it for each extra
  light, at most +20% (`extra_light_bonus`, `extra_light_cap`). A dead hero's light goes out (it neither shines nor burns).
- **Quick slots** take torches and candles. Clicking one puts it lit into a hand: the one already holding a light, else a free one, else
  the second hand. A single light swaps with what was there, which waits in the quick slot (so the next click brings the shield back and
  puts the light out, keeping its time); from a stack of several, one comes off and the hand's item goes into the backpack.
- **Running out:** in its last 15 s (`gutter_seconds`) the flame flickers hard and its hand bar blinks (not with Reduce flashing), then
  "{name}'s torch gutters out." and the stub is gone. A thin bar along the foot of the hand slot shows the time left; a PixelLab flame
  plays over the icon while it is lit.
- **Fire:** a torch's landed blow adds 1-2 fire damage. A monster with `MonsterDef.fears_fire` (both slimes; the rat when it exists)
  recoils: a swing it had started is lost, its next blow comes 1 s later (`recoil_delay`), and it backs off one tile if the tile behind
  it is free. "The slime recoils from the flame."
- **Critical fails:** a missed torch swing can slip like any melee weapon (half of the 8% fails): the torch rolls onto the tile in front
  still burning ("It rolls away, still burning."), and the light is there now, not with the party (`light_field.gd`, 70% of its
  energy). It burns down there; burned out on the floor it is gone. Picked up, it goes back to the hand it slipped from, lit again.
- **News:** `GameEvents.light_out(hero)` when a held light burns out; `light_changed(level)` when the party's light really changes (0 is
  dark, else the brightest's energy with the bonus), never as it flickers, never for a new run or while a save loads.
- **Saving:** each stack's burn time (`burn`) and whether it lies burning on the floor (`burning`); burning floor lights are lit again
  after a load. An older save has none (fresh lights).
- **Start:** the Cleric holds a lit torch and carries two candles in a quick slot.
- **Banter:** `light_taken` (the Cleric with a torch: "I am a priest, not a lamp."), `light_out` (the Fighter, in a fight: "Brilliant.").
- **Why these numbers:** a torch lasts about one long stretch of the floor, a candle about the floor but barely lights past the next
  tile, so a party in a hurry burns torches and a careful one walks by candle. The fire is a nudge (a slime backs off, it doesn't run).
- **Not built yet:** wall sconces, curse zones that snuff flames, throwing torches, oil, monsters that avoid fire (roadmap 7l.2-7l.6).
- **Braziers** (7e.3): an iron bowl on a floor tile, dark or burning. **Solid:** neither the party nor a monster can step onto it, but sight and missiles pass; a burning one is a light of energy 1.4, range 7,
  until snuffed. **Lit only by** a torch taken from a wall sconce, held burning in a living hero's hand (a click on the tile in front with an empty
  cursor), or a Fireball aimed at it or passing or bursting within a tile. The party's own torches and candles, a thrown torch and
  burning oil do not light it.
  **Snuffed by** an empty-handed click (an item lying on the tile is picked up first). It will not light in a curse zone, and one a zone
  covers goes out. Saved.
- **Darkness runes** (7e.4): a ring of runes on a wall that shows only while no light reaches the floor tile in front of it beyond the
  dark's own: no held torch or candle in reach, no lit sconce or brazier, no spell in flight. It comes in over a second. Once fully
  shown, a click or F opens the wall, for good. Saved.

### Floor 1's puzzles

Roadmap 7e.7. Each pays 50 XP; none is needed to reach the stairs. (The other two are older: the nook's blessing and the rats' cave.)

- **Room 7, two dead fires.** The closet door (18,2) is warded: no hand or key opens it until the braziers at (18,4) and (20,4) both burn.
  The nearest wall torch hangs unlit in room 2, at (19,9); a Fireball does it too. A sign by the door says so. Inside: three healing
  potions, two flasks of oil, a bedroll and the Tower Shield.
- **Room 6, the purge.** Stepping in seals the door (15,19) and the plate's gate (19,21) until nothing in the room lives: a skeleton, a
  guard and an acid slime. Then a chest rises at (17,20) with an Ember Stone and two healing potions. (The stone keeps the place of the
  Penitent's Mace, 7g.6.) Being sealed in pays nothing; clearing the room does.
- **Room 4, what the light hides.** Snuff the braziers at (12,19) and (14,17) and put every flame away: runes show on the north wall at
  (13,17), and touching them opens (13,16), a short way out to the long corridor.
- The design page had room 7's braziers at (18,3) and (20,3). A brazier is solid and those tiles are in front of the two closet doors, so
  they stand one tile south.

## Oil and fire

Roadmap 7l.5; the numbers are in `docs/design/expansion_design.md` section 2 and live in `data/light.tres` ("Oil"), the code is `scripts/oil_field.gd`
(the node "Oil", `Dungeon.oil`), `Party._throw_oil` / `_oil_weapon` / `burn_party`, and `Monster.take_hit`.

| | Number |
|---|---|
| Flask of oil (`data/items/oil_flask.tres`, `ItemDef.is_oil`) | Stacks to 3. A quick slot or a hand takes it; clicking it throws it |
| Oil slick | Lasts until lit or 120 s (`slick_seconds`) |
| Burning tile | 6 s (`burn_seconds`); 2 fire a second to a monster on it, 1 a second to each hero when the party stands on it (source `"fire"`); a light of energy 1.2, range 6 in the `sprite_lights` group |
| Doused monster | 30 s (`doused_seconds`); the next fire that touches it does +6 and sets it burning: 2 a second for 3 s (status `burning`) |
| Oiled weapon | The next 3 landed melee hits do +2 fire (`oiled_hits`, `oiled_bonus`) |

- **Throwing.** A hand or quick-slot click throws a flask (`Party._throw_oil`, the hero's action cooldown, one flask spent). **At a monster in line**
  (within `MISSILE_RANGE` 4): it bursts on it and the monster is DOUSED (`try_status` on the tier table's row `doused`: 100% at every tier, slimes and
  the Warden included; a wall monster is immune, "The oil runs off"). **Otherwise it is thrown AT THE FLOOR: it always lands on the tile in front, never
  under the party**, and leaves a slick there (more oil on a slick makes it a fresh 120 s). Refused, and nothing spent, with no room to throw or while
  **the party stands in a curse zone** ("The air here hates fire. The flask stays corked."). The splash is a PixelLab VFX (`art/spells/oil/burst_sheet.png`).
- **Lighting a slick** (`OilField.ignite`, the news `GameEvents.oil_ignited(cell)`, "The oil catches!" if the party sees it): **a Fireball** (its blast lights
  every slick within a tile of where it lands, `spell_effects.explosion`), **a lit torch's swing at that tile** (`Party._melee`: hit or miss), and **a burning
  torch lying on it** (a slipped one, or one thrown there: `LightField.drop`; a thrown torch does exactly that). A slick in a curse zone will not catch,
  and neither will a doused monster there.
- **A burning tile** shows PixelLab flames (`art/spells/oil/flames_sheet.png`) and lights its surroundings for 6 s. Each second it does 2 to a monster
  standing on it (a doused one catches and takes +6) and 1 to each hero if the party is on it; someone remarks on the party's own fire (banter
  `walked_into_fire`). **Monsters that fear fire** (slimes, acid slimes, plague rats) **will not step onto a burning tile or a tile with a burning
  torch** (`Dungeon.fire_at`, `Monster._can_enter`): a one-wide corridor with a burning tile is a wall to them for 6 s. Intended: it is what oil is for.
- **Doused** (`data/statuses/doused.tres`, no effect of its own but a darker tint) **and burning** (`data/statuses/burning.tres`: 2 a second, flames on the monster)
  are `StatusDef`s with rows in `data/tiers.tres`. A hit counts as FIRE when it carries `fire: true`: a Fireball (`SpellDef.fire`), a torch's flame, oil on a
  weapon, or standing in burning oil. Fire on a doused monster: +6 damage, `doused` ends, `burning` begins; fire on a plain monster does only its own damage.
- **Oil on a weapon:** use a flask on a hero (the inventory's shift+right-click: `Party.use_item` -> `_oil_weapon`, which needs a weapon in a hand and
  refuses a second coat): the next 3 landed melee hits do +2 and count as fire (so they light a doused monster). Saved per hero (`oiled`).
- **The trap combo:** a monster held by a bear trap on a slick can be lit and takes 2 a second while it burns; with a Fireball on a doused Warden that is
  about 20 damage (+6 and the burning) for one flask, one trap and 6 mana. Intended: the best trick in the game.
- **Saving:** slicks and burning tiles (with the time left) are saved under the dungeon's `oil`; doused and burning monsters ride on their `statuses`;
  an older save has none.

## Levelling

**Changed 9 Dec 2026 (replaces the numbers in the tables below where they differ):** levels go to **20**, about four a dungeon
floor over five planned floors. One XP curve everywhere: 0, 100, 250, 450, 700, then 250 more for each level (level 20 at 4450).
Each level gives **5 ability points** (95 by level 20). The "each level" gains apply at every
level; the level 2 extras come again at 6, 10, 14, 18 and the level 4 extras at 8, 12, 16, 20. What a point does and the cap on
a score were changed again on 23 Dec 2026: see "Ability scores and points" (every point a small step, a score at most its
starting value + 40).
Monsters follow the old table up to level 5, then gently: +10% HP a level, +1 attack every fourth level, +1 damage every third,
+1 defence every sixth (a skeleton at 20: 38 HP, attack 8, defence 5, damage 8-13).

Roadmap phase 7i. **Built:** shared XP, the curve, the gains, levels that wait until the player asks for them at a camp (7i.2), levelling up by the fire (7i.3), the level 3 perks (7i.4), and level-up banter with the perks on the character sheet (7i.5). The perk ladder (levels 3, 5, 9, 13, 17, a pick of two from 5) is below. The source is `docs/design/expansion_design.md` sections 2 and 3 "7i".

**XP** is one number for the whole party, shared by everyone, dead or alive. Clever play earns as much as fighting.

| Source | XP |
|---|---|
| Kill, tier 1 / 2 / 3 / 4 | 10 / 25 / 150 / 400 |
| Ambush survived (all its monsters dead) | 60 |
| Puzzle solved | 50 |
| Secret found (a hidden room opened) | 40 |
| Legendary found | 30 |
| Remains searched | 5 |

**Level curve** (levels 1 to 20, one curve everywhere, `Levelling.CURVE`):

| Level | 1 | 2 | 3 | 4 | 5 | 6 and on |
|---|---|---|---|---|---|---|
| Total XP | 0 | 100 | 250 | 450 | 700 | +250 a level (4450 at 20) |

Floor 1 as designed holds about 930 XP: level 5 for a thorough party. Each floor after it is meant to give about four levels, over five planned floors.

**Gains** (fixed, never rolled; the "Each level" column applies at every level, the others are added at that level):

| Hero | Each level | Level 2 | Level 3 (perk) | Level 4 | Level 5 (perk, floor 2) |
|---|---|---|---|---|---|
| Fighter | +6 HP | +1 attack | Follow-through | +1 defence | Stand fast or Cleave |
| Cleric | +5 HP, +2 mana | - | Firm hand | +1 defence | Turn Undead or Shared grace |
| Thief | +4 HP | +1 attack | Light fingers | +1 attack | Backstab or Quick hands |
| Mage | +3 HP, +3 mana | - | Deep breath | +1 defence | Wide blast or Thrift |

**Perks at level 3** (one line each on the character sheet; the later ones are in "The perk ladder" below):

- **Follow-through** (Fighter): a landed blow has a 20% chance to halve his wait.
- **Firm hand** (Cleric): Heal restores half as much again.
- **Light fingers** (Thief): monsters drop loot half as often again; her traps never break.
- **Deep breath** (Mage): his mana returns a quarter faster.

How they work in the game: Follow-through is rolled on each landed melee blow (not throws or shots) and the log says "{hero} follows through."; Firm hand multiplies every healing spell the Cleric casts, Wisdom bonus included, rounded up; Light fingers raises every monster's drop chance by half while the Thief is alive (whoever lands the kill), and a bear trap she set never snaps its spring; Deep breath shortens the Mage's 6 s a point to 4.8 s. Each is data (`data/perks/`), shown on the level-up screen (with a choice of two where a class offers two perks at one level: the player picks, and the pick is saved) and on the character details panel.

### The perk ladder (agreed 23 Dec 2026)

**A perk at levels 3, 5, 9, 13 and 17 for every class.** Level 3 stays one perk (the four already built). **From level 5 every
perk level offers two, and the player picks one** on the level-up screen's choice panel (the pick is saved; SKIP ALL or a rest
ended takes the first). So a level 17 hero has five perks, four of them chosen, and two Fighters can play differently. Every perk
is small, none is needed to finish a floor, and each one is a number that an existing system already reads (`Party.perk_value`),
so nothing is a special case. Each has a name, the rule (the tables below; the panel shows it in 54 characters or fewer, so it
fits three lines beside its rival) and one line the hero says when it is learned (their own voice, `docs/tone.md`, at most
40 characters).

**Changed from the old plan:** "A fifth spell" for the Mage is dropped, because the spellbook already holds five spells (Magic
Missile, Shield... the five in `spellbook.tres`); his level 5 is a choice like everyone else's. Stand fast cannot mean "not knocked
back", because nothing in the game knocks a hero back; the nearest thing is the tentacle's drag, so it uses that.

**Fighter (Brannoc)**

| Level | Perk | Effect | His line |
|---|---|---|---|
| 3 | Follow-through (built) | A landed blow may halve the wait before the next (20%). | "Again. Faster." |
| 5 | Stand fast | +2 defence below half HP. No tentacle can drag the party while he stands. | "Not moving. Go round." |
| 5 | Cleave | A killing blow carries its leftover damage into a monster beside it. | "One swing. Two problems." |
| 9 | Draw their eye | A monster that can reach him and another hero hits him 3 times in 4. | "Over here. Aye, you." |
| 9 | Brutal | His critical hits do x2.5, not x2. | "Harder. That's the trick." |
| 13 | Second wind | Once a fight, falling under a quarter HP heals him a quarter. | "Not yet. Not today." |
| 13 | Iron gut | Food heals him twice as fast; no food or bite makes him sick. | "Ate worse than that." |
| 17 | Unbroken | Once between camps, a killing blow leaves him at 1 HP. | "Still standing. Annoyed now." |
| 17 | Executioner | +50% damage to a monster under a quarter of its HP. | "Finish it. Then dinner." |

**Cleric (Brother Felix)**

| Level | Perk | Effect | His line |
|---|---|---|---|
| 3 | Firm hand (built) | Heal restores half as much again. | "My healing has improved. You're welcome." |
| 5 | Turn Undead | His holy spells hold undead within 2 tiles for 3 s (the tier table decides). | "Back to your graves. Kindly." |
| 5 | Shared grace | His Heal also heals every other living hero for a quarter. | "The Light shares. I merely allow it." |
| 9 | Long blessing | Bless and Shield last half as long again. | "My blessings linger. Like my advice." |
| 9 | Quick prayer | The wait after each of his spells is a quarter shorter. | "The Light answers me first. Naturally." |
| 13 | Last rites | While he lives, a Scroll of Resurrection raises at full HP, and nobody is shaken. | "Up you get. Do say thank you." |
| 13 | Lantern bearer | Holy Light shines twice as long. | "Follow the light. Mine, specifically." |
| 17 | Miracle | Once between camps, a hero who falls is raised at a quarter HP 3 s later, while he lives. | "Not on my watch, my child." |
| 17 | Smite | +50% damage with any blow or spell against undead. | "The Light forgives. I hit." |

**Thief (Wren)**

| Level | Perk | Effect | Their line |
|---|---|---|---|
| 3 | Light fingers (built) | Monsters drop loot half as often again; their traps never break. | "Finders keepers. Always was." |
| 5 | Backstab | Their blow on a monster that has not yet struck the party is a sure crit. | "They never look behind them." |
| 5 | Quick hands | Their throws and shots: a third less wait. | "Faster. Nobody saw a thing." |
| 9 | Trapper | Their traps hold 1.5 s longer and bite for 2 more. | "Mind your feet. Not you. Them." |
| 9 | Dead eye | Throws and shots: +10% to hit and +2 damage. | "Name the spot. Small fee." |
| 13 | Second pocket | A monster they kill rolls its drop twice. | "Two pockets. Both full." |
| 13 | Nimble | A monster's blow at them misses outright one time in seven. | "Wasn't there. Never was." |
| 17 | Assassin | +25 crit against a held monster (over their own 25; the cap of 60 stays). | "Hold it still. I'll do the rest." |
| 17 | Shadow | No penalty fighting in the dark, and +10 crit there. | "Dark's cheaper than armour." |

**Mage (Fennick)**

| Level | Perk | Effect | His line |
|---|---|---|---|
| 3 | Deep breath (built) | His mana returns a quarter faster. | "Breathe in. Breathe out. Don't die." |
| 5 | Wide blast | Fireball's splash does three quarters, not half. | "Bigger. Technically, that is safer." |
| 5 | Thrift | Magic Missile costs 1 less mana. | "Cheaper casting. I did the sums." |
| 9 | Long hold | Hold Monster lasts half as long again. | "It stays held. Probably. Mostly." |
| 9 | Forked | Chain Lightning leaps to one more monster. | "It jumps further now. Oh no." |
| 13 | Mana shield | Half of any blow he takes comes off his mana while he has it. | "In theory the mana takes the hit." |
| 13 | Sharp mind | +8 crit with his spells. | "I know exactly where it hurts." |
| 17 | Arcane surge | A kill with a spell makes his next spell free. | "One down. The next one's free." |
| 17 | Quick study | His spell recasts (Hold Monster's 12 s) take half as long. | "I said I'd learn it faster." |

**Checked against the game.** Nothing makes a fight free: the biggest are Brutal (a crit 25% bigger; the Fighter crits 5 to 15%),
Executioner (only finishes what is nearly dead), Mana shield (spends the mana he fights with), Miracle and Unbroken (once between
camps, and a camp is a Hearth Coal or a bedroll). No perk passes a cap: hit stays 10-95%, crit 40% (60 against a held monster),
Charisma's 80/20 rule still holds (Draw their eye sets 75/25). Bosses keep their rules: Turn Undead and Long hold go through the
tier table, so the Warden is held rarely and briefly, as now.

**How it is built:** each perk is a `data/perks/*.tres` with `level`, `effects` (one or two plain keys) and a new `quote`
(his line, shown on the level-up screen when it is learned, instead of a banter line); `CharacterDef.perks` lists both of a pair
at the same level (the level-up screen already offers two side by side); the systems read `Party.perk_value(m, key)` where the
thing happens (blows, crits, spells, statuses, traps, drops, food, the grab, being hit); the "once between camps" perks keep a
run flag cleared by `camp_made`. The character details panel lists a hero's perks; in the test room K jumps a hero to just below their next perk level, and
camping (.) takes it on the real screen. Committed a class at a time.

**Rules**

- Each XP award is its own short log line, under the line for the event.
- A level waits, shown as a small warm mark on the portrait, until the player asks for it at a camp fire (a hero's bed, the fire itself, or LEVEL UP in a campfire's pop-up). Nothing levels by itself: not at the stairs, not by resting. XP is shared and kept, so waiting loses nothing.
- An interrupted rest keeps its levels.

**In the game:** XP is earned in every level, on the same curve. A secret is a cracked or corrupted wall that the level lists in `SECRETS` (floor 1: the west closet, the nook above room 3 and the skull door in the east corridor). At a camp the levels asked for land one hero at a time, with the gains counting up on the bedroll; a click skips, and a rest cut short (stopped, walked out of, or broken by a fight) still keeps every level already asked for. The stairs apply nothing: waiting levels go with the party. An ambush pays its 60 when its last monster dies. Searching a fallen adventurer pays 5. Numbers: `scripts/levelling.gd`.

## Holy Light (the Cleric)

Built on request. **6 mana, 50 seconds.** A pale gold light shines from the party, as bright as a torch, and counts as a held light for
everything (the dark's -10 to hit, sight); no curse zone puts it out, since it is not a flame. Recasting refreshes the 50 seconds.
While it shines, **undead** (skeletons, the skeleton guard, the zombie; never a boss, so not the Warden) will not step onto a tile
beside the party, and one already there backs a tile away; a cornered one still fights, and the party can strike them as ever.

## Monsters and the party's level

*Numbers changed on 9 Dec 2026: see the note at the top of "Levelling".*

Built after a playtest of the Demo Level: levelled heroes outgrew the monsters. **Every monster now matches the party's level**,
the highest level any hero has taken (a level still waiting for a camp makes nothing harder). Per level above 1:

| Party level | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Monster HP | x1.00 | x1.15 | x1.30 | x1.45 | x1.60 |
| Attack and damage (min and max) | +0 | +0 | +1 | +1 | +2 |
| Defence | +0 | +0 | +0 | +1 | +1 |

A monster already hurt keeps its share of HP when the level rises. Tiers, statuses, crits and pacing are unchanged. At level 5 a
skeleton has 20 HP, attack 5, defence 3, damage 3-8; the Warden 128 HP. Heroes grow faster than this (a Fighter's HP x1.8 plus
points), so levelling still helps, but it no longer outruns the dungeon. Numbers: `scripts/levelling.gd`.

## Ability scores and points

Roadmap 7i.6. **Built** (the rules and the "Allocate points" panel); numbers as changed on 9 Dec 2026, checked again on 22 Dec
2026 against levels 5 and 20. Every level gives points to spend on ability scores at the camp fire, on top of the fixed gains in
"Levelling".

**The six scores** are the character generator's (8b): Strength, Dexterity, Constitution, Intelligence, Wisdom, Charisma. Every
hero has all six (`CharacterDef`, copied into `Member.base` and saved per hero), starting at:

| Hero | Str | Dex | Con | Int | Wis | Cha | Key scores (gold marker) | Odd scores (a remark) |
|---|---|---|---|---|---|---|---|---|
| Fighter | 14 | 11 | 14 | 8 | 9 | 10 | Strength, Constitution | Intelligence, Wisdom |
| Cleric | 11 | 10 | 12 | 10 | 14 | 12 | Wisdom, Constitution | Intelligence |
| Thief | 10 | 16 | 11 | 11 | 9 | 11 | Dexterity, Strength | Intelligence, Wisdom |
| Mage | 8 | 12 | 9 | 15 | 12 | 10 | Intelligence, Constitution | Strength |

**Every effect is counted from the hero's starting score, not from 10**, so an untouched party plays exactly as before. When the
generator (8b) rolls a score, the difference from these starting values counts in the same way (a rolled Constitution of 16 on
the Fighter is +2). This replaces the generator design's modifier table ((score - 10) / 2): one rule for rolled and spent points.

**Points** (changed 23 Dec 2026 so that every point does something: until then bonuses came every 5 points and a score could
reach 100, so 4 points in a score showed nothing)

- **5 points a level** (`Levelling.POINTS_PER_LEVEL`): 20 by level 5, 95 by level 20.
- **A score can rise at most 40 above the hero's starting value** (`Levelling.SCORE_ROOM`, `Levelling.score_cap`): the Fighter's
  Strength stops at 54, the Mage's Intelligence at 55, a rolled 16 (8b) at 56. 95 points fill two scores and leave 15 for a
  third, so every level 20 build is a mix. Points only go up; no score is ever lowered.
- **Points can be saved** for a later camp (LATER), shown by a mark on the portrait.

**What the points do: a small step on every point, in a repeating cycle** (`Levelling.score_gains`, applied in
`HeroStats.apply_scores`; counted above the starting score):

| Score | Point 1 | Point 2 | Point 3 | then again | At the cap (+40) |
|---|---|---|---|---|---|
| Strength | +1 max damage | +1 min damage | +1% to hit | ... | +14 max, +13 min damage, +13% to hit |
| Dexterity | +1% to hit | +1% crit | | (a 2-point cycle) | +20% to hit, +20% crit (crit still capped at 40%) |
| Constitution | +1 max HP | | | every point | +40 HP |
| Intelligence (Mage) | +1 max mana | +1 max mana | +1 spell damage | ... | +27 mana, +13 spell damage |
| Wisdom (Cleric) | +1 max mana | +1 max mana | +1 healing | ... | +27 mana, +13 healing |
| Charisma | 1% of a monster's blows moved to the other hero it can reach | | | every point | the 80 / 20 limit is reached at 30 |

Intelligence and Wisdom do nothing for a hero without that kind of magic (the panel says "No use"). Strength's damage goes
on melee blows, fists and throws; bows, slings and spells get nothing. Hit stays within 10-95%, crit under its 40% cap,
healing applies to heal spells only. The game has no carry weight, shops or disarming, so Charisma stays a quiet score.

**At the camp fire:** the points are spent on the level-up screen's own page. After a hero's gains, NEXT turns the page to
"Allocate points" for that hero: their portrait on the left with HP, mana (casters), damage, to hit and crit under it, changing
as the points move; on the right the six scores with - and + (Shift+click moves 5), each with what its next point gives under it ("Next: +1 min damage", "At its limit.", "No use: not a mage."), the class's key scores marked with a small
gold square (a suggestion, nothing more), and the points left; across the foot, the hovered score's one-line hint. Nothing is
spent until CONFIRM (or Enter; a stray Space spends nothing); RESET puts the points back; LATER keeps them. Then the next hero's
level, or the next hero with points. A bed click or SPEND POINTS opens the same page for saved points. The rest waits meanwhile.
A point in an odd score gets a remark (banter event `odd_score`). The character sheet lists the six scores (spent ones in
colour) and the allocated total ("Spent 10 Left 5"). Numbers: `scripts/levelling.gd`; effects: `HeroStats.apply_scores`; the page:
`scripts/points_panel.gd` on `scripts/level_up_screen.gd`.

**Checked against the game** (monsters as they scale: level 5 HP x1.6, defence +1, damage +2; level 20 HP x3.1,
attack +5, defence +3, damage +7):

| Level | Build | What it gets | Against what | The old rules |
|---|---|---|---|---|
| 5 | Fighter, 20 in Strength | Long sword 11-16, +6% to hit | Warden (128 HP): about 10 blows | 8-13: about 12 |
| 5 | Thief, 20 in Dexterity | +10% to hit, crit 24% (32% with a dagger) | Fodder dies in 1 to 2 blows anyway | crit 18% / 26% |
| 5 | Mage, 20 in Intelligence | 38 mana, Fireball 11-17 | 6 Fireballs a pool | 32 mana (5 Fireballs), 9-15 |
| 5 | Cleric, 20 in Wisdom | 32 mana, Heal 10-16 | 8 Heals a pool | 26 mana (6 Heals), 8-14 |
| 20 | Fighter: Str 40, Con 40, Dex 15 | Long sword 17-23, to hit capped at 95% vs the Warden, 184 HP | Warden (248 HP): about 13 blows; troll (14-19 a blow): 11 blows to fell him | all Str: 21-26, 144 HP |
| 20 | Fighter with the Azure Brand | 21-27 plus a tenth as fire | Warden: about 10 blows | 22-28 plus fire |
| 20 | Thief: Dex 40, Str 40, Con 15 | Dagger 15-20, +33% to hit, crit 34% (40% with a dagger, the cap) | Skeleton (38 HP): 2 to 3 blows | crit 30% / 38% |
| 20 | Mage: Int 40, Con 40, 15 spare | 96 mana, Fireball 18-24, 111 HP | Warden: about 12 Fireballs | all Int: 103 mana, 22-28, 71 HP |
| 20 | Cleric: Wis 40, Con 40, 15 spare | 75 mana, Heal 17-23, 159 HP | About 18 Heals a pool | all Wis: 82 mana, 21-27 |

The early levels get a little stronger per point (the point of the change), the top end a little weaker in any one score and
sturdier overall, because the cap forces a mix. No build reaches 100% to hit or passes the 40% crit cap, and nothing makes a
monster, legendary or the Warden harmless. No change to monsters is needed.

**Old saves.** A save made before 23 Dec 2026 (each hero saved without `scores` 2, `Levelling.SCORES_VERSION`) gives every
spent point back on loading (`Party._refund_scores`): the scores return to the starting values, the points wait unspent, and
the log says "The rules for ability points have changed. Spend them again at a camp." A point now buys something different,
so handing them back is the only conversion that is fair to every build; nothing is lost.


## The party screen: rolled scores

Roadmap 8b. **Built:** the screen (8b.2), the scores (8b.3), and names and portraits (8b.4: a name of up to 14 letters, typed or from `CharacterDef.random_names`; three portraits a class, `scripts/portraits.gd`). All of it is
saved with the hero, and Restart starts again with the same people, after loading a save too (8b.5). The idea is in `docs/design/expansion_design.md` section 3
"8b": the party starts as the ready-made four, Play is lit from the start, and any hero's name, portrait and scores may be
changed first. No races. That page's formula table ((score - 10) / 2) is **out of date**: the rules here replace it.

- **Class (C.1):** the arrows on a card choose between the three classes of that hero's role (front, healer, sneak, caster). A new class
  brings its own name, portrait and scores. Stats, gains and key scores of all twelve: `docs/design/new_classes_plan.md` section 3.
- **Rolling (changed 26 Dec 2026):** each score is rolled on its own, 4d6 drop the lowest (3 to 18), and may be rolled once more. The
  second roll stands, better or worse. (They used to roll all six together, as often as the player liked.)
- **5 points to add** once all six are rolled, one at a time, none taking a score above 18. PLAY says once if any are left; they
  are lost if not added. Someone who rolls again anything under 12 ends at about 80 in all, 85 with the points, against 66 to 69
  for the ready-made heroes: about three levels' worth of points.
- **RESET** puts the ready-made scores back and gives no rolls back; TAKE BACK undoes it. Closing the window, or another class and
  back, gives none back either (each class has its own two rolls a score). Leaving for the menu starts afresh.
- **Key score:** the class's first key score must be 9 or more, points included, or PLAY refuses with a line:
  Fighter Strength, Cleric Wisdom, Thief Dexterity, Mage Intelligence.
- **What a rolled score does:** the same as spent points ("Ability scores and points"). Only the difference from the class's
  ready-made score counts, so the ready-made four play exactly as today.
- **Below the ready-made score** the same steps are taken away, in the same order: a Fighter with Strength 12 (2 under) loses
  1 from his maximum and 1 from his minimum damage; one with Constitution 10 loses 4 HP. Damage never falls under 1, nor crit
  under 0. Rolled and spent points make one total: points spent on a low score first win back what the roll took.
- **The cap** is the rolled score + 40, so the game must remember what was rolled apart from what was spent.
- **Not rolled:** attack, defence, speed, starting gear and perks. They are the class's.

**The ready-made scores give today's numbers** (bare-handed, no gear; crit includes Dexterity's share):

| Hero | Str | Dex | Con | Int | Wis | Cha | HP | Mana | Attack | Defence | Damage | Crit |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Brannoc (Fighter) | 14 | 11 | 14 | 8 | 9 | 10 | 30 | - | 4 | 4 | 1-6 | 5% |
| Brother Felix (Cleric) | 11 | 10 | 12 | 10 | 14 | 12 | 24 | 10 | 3 | 3 | 2-6 | 3% |
| Wren (Thief) | 10 | 16 | 11 | 11 | 9 | 11 | 18 | - | 3 | 2 | 1-6 | 14% |
| Fennick (Mage) | 8 | 12 | 9 | 15 | 12 | 10 | 14 | 12 | 1 | 1 | 1-4 | 3% |

**How far a roll can move them** (worst: the key score at 9 and everything else at 3; best: six 18s; spell is spell damage or healing):

| Class | HP worst / best | Mana | Damage | To hit | Crit | Spell |
|---|---|---|---|---|---|---|
| Fighter | 19 / 34 | - | 1-4 / 2-8 | -5% / +5% | 1% / 8% | - |
| Cleric | 15 / 30 | 6 / 13 | 1-3 / 4-9 | -6% / +6% | 0% / 7% | -1 / +1 |
| Thief | 10 / 25 | - | 1-3 / 4-9 | -6% / +3% | 11% / 15% | - |
| Mage | 8 / 23 | 8 / 14 | 1-2 / 4-8 | -6% / +6% | 0% / 6% | -2 / +1 |

An accepted roll usually beats the ready-made hero in total (75 to 87% of rolls) but not in the key score (40% match it or do
better for the Fighter and the Cleric, 26% for the Mage, 15% for the Thief): a rolled hero is rounder, a ready-made one is
better at the job.

**In the game:** `Levelling.roll_scores` / `roll_refusal`, `HeroStats.apply_scores` (the steps up and down), the editor
`scripts/hero_editor.gd` on `scripts/party_screen.gd`. The scores wait in `PartySetup.scores` until `Party._ready`; each hero keeps
what they began with in `Member.start` (saved as `start`; an older save has the class's). Tests: `tests/party_screen_test.gd`.


## Making camp

Roadmap phase 7h. **Built:** making camp (7h.2), cooking (7h.3), rests that get broken ("Broken rests" below, 7h.4) and
campfire chats (7h.5) and floor 1's camp spots (7h.6).

**Floor 1 has three rests:** two bedrolls (on the body in the long first corridor, and in the warded closet by room 7) and the Hearth Coal (the corridor south of room 5).
Its two camp spots are in rooms whose every way in is a door or a gate: room 3 at (14,11), for the first half, and room 6 at (17,19),
past the Warden, once the room is purged and the Horned Knight behind its west door is dead. A bedroll works anywhere quiet; the ash only
makes a broken rest rare. A door the party has opened stays open: there is no shutting one by hand.

**Campfire chats (7h.5)** change no numbers. 4 s into a rest the heroes talk, and in about a third of rests once more at 14 s, a line
every 2.5 s. No chat comes twice in a run until all that this party can have are used up; the softer ones are one pick in five.
What happened since the last camp (a hero raised, one still dead, a legendary sword, a broken rest, food just cooked) comes first. A
chat breaks off when the rest ends or the fire spits, and waits while a level-up or the points page is open. **The hint:** 5 s
after a fight, if the living have half their HP or less between them, the party may camp on that tile and has a bedroll or a fire
beside it, the Fighter asks for a fire (even odds, at most once in 5 minutes).

| | Number |
|---|---|
| Making camp | 1 bedroll, or nothing at a campfire. No tinderbox. |
| Refused | in a fight, a living monster within 4 tiles or in sight within 12, an armed ambush trigger within 2, a sealed room, a monster's grip |
| A whole rest | 30 s on screen; HP and mana climb evenly to full; stop at any time and keep what you have |
| Clears at once | the Cleric's "shaken", sickness, spell recasts; the rest of a running meal or poultice is healed at once |
| Gives back at once | uses per rest and the "once between camps" perks |
| Stands still | burn time of every light, food, the slow mana regeneration; set traps stay set |
| Does not | raise the dead, or level anybody up unasked |
| Saves the game | when it runs its course or is stopped; not when it is broken |
| Cooked food | never makes anybody sick. Rat meat: 12 HP over 6 s (raw 6 over 6). Toasted bread: 9 HP over 4 s (mouldy 6 over 8). |

- **Making camp.** One **Bedroll** (`data/items/bedroll.tres`, `ItemDef.makes_camp`, a consumable that stacks to 3) used from a hand, a quick slot or the
  pack, if `Party.camp_refusal()` says "" (the log says why not and nothing is spent): not in a fight (`Party.fight.in_fight`), no living monster within
  4 tiles (a square, `CAMP_MONSTER_REACH`) or in sight within 12 (`CAMP_SIGHT_REACH`), no armed ambush trigger within 2 (`CAMP_AMBUSH_REACH`;
  `DungeonMap.ambush_trigger_near`), and not shut in by a seal (a sealed room or its doorway: "The doors are sealed."). There is no tinderbox.
- **The rest** (`scripts/camp.gd`, group `camp`, canvas layer 3 over the 3D view): the view is covered by a near-black camp screen round a small fire with
  a bedroll for each hero (portrait on the pillow, name, HP and mana bars). For 30 s (`REST_SECONDS`) every living hero's HP (whole points) and mana climb
  evenly from where they began to full. The dead are not raised. The corner map is hidden meanwhile.
- **It ends** at 30 s, by the STOP RESTING button, by any step or turn (`Player.command` asks `Camp.consumes_move`; the key that did it goes no further and
  a held key stays spent for 0.35 s) or when a fight starts (`GameEvents.camp_ended(true)`). Everything gained is kept. **A camp that ends by itself or by
  Stop saves the game** (`SaveGame.save`; refused in the test room and built levels, quietly). An interrupted one does not.
- **Beginning a camp also:** clears the Cleric's "shaken", everyone's sickness and their spell recasts, gives the rest of a running meal's healing at once,
  and starts `Party.camping`: burn timers stop (held lights `_tick_lights`, lights lying burning `light_field.gd`), meals and the slow mana regeneration wait.
- **Bedrolls** are buttons: a click opens that hero's pack and character sheet (`inventory.show_screen`, which pauses the game and so the camp). A hero with a
  level waiting says so on their bedroll, and a click there takes it (see "Levelling"). The rest's clock waits while a level or points page is open.
- **Camp spots** are STRUCTURES entries `{"cell", "kind": "camp_spot"}` (old ash on the floor, `art/camp/ash.png`; `DungeonMap.camp_spot_at`): places where a
  rest is rarely broken. Once seen it is a small fire on both maps.
- **At a campfire** (click it, MAKE CAMP) the same rest costs no bedroll. **A Hearth Coal** takes the party to a safe room with a fire of its own and brings them
  back to the tile they left; nothing ever breaks a rest there.
- **Cooking** (7h.3): while camped, food whose `ItemDef.cooks_into` is set can be cooked: the **COOK (n)** button cooks every such stack the party carries (hands, packs, quick slots, the fallen's too), one stack every 0.8 s, each with a sizzle (`art/spells/cooking/sizzle_sheet`, a PixelLab VFX burst of sparks and smoke, and `audio/sfx/sizzle.wav`) and a log line ("Wren cooks the rat meat."); or hold the food on the cursor and click the fire. A cook burns the food 15% of the time (the line "Wren burns the rat meat. Nobody mentions it.", the same result). Cooking keeps the count. What it makes: **raw rat meat** (6 HP over 6 s, 50% sickness) becomes **Cooked Rat Meat** (12 HP over 6 s, none); **mouldy bread** (6 HP over 8 s, 35% sickness) becomes **Toasted Bread** (9 HP over 4 s, none). Nothing else is cookable yet: another food is made cookable by giving it a cooked item and a `cooks_into`. `GameEvents.food_cooked(def, hero)`. Cooking needs a camp (the button and the fire exist only on the camp screen).
- **News:** `GameEvents.camp_made` and `camp_ended(interrupted)`. Test room: the camp survival station (T "Campfire"): bedroll in front, ash on the spot, a 3D camp
  (`camp_site.gd`) and the keys `,` (wound, drain and sicken the party) and `.` (make camp without bedroll); the H overlay shows `CAMP MAY CAMP` or why not.

### Broken rests

Roadmap 7h.4. The numbers, the tiles and the monsters are in `scripts/broken_rest.gd`; `scripts/camp.gd` rolls and runs the show.

| Where the party rests | Chance at each roll | Over a whole rest |
|---|---|---|
| A camp spot, or beside a campfire | 3% | about 1 rest in 11 |
| A dead end | 6% | about 1 in 6 |
| Anywhere else | 12% | about 1 in 3 |
| The Hearth Coal's room, and anywhere in the Gauntlet | never | never |

- **Three rolls a rest,** at 10, 20 and 30 s of resting, with the combat dice. Nothing ever comes in the first 10 s, and no roll falls while a level or points
  page is open. The roll at 30 s comes before the rest ends, so by then everybody is healed.
- **A dead end** is a tile with only one way off it: walls or shut doors on the other three sides.
- **A necromancer's minion keeps watch:** with one standing when the party lies down, every chance is halved.
- **Never two rests running.** After a broken rest, the next one to last 10 s is left alone from start to finish. That is saved (run flag `camp.broken`).
- **What comes:** one or two tier 1 monsters (even odds), each a plague rat, slime, skeleton or goblin, scaled to the party's level as usual. They appear 2 steps
  away on a free tile the party can see, in front of them if there is one. If there is no such tile, nothing comes.
- **They pay no XP and drop nothing,** so a free campfire can't be farmed, and a short level's XP still adds up. They belong to no puzzle, gate or ambush
  (`Monster.intruder`, saved).
- **What the party sees:** the fire spits for 0.6 s (stopping then does not dodge it), the view cuts back to the dungeon, a short sting plays (`rest_sting`) and the
  fight is on. No ambush build-up. Banter is quiet until the fight is over, then somebody grumbles (banter event `rest_broken`).
- **What the party keeps:** the healing so far, any level taken, whatever was cooked. The bedroll is spent, and the game is not saved.
- The dead stay dead, corpses stay (only a whole rest clears them) and a minion falls apart, as when any rest ends.
- **Test room:** `.` makes camp; `.` again while resting breaks the rest. Tests switch the rolls off with `Camp.undisturbed`.

