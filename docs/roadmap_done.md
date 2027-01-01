# Roadmap: finished phases

Phases whose every step is done, moved here from `docs/roadmap.md` with their prompts (CLAUDE.md "Roadmap"). The newest is at the bottom.

## Phase 7i: Levelling up

The party grows stronger as they survive. XP is earned for clever play as well as fighting, and levels land at the campfire.

Updated 18 Nov from docs/design/expansion\_design.md (sections 2 and 3 "7i"): level 3 at the stairs for most parties, 4 for thorough ones; level 5 waits for floor 2. Everyone shares XP, dead or alive. Do Foundations Steps 7 and 8 first.

- [x] 7i.1 Levelling rules into the combat page
- [x] 7i.2 Shared XP
- [x] 7i.3 Level up at the campfire
- [x] 7i.4 Class perks
- [x] 7i.6 Ability scores and points (built on request: 5 points a level (3 when first built), spent at the camp fire)
- [x] 7i.5 Banter, character sheet and saving

**7i.1 prompt (Levelling rules into the combat page)**

```
Copy the XP table, the level curve, the per-level gains and the perks
from docs/design/expansion_design.md section 2 (and the rules in section
3 "7i") into docs/combat_design.md and the blueprint artifact. No code.
```

**7i.2 prompt (Shared XP)**

```
Do Foundations steps 7 and 8 first if they are not ticked.

Add shared party XP, following docs/design/expansion_design.md sections
2 and 3 "7i".
- Party.add_xp(amount, reason) and Party.level_up_party(): the test
  room's X and U keys already call these names.
- Award XP by listening to GameEvents: monster_killed (by the monster's
  tier), puzzle_solved, wall_broken and wall_purified where they open a
  hidden room, legendary_found, remains_searched, and the ambush's end.
- Everyone shares, dead or alive.
- The log shows the XP as its own short line under the event's line.
- A waiting level shows as a small warm mark on the portrait and is
  applied at the next camp, or at the stairs.
- A thin XP bar on the character sheet.
Run the tests.
```

**7i.3 prompt (Level up at the campfire)**

```
Apply level ups at the campfire: when the party makes camp, any
character with a level waiting levels up during the rest, one at a time.
For each: a warm golden pulse on their portrait from the fire, the new
level, and their HP and mana gains rolling up like the stat roll in the
character generator. If a perk is unlocked, show a short panel
explaining it. Keep it quick and skippable, and following
docs/art_style.md, not flashy or jingly: a quiet moment by the fire.
```

**7i.4 prompt (Class perks)**

```
Add the level 3 perks from docs/design/expansion_design.md section 2:
Follow-through (Fighter), Firm hand (Cleric), Light fingers (Thief),
Deep breath (Mage). Each is a line of data on the class and one hook in
the system it touches; no special cases by class name. Each shows on the
character sheet with a one-line description (read docs/tone.md first and
show me the four lines). Leave level 5 perks as named placeholders.
Run the tests.
```

**7i.5 prompt (Banter, sheet and saving)**

```
Finish levelling:
- Banter (following docs/tone.md): a line when each class levels up,
  e.g. fighter: "Feel stronger. Still hungry." cleric: "The Light
  rewards the faithful." Add a reply event so if the fighter levels up
  again soon after the cleric, the cleric is quietly furious.
- Character sheet: show level, XP to next level and unlocked perks.
- Save/load stores XP, levels, pending level ups and perks, and old
  saves without them still load.
- Add a line about levelling to CLAUDE.md.
```

Done when: levelling up by the fire feels like a reward for surviving, and the party is noticeably tougher at the stairs than at the start.

Finished 22 Dec 2026 (7i.4 `16f66a6`, 7i.5 the commit after it).

## Phase 8b: Character generator

You don't roll four strangers: you're handed Brannoc, Brother Felix, Wren and Fennick, and you may change their names, portraits and rolled scores. Play is lit from the start. Updated 18 Nov from docs/design/expansion\_design.md (section 3 "8b"): no races for now, one hero per role always (Phase C adds the class choice within each role). Do Foundations Step 8 first.

- [x] 8b.1 Stats rules into the combat page
- [x] 8b.2 Party screen
- [x] 8b.3 Scores and rolling
- [x] 8b.4 Portrait picker and names
- [x] 8b.5 Finishing the generator

**Read first (23 Dec 2026):** the rules are `docs/combat_design.md` "The party screen: rolled scores". They replace the modifier table in the expansion design: a rolled score counts as its difference from the ready-made one, as spent ability points do. So under the scores 8b.3 shows HP, mana, damage, to hit, crit and spell power (attack and defence are never rolled). The screen follows the six-hero layout, and leaves room for C.1's class arrows.

**8b.1 prompt (Stats rules into the combat page)**

```
Copy the character generator's rules from
docs/design/expansion_design.md section 3 "8b" into
docs/combat_design.md: six scores, the modifier, the formula table, the
key-score minimums. No races. Then give the four heroes scores that
produce exactly today's numbers and show me the table. No code.
```

