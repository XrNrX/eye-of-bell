extends RefCounted
## THE PARTY THE PLAYER CHOSE on the party screen (roadmap 8b, party_screen.gd), waiting for main.tscn to build it. Party._ready
## reads it, so starting the same run again (Game over's Restart reloads the scene) keeps the choice. The main menu clears it.

## The hero_index standing in each position (Party.formation), or empty for the ready-made order.
static var formation: Array[int] = []


static func clear() -> void:
	formation = []
