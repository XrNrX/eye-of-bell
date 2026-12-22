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