**8b.2 prompt (Party screen)**

```
Do Foundations step 8 first if it is not ticked.

Add the party screen from docs/design/expansion_design.md section 3
"8b", at 640x360 in the stone UI style. New Game opens it (after the
intro on a first launch). It shows Brannoc, Brother Felix, Wren and
Fennick in their 2x2 formation with Play already lit: one click starts
the game with the party as it is today. Clicking a hero opens their
editor (next step). Dragging one portrait onto another swaps places, as
in the game. Show me a screenshot of the layout before going on.
```

**8b.3 prompt (Scores and rolling)**

```
Add the hero editor's scores, from docs/design/expansion_design.md
section 3 "8b". The class of a slot cannot be changed. Six scores,
rolled 4d6 dropping the lowest, all six at once, with a quick tumble of
the numbers and no limit on rerolls. Under them, the HP, attack,
defence, mana and crit they give, with the change from the ready-made
hero in the sheet's better/worse colours. A roll below 9 in the class's
key score is refused with a line. A Reset button puts the ready-made
scores back. Saved with the hero. Run the tests.
```

**8b.4 prompt (Portrait and name)**

```
Add the name and portrait to the hero editor. A name of up to 14
letters with a Random button (a short list per class; read docs/tone.md
and show me the lists first). Three portraits per class to flick
through: the one that exists and two new ones from PixelLab at the same
size and style, generated one at first for my OK, with hurt and dead
versions derived as the existing ones were. Log them. Run the tests.
```

**8b.5 prompt (Finishing the generator)**

```
Finish the party screen: starting gear stays the class's own
(CharacterDef.start_hands and start_quick); the formation chosen on the
screen is the one the game starts in; the save stores scores, name and
portrait, and an older save loads with the ready-made heroes. There is
no Quick Party button: the screen already starts full. Add a paragraph
to CLAUDE.md. Run the tests.
```

Done when: you can roll a party from scratch in under two minutes, and their stats noticeably change how fights go (a weak mage feels weak, a strong fighter hits hard).

Parking lot for later: alignment, multi-classing, importing a party into the next floor.

Finished 23 Dec 2026 (8b.1 `1fa3767`, 8b.2 `cbcc7d2`, 8b.3 `509d720`, 8b.4 `bca650f` and `a4a15a7`, 8b.5 the commit after them).

## Phase C: New classes (four roles, three classes each)

The party is always four heroes, one per role; a slot's role never changes, but the class inside it can. Front line: Fighter, Barbarian, Monk. Healer: Cleric, Druid, Paladin. Sneak: Thief, Ranger, Bard. Caster: Mage, Necromancer, Spellsword. The ready-made four stay, so New Game is still one click. The full plan, with every number and banter line, is docs/design/new\_classes\_plan.md.

Resting, levelling, curse zones, oil, the grab and the party screen are built, so this phase can go ahead of ambushes, fallen adventurers and the legendaries (23 Dec 2026). The plan's "What leans on something not built yet" says what each class does until those exist. Stats, gains and all 72 perks were agreed in C.0.

- [x] C.0 Class plan refresh: numbers and perk ladders
- [x] C.1 Roles and the class picker
- [x] C.2 Class abilities and the ability button
- [x] C.3 Banter groundwork and the new voices
- [x] C.4 Corpses
- [x] C.5 Minions and the third row
- [x] C.6 Placeholder portraits
- [x] C.7 Barbarian (batch 1)
- [x] C.8 Bard (batch 1)
- [x] C.9 Ranger (batch 1)
- [x] C.10 Necromancer (batch 1)
- [x] C.11 Batch 1 check
- [x] C.12 Monk (batch 2)
- [x] C.13 Spellsword (batch 2)
- [x] C.14 Druid (batch 2)
- [x] C.15 Paladin (batch 2)
- [x] C.16 Batch 2 check

**C.0 prompt (Class plan refresh)**

```
Design only, no code. Bring docs/design/new_classes_plan.md up to date
with the game. Its stats predate 20 levels, ability points and the perk
ladder: redo section 3 from docs/combat_design.md ("Levelling", "The
perk ladder", "Ability scores and points", "The party screen"), with
key and odd scores, level gains and what each score does for each new
class. Design a full perk ladder for each of the eight (one perk at
level 3, a pick of two at 5, 9, 13 and 17: 9 each, 72 in all, keeping
the 16 the plan has where they still fit), each with its effect, its
key and a quote that passes docs/tone.md. Say which abilities lean on
systems that are not built (ambushes, the giant hand, most legendaries,
remains) and what each class does until they are. Check cant_use on
every item for the new classes. Show me the ladders a class at a time
for my OK, then update the C prompts.
```

**C.1 prompt (Roles and the class picker)**

