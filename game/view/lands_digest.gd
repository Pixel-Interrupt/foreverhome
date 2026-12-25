extends RefCounted
## 0.84 (lands): what the reading screens keep of a land the player has left (the designer: "changing
## maps wiped the fights history. it also wiped the history history"). Made as a map is left
## (handed to `Atlas.cross` by main.gd as its `digest`; on the crossing's worker, while nothing else touches the world)
## and once for every other land of a world from before it (`migrate`, at start-up), it is words
## already written, so a screen opened on another land reads them without that land's file or people:
## kept on the player's line in the atlas (sim/systems/lands.gd), a land's own digest replaced each
## time it is left.
##
##   {name: the land, t: when it was left,
##    history: [[t, sentence]] oldest first, its HISTORY_MOST newest main points (as History shows them)
##    fights:  [[t, who against whom, when and where, what happened]] its FIGHTS_MOST newest
##    obits:   [[died, "Sorrel · 41", "slain by Orrin · Zug's band", lifespan line, id]] its OBITS_MOST newest}
##
## Capped so the atlas, written whenever it changes, stays small: a land's digest is at most ~60 KB
## (the designer's home land, 52 lines, 30 fights and 118 dead: measured in check_lands084).

const HistoryScreens := preload("res://view/history_screens.gd")
const EventText := preload("res://view/event_text.gd")
const FightText := preload("res://view/fight_text.gd")
const LifeStory := preload("res://view/life_story.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Lands := preload("res://sim/systems/lands.gd")

const HISTORY_MOST := 200
const FIGHTS_MOST := 30
const OBITS_MOST := 150
const STORY_MOST := 900     # letters of a fight's telling kept


## The digest of `world`'s land as it stands.
static func make(world, defs) -> Dictionary:
	var hist := []
	var h: Array = world.homestead_history
	for i in range(maxi(0, h.size() - HISTORY_MOST), h.size()):
		var ev: Dictionary = h[i]
		var said: String = ("A fight: " + FightText.sides_line(world, defs, ev)) if ev.kind == "fight" else EventText.sentence(ev, world, defs)
		hist.append([int(ev.t), said])
	var fights := []
	var all := HistoryScreens.fights_of(world)
	for i in mini(all.size(), FIGHTS_MOST):
		var ev: Dictionary = all[i]
		var story := " ".join(FightText.story(world, defs, ev))
		if story.length() > STORY_MOST:
			story = story.left(STORY_MOST - 1).strip_edges() + "…"
		fights.append([int(ev.t), HistoryScreens.fight_summary(world, defs, ev), FightText.heading(world, defs, ev), story])
	var obits := []
	var bands := HistoryScreens._bands_of_the_dead(world)
	var o: Array = world.obituaries
	for i in range(maxi(0, o.size() - OBITS_MOST), o.size()):
		var ob: Dictionary = o[i]
		obits.append([int(ob.died), HistoryScreens.obituary_title(world, defs, ob), HistoryScreens.obituary_sub(world, defs, ob, bands),
				LifeStory.lifespan(world, defs, ob), int(ob.id)])
	return {"name": Atlas.map_name(world.atlas, String(world.cell)), "t": int(world.time), "history": hist, "fights": fights, "obits": obits,
			"pc": int(world.pc), "mine": mine(world, defs)}


## 0.91 (the designer: "the player's story leaves out Hearthfold entirely"): the player's story on this
## land, by its parts as LifeStory.sections gives them (this land's alone: no other land's, so nothing is
## told twice), less its last part ("Now", "The end": the story where it is read says that).
## [[title, [sentences]]]. A few KB.
static func mine(world, defs) -> Array:
	var out := []
	var pc = world.entities.get(world.pc)
	if pc == null:
		return out
	var back := LifeStory.fell_back(world, defs, int(world.pc))
	for sec in LifeStory.sections(world, defs, int(world.pc), false):
		if String(sec[0]) in ["Now", "The end"]:
			continue
		var lines := Array(sec[1])
		if back and String(sec[0]) == "How it began" and not lines.is_empty():
			var cross := LifeStory.crossing_line(world, defs, pc.name)   # (come from a land before this one)
			if cross != "":
				lines[0] = cross
			else:
				lines.remove_at(0)
			if lines.is_empty():
				continue
		out.append([String(sec[0]), lines])
	return out


## 0.91: once, at start-up, for lands left before 0.91: the player's story there (`mine`) from that
## land's file, read once each (a digest kept since has it). Returns how many were read.
static func migrate_mine(world, defs, store) -> int:
	if not Atlas.on(world) or store == null:
		return 0
	var read := 0
	var lands: Dictionary = Lands.line(world).lands
	for k in lands.keys():
		var dg = lands[k]
		if String(k) == String(world.cell) or not dg is Dictionary or dg.has("mine"):
			continue
		if not store.has_map(String(k)):
			dg["mine"] = []
			continue
		var r: Dictionary = store.load_map(String(k), defs)
		if r.get("world") == null:
			dg["mine"] = []
			continue
		var w = r.world
		w.atlas = world.atlas
		w.cell = String(k)
		dg["pc"] = int(w.pc)
		dg["mine"] = mine(w, defs)
		read += 1
	return read


## Once, at start-up, for a world from before 0.84 (sim/systems/lands.gd `migrate`): every other land's
## file read once, its book and explored map onto the line and its digest made. The maps read.
static func migrate(world, defs, store) -> int:
	return Lands.migrate(world, defs, store, func(k: String, w): Lands.line(world).lands[k] = make(w, defs))
