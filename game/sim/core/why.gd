## 1.3 (report_parity): which processes villagers ran, for the world report's parity line, where
## nothing in the world records it (the day step's gathering, its sowing and tending, a herd eating
## from its stores, crafts' inputs spent and outputs made). Debug builds only: `on` is false unless
## the view's debug log turns it on, and then this only writes `did`, beside the world, never in it,
## and never draws on world.rng. No dependencies, so any system may preload it.

static var on := false
static var did := {}   # "pr:<process id>" -> true


## `e` ran process `d` (a definition with an id, or the id itself); not the player.
static func by(world, e, d) -> void:
	if e == null or e.id == world.pc:
		return
	var id: String = d if d is String else String(d.get("id", ""))
	if id != "":
		did["pr:" + id] = true


## Process `id` done with nobody's hand in it (a herd eating from its stores), `theirs` false for
## the player's own home.
static func done(id: String, theirs: bool) -> void:
	if theirs and id != "":
		did["pr:" + id] = true