```
Read docs/design/new_classes_plan.md sections 1-3 and CLAUDE.md "The
party screen". Move what is keyed by class id in scripts/levelling.gd
(GAINS, KEY_SCORES, ODD_SCORES) onto CharacterDef, and give score_gains
a third kind of magic (song: the Bard's Charisma) so a new class is one
data file. Add CharacterDef.role (front, healer, sneak, caster), set it
on the four existing classes, and add data/classes.tres listing every
class file. Give the party screen's four cards a class choice: arrows
step through the classes of that role only; changing class resets the
name, portrait and scores to the class's own; Play stays lit with the
ready-made four. PartySetup carries the class of each hero and
Party.hero_defs is filled from it. Save each hero's class_id (and
PartySetup.take reads it, so Restart keeps it); an older save loads as
the ready-made four. The healer always starts with the lit torch and
two candles. Set cant_use on the items as the plan's table says. Keep
the smoke test on the ready-made four and add tests/classes_test.gd.
Show me the screen before going further.
```

**C.2 prompt (Class abilities and the ability button)**

```
Read the plan's section 4 opening. Add CharacterDef.abilities (SpellDef
files) and a small button beside each hero's name that opens that list
in the spell list's frame, through the pop-up layer. Abilities use the
spell rules that exist: mana, the action wait, recast waits, sounds.
Add the SpellDef fields the classes need (toggled song, shape, weapon
enchantment, raise, corpse cost, no-mana once per rest) without using
them yet. The Cleric and Mage keep their holy symbol and spellbook as
they are. Add CharacterDef.refuses (item kinds), the no-weapons /
no-armour flags and a class dodge chance. Add the slowed status and its
tier row (100 / 100 / 60 / 30%, tiers 3 and 4 half the time) and the
plan's flinch rule (Monster.recoil for any tier 1 or 2 monster when a
perk asks). Test with a dummy ability in the test room.
```

**C.3 prompt (Banter groundwork and the new voices)**

```
Read docs/tone.md and the plan's section 6. Add role speakers
(role:front etc., spoken only when the slot's class has no line for the
event), the `with` condition (class ids that must be in the party), and
the {minion} and {was} placeholders. Give every existing line that
names a job or answers a particular class a `with`. Extend
tests/banter_test.gd: every class or its role must cover fight_started,
hero_died, hero_revived, ambush_warning, ambush_started, ambush_over
and boss_seen. Add the plan's 16 role lines. Add a voice entry for each
new class to docs/tone.md section 6, from the plan. No class lines yet.
```

**C.4 prompt (Corpses)**

```
Read the plan's Necromancer section. A slain skeleton, skeleton guard,
zombie, goblin, halberdier, red shaman, horned knight, bone spider or
plague rat leaves a corpse on its tile for 45 s: a placeholder heap
sprite, tinted by sprite_lighting, never blocking, never on the map,
never saved. Make it a MonsterDef flag (leaves_corpse). Slimes, the
slug, tentacles, the giant hand and minions leave none; tier 3 and
above crumbles at once. Call them corpses, never remains (7j).
GameEvents.corpse_left / corpse_gone. MonsterDef.undead is built; add
.cursed and set it as the plan's Paladin section says. Smoke checks.
```

**C.5 prompt (Minions and the third row)**

```
Read the plan's Necromancer section and "the third row". A minion is a
party member without a class: it sits in a spare panel (positions 4
and 5), has the stats the plan gives, strikes by itself only from the
front row, can be dragged like a hero, is never healed, and falls apart
on the plan's four conditions. Widen the party code to three rows: a
blow from behind lands on the rearmost occupied row; who can swing is
unchanged. Names from the plan's list on the panel and in the log.
Minions are saved. No Necromancer yet: spawn one with a test-room key.
```

**C.6 prompt (Placeholder portraits)**

```
Make placeholder portraits for the plan's section 8 list by script from
the existing portraits (recoloured, with the class's initial), at the
real portrait size, with hurt and dead versions derived as usual. List
every one in the placeholder list of docs/asset_log.md. Do not spend
PixelLab generations unless I say so: ask me first whether to go
straight to real ones, made as 8b.4's were (create_image_pro_from_style
with the built portraits as the style images, 10 generations each).
Draft each class's random names (8 each, 14 letters at most,
docs/tone.md) and show me the lists.
```

**C.7 prompt (Barbarian)**

```
Read the plan's Barbarian section, his row in section 3, his perk
ladder and his banter. Build him: data file, rage bar in the mana row
(filled by the share of full HP lost, half his HP fills it, and 10 a
kill; ignites at 100 for 10 s: damage x1.5, no tentacle drags the party
and igniting breaks a grip; drains 5 a second out of a fight; empties
at camp), refuses potions and scrolls, level gains and all nine perks
(data/perks, icons as the built ones). Add his banter and the Barbarian
scroll pairs. Smoke and class-test checks, a test-room key, docs and
the blueprint. Run all tests and the game.
```

