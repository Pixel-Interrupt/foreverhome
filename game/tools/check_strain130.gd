extends SceneTree
## 1.3 the century's strain (docs/ASKS.md century_strain): a 100-year skip left an industrial
## village's land strained for decades, the dead walking and its people dying. Not spells: spoil.
## A mining village dug its ground out for stone, every spoil tile strains its land each day for
## twenty to forty years (systems/spoil.gd), and nothing told it to stop. Now a village weighs its
## want to dig by what it knows of its land (Spoil.wary: Strain.known_strain from its readers, word
## carried, soured land anyone sees, and the strain its standing spoil will hold the land at, in
## plain sight), continuously, so it eases off before its land is felt. Tending the land is
## wanted more with severity, as it was; its numbers against spoil are checked here.
## tests/test_strain130.py runs it.
##   godot --headless --path game --script res://tools/check_strain130.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Spoil := preload("res://sim/systems/spoil.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Children := preload("res://sim/systems/children.gd")
const AWAY := Vector2i(2, 2)
const UTC := "2026-01-01T00:00:00Z"
const PID := "eastmere"

var defs: Defs
var c: Dictionary

const SCENARIOS := [
	"holding_back_is_continuous_in_what_the_land_bears",
	"a_village_that_reads_its_land_souring_digs_less_and_tends_more",
	"a_village_sees_its_own_pits_coming",
	"pits_on_a_neighbours_side_count",
	"a_village_at_rest_digs_as_before",
	"the_day_step_holds_back_the_same",
	"tending_carries_a_few_pits_and_only_rest_the_rest",
	"the_player_decides_for_themselves",
	"a_reload_carries_on",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	c = defs.config.balance
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in SCENARIOS:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

## Eastmere turned to stone and iron (keen to clear), the player far away.
func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	var mix := {}
	var others: Array = Bent.ids(defs).filter(func(t): return t != "mining")
	for th in Bent.ids(defs):
		mix[th] = 0.6 if th == "mining" else 0.4 / float(others.size())
	w.entities[int(w.place_ids[PID])].ai[Bent.KEY] = Bent._thousandths(mix)
	Bent._rev += 1
	w.pc_entity().pos = AWAY
	Tiers.update(w, defs)
	return w


func _reload(w: World) -> World:
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


func _folk(w: World) -> Array:
	return Places.members(w, PID)


func _grown(w: World) -> Array:
	return _folk(w).filter(func(o): return o.alive and not Children.is_child(o))


## Nobody of the village reads the land; or (`reader`) one grown one does.
func _readers(w: World, reader: bool) -> void:
	for o in _folk(w):
		o.skills.erase("magic")
		o.ai.erase("news")
	if reader:
		_grown(w)[0].skills["magic"] = float(c.read_level)


## Short of stone, every day (the want to dig stays).
func _no_stone(w: World) -> void:
	var home: Rect2i = Places.area(w, PID)
	for st in Places.stores(w, defs, home):
		var n := Inventory.count(st.storage, "stone")
		if n > 0:
			Inventory.take(st.storage, "stone", n)
			w.ledger_change("stone", -n)
	for o in _folk(w):
		var n := Inventory.count(o.inventory, "stone")
		if n > 0:
			Inventory.take(o.inventory, "stone", n)
			w.ledger_change("stone", -n)


func _set_strain(w: World, s: float) -> void:
	var pe = w.entities[int(w.place_ids[PID])]
	if s <= 0.0:
		pe.ai.erase("strain")
	else:
		pe.ai["strain"] = int(round(s * 1000.0))


func _forget_spoil(w: World) -> void:
	w.entities[w.homestead].ai.erase(Spoil.KEY)


## The ground about the village dug out `n` tiles (standing spoil in its land).
func _pits(w: World, n: int) -> int:
	var made := 0
	for i in n:
		var p := Spoil.site_for(w, defs, PID)
		if p.x < 0:
			break
		Work.work_out(w, defs, p, Spoil.SPOIL)
		made += 1
	return made


## `days` days of the village's own digging with its land held at strain `s` and its spoil
## forgotten each day (only what it knows of the land weighs on it). Returns the tiles dug.
func _digs_at(s: float, reader: bool, days: int) -> int:
	var w := _world()
	_readers(w, reader)
	var dug := 0
	for i in days:
		w.time += Clock.DAY
		_no_stone(w)
		_forget_spoil(w)
		_set_strain(w, s)
		dug += Spoil.village_day(w, defs)
	return dug


# --- scenarios ------------------------------------------------------------------------------

## The chance a day falls smoothly with the strain a reader knows: the whole chance at rest, none
## once the land is felt; no jump anywhere between.
func holding_back_is_continuous_in_what_the_land_bears() -> String:
	var w := _world()
	_readers(w, true)
	var folk := _folk(w)
	var felt := float(c.felt_from)
	var last := -1.0
	var line := []
	for i in 121:
		var s := float(i) * 0.1
		_set_strain(w, s)
		var ch: float = Spoil.chance(w, defs, PID, folk)
		if i == 0 and absf(ch - Spoil.WRECK_CHANCE) > 0.0001:
			return "at rest the chance is %.3f, not %.3f" % [ch, Spoil.WRECK_CHANCE]
		if s >= felt and ch > 0.0:
			return "the land felt (%.1f) and still a chance of %.3f" % [s, ch]
		if last >= 0.0 and (ch > last + 0.00001 or last - ch > Spoil.WRECK_CHANCE * 0.1 / felt + 0.0005):
			return "the chance jumped from %.4f to %.4f at strain %.1f" % [last, ch, s]
		last = ch
		if i % 20 == 0:
			line.append("%.0f: %.3f" % [s, ch])
	print("   chance a day by the strain a reader knows: %s" % ", ".join(line))
	return ""


## A reader of the land (or word carried) weighs the village's digging down: fewer tiles dug the
## more strained it knows its land, none once it is felt; and tending is wanted more as it sours.
func a_village_that_reads_its_land_souring_digs_less_and_tends_more() -> String:
	var counts := []
	for s in [0.0, 2.0, 4.0, 6.0, float(c.felt_from)]:
		counts.append(_digs_at(s, true, 240))
	print("   tiles dug in 240 days, land held at strain 0, 2, 4, 6, %d (a reader): %s" % [int(c.felt_from), counts])
	for i in range(1, counts.size()):
		if int(counts[i]) >= int(counts[i - 1]) and int(counts[i - 1]) > 0:
			return "dug no fewer at the higher strain: %s" % [counts]
	if int(counts[0]) < 10 or int(counts[-1]) != 0:
		return "at rest %d, once felt %d" % [counts[0], counts[-1]]
	# with nobody who reads it, a land worn but not felt doesn't hold the village back...
	var blind := _digs_at(4.0, false, 240)
	if blind != int(counts[0]):
		return "nobody reads it, yet a worn land changed the digging (%d against %d)" % [blind, counts[0]]
	# ...word carried does, as a reader's would
	var w := _world()
	_readers(w, false)
	_set_strain(w, 20.0)
	var sev := Strain.severity(w, defs, PID)
	var it := {"k": "strained", "p": PID, "t": w.time, "s": Strain.word(sev, 20.0), "n": int(round(sev * 100.0))}
	if Spoil.wary(w, defs, PID, _folk(w)) < 1.0:   # (soured past a quarter: anyone sees it)
		return "a soured land doesn't hold a village with no reader back"
	_set_strain(w, 12.0)
	var before: float = Spoil.wary(w, defs, PID, _folk(w))
	_grown(w)[0].ai["news"] = [it]
	var after: float = Spoil.wary(w, defs, PID, _folk(w))
	print("   no reader, land at 12: wary %.2f; with word of it carried: %.2f" % [before, after])
	if before != 0.0 or after < 1.0:
		return "word carried of a strained land didn't hold the village back (%.2f -> %.2f)" % [before, after]
	# tending: wanted more as the land sours, and the day step tends once it is felt past rite_from
	var mage = _grown(w)[0]
	mage.skills["magic"] = float(c.read_level)
	for n in mage.needs:
		mage.needs[n] = 100.0
	var wants := []
	for sv in [0.0, 0.1, 0.3, 0.6, 0.9]:
		_set_strain(w, float(c.felt_from) + sv * (float(c.full_at) - float(c.felt_from)) + (0.0 if sv > 0.0 else 4.0))
		wants.append(Strain.rite_wanted(w, defs, mage))
	print("   the rite wanted at severity 0, 0.1, 0.3, 0.6, 0.9: %s" % [wants])
	for i in range(1, wants.size()):
		if float(wants[i]) < float(wants[i - 1]):
			return "the rite is wanted less as the land sours: %s" % [wants]
	if float(wants[0]) != 0.0 or float(wants[-1]) <= float(wants[2]):
		return "the rite isn't wanted more as the land sours: %s" % [wants]
	var tended := 0
	for d in 10:
		w.time += Clock.DAY
		_set_strain(w, 20.0)
		for n in mage.needs:
			mage.needs[n] = 100.0
		if Strain.member_day(w, defs, mage, 8.0) > 0.0:
			tended += 1
	if tended < 9:
		return "the day step tended a sour land on %d days in 10" % tended
	return ""


## With nobody who reads the land, the village still sees its pits: the strain its standing spoil
## will hold its land at weighs its digging down, a tile at a time; a pit or two weighs nothing.
func a_village_sees_its_own_pits_coming() -> String:
	var w := _world()
	_readers(w, false)
	var folk := _folk(w)
	var line := []
	var last := 1.0
	var standing := 0
	for n in 9:
		if n > 0:
			standing += _pits(w, 1)
		_set_strain(w, 0.0)   # (the land itself at rest: only the pits are seen)
		var ch: float = Spoil.chance(w, defs, PID, folk)
		line.append("%d: %.3f" % [standing, ch])
		if standing <= 2 and absf(ch - Spoil.WRECK_CHANCE) > 0.0001:
			return "two pits already hold the village back (%.3f)" % ch
		if ch > last + 0.00001:
			return "a pit more and a higher chance"
		last = ch
	print("   chance a day by the pits standing (no reader): %s; coming strain at 8 pits %.1f" % [", ".join(line), Spoil.coming(w, defs, PID)])
	if last > 0.0:
		return "eight pits (%.1f coming) and still digging (%.3f)" % [Spoil.coming(w, defs, PID), last]
	return ""


## 1.6: a pit lies in the land of whoever's side it is on the day it's dug, and in another's once they
## grow over it. So a village counts every pit in reach of its homes, and holds back as much from
## one it would dig on a neighbour's side: from what its own land would come to, and from what theirs would.
func pits_on_a_neighbours_side_count() -> String:
	var w := _world()
	_readers(w, false)
	var folk := _folk(w)
	var n := _pits(w, 9)
	_set_strain(w, 0.0)
	var other: Dictionary = {}
	for pl in w.map.places:
		if String(pl.id) != PID:
			other = pl
			break
	var was: Rect2i = other.area
	w.map.places.erase(other)
	w.map.places.push_front(other)   # (a tile in two areas is the first's)
	other.area = Places.area(w, PID).grow(Spoil.WRECK_REACH)
	var there := 0
	for t in Spoil.tiles(w):
		there += 1 if Strain.place_at(w, defs, t[0]) == String(other.id) else 0
	var ch: float = Spoil.chance(w, defs, PID, folk)
	print("   %d pits, %d of them on %s's side: chance %.3f" % [n, there, other.id, ch])
	other.area = was
	if there < n:
		return "the pits should lie on the neighbour's side here"
	if ch > 0.0:
		return "nine pits about its homes, a neighbour's by today's line, and still digging (%.3f)" % ch
	var base: Rect2i = Places.area(w, PID)
	for pl in w.map.places:
		if String(pl.id) == PID:
			base = pl.get("base", base)
	var y := base.get_center().y
	if not Spoil._in_reach(w, defs, PID, Vector2i(base.end.x + Places.GROW_LOOK - 1, y)):
		return "ground its homes may yet grow over should count"
	if Spoil._in_reach(w, defs, PID, Vector2i(base.end.x + Places.GROW_LOOK + 60, y)):
		return "ground far past any it may come to should not"
	return ""


## A land at rest with no spoil to speak of: the village digs on exactly the days it did before
## (its hash under WRECK_CHANCE, resting WRECK_REST days between).
func a_village_at_rest_digs_as_before() -> String:
	var w := _world()
	_readers(w, true)
	var pe = w.entities[int(w.place_ids[PID])]
	var dug := []
	var expect := []
	var last := -Spoil.WRECK_REST
	for i in 200:
		w.time += Clock.DAY
		_no_stone(w)
		_forget_spoil(w)
		_set_strain(w, 0.0)
		var today := Clock.day(w.time)
		if absi(hash([PID, today, Spoil.PROCESS])) % 1000 < roundi(Spoil.WRECK_CHANCE * 1000.0) and today - last >= Spoil.WRECK_REST:
			expect.append(today)
			last = today
		if Spoil.village_day(w, defs) > 0:
			dug.append(today)
		if int(pe.ai.get(Spoil.LAST, -1)) == today and not dug.has(today):
			return "dug on day %d without saying so" % today
	print("   200 days at rest: dug on %d days (the old rule: %d)" % [dug.size(), expect.size()])
	if dug != expect:
		return "dug on %s, the old rule %s" % [dug, expect]
	return ""


## The day step (a skip) goes through the same village day: a village that knows its land worn
## digs less there too, and none once it is felt.
func the_day_step_holds_back_the_same() -> String:
	var counts := []
	for s in [0.0, 6.0, float(c.felt_from)]:   # (at 4 it's 17 tiles for 22, less than two runs of one world differ by; at 6 it's half)
		var w := _world()
		_readers(w, true)
		Skip.begin(w, defs)
		var dug := [0]
		var at: float = s
		var count := func(_d):
			_no_stone(w)
			_forget_spoil(w)
			_set_strain(w, at)
			var grown := _grown(w)
			if not grown.is_empty() and not grown.any(func(o): return Strain.reads(defs, o)):
				grown[0].skills["magic"] = float(c.read_level)   # (a reader dead or gone: another reads it)
			var pe = w.entities[int(w.place_ids[PID])]
			if int(pe.ai.get(Spoil.LAST, -1)) == Clock.day(w.time):
				dug[0] += 1
		_no_stone(w)
		_set_strain(w, s)
		Chronicle.run_days(w, defs, 150, count)
		counts.append(int(dug[0]))
	print("   the day step, 150 days, land at strain 0, 6, %d (a reader): tiles dug %s" % [int(c.felt_from), counts])
	if int(counts[0]) < 6 or int(counts[1]) >= int(counts[0]) or int(counts[2]) != 0:
		return "the day step dug %s" % [counts]
	return ""


## The rite against spoil, by the numbers: a day's tending carries about eight tiles' daily strain
## (sixteen beside standing stones), so a land with ten pits tended every day stays below felt;
## twenty-five pits are past any tending without stones (only rest answers them), and a village
## that sees them digs no more.
func tending_carries_a_few_pits_and_only_rest_the_rest() -> String:
	var mage_level := 3.0
	var rite := float(c.rite_restores) * (1.0 + float(c.rite_per_level) * Work.effective_level(defs, mage_level))
	print("   a day's rite (magic %.0f): %.2f strain; a spoil tile %.2f a day: carries %.1f tiles (%.1f beside standing stones)" % [mage_level, rite, Spoil.SPOIL_STRAIN_DAY, rite / Spoil.SPOIL_STRAIN_DAY, rite * float(c.shrine_rite_mult) / Spoil.SPOIL_STRAIN_DAY])
	var ends := {}
	for n in [10, 25]:
		var w := _world()
		_readers(w, false)
		var got := _pits(w, n)
		if got < n:
			return "only %d pits could be dug" % got
		var mage = _grown(w)[0]
		mage.skills["magic"] = mage_level
		for d in 150:
			w.time += Clock.DAY
			_no_stone(w)
			Spoil.day(w, defs)
			if Strain.strain_of(w, PID) > 0.0 and not Strain.tended_today(w, PID):
				Strain.rite_at(w, defs, mage, PID)
			Strain.day(w, defs)
		ends[n] = Strain.strain_of(w, PID)
		if Spoil.tiles(w).size() > n:
			return "the village dug on beside %d pits (%d now)" % [n, Spoil.tiles(w).size()]
	print("   150 days tended every day: 10 pits -> strain %.1f, 25 pits -> %.1f (felt from %d)" % [ends[10], ends[25], int(c.felt_from)])
	if float(ends[10]) >= float(c.felt_from):
		return "ten pits tended daily are still felt (%.1f)" % ends[10]
	if Strain.severity_of(defs, float(ends[25])) < 0.5:
		return "twenty-five pits are within tending's reach (%.1f): the doc's numbers are off" % ends[25]
	return ""


## The player is told, and decides: a strained land doesn't stop them digging it out.
func the_player_decides_for_themselves() -> String:
	var w := _world()
	var home: Rect2i = Places.area(w, PID)
	_set_strain(w, 30.0)
	var spot := Vector2i(-1, -1)
	var stand := Vector2i(-1, -1)
	for y in range(home.position.y - 12, home.end.y + 12):
		for x in range(home.position.x - 12, home.end.x + 12):
			var p := Vector2i(x, y)
			if spot.x >= 0 or not w.map.in_bounds(p) or not w.map.has_tag(p, "dig") or Spoil.refusal(w, defs, p) != "":
				continue
			for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = p + off
				if spot.x < 0 and w.map.walkable(q) and w.structure_at(q) == null and not w.map.has_tag(q, "dig"):
					spot = p
					stand = q
	if spot.x < 0:
		return "no ground to dig about %s" % PID
	var pc = w.pc_entity()
	pc.pos = stand
	Inventory.add(pc.inventory, "pickaxe", 1)
	w.ledger_change("pickaxe", 1)
	var ch := Work.check(w, defs, pc, "dig_out_ground")
	if String(ch.why) != "":
		return "the player can't dig on strained land: %s" % ch.why
	return ""


## A village part way along (pits standing, the land worn, a reader) saved and loaded goes on the
## same: the same tiles dug on the same days, the same strain.
func a_reload_carries_on() -> String:
	var w := _world()
	_readers(w, true)
	_pits(w, 3)
	_set_strain(w, 3.0)
	var w2 := _reload(w)
	for i in 120:
		for x in [w, w2]:
			x.time += Clock.DAY
			_no_stone(x)
			Spoil.day(x, defs)
			Strain.day(x, defs)
	var a := Spoil.tiles(w)
	var b := Spoil.tiles(w2)
	print("   120 days on after a reload: %d tiles standing (and %d), strain %.2f (and %.2f)" % [a.size(), b.size(), Strain.strain_of(w, PID), Strain.strain_of(w2, PID)])
	if a != b or Strain.strain_of(w, PID) != Strain.strain_of(w2, PID):
		return "the two went different ways"
	if a.size() <= 3:
		return "the village didn't dig at all in 120 days (%d tiles)" % a.size()
	return ""

