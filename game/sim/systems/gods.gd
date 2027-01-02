extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.81 Gods & religion (the designer, 2026-12-05: "religion is personal, not village-based";
## the cost plan agreed 2026-12-06). Config `gods` (data/config/gods.json says what each number
## does); shrines are `god_shrine` structures (data/structures/gods.json) with `god` on them.
##
## The same six gods in every world (the Sower, the Green, the Shield, the Quiet, the Anvil, the
## Mender): forces of nature, who don't dislike each other. Each person follows one or none:
## `ai.faith` {g: the god ("" none), f: favour, n: others at home who follow the same god, d: the
## day they took it up, o: the day of their last offering, t: the day of their last taboo broken;
## the Shield's `s`/`x`, when they last began a fight or were set upon}. Whole numbers and words.
##
##  - **Who follows whom** (`weights`): each god's weight (no god's: `godless`) x their traits' and
##    life aim's leanings x the pull of those at home they think well of. Taken up once
##    (`assign`: a new person, or everyone of an older world on load: `populate`), then weighed
##    again on their own day every `weigh_days` with chance `turn_chance` (`_reconsider`), the god
##    they follow counting `hold` + `hold_per_favour` x favour. Hashes, never world.rng. The player
##    chooses (`set_god`, a button). Changing god resets favour to nothing: the whole cost.
##  - **Favour** rises with offerings (`per_offering` by the shrine's level) and prayer (the day of
##    prayer kept, a prayer alone: `prayed`), falls `fade` of itself a day and with a broken taboo.
##  - **Offerings**: once a day in the daily pass a villager offers from the household's stores (no
##    walk: as kept animals feed since 0.79), at the household's best shrine of their god, if the
##    household has `spare_days` of food a head; the player walks to a shrine of theirs and offers
##    from the pack (`offer`). None is made of what home's crafts or its herd's winter need kept.
##  - **Answered prayers** (`_answer`): a day's chance `answer_chance` x favour, real but rare:
##    yield or pace in the god's skills (Aims.yield_mult / pace_mult read `ai.blessed`), nerve in
##    a fight (Combat.morale_check), mood, or the household's sick and hurt made well.
##  - **Taboos** ride on what happens anyway: the hour's look at the log (`from_event`, from
##    News._origins: food rotted, a fight begun then fled, a dark cast or a thrall raised, a word
##    broken, the sick turned away), a blow at someone fleeing in panic (`struck`, Combat), a
##    gathering on land worked bare (`worked`, Work._complete). `broke`: favour, mood, regard.
##  - **Belonging** (`belonging`, Needs.belonging_target) reads `n`, counted once a place a day.
##  - **Shrines**: `shrine_want` (Priorities' building want and the day step's plan): sticks for a
##    god with `build_at` followers at home and no shrine, a level up at `raise_at`. Only a follower
##    raises one (Upgrades.refusal); a new one is its planner's god (`god_for_plan`).
##  - **Moving** (`move_to`, Moving.day): a life aim of faith, nobody at home of their god.
##  - **Pacts and levies** (`shared`): heads of one god lean toward agreeing.
## Cost: the daily pass is once a person a day in the night's place parts (and the day step);
## nothing a tick or a think.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const KEY := "faith"
const BLESS := "blessed"      # {g, k: yield|pace|nerve, u: the last day, sk: [skills], m: percent, nv: nerve}
const NONE := {}
const NO_LIST := []
const FAITH_AIMS := ["faith", "faith_2", "faith_3"]   # a life aim of faith (Moving)
const STAMP := "gods"      # on the homestead entity: everyone has taken up a faith once (populate)
const SALT_TAKE := 811
const SALT_TURN := 812
const SALT_WEIGH := 813
const SALT_ANSWER := 814
const SALT_MOVE := 815
const SALT_PRAYER := 816

static var off := false       # tools: the before


static func cfg(defs) -> Dictionary:
	return NONE if off else defs.config.get("gods", NONE)


# --- the gods --------------------------------------------------------------------------------------

static var _ix_defs = null
static var _ix := {}

static func god(defs, id: String) -> Dictionary:
	if not is_same(_ix_defs, defs):
		_ix = {}
		for g in cfg(defs).get("list", NO_LIST):
			_ix[String(g.id)] = g
		_ix_defs = defs
	return _ix.get(id, NONE)


## The gods' ids in the data's order.
static func ids(defs) -> Array:
	return cfg(defs).get("list", NO_LIST).map(func(g): return String(g.id))


static func label(defs, id: String) -> String:
	return String(god(defs, id).get("label", "no god")) if id != "" else "no god"


## "The Sower" -> "the Sower's" for words in a sentence.
static func name_of(defs, id: String) -> String:
	var l := label(defs, id)
	return "the " + l.substr(4) if l.begins_with("The ") else l


# --- a person ------------------------------------------------------------------------------------

## 0.85 (the designer: "A prayer currently toasts 'amen'. Make it fantasy and themed per god"):
## a line of `e`'s prayer, from their god's `prayer_words` (the godless: `godless_prayer_words`), one
## by a hash of the world, the person and the day (no draw: a pure read for the screen). `salt`
## tells two prayers of the same day apart.
static func prayer_line(world, defs, e, salt := 0) -> String:
	var g := of(e)
	var lines: Array = god(defs, g).get("prayer_words", NO_LIST) if g != "" else cfg(defs).get("godless_prayer_words", NO_LIST)
	if lines.is_empty():
		return "Amen."
	var i: int = Lazy.l("res://sim/systems/aims.gd").mix(world.world_seed, int(e.id), Clock.day(world.time), SALT_PRAYER + salt) % lines.size()
	return String(lines[i])


## The god `e` follows ("" for none, or not yet weighed).
static func of(e) -> String:
	var f = e.ai.get(KEY)
	return String(f.get("g", "")) if f is Dictionary else ""


static func favour(e) -> int:
	var f = e.ai.get(KEY)
	return int(f.get("f", 0)) if f is Dictionary else 0


static func _hash01(world, a: int, b: int, salt: int) -> float:
	return float(Lazy.l("res://sim/systems/aims.gd").mix(world.world_seed, a, b, salt) % 100003) / 100003.0


## The path's start a life aim is on (the data's leanings name the starts, and some steps).
static var _root_defs = null
static var _roots := {}

static func _root(defs, gid: String) -> String:
	if not is_same(_root_defs, defs):
		_roots = {}
		_root_defs = defs
	if _roots.has(gid):
		return _roots[gid]
	var Aims = Lazy.l("res://sim/systems/aims.gd")
	var at := gid
	for i in 8:
		var b: Array = Aims.before(defs, at)
		if b.is_empty():
			break
		at = String(b[0])
	_roots[gid] = at
	return at


static func _aim_mult(defs, table: Dictionary, e) -> float:
	var a = e.ai.get("aim")
	if not a is Dictionary or table.is_empty():
		return 1.0
	var gid := String(a.get("id", ""))
	if table.has(gid):
		return float(table[gid])
	return float(table.get(_root(defs, gid), 1.0))


static func _trait_mult(defs, table: Dictionary, e) -> float:
	var m := 1.0
	for t in Lazy.l("res://sim/systems/traits.gd").of(defs, e):
		m *= float(table.get(String(t), 1.0))
	return m


## [[god or "", weight]], no god first, then the gods in the data's order: their nature, their aim
## and the pull of those they live with and think well of.
static func weights(world, defs, e) -> Array:
	var c := cfg(defs)
	var pulls := {}
	var home := Places.home_id(world, e)
	if home != "" and world.place_ids.has(home):
		var at := float(c.pull_regard)
		for o in Places.members(world, home):
			if o == e or o.kind != "person" or not o.alive or not o.ai.has(KEY):
				continue
			if Social.opinion(world, e.id, o.id) >= at:
				var og := of(o)
				pulls[og] = int(pulls.get(og, 0)) + 1
	var out := []
	out.append(["", float(c.godless) * _trait_mult(defs, c.get("godless_traits", NONE), e) * _aim_mult(defs, c.get("godless_aims", NONE), e) * _pull(c, pulls, "")])
	for g in c.list:
		var id := String(g.id)
		var v: float = _trait_mult(defs, g.traits, e) * _aim_mult(defs, g.aims, e) * _pull(c, pulls, id)
		if id == MENDER:   # 1.7 (healers_mender): whoever heals others comes to the one who binds wounds, the more the better they are at it
			v *= 1.0 + HEALS_LEAN * clampf(float(e.skills.get("medicine", 0.0)) / HEALS_FULL, 0.0, 1.0)
		out.append([id, v])
	return out


static func _pull(c: Dictionary, pulls: Dictionary, id: String) -> float:
	return minf(float(c.pull_most), 1.0 + float(c.pull_per) * int(pulls.get(id, 0)))


static func _pick(world, ws: Array, e, salt: int) -> String:
	var total := 0.0
	for w in ws:
		total += float(w[1])
	if total <= 0.0:
		return ""
	var r := _hash01(world, Clock.day(world.time), int(e.id), salt) * total
	for w in ws:
		r -= float(w[1])
		if r < 0.0:
			return String(w[0])
	return String(ws[-1][0])


## Takes up a faith for the first time (a new person; everyone of an older world on load).
static func assign(world, defs, e) -> void:
	var g := _pick(world, weights(world, defs, e), e, SALT_TAKE)
	e.ai[KEY] = {"g": g, "f": 0, "d": Clock.day(world.time)}


## On their own day, now and then, they weigh it again; the god they follow holds them.
static func _reconsider(world, defs, e) -> void:
	var c := cfg(defs)
	var day := Clock.day(world.time)
	if (day + int(e.id)) % int(c.weigh_days) != 0 or _hash01(world, day, int(e.id), SALT_WEIGH) >= float(c.turn_chance):
		return
	var now := of(e)
	var ws := weights(world, defs, e)
	for w in ws:
		if String(w[0]) == now:
			w[1] = float(w[1]) * (float(c.hold) + float(c.hold_per_favour) * favour(e))
	var g := _pick(world, ws, e, SALT_TURN)
	if g != now:
		turn(world, defs, e, g)


## `e` follows `g` from now ("" for none): favour starts again from nothing. `cast_out`: their god
## left them (0.88: they learned the hollow art), not they it.
static func turn(world, defs, e, g: String, cast_out := false) -> void:
	var was := of(e)
	var stung := 0
	if was != "" and g != was and not cast_out:   # 0.96: leaving a god stings (`leave_sting`)
		stung = leave_sting(world, e, was)
	e.ai[KEY] = {"g": g, "f": 0, "d": Clock.day(world.time)}
	if not e.ai.get(BLESS, NONE).has("angry"):
		e.ai.erase(BLESS)   # (0.86: an angered god's turn against them stands its days: no turning away from it)
	var data := {"g": g, "from": was}
	if cast_out:
		data["hollow"] = 1
	if stung > 0:
		data["stung"] = stung
	world.record("turned_to", [e.id], data, e.id == world.pc)


## 0.96 (the designer: "a real sting"): turning away from a god (to another, or to none) costs each
## living follower of it who knows `e` (an opinion of them held at all) LEAVE_REGARD of their regard,
## fading as any grudge does (Social.drift); the god's favour is lost with it (`turn` starts afresh).
## Everyone alike, the player and villagers (NPC parity); not a god who left them (the hollow art).
## Returns how many it stung. Cost: one pass over the living on a turn (a villager's turn is rare).
const LEAVE_REGARD := 15.0

static func leave_sting(world, e, was: String) -> int:
	var n := 0
	for o in stung_by(world, e, was):
		Social.shift(world, o.id, e.id, -LEAVE_REGARD)
		n += 1
	return n


## The living followers of `g` who know `e` (hold any opinion of them): who leaving `g` would sting.
static func stung_by(world, e, g: String) -> Array:
	var out := []
	if g == "":
		return out
	var ops: Dictionary = world.opinions
	for o in world.living_people():
		if o != e and o.kind == "person" and of(o) == g and ops.has(Vector2i(o.id, e.id)):
			out.append(o)
	return out


## The words a choice that leaves `e`'s god carries before it is made ("" when they follow none).
static func leave_words(world, defs, e) -> String:
	var g := of(e)
	if g == "":
		return ""
	var n := stung_by(world, e, g).size()
	var who := ("the %d who follow %s and know you think %d less of you" % [n, name_of(defs, g), int(LEAVE_REGARD)]) if n != 1 \
			else ("the one who follows %s and knows you thinks %d less of you" % [name_of(defs, g), int(LEAVE_REGARD)])
	if n == 0:
		who = "nobody who follows %s knows you yet to mind" % name_of(defs, g)
	return "Leaving %s: your favour is lost, and %s." % [name_of(defs, g), who]


## 0.96 (gods at character creation): what following `gid` gives and asks, in plain words from the
## data ({pros: [], cons: []}); "" is no god.
static func pros_cons(defs, gid: String) -> Dictionary:
	if gid == "":
		return {"pros": ["No taboo to keep and no offerings to make.", "Nobody to let down by leaving."],
				"cons": ["No prayers answered.", "No fellowship of faith at home."]}
	var gd := god(defs, gid)
	return {"pros": ["Answered prayers: %s." % String(gd.get("answer_words", "")),
				"Belonging grows with others at home who follow %s." % name_of(defs, gid),
				"Favour from prayer and from offerings at its shrines, more at a temple."],
			"cons": ["Taboo: %s." % taboo_words(defs, gid),
				"Offerings cost food or goods: %s." % _offer_list(defs, gid),
				"Lonely with nobody at home who follows %s: belonging falls." % name_of(defs, gid)]}


static func _offer_list(defs, gid: String) -> String:
	var names := PackedStringArray()
	for it in god(defs, gid).get("offerings", NO_LIST):
		if defs.has("items", String(it)):
			names.append(String(defs.get_def("items", String(it)).label).to_lower())
		if names.size() >= 3:
			break
	return Words.or_list(names) if not names.is_empty() else "what it asks"


## 0.88 (the designer: learning hollow magic "can't unlearn it, and it's taboo to all gods. Yara can't
## worship a god now (which is fine - teeth)"): whether `e` knows the hollow art, which every god
## holds taboo (`every_taboo`), so that none will have them: they follow no god for as long as they
## live. Ties and cost: Dark.art_of (a look over their spells), once a day each and on a choice.
static func hollow(defs, e) -> bool:
	return Lazy.l("res://sim/systems/dark.gd").art_of(defs, e) != ""


## Magic.learn: the hollow art learned, their god leaves them.
static func learned_art(world, defs, e) -> void:
	if not cfg(defs).is_empty() and e.ai.has(KEY) and of(e) != "":
		turn(world, defs, e, "", true)


## The `set_god` command: the player chooses ("" for none). "" or why not.
static func set_god(world, defs, e, g: String) -> String:
	if cfg(defs).is_empty():
		return "There are no gods here."
	if g != "" and god(defs, g).is_empty():
		return "There's no such god."
	if e.ai.has(KEY) and of(e) == g:
		return "You follow %s already." % label(defs, g) if g != "" else "You follow no god already."
	if g != "" and hollow(defs, e):
		return "No god will have you: you know the hollow art, and every god holds it taboo."
	turn(world, defs, e, g)
	return ""


## 0.96: the god chosen on the creation pages (view/new_world_screen.gd's "god"; "" for none), taken up
## as a new person takes up a faith: no favour yet, nothing left behind (so no sting). An unknown god,
## or one the hollow art bars, is no god.
static func chosen(world, defs, e, g: String) -> void:
	if cfg(defs).is_empty():
		return
	if g != "" and (god(defs, g).is_empty() or hollow(defs, e)):
		g = ""
	e.ai[KEY] = {"g": g, "f": 0, "d": Clock.day(world.time)}


## Everyone of an older world (or a world just founded) who has no faith yet takes one up, once:
## by the same rules as anyone new. Not the player: they choose. Returns how many.
static func populate(world, defs) -> int:
	var hs = world.entities.get(world.homestead)
	if cfg(defs).is_empty() or hs == null or int(hs.ai.get(STAMP, 0)) > 0:
		return 0
	hs.ai[STAMP] = 1   # (once: a reload is the same world)
	var n := 0
	for e in world.living_people():
		if _counts(world, e) and not e.ai.has(KEY):
			assign(world, defs, e)
			n += 1
	if n > 0:
		var seen := {}
		for e in world.living_people():
			if _counts(world, e) and of(e) != "":
				var home := Places.home_id(world, e)
				if not seen.has(home):
					seen[home] = _tally(world, home)
				_set_n(world, e, home, seen[home])
	return n


static func _counts(world, e) -> bool:
	return e.kind == "person" and e.alive and e.id != world.pc and not e.ai.has("undead") and not e.ai.has("trader")


# --- the day ---------------------------------------------------------------------------------------

## Once a day for everyone (the night's place parts, `Night.mine`; the day step): the faith taken
## up or weighed again; then for each follower: others of their god at home, favour fading, the
## household's offering, and now and then an answered prayer.
static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	var Night = Lazy.l("res://sim/systems/night.gd")
	var today := Clock.day(world.time)
	var mine := []
	for e in world.living_people():
		if e.kind != "person" or not e.alive or e.ai.has("undead") or e.ai.has("trader") or not Night.mine(e):
			continue
		mine.append(e)
		var bl = e.ai.get(BLESS)
		if bl is Dictionary and int(bl.get("u", -1)) < today:
			e.ai.erase(BLESS)
		if hollow(defs, e):   # 0.88: no god keeps one who knows the hollow art (an older world's too)
			if not e.ai.has(KEY):
				e.ai[KEY] = {"g": "", "f": 0, "d": today}
			elif of(e) != "":
				turn(world, defs, e, "", true)
			continue
		if e.id == world.pc:
			continue
		if not e.ai.has(KEY):
			assign(world, defs, e)
		else:
			_reconsider(world, defs, e)
	var places := {}
	for e in mine:
		var f = e.ai.get(KEY)
		if not f is Dictionary:
			continue
		var g := String(f.get("g", ""))
		if g == "":
			if f.size() > 3:
				e.ai[KEY] = {"g": "", "f": 0, "d": int(f.get("d", today))}
			continue
		var home := Places.home_id(world, e)
		if home != "" and world.place_ids.has(home) and not places.has(home):
			places[home] = _place(world, defs, home)
		var pl: Dictionary = places.get(home, NONE)
		_set_n(world, e, home, pl.get("n", NONE))
		var fv := int(f.get("f", 0))
		if fv > 0:
			fv -= maxi(1, roundi(float(fv) * float(c.fade)))
		if e.id != world.pc and not pl.is_empty() and pl.sh.has(g) and int(f.get("o", -1)) != today and bool(pl.spare):
			if _offer_from_stores(world, defs, pl, g):
				fv += int(c.per_offering[int(pl.sh[g][1]) - 1])
				f["o"] = today
		fv = clampi(fv, 0, int(c.favour_most))
		f["f"] = fv
		if fv > 0 and _hash01(world, today, int(e.id), SALT_ANSWER) < float(c.answer_chance) * float(fv) / float(c.favour_most):
			_answer(world, defs, e, g)


## A place's faith for the day: {n: god -> followers, sh: god -> [shrine, level], area, hid, spare, heads}.
static func _place(world, defs, home: String) -> Dictionary:
	var c := cfg(defs)
	var area := Places.area(world, home)
	var sh := {}
	for s in Places.in_area(world, area):
		var lv := int(defs.get_def("structures", s.type).get("god_shrine", 0))
		if lv > 0 and s.has("god") and (not sh.has(String(s.god)) or int(sh[String(s.god)][1]) < lv):
			sh[String(s.god)] = [s, lv]
	var n := _tally(world, home)
	var spare := false
	if not sh.is_empty():
		var heads := 0
		for o in Places.members(world, home):
			if o.kind == "person" and o.alive:
				heads += 1
		var per: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
		spare = Places.food_at(world, defs, area) >= float(c.spare_days) * per * maxi(1, heads)
	return {"n": n, "sh": sh, "area": area, "hid": home, "spare": spare, "heads": Places.members(world, home).size()}


static func _tally(world, home: String) -> Dictionary:
	var n := {}
	if home == "" or not world.place_ids.has(home):
		return n
	for o in Places.members(world, home):
		if o.kind == "person" and o.alive and o.ai.has(KEY):
			var g := of(o)
			if g != "":
				n[g] = int(n.get(g, 0)) + 1
	return n


static func _set_n(world, e, home: String, n: Dictionary) -> void:
	var f = e.ai.get(KEY)
	if not f is Dictionary:
		return
	if home == "" or not world.place_ids.has(home) or Places.is_group_home(home):
		f.erase("n")   # (no village: belonging from faith neither rises nor falls)
		return
	f["n"] = maxi(0, int(n.get(of(e), 0)) - 1)


## One offering from the household's stores to `g`: the god's own offerings first, else any food.
## 1.5 (offerings_spare_materials; the designer: "I've made a LOT of charcoal on my current map but it just
## disappears"; four of the Anvil's gave one each a day, all but the two a smelt takes): never what is worked
## with, its charcoal and iron. Who wants to give those carries them to a shrine themself (`offer`).
## Through the ledger, no walk. True if one was made.
static func _offer_from_stores(world, defs, pl: Dictionary, g: String) -> bool:
	var area: Rect2i = pl.area
	var item := ""
	var herd: Dictionary = Lazy.l("res://sim/systems/livestock.gd").herd_keep(world, defs, String(pl.hid))   # 1.6: nor the grain the hens winter on
	for it in god(defs, g).get("offerings", NO_LIST):
		if "material" in defs.get_def("items", String(it)).get("tags", NO_LIST) or "metal" in defs.get_def("items", String(it)).get("tags", NO_LIST):
			continue
		if Places.count_at(world, defs, area, String(it)) > _kept_for_crafts(defs, String(it), int(pl.get("heads", 1))) + int(herd.get(String(it), 0)):
			item = String(it)
			break
	if item == "":
		item = _any_food(world, defs, area, herd)
	if item == "":
		return false
	var got := Places.take_at(world, defs, area, item, 1)
	if int(got.qty) <= 0:
		return false
	world.ledger_change(item, -int(got.qty))
	return true


## 1.1 (the Alderthorpe charcoal): what a household keeps of `item` for its own crafts (a smith's
## charcoal and iron: HomeCrafts' keep), which no offering from the stores takes. A worshipper of
## the Anvil offered the smelt's charcoal every night, and the smith, with ore at home, never smelted.
static func _kept_for_crafts(defs, item: String, heads: int) -> int:
	var HomeCrafts = Lazy.l("res://sim/systems/home_crafts.gd")
	var most := 0
	for c in HomeCrafts.crafts(defs):
		if String(c[1]) == item:
			most = maxi(most, HomeCrafts.keep_of(c, maxi(1, heads)))
	return most


static func _any_food(world, defs, area: Rect2i, herd: Dictionary) -> String:
	for s in Places.stores(world, defs, area):
		for st in s.storage:
			if "food" in defs.get_def("items", String(st.item)).get("tags", NO_LIST) \
					and (not herd.has(String(st.item)) or Places.count_at(world, defs, area, String(st.item)) > int(herd[String(st.item)])):
				return String(st.item)
	return ""


# --- prayer and the player's offering --------------------------------------------------------------

## A day of prayer kept, or a prayer alone (Worship._credit): favour for a follower.
static func prayed(defs, e) -> void:
	var c := cfg(defs)
	var f = e.ai.get(KEY)
	if c.is_empty() or not f is Dictionary or String(f.get("g", "")) == "":
		return
	f["f"] = mini(int(c.favour_most), int(f.get("f", 0)) + int(c.per_prayer))


## A shrine `pos` touches (any god's), the one it is on first (1.5, underfoot_first), else null.
static func shrine_near(world, defs, pos: Vector2i):
	var beside = null
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		if int(d.get("god_shrine", 0)) <= 0 or not s.has("god"):
			continue
		var at := Rect2i(int(s.pos[0]), int(s.pos[1]), int(d.footprint[0]), int(d.footprint[1]))
		if at.has_point(pos):
			return s
		if beside == null and at.grow(1).has_point(pos):
			beside = s
	return beside


static func level(defs, s) -> int:
	return int(defs.get_def("structures", s.type).get("god_shrine", 0)) if s != null else 0


## What `e` would offer from their pack to `g` ("" for nothing fitting).
static func pack_offering(defs, e, g: String) -> String:
	for it in god(defs, g).get("offerings", NO_LIST):
		if Inventory.count(e.inventory, String(it)) > 0:
			return String(it)
	for st in e.inventory:
		if "food" in defs.get_def("items", String(st.item)).get("tags", NO_LIST):
			return String(st.item)
	return ""


## Why `e` can't offer at the shrine beside them now ("" if they can).
static func offer_refusal(world, defs, e) -> String:
	var c := cfg(defs)
	if c.is_empty() or e.pos == null:
		return "There's nowhere to make an offering here."
	var s = shrine_near(world, defs, e.pos)
	if s == null:
		return "You'd need to be at a shrine."
	var g := of(e)
	if g == "":
		return "You follow no god. Choose one on your Character sheet."
	if String(s.god) != g:
		return "This shrine is %s's; you follow %s." % [name_of(defs, String(s.god)), name_of(defs, g)]
	if not e.combat.is_empty():
		return "Not in the middle of a fight."
	if int(e.ai[KEY].get("o", -1)) == Clock.day(world.time):
		return "You've made an offering today."
	if pack_offering(defs, e, g) == "":
		return "You carry nothing to offer: %s takes food (%s best)." % [name_of(defs, g), _offer_words(defs, g)]
	return ""


static func _offer_words(defs, g: String) -> String:
	var bits := PackedStringArray()
	for it in god(defs, g).get("offerings", NO_LIST).slice(0, 2):
		bits.append(String(defs.get_def("items", String(it)).get("label", it)).to_lower())
	return Words.or_list(bits)


## The `offer` command: the player's offering by hand at a shrine of their god.
static func offer(world, defs, e) -> String:
	var why := offer_refusal(world, defs, e)
	if why != "":
		return why
	var c := cfg(defs)
	var s = shrine_near(world, defs, e.pos)
	var g := of(e)
	var item := pack_offering(defs, e, g)
	var got := Inventory.take(e.inventory, item, 1)
	world.ledger_change(item, -int(got.qty))
	var f: Dictionary = e.ai[KEY]
	var add := int(c.per_offering[level(defs, s) - 1])
	f["f"] = mini(int(c.favour_most), int(f.get("f", 0)) + add)
	f["o"] = Clock.day(world.time)
	world.record("offering", [e.id], {"g": g, "item": item, "shrine": int(s.id), "add": add}, e.id == world.pc)
	return ""


# --- answered prayers --------------------------------------------------------------------------------

static func _answer(world, defs, e, g: String) -> void:
	var c := cfg(defs)
	var a: Dictionary = god(defs, g).get("answer", NONE)
	var k := String(a.get("kind", ""))
	var data := {"g": g, "k": k}
	var until := Clock.day(world.time) + int(c.answer_days)
	match k:
		"yield", "pace":
			e.ai[BLESS] = {"g": g, "k": k, "u": until, "sk": a.get("skills", NO_LIST).duplicate(), "m": roundi(float(c.answer_mult) * 100.0)}
		"nerve":
			e.ai[BLESS] = {"g": g, "k": k, "u": until, "nv": int(c.answer_nerve)}
		"mood":
			Social.add_moodlet(world, e, float(c.answer_mood), float(c.answer_days) * 24.0, "prayer_answered")
		"heal":
			var who = _ailing(world, defs, e)
			if who == null:
				return   # (nobody to heal: the prayer waits, the favour kept)
			_heal(world, defs, who)
			data["who"] = int(who.id)
		_:
			return
	e.ai[KEY]["f"] = maxi(0, favour(e) - int(c.answer_cost))
	var pc = world.pc_entity()
	var theirs: bool = e.id == world.pc or (pc != null and Places.home_id(world, e) == Places.home_id(world, pc) and Places.home_id(world, pc) != "")
	world.record("prayer_answered", [e.id], data, theirs)


## The household's worst off (sick, hurt or short of HP): `e` first when they are.
static func _ailing(world, defs, e):
	var best = null
	var bw := 0
	var people := [e]
	var home := Places.home_id(world, e)
	if home != "" and world.place_ids.has(home):
		people.append_array(Places.members(world, home))
	for o in people:
		if o.kind != "person" or not o.alive:
			continue
		var w: int = o.conditions.size() * 3 + o.injuries.size() * 2 + (1 if o.hp < o.hp_max else 0)
		if w > bw:
			bw = w
			best = o
	return best


static func _heal(world, defs, o) -> void:
	for cnd in o.conditions:
		cnd["treated"] = true
	for inj in o.injuries.duplicate():
		o.injuries.erase(inj)
		world.record("injury_healed", [o.id], {"injury": inj.id}, o.id == world.pc)
	o.hp = o.hp_max


## Aims.yield_mult / pace_mult: x this in `skill` while answered.
static func blessed_mult(e, kind: String, skill: String) -> float:
	var bl = e.ai.get(BLESS)
	if not bl is Dictionary or String(bl.get("k", "")) != kind or not skill in bl.get("sk", NO_LIST):
		return 1.0
	return float(bl.get("m", 100)) / 100.0


## Combat.morale_check: nerve while answered.
static func nerve(e) -> int:
	var bl = e.ai.get(BLESS)
	return int(bl.get("nv", 0)) if bl is Dictionary else 0


# --- taboos ------------------------------------------------------------------------------------------

## 0.85 (the designer: "make dark magic taboo for every god"): `why` is god `g`'s taboo, its own or
## the one every god holds (`every_taboo`).
static func holds_taboo(defs, g: String, why: String) -> bool:
	if g == "" or why == "":
		return false
	return String(god(defs, g).get("taboo", "")) == why or String(cfg(defs).get("every_taboo", "")) == why


## The words for taboo `why` of god `g` (its own words, or every god's); "" for `why` "" gives all of
## `g`'s: its own, then every god's when that is another.
static func taboo_words(defs, g: String, why := "") -> String:
	var d := god(defs, g)
	var c := cfg(defs)
	var every := String(c.get("every_taboo", ""))
	if why != "" and why != String(d.get("taboo", "")) and why == every:
		return String(c.get("every_taboo_words", why))
	var own := String(d.get("taboo_words", "a taboo"))
	if why == "" and every != "" and every != String(d.get("taboo", "")):
		return "%s; and, as for every god, %s" % [own, String(c.get("every_taboo_words", every))]
	return own


## `e` broke `why` (a taboo word): only theirs counts (their god's own, or every god's), once a day.
static func broke(world, defs, e, why: String) -> void:
	var c := cfg(defs)
	var f = e.ai.get(KEY) if e != null else null
	if c.is_empty() or not f is Dictionary or e.kind != "person" or not e.alive:
		return
	var g := String(f.get("g", ""))
	if not holds_taboo(defs, g, why):
		return
	var today := Clock.day(world.time)
	if int(f.get("t", -1)) == today:
		return
	f["t"] = today
	f["f"] = maxi(0, int(f.get("f", 0)) - int(c.taboo_favour))
	Social.add_moodlet(world, e, float(c.taboo_mood), float(c.taboo_hours), "broken_taboo")
	var home := Places.home_id(world, e)
	var n := 0
	if home != "" and world.place_ids.has(home):
		for o in Places.members(world, home):
			if o != e and o.kind == "person" and o.alive and of(o) == g:
				Social.shift(world, o.id, e.id, -float(c.taboo_regard))
				n += 1
	world.record("taboo_broken", [e.id], {"g": g, "why": why, "n": n}, e.id == world.pc)


## The hour's look at the log (News._origins): the deeds that break a taboo.
static func from_event(world, defs, ev: Dictionary) -> void:
	var who: Array = ev.who
	if who.is_empty():
		return
	match String(ev.kind):
		"rotted":
			_rotted(world, defs, ev)
		"engaged":   # the Shield's: a fight they began (not one they were drawn into)
			var a = world.entities.get(int(who[0]))
			var t = world.entities.get(int(who[1])) if who.size() > 1 else null
			if t != null and of(t) == "shield":
				t.ai[KEY]["x"] = int(ev.t)
			if a != null and of(a) == "shield" and int(a.ai[KEY].get("x", -1)) < int(ev.t) - Clock.HOUR:
				a.ai[KEY]["s"] = int(ev.t)
		"ran_from_fight":
			var r = world.entities.get(int(who[0]))
			if r != null and of(r) == "shield" and int(r.ai[KEY].get("s", -1)) >= int(ev.t) - 3 * Clock.HOUR:
				r.ai[KEY].erase("s")
				broke(world, defs, r, "flee")
		"cast":
			if ev.data.has("from"):   # paid through someone else: the dark art
				broke(world, defs, world.entities.get(int(who[0])), "dark")
		"raised":
			broke(world, defs, world.entities.get(int(who[0])), "dark")
		"obligation_broken", "pledge_broken", "promise_broken":   # (0.95: a promised hand let slide is a broken word too, as Help says)
			broke(world, defs, world.entities.get(int(who[0])), "word")
		"healer_wanted_pay":   # 1.7: the sick turned away for want of pay
			broke(world, defs, world.entities.get(int(who[1])), "sick")
		"help_answered":
			if String(ev.data.get("need", "")) in ["sick", "hurt", "wounded"] and String(ev.data.get("choice", "")) in ["no", "lapse"]:
				broke(world, defs, world.entities.get(int(who[0])), "sick")


## 0.95 (the designer): food rotting in your own pack always breaks the Sower's taboo; rot in the
## household's stores only when a lot rots at once: `rot_store_most` portions or more in one day for
## that household (the place entity's `ai.rot_day` [day, portions], whole numbers), so a crumb gone
## off in a full store is no sin, a winter's meat let spoil is.
const ROT_DAY := "rot_day"
const MENDER := "mender"
const HEALS_LEAN := 2.0    # 1.7 (healers_mender): a master healer is this much more drawn to the Mender
const HEALS_FULL := 40.0   # ...with this much Medicine

static func _rotted(world, defs, ev: Dictionary) -> void:
	if not "food" in defs.get_def("items", String(ev.data.get("item", ""))).get("tags", NO_LIST):
		return
	var owner := int(ev.who[0])
	var e = world.entities.get(owner)
	if e != null and e.kind == "person":
		broke(world, defs, e, "rot")   # (their own pack)
		return
	var key := String(Lazy.l("res://sim/systems/night.gd").structure_keys(world).get(owner, ""))
	if key == "" or not world.place_ids.has(key):
		return
	var pe = world.entities.get(int(world.place_ids[key]))
	if pe == null:
		return
	var today := Clock.day(int(ev.get("t", world.time)))
	var tally = pe.ai.get(ROT_DAY)
	if not (tally is Array) or int(tally[0]) != today:
		tally = [today, 0]
	tally[1] = int(tally[1]) + int(ev.data.get("qty", 1))
	pe.ai[ROT_DAY] = tally
	if int(tally[1]) < int(cfg(defs).get("rot_store_most", 4)):
		return
	for o in Places.members(world, key):
		if of(o) == "sower":
			broke(world, defs, o, "rot")


## Combat: a blow landed on someone fleeing in panic (the yielded).
static func struck(world, defs, attacker, target) -> void:
	if target.kind == "person" and bool(target.combat.get("panic", false)) and attacker.kind == "person" and of(attacker) == "shield":
		broke(world, defs, attacker, "flee")


## Work._complete: a gathering of the wild land where it gives `lm` of untouched ground's.
static func worked(world, defs, e, lm: float) -> void:
	var c := cfg(defs)
	if not c.is_empty() and lm < float(c.bare_below) and of(e) == "green":
		broke(world, defs, e, "bare")


## 0.95 (the designer): whether a round of `pid` from `source` would break the Green's taboo for `e`
## (a follower of the Green, the wild land there worked bare: Work._complete's reading). The Do
## sheet's gather rows warn by it; a repeated round stops before it (Work.tick; a villager's too);
## villagers look past such ground for better (AI._nearest_tag_spot). A single round begun by hand
## there still breaks it.
static func bare_at(world, defs, e, pid: String, source) -> bool:
	if e == null or not (source is Vector2i) or of(e) != "green":
		return false
	var c := cfg(defs)
	var Land = Lazy.l("res://sim/systems/land.gd")
	if c.is_empty() or not Land.wild(defs, pid) or Lazy.l("res://sim/systems/sward.gd").sown_ground(world, defs, source):
		return false
	return Land.mult_at(world, defs, pid, source) < float(c.bare_below)


## The words a stopped run gives (`work_stopped`'s why): "the ground here is worked bare (the Green's taboo)".
static func bare_words(defs) -> String:
	return "the ground here is worked bare (%s's taboo)" % name_of(defs, "green")


# --- the Anvil's warning -----------------------------------------------------------------------------

## 0.95 (the designer): four game hours before one of the player's promises (Offers) or pledges
## (Asks) lapses, a toast, only for a follower of the Anvil (whose taboo a lapse breaks). Once a
## promise: `warned` on its dictionary. Called from Offers.hour and Asks' pledge hour (live only).
## 0.95 (the designer: "employer tasks too"): an employer's task (Requests.assign: `due`, a day
## after it is given) is warned the same way, `kind` "task", `who` the employer (warn_task).
const WORD_WARN_HOURS := 4

static func warn_word(world, defs, pc, d: Dictionary, kind: String, who := -1) -> void:
	if pc == null or d.has("warned") or of(pc) != "anvil" or not (d.has("until") or d.has("due")):
		return
	var left: int = int(d.get("until", d.get("due", 0))) - world.time
	if left <= 0 or left > WORD_WARN_HOURS * Clock.HOUR:
		return
	d["warned"] = 1
	var data := {"kind": kind, "h": maxi(1, ceili(float(left) / Clock.HOUR))}
	if who < 0:
		who = int(d.get("for", d.get("from", -1)))
	world.record("word_due", [pc.id, who] if who >= 0 else [pc.id], data, true)


## The player's employer's task, if they follow the Anvil and have one (Offers.hour, live only).
static func warn_task(world, defs, pc) -> void:
	if pc == null or of(pc) != "anvil":
		return
	var emp: Array = Lazy.l("res://sim/systems/requests.gd").employment(world, pc)
	if not emp.is_empty() and emp[0].state.get("task") is Dictionary:
		warn_word(world, defs, pc, emp[0].state.task, "task", int(emp[1].id))


# --- a shrine wronged --------------------------------------------------------------------------------

## 0.86 (the designer: "dismantling a shrine displeases its god, burning one angers it"): `doer` took
## down (`how` "dismantle", Dismantle.dismantle) or burned down ("burn", Burning._burned_down) a
## shrine of god `g`. The doer's favour with that god falls (if it is theirs: favour is only ever
## with one's own god) and it weighs on them, more for burning. The god's followers who know think
## the less of the doer: those of the shrine's own village (their shrine, gone: they find it so) and
## any other follower who saw it (in sight, awake, in the bubble). A burning also angers the god
## (`_angered`): whoever burned it, follower or not, has the god's answer turned against them a few
## days (its yield or pace slowed, nerve lost, or a dark mood), as a prayer answered the other way.
## The same for everyone: the player, a villager, a band's fire-raiser (parity).
## Ties and cost: faith (favour, the answered prayer's own shapes), bonds (regard), the taboo's
## pattern (favour, mood, followers' regard). One pass over the shrine's village and the bubble when a
## shrine comes down; nothing a tick or a think.
const WRONG_FAVOUR := {"dismantle": 30, "burn": 80}
const WRONG_REGARD := {"dismantle": 6.0, "burn": 18.0}
const WRONG_MOOD := {"dismantle": -6.0, "burn": -12.0}
const WRONG_HOURS := 48.0
const WRONG_SIGHT := 20      # tiles: a follower who saw it
const ANGER_MULT := 0.7      # an angered god's answer turned about: yield or pace x this

static func shrine_wronged(world, defs, doer, s: Dictionary, how: String) -> void:
	var c := cfg(defs)
	var g := String(s.get("god", ""))
	if c.is_empty() or g == "" or god(defs, g).is_empty() or level(defs, s) <= 0 or doer == null or doer.kind != "person" or not WRONG_FAVOUR.has(how):
		return
	if of(doer) == g:
		doer.ai[KEY]["f"] = maxi(0, favour(doer) - int(WRONG_FAVOUR[how]))
		Social.add_moodlet(world, doer, float(WRONG_MOOD[how]), WRONG_HOURS, "shrine_wronged")
	var knew := {}
	var place: String = Lazy.l("res://sim/systems/hospitality.gd").place_of(world, s)
	if place != "" and world.place_ids.has(place):
		for o in Places.members(world, place):
			if o != doer and o.kind == "person" and o.alive and of(o) == g:
				knew[o.id] = o
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	for o in world.bubble():
		if o.kind == "person" and o.alive and o != doer and o.pos != null and not knew.has(o.id) and of(o) == g \
				and maxi(absi(o.pos.x - at.x), absi(o.pos.y - at.y)) <= WRONG_SIGHT and not Lazy.l("res://sim/systems/rouse.gd").asleep(o):
			knew[o.id] = o
	for id in knew:
		Social.shift(world, int(id), doer.id, -float(WRONG_REGARD[how]))
	var data := {"g": g, "how": how, "type": String(s.type), "n": knew.size()}
	if place != "":
		data["place"] = place
	if how == "burn":
		data["k"] = _angered(world, defs, doer, g)
	var pc = world.pc_entity()
	world.record("shrine_wronged", [doer.id], data, doer.id == world.pc or (pc != null and place != "" and place == Places.home_id(world, pc)))


## The god's answer turned against `e` for `answer_days` (its own shapes, the other way): "yield" or
## "pace" x ANGER_MULT in its skills, "nerve" less, else a dark mood. Their blessing, if any, is gone.
static func _angered(world, defs, e, g: String) -> String:
	var c := cfg(defs)
	var a: Dictionary = god(defs, g).get("answer", NONE)
	var k := String(a.get("kind", ""))
	var until := Clock.day(world.time) + int(c.answer_days)
	match k:
		"yield", "pace":
			e.ai[BLESS] = {"g": g, "k": k, "u": until, "sk": a.get("skills", NO_LIST).duplicate(), "m": roundi(ANGER_MULT * 100.0), "angry": 1}
		"nerve":
			e.ai[BLESS] = {"g": g, "k": k, "u": until, "nv": -int(c.answer_nerve), "angry": 1}
		_:
			e.ai.erase(BLESS)
			Social.add_moodlet(world, e, -float(c.answer_mood), float(c.answer_days) * 24.0, "god_angered")
			k = "mood"
	return k


# --- belonging, pacts, moving --------------------------------------------------------------------

## Needs.belonging_target: with others of their god at home it rises, with none it falls; the
## godless (and those of no village) nothing.
static func belonging(defs, e) -> float:
	var f = e.ai.get(KEY)
	if not f is Dictionary or not f.has("n"):   # (only a follower with a village home has `n`)
		return 0.0
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	var n := float(f.n)
	if n <= 0.0:
		return -float(c.belonging_alone)
	return float(c.belonging_per) * n / (n + float(c.belonging_company))


## Pacts.weigh and Defend.will: whether two heads follow one god.
static func shared(a, b) -> bool:
	return a != null and b != null and of(a) != "" and of(a) == of(b)


## Moving.day: someone living for their faith with nobody at home of their god goes, now and then,
## to the village where most follow it (with a bed and food for them). The place, or "".
static func move_to(world, defs, e, seen: Dictionary) -> String:
	var c := cfg(defs)
	var f = e.ai.get(KEY)
	if c.is_empty() or not f is Dictionary or String(f.get("g", "")) == "" or int(f.get("n", 1)) != 0:
		return ""
	var a = e.ai.get("aim")
	if not a is Dictionary or not String(a.get("id", "")) in FAITH_AIMS:
		return ""
	if _hash01(world, Clock.day(world.time), int(e.id), SALT_MOVE) >= float(c.move_chance):
		return ""
	var g := String(f.g)
	var home := Places.home_id(world, e)
	var Moving = Lazy.l("res://sim/systems/moving.gd")
	var best := ""
	var most := 0
	for p in world.map.places:
		var pid := String(p.id)
		if pid == home or not world.place_ids.has(pid) or Lazy.l("res://sim/systems/salt.gd").barred(world, pid):
			continue
		var n := int(_tally(world, pid).get(g, 0))
		if n <= most:
			continue
		var there: Dictionary = Moving.provision(world, defs, pid, e, false, seen)
		if not bool(there.bed) or float(there.food_days) < 3.0:
			continue
		best = pid
		most = n
	return best


# --- shrines --------------------------------------------------------------------------------------

## Priorities' building want (and the day step's plan): {u, type, by, god[, on]} or {}.
static func shrine_want(world, defs, home_id: String, people: Array) -> Dictionary:
	var c := cfg(defs)
	if c.is_empty() or home_id == "" or not world.place_ids.has(home_id) or Places.is_group_home(home_id):
		return NONE
	var area := Places.area(world, home_id)
	var Upgrades = Lazy.l("res://sim/systems/upgrades.gd")
	var Building = Lazy.l("res://sim/systems/building.gd")
	for pl in world.plans:
		if int(defs.get_def("structures", pl.type).get("god_shrine", 0)) > 0 and Building.of_home(world, pl, area):
			return NONE   # (one shrine at a time)
	var n := {}
	var by := {}
	for o in people:
		var g := of(o)
		if g != "" and o.id != world.pc:
			n[g] = int(n.get(g, 0)) + 1
			if not by.has(g):
				by[g] = o
	if n.is_empty():
		return NONE
	var sh := {}
	for s in Places.in_area(world, area):
		var lv := int(defs.get_def("structures", s.type).get("god_shrine", 0))
		if lv > 0 and s.has("god") and (not sh.has(String(s.god)) or level(defs, sh[String(s.god)]) < lv):
			sh[String(s.god)] = s
	var best := ""
	for g in ids(defs):   # (the most followers first; ties in the data's order)
		if n.has(g) and (best == "" or int(n[g]) > int(n[best])):
			best = g
	for g in [best] + ids(defs):
		if not n.has(g):
			continue
		var k := int(n[g])
		if not sh.has(g):
			if k >= int(c.build_at):
				return {"u": 0.32, "type": String(c.shrines[0]), "by": int(by[g].id), "god": g}
			continue
		var s: Dictionary = sh[g]
		var lv := level(defs, s)
		if lv < 3 and k >= int(c.raise_at[lv]) and Upgrades.plan_on(world, int(s.id)) == null \
				and Lazy.l("res://sim/systems/wear.gd").plan_on(world, int(s.id)) == null:
			return {"u": 0.3, "type": String(c.shrines[lv]), "by": int(by[g].id), "god": g, "on": int(s.id)}
	return NONE


## Building.place: the god a new shrine laid by `by_id` is for: theirs; else (one who follows none)
## the god most at their home follow that has no shrine there. "" for none.
static func god_for_plan(world, defs, by_id: int) -> String:
	var e = world.entities.get(by_id)
	if e == null:
		return ""
	if e.id == world.pc:
		return of(e)
	var home := Places.home_id(world, e)   # (a villager lays the one the household wants, whoever they follow)
	var want := shrine_want(world, defs, home, Places.members(world, home)) if home != "" and world.place_ids.has(home) else NONE
	return String(want.get("god", of(e)))


## Upgrades.refusal: only a follower raises a shrine.
static func raise_refusal(defs, e, s: Dictionary) -> String:
	if not s.has("god") or of(e) == String(s.god):
		return ""
	return "Only those who follow %s raise %s shrine." % [name_of(defs, String(s.god)), name_of(defs, String(s.god)) + "'s"]


# --- words --------------------------------------------------------------------------------------------

## A shrine's name: "the Sower's shrine".
static func shrine_words(defs, s: Dictionary) -> String:
	var l := String(defs.get_def("structures", s.type).label).to_lower()
	return "%s's %s" % [name_of(defs, String(s.get("god", ""))), l] if s.has("god") else l


## The chore board's line: who follows whom there, and their shrines ("" for nobody).
static func place_words(world, defs, pid: String) -> String:
	if cfg(defs).is_empty() or not world.place_ids.has(pid):
		return ""
	var n := _tally(world, pid)
	var none := 0
	for o in Places.members(world, pid):
		if o.kind == "person" and o.alive and o.ai.has(KEY) and of(o) == "":
			none += 1
	if n.is_empty() and none == 0:
		return ""
	var sh := {}
	for s in Places.in_area(world, Places.area(world, pid)):
		var lv := int(defs.get_def("structures", s.type).get("god_shrine", 0))
		if lv > 0 and s.has("god") and (not sh.has(String(s.god)) or level(defs, sh[String(s.god)]) < lv):
			sh[String(s.god)] = s
	var bits := PackedStringArray()
	for g in ids(defs):
		if n.has(g) or sh.has(g):
			bits.append("%s %d%s" % [label(defs, g), int(n.get(g, 0)),
					(" (" + String(defs.get_def("structures", sh[g].type).label).to_lower() + ")") if sh.has(g) else ""])
	if none > 0:
		bits.append("no god %d" % none)
	return "Faith: " + ", ".join(bits) + "."


## The Talk sheet's chip text and its card for `o`.
static func person_words(world, defs, o) -> Array:
	if cfg(defs).is_empty() or not o.ai.has(KEY):
		return []
	var g := of(o)
	if g == "":
		return ["No god", "%s follows no god." % o.name]
	var gd := god(defs, g)
	var n = o.ai[KEY].get("n")
	var home_line := "" if n == null else (" Nobody else at home follows %s." % name_of(defs, g) if int(n) == 0 else " %d others at home follow %s too." % [int(n), name_of(defs, g)])
	return [label(defs, g), "%s follows %s, god of %s.%s" % [o.name, name_of(defs, g), String(gd.of), home_line]]