**C.8 prompt (Bard)**

```
Read the plan's Bard section, his perk ladder and his banter. Build
him: data file, the three songs as toggled abilities (1 mana to start,
1 every 3 s; one at a time; never on himself; stop on no mana, death,
camp or grab), Charisma as his mana and song strength, the note on his
panel, four short lute sounds (log them in docs/asset_log.md), level
gains and all nine perks. Check that no song outlasts his mana for ever
with Encore and Deep lungs. Add his 25 lines and the Bard pairs with
the Cleric and the Paladin. Checks, a test-room key, docs and the
blueprint. Run all tests and the game.
```

**C.9 prompt (Ranger)**

```
Read the plan's Ranger section, his perk ladder and his banter. Build
him: data file (a bow, a quiver holding 12 arrows, a dagger), tracking
(2 tiles ahead along open tiles, a paw mark at the top of the view and
one log line per monster, works in the dark, never sees an ambush or an
unsearched body), with a launcher +2 attack, shot damage growing by
level and half of misses recoverable, no sickness from raw or mouldy
food, level gains and all nine perks. His banter. Checks, a test-room
key, docs and the blueprint. Run all tests and the game.
```

**C.10 prompt (Necromancer)**

```
Read the plan's Necromancer section, his perk ladder and his banter.
Build him on C.4 and C.5: Raise Dead, Life Drain (nothing back from the
undead), Bone Armour (does not add to Shield), refused healing from the
Cleric and the Paladin, level gains and all nine perks. The minion's
watch at camp only if 7h.4 is built. His banter (including the offer
over a fallen hero) and nothing for the Paladin pairs yet. Checks, a
test-room key, docs and the blueprint. Run all tests and the game.
```

**C.11 prompt (Batch 1 check)**

```
Play floor 1 start to stairs with each batch 1 class in its slot (four
runs, the rest ready-made), then once with all four. Fix what breaks,
note what feels off, measure the new front and sneak numbers against
the plan's section 3, and report. Look hardest at a raised Horned
Knight with Dear departed: if it is a second Fighter, shorten the time
of tier 2 minions. Build a demo only if I ask.
```

**C.12 prompt (Monk)**

```
Read the plan's Monk section, his perk ladder and his banter. Build
him: data file, no weapons, armour or shield (a light is allowed),
fists by level (section 3), dodge 15% and the counter, a 4-slot
backpack that Take all skips, "LIGHT PACK" in the loot pop-up, level
gains and all nine perks, Grudge's refusal once Grudge exists. His
banter and the Monk and Thief pairs. Checks, a test-room key, docs and
the blueprint. Run all tests and the game.
```

**C.13 prompt (Spellsword)**

```
Read the plan's Spellsword section, his perk ladder and his banter.
Build him: data file, Enchant (fire, frost, shock; 4 hits or 20 s; one
at a time; his Intelligence on every enchanted blow), frost through the
slowed status, fire counting as a torch's fire with oil, the blade's
light, fire going out in a curse zone, level gains and all nine perks.
His banter. Checks, a test-room key, docs and the blueprint. Run all
tests and the game.
```

**C.14 prompt (Druid)**

```
Read the plan's Druid section, her perk ladder and her banter. Build
her: data file, Poultice on its own track, Reclaim (purifies corruption
and makes the curse-zone pocket as Bless does), bear and wolf (a stat
and portrait swap that grows with her level; no casting, items or quick
slots; a held light is stowed; the wolf tracks and ignores the dark),
Change back, level gains and all nine perks. Her banter and the Ranger
and Druid pair. Checks, a test-room key, docs and the blueprint. Run
all tests and the game.
```

**C.15 prompt (Paladin)**

```
Read the plan's Paladin section, his perk ladder and his banter. Build
him: data file, Lay on Hands once per rest (growing with level, refused
on the Necromancer), the +1 defence aura, Judgement (undead and cursed,
+1 every second level, the flash on minions; purifying and the pocket
cost 5 mana), the Vow (only monsters that struck or were struck count),
level gains and all nine perks. His banter and the Paladin pairs with
the Necromancer and the Bard. Checks, a test-room key, docs and the
blueprint. Run all tests and the game.
```

**C.16 prompt (Batch 2 check)**

```
As C.11, for batch 2, then three runs with mixed parties chosen to be
hard (Barbarian with Paladin; Monk with Necromancer; Bard, Ranger and
Spellsword together). Report what is too strong and too weak against
the plan's section 3, with numbers, before changing any.
```

Done when: every class is selectable in its role's slot with working abilities, no party is ever silent, and the three hard mixed parties can all reach the stairs.

Finished 26 Dec 2026. C.16 found nothing broken and changed no numbers. (Its third hard party could not be made: the Bard and the Ranger share a slot, so each was played with the Spellsword.)

## Phase 7d: Ambushes and jump scares

The dungeon fights back: build-up, silence, then something bursts out of the wall and the party can't run.

