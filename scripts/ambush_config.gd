extends Resource
## Ambushes: data/ambush.tres. The numbers every ambush shares (ambush_field.gd); one ambush may set its own "build_up" and "snap" in its
## AMBUSHES entry. Rules: docs/combat_design.md "Ambushes". Read it with AmbushConfig.get_config() (a plain load); never preload the .tres.

const PATH := "res://data/ambush.tres"

@export_group("The sequence")
@export var build_up := 1.8         # Seconds from the step to the burst. Input is ignored meanwhile. 0 in an entry: no build-up at all.
@export var snap_seconds := 0.15    # Then the party is turned to face it, this fast (and input comes back).
@export var warn_distance := 6      # Tiles from a trigger at which banter gets its "something's wrong" line, once.

@export_group("The build-up")
@export var dim_to := 0.3           # The party's light and the fixed lights nearby sink to this share...
@export var dim_seconds := 1.0      # ...over this long...
@export var dim_reach := 3          # ...out to this many tiles...
@export var dim_back_seconds := 0.4 # ...and come back this fast at the burst.
@export var gloom_color := Color(0.227, 0.42, 0.298)  # Palette curse_700. A party with no light: the dark itself pulses this green instead...
@export var gloom_pulses := 3       # ...this many times (one slow swell with Reduce flashing).
@export var music_out := 1.2        # The music fades away in this long...
@export var music_back := 2.5       # ...and is back this long after the burst.

@export_group("Clues")
@export var scrape_reach := 2       # Tiles from an armed ambush's trigger or wall at which its "scrape" clue is heard...
@export var scrape_every := 20.0    # ...at most once in this many seconds...
@export var scrape_db := -7.0       # ...quieter than the build-up's own scrape.

@export_group("The burst")
@export var shake := 0.14           # Never with Reduce flashing, nor the flash.
@export var shake_seconds := 0.6
@export var flash_seconds := 0.18   # Pale, over the 3D view, in three hard steps.


@export_group("The double tap")
@export var relief_delay := 1.2     # Seconds from a fake-out's bang to the log's line and the relief banter.


static func get_config() -> Resource:
	return load(PATH)
