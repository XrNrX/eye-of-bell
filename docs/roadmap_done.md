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