Design rules: one or two per floor at most; always leave a clue for observant players; a surprise should hurt, never wipe the party; and players can turn down flashes and shake in Options.

Updated 18 Nov from docs/design/expansion\_design.md (section 3 "7d" and section 5): two ambushes on floor 1, the giant hand by the key room and the double tap into room 2. Do Foundations Step 10 first.

- [x] 7d.1 Ambush rules into the combat page
- [x] 7d.2 Trigger tiles and the scare sequence
- [x] 7d.3 The giant hand and the tentacles
- [x] 7d.4 Locking the party in
- [x] 7d.5 Clues and tuning
- [x] 7d.5b Fake-out, then the real scare (double tap)
- [x] 7d.6 Place ambushes in the floor 1 map (with one secret skull door, which was not in the plan)

**7d.1 prompt (Ambush rules into the combat page)**

```
Copy the ambush rules from docs/design/expansion_design.md (section 3,
"7d", and the tier and monster tables in section 2) into
docs/combat_design.md and the combat blueprint artifact, replacing the
parked boss-ambush rules there. No code. Show me the two sections before
you publish the artifact.
```

**7d.2 prompt (Trigger tiles and the scare sequence)**

```
Do Foundations step 10 first if it is not ticked.

Build ambushes as data, following docs/design/expansion_design.md section
3 "7d". Start from the DungeonMap.AMBUSHES shape on the branch
wip/boss-ambush (pickup, trigger, seal, walls) and from the test room's
stand-in ambush, which already drives the banter quiet switch and the
ambush_warning / ambush_started / ambush_over events. Use those; add no
second set.
- An ambush has: id, armed_by (nothing, or picking up an item on a cell),
  trigger tiles, monsters, a lock-in kind, and its timings in a config.
- State is one run flag, ambush.<id>: armed, sprung or done.
- The sequence: build-up 1.8 s (input ignored, the party's light and
  sconces within 3 tiles sink to 30%, music and ambience fade, a scrape),
  burst (the cracked wall's cubes, a sting, a shake, a flash), snap (the
  party turns to face it in 0.15 s), fight.
- If the party holds no light, pulse the ambient green during the
  build-up instead.
- Reduce flashing: no flash or shake; the light sinks without flicker.
- Saving is refused during the build-up only. A save made while sprung
  restores the monsters and the lock-in on load, with no second scare.
- 60 XP when the last ambush monster dies, if Party.add_xp exists.
- A debug key in the test room that springs the nearest ambush.
Sounds can be placeholders, listed in docs/asset_log.md. Run the tests.
The camp check counts only ambush triggers that are still armed.
```

**7d.3 prompt (The giant hand and the tentacles)**

```
Add the two ambush monsters from docs/design/expansion_design.md (section
2 for numbers, section 3 "7d" for rules).
- The giant hand is a wall monster (MonsterDef.wall_monster): it sits in
  a wall tile, is registered in DungeonMap.occupied there so the tile in
  front of the party can be struck, draws on the wall face, never moves
  and is immune to every status. It grabs one living front-row hero:
  that hero cannot act and takes 2 damage every 1.5 s through Party.hurt.
  After 10 damage since the grab it lets go for 4 s. A squeeze cannot
  take a hero below 1 HP if they had half their HP or more when grabbed.
- Hold Monster on it costs nothing and says why, in one dry line.
- Tentacles are ordinary tier 1 monsters with a rooted behaviour: three
  sprout on free tiles beside the party (front, left, right). The party
  cannot step away while a living, unheld tentacle is beside it.
- Art with PixelLab, following docs/art_style.md, one first for my OK: a
  huge rotting hand with cracked grey skin, blackened nails and green
  veins; dark slick tentacles with pale suckers. Reach out, idle, attack
  or squeeze, hurt, death. Reuse the tentacle on wip/boss-ambush if it
  still fits the style. Log everything in docs/asset_log.md.
- Hit effects for both (MonsterDef.hit_effect) from the VFX tool.
- A test-room station with one of each. Smoke checks for the grab's
  limit, letting go, and the tentacles holding the party. Run the tests.
```

**7d.4 prompt (Locking the party in)**

```
Add the two lock-ins from docs/design/expansion_design.md section 3 "7d".
- Grab hold: while a grabbing limb lives the party cannot step or turn
  ("You are held fast!").
- Trap shut: every exit of the ambush's area closes and holds until its
  monsters are dead. Portcullises drop. Plain doors slam and take a curse
  seal. Build the seal as one shared mechanism (Dungeon.seal_area /
  unseal_area) because the purge room in 7e uses the same one.
- A door never closes on the party or a monster standing in it (the rule
  that exists).
- The lock-in is worked out from the living ambush monsters, never
  stored on its own, so a loaded save has it right.
- The inventory, the map and the loot pop-up still open while locked in.
Run the tests, and add a smoke check that saving and loading inside a
trap-shut room leaves the doors shut.
Party.camp_refusal() refuses while the party is locked in, so the
bedroll, Hearth Coal and campfire can't escape a sealed room. Add a
smoke check.
```

