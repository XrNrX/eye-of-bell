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