**7d.5 prompt (Clues and tuning)**

```
Add ambush clues, following docs/design/expansion_design.md section 3
"7d". The Reduce flashing option already exists; do not add another.
- Clue decals near an ambush wall: deep claw scratches, piled bones, wet
  drag marks (these need light to see), and a faint green glow in the
  mortar (an emissive decal, like the curse veins, so it shows best in
  the dark).
- A scraping sound when the party is within 2 tiles of an armed ambush,
  at most once every 20 s.
- Every ambush must have at least two clues, one of which needs no light.
  Make the level check this when it loads and warn in the log if not.
- Art from PixelLab following docs/art_style.md; log it.
Run the tests.
```

**7d.5b prompt (Double-tap fake-out)**

```
Add fake-out scares that chain into a real ambush (the horror "double
tap"):

- A fake-out uses the same build-up as an ambush, including a banter
  setup (cleric: "I smell evil." fighter: "Shut up."), then a BOOM that
  turns out to be harmless: a section of wall crumbling to reveal
  nothing, a skull dropping from a niche, or a shrieking bat bursting
  out and flying off. Same sting and shake, no fight.
- Then relief: lights return to normal, calm ambient sound comes back,
  and the party reacts with relief banter (e.g. fighter: "It was a bat."
  cleric: "Evil comes in many forms."). Following docs/tone.md, write a
  few lines for this.
- The fake-out arms a linked real ambush: it fires a few tiles later
  (set per ambush in the level data), with NO build-up and NO banter, so
  it hits while the player's guard is down: tentacles bursting from the
  walls and portcullises slamming shut (trap shut lock-in).
- As the real fight starts, a quick battle-cry exchange plays (cleric:
  "I did say!" fighter: "Shut up, cleric!"). After the fight, the
  cleric, grudgingly: "You're not so bad with a sword."
- Use the double tap once per floor at most, or it stops working.
```

**7d.6 prompt (Ambushes on floor 1)**

```
Place the ambushes from docs/design/expansion_design.md section 5.
- The hand: wall tile (7,10), armed by picking up key one at (10,10),
  trigger tiles (7,9) and (7,11), bursting into whichever the party is
  on. Grab hold. Clues on both faces of (7,10). Move the bear trap from
  (7,11) to (6,12).
- The double tap: a fake-out at (18,12) (a skull drops from a niche; add
  the alcove), then tentacles in room 2 with no build-up, three steps in.
  Trap shut on the doors at (18,10) and (17,9) and the gate at (20,6).
  Remove the skeleton at (19,8).
- Banter lines for the fake-out's set-up and relief (read docs/tone.md
  first; show me the lines before they go in).
Redo the walk-through check, run the tests, and tell me what a first run
through each felt like in numbers: HP lost, seconds, mana spent.
```

Done when: a first-time player jumps at the first ambush, and afterwards says "I should have noticed those scratches."

Finished 27 Dec 2026.

## Phase 7e: Cursed puzzles

Old-school dungeon puzzles dressed in the cursed theme. Rewards are always something in the world (a door, a hidden nook, a relic), never a game-y pop-up or jingle.

Updated 18 Nov from docs/design/expansion\_design.md (section 3 "7e" and section 5): the brazier closet in room 7, the purge room in room 6 and the darkness runes in room 4. Offering altars go in the test room only. Do Foundations Step 9 first.

- [x] 7e.1 Puzzle framework (conditions and effects as data)
- [x] 7e.2 Purge the room: the curse loosens its grip
- [x] 7e.3 Braziers that push back the curse
- [x] 7e.4 Paths that only appear in darkness
- [x] 7e.5 Offering altars
- [x] 7e.6 Weighted pressure plates
- [x] 7e.7 Place puzzles in the floor 1 map

**7e.1 prompt (Puzzle framework)**

```
Do Foundations step 9 first if it is not ticked.

Extend the puzzle framework that exists (scripts/puzzles.gd,
DungeonMap.PUZZLES) rather than adding a new one. See
docs/design/expansion_design.md section 3 "7e".
- New conditions: every monster in an area dead; every brazier in a
  group lit, or every one dark; an item (by file or by tag) on an altar;
  a plate held.
- New effects: seal and unseal an area's exits (the shared seal from
  7d.4 if it exists, else build it here), raise a reliquary on a cell
  with given items, clear a curse zone, play a sound.
- 50 XP when a puzzle is solved, if Party.add_xp exists.
- A list in the test room's H overlay: each puzzle, its conditions, and
  which are met.
Keep every existing puzzle working. Run the tests.
```

**7e.2 prompt (Purge the room)**

```
Add a "purge the room" puzzle: entering a marked area seals its doors
with glowing green curse seals (overlays on the doors). When every
monster in the area is dead, the curse loosens its grip: the green glow
in the room's mortar fades out, the door seals crumble to dust, and a
sealed reliquary chest grinds up out of the floor with a low rumble and
dust particles. The reliquary holds items set in the level data. No
jingle or sparkle: just the sound of stone and the curse retreating.
Generate the seals and reliquary following docs/art_style.md; log it.
Run the tests.
```

**7e.3 prompt (Braziers)**

```
Add braziers, following docs/design/expansion_design.md sections 2 and 3.
- A prop on a floor tile that does not block it, lit or dark, in a named
  group. Saved.
- Lit by: clicking it with a lit torch or candle in a hand; a Fireball
  that passes or lands within a tile; a thrown torch landing on its
  tile; burning oil beside it. Snuffed by clicking with empty hands.
- A lit brazier is a light (energy 1.4, range 7) in the sprite_lights
  group, so monsters and items beside it are lit. It will not light
  inside a curse zone.
- Art and flames from PixelLab (the flames from the VFX tool), following
  docs/art_style.md; log it. One picture first for my OK.
- A test-room station: two braziers and a warded door.
Run the tests.
```

**7e.4 prompt (Paths that only appear in darkness)**

```
Add darkness runes, following docs/design/expansion_design.md section 3.
- A decal on a wall face that shows only when the light reaching the
  floor tile in front of it is no more than the ambient. Use
  sprite_lighting.gd's light_at for this; do not write a second light
  query. The party's own held light counts.
- It fades in over a second in palette steps, never a smooth fade.
- While the runes show, clicking the wall (or F) opens it, as a purified
  wall opens. A puzzle condition "runes_read".
- Art from the VFX tool, in the curse greens; log it.
- A test-room station: a room with two lit braziers and a sign.
Run the tests, and show me the room lit, then dark.
```

**7e.5 prompt (Offering altars)**

```
Add offering altars: a wall or floor altar that accepts items placed
with the click-to-place system. The level data says what it wants
(a specific item, or any item with a tag such as "bone" or "cursed").
The right offering triggers its puzzle; a wrong one is rejected with a
message like "The altar ignores your offering." Add a carved hint near
each altar (wall text overlay). Add a bone and a skull item to use as
offerings, following docs/art_style.md; log it.
Run the tests.
```

**7e.6 prompt (Weighted pressure plates)**

```
Extend pressure plates so items dropped on them can hold them down:
each item has a weight, and each plate a required weight. Show a subtle
click and the plate sinking when it's held. Make sure monsters standing
on plates also count. Build a test where the party drops a heavy item
on a plate to keep a door open, then walks through.
Run the tests.
```

**7e.7 prompt (Puzzles on floor 1)**

```
Place the puzzles from docs/design/expansion_design.md section 5.
- Room 7: braziers at (18,3) and (20,3); the closet door (18,2) is
  warded until both burn. Move key two to (19,4). The closet holds three
  potions, two flasks of oil and one bedroll.
- Room 6: a purge room. Add a plain door at (15,19). A skeleton at
  (17,20), a guard at (16,21), an acid slime at (18,19). The reliquary
  rises at (17,20) with whatever 7g has put in it (a placeholder scroll
  until then). The plate at (18,21) needs weight 3.
- Braziers light only from a wall torch or a Fireball: check a sconce
  with a torch can be reached before the room 7 closet.
- Room 4: lit braziers at (12,19) and (14,17), runes on the north wall
  (13,16), which opens onto (13,15). A sign: "What the light hides."
Redo the walk-through check and run the tests.
```

Done when: each puzzle can be solved without a guide, and solving one feels like pushing the curse back, not pressing a button.

Finished 27 Dec 2026.

## Phase 7h: Campfire and resting

A place to catch your breath: make camp, heal up, cook, and let the party talk. It's the calm between scares, and the home of the quieter character moments.

Updated 18 Nov from docs/design/expansion\_design.md (section 3 "7h"): one bedroll makes one camp, there is no tinderbox, and camp is made by using the bedroll like any other item. Camp spots are placed with 7j's remains.

- [x] 7h.1 Resting rules into the combat page
- [x] 7h.2 Making camp
- [x] 7h.3 Cooking at the fire
- [x] 7h.4 Interrupted rests
- [x] 7h.5 Campfire banter
- [x] 7h.6 Camp spots and bedroll in floor 1

**7h.1 prompt (Resting rules into the combat page)**

```
Copy the resting rules and numbers from docs/design/expansion_design.md
(sections 2 and 3 "7h") into docs/combat_design.md. No code. There is no
tinderbox.
```

**7h.2 prompt (Making camp)**

```
Add making camp, following docs/design/expansion_design.md sections 2
and 3 "7h".
- Bedroll is an item (stacks to 3). Using it (from a hand, a quick slot
  or the inventory) makes camp, if no living monster is within 4 tiles
  or in sight, the party is not in a fight, and no armed ambush trigger
  is within 2 tiles. Otherwise refuse with a line and spend nothing.
- Camp view: the dungeon view sinks to near black round a small fire
  that lights the walls beside it (a light in the sprite_lights group).
  HP and mana climb evenly to full over 30 s. A Stop button, and any
  movement key, ends it and keeps what was gained.
- A rest clears shaken and sickness, gives the rest of a running meal at
  once, clears spell recasts, and pauses every burn timer.
- Camp spots (DungeonMap.CAMP_SPOTS): old ash on the floor, a symbol on
  the map once seen. The interruption chances in section 2 depend on it.
- Making camp saves the game. F5 and the pause menu still save.
- GameEvents.camp_made and camp_ended(interrupted).
- The fire from the VFX tool, the bedroll and ash from PixelLab; log.
- A test-room station replacing the "not built yet" campfire.
Run the tests.
```

**7h.3 prompt (Cooking)**

```
Add cooking: while camped, raw food can be cooked at the fire (click
the food on the fire, or a Cook button in the camp view). Cooked food
heals more and faster than raw, and cooking mouldy bread removes its
sickness chance. Add raw meat (dropped by some monsters) that can't be
eaten raw without a sickness chance. Show a short sizzle and a message
("{name} burns the meat. Nobody mentions it.").
```

**7h.4 prompt (Interrupted rests)**

```
Add interrupted rests, following docs/combat_design.md "Broken rests"
(it is newer than docs/design/expansion_design.md): three rolls a rest, at 10, 20
and 30 s, never in the first 10 s, never two rests running. On one: the
fire spits, the view cuts back, one or two tier 1 monsters appear 2
tiles away on a free tile the party can see, and a fight begins. The
party keeps what it healed and any level it gained. A short sting, not
the ambush build-up. One groggy line once the fight is over.
Run the tests, with a smoke check that seeds the dice for an
interruption and for none.
Interruptions never happen in the Hearth Coal's safe camp room.
```

**7h.5 prompt (Campfire banter)**

```
Add campfire banter, following docs/tone.md: while resting, the party
has short exchanges around the fire, slower and quieter than combat
banter. Mix grim jokes with rare softer moments (the fighter and cleric
grudgingly agreeing on something, the mage admitting he's scared, the
thief sharing stolen food). Lines can reference what happened recently
(who died, who was revived, which legendary was found). Include the
fighter's "*cough* I'm hungry. Someone get a fire on." as a line that
can prompt making camp.
```

**7h.6:** add one or two safe-ish camp spots to the floor 1 map (cleared rooms with a door to shut), and place bedroll sparingly: enough for two or three rests in total.

Done when: making camp feels like a relief, being woken by a monster feels like a betrayal, and the campfire chats are where players get attached to the party.

## Phase 7j: Fallen adventurers

The remains of those who came before, slumped in alcoves and corridors. Search them and you might find something useful... or not.

- [x] 7j.1 Searchable remains
- [x] 7j.2 Place remains in floor 1

**7j.1 prompt (Searchable remains)**

```
Add searchable remains, following docs/design/expansion_design.md
section 3 "7j".
- A prop against a wall on a floor tile; it does not block the tile.
  Four looks from PixelLab following docs/art_style.md. One first, shown
  in the game, for my OK.
- Search with F facing it, or a click, once. Afterwards it looks
  disturbed and the map marks it.
- DungeonMap.REMAINS sets the result: items (dropped on the tile in
  front, taken with the usual clicks and the loot pop-up), a note (a
  small parchment panel), nothing and a dry line, a bite (1-3 damage to
  the searcher through Party.hurt, and a closed bear trap to take), or
  it sits up (a skeleton beside the party; an ordinary fight).
- GameEvents.remains_searched(kind, hero); 5 XP if Party.add_xp exists.
- Banter for each kind (read docs/tone.md first; show me the lines).
- Saved. A test-room station with one of each kind.
Run the tests.
```

**7j.2 prompt (Remains on floor 1)**

```
Place the six remains from docs/design/expansion_design.md section 5:
1 at (8,13) in the alcove: bedroll. 2 at (8,9): nothing. 3 at (16,5):
a candle and Bellius's note (ask me for the text). 4 at (20,17):
bedroll, with old ash beside it (a camp spot). 5 at (16,15): it bites;
a bear trap and a flask of oil (remove the loose trap at (18,14)). 6 at
(14,19): it sits up. Run the tests.
```

Done when: players hesitate before searching a body, and search it anyway.

As built (1 Jan 2027), the spots differ from the prompt because the floor had changed: (8,13) the bedroll from room 5; (2,7) nothing; (16,5) a candle and Bellius's note; (20,17) left to chance; (14,15) bites, with the trap from (18,14) and a flask of oil; (7,19) in the rats' cave sits up. A body whose kind is not set is left to chance, which was asked for on the way.
