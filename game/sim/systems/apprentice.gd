extends RefCounted
## 0.99 (apprentice; the designer, 2026-12-21, "lock that all in"): an apprenticeship. A new
## character, once made (and after the tutorial dream, if they dream), chooses what they were
## apprenticed in before the story begins: one skill they have none of, from any skill in the game,
## the hollow art too, at LEVEL. The tutorial dream carries nothing back (Dreaming.wake): the
## apprenticeship is the one thing a new character starts with beyond their people's skills, and real
## learning after it means finding teachers. The lead's notes, approved with it:
##  (a) a first use at LEVEL, so it can be used at once: a first recipe, plan, or spell learned with it
##      (`first`: FIRST's choice for the skill, else the first learnable recipe of the skill at LEVEL
##      or under that they don't know); a skill whose works are open to all (foraging, hunting, the
##      songs of Oaksinging once it is known) needs nothing more, and its words say what it does;
##  (b) word of where a master of it lives: a news piece `master` {a, nm, p: their village, s: the
##      skill} for the best living hand at it on the map (`master`), carried like any news;
##  (c) the hollow art warns first (the screen) and, learned through Magic.learn, its god leaves them
##      as any learner's does (Gods.learned_art);
##  (d) children coming of age take one too (`come_of_age`, from Children.grow_up and Chronicle's
##      grown arrivals): chosen as a villager chooses what to learn, by their leanings, what their
##      household lacks and their village is given to (Leanings.want), and a parent's trade; the
##      hollow art only for one who has come round to it (Hollow `accept` at `teach_at`);
##  (e) the title "apprentice oaksinger" (`title`; 1.5: it grows with the skill, to "oaksinger" and
##      "master oaksinger") shows where titles show, until a reached aim gives them a better one.
## State (whole words, no format bump): `ai.appr` the apprenticeship taken (a skill id, or ART);
## `ai.appr_due` 1 while a new player character's choice waits (the screen asks, at once and again
## on load). Event `apprenticed {skill, first, master, place}` (history).
## Ties and cost: Leanings, Knowledge, Magic.learn (the art's god), News, Places. Nothing in a tick:
## one pass over the living at a choice (the master), a leanings reckoning at a coming of age.

const Lazy := preload("res://sim/core/lazy.gd")
const Words := preload("res://sim/core/words.gd")

const KEY := "appr"
const DUE := "appr_due"
const ART := "dark_art"            # the hollow art (Dark.ART): an apprenticeship of its own
const LEVEL := 1.0
const MASTER_LEAST := 3.0          # a master knows it at least this well (Knowledge.ROLE_LEVEL)
const MAGIC := "magic"
const SALT := 99099
## The first use learned with an apprenticeship, where the skill's works must be learned (else the
## first learnable recipe of the skill at LEVEL or under: `first`).
const FIRST := {"crafting": "process:make_shield", "smithing": "process:forge_knife", "medicine": "process:make_woundwort_poultice",
		"construction": "structure:storehouse", "magic": "spell:glimmer", "dark_art": "spell:glimmer"}
## What an apprentice of each can do, said where nothing has to be learned for it.
const USE_WORDS := {
	"foraging": "gather berries, roots, and mushrooms with a surer hand",
	"cooking": "cook a meal at a fire",
	"construction": "build",
	"crafting": "make things at a bench",
	"hunting": "hunt game and set snares",
	"melee": "fight hand to hand",
	"ranged": "shoot a sling or a bow",
	"social": "talk people round",
	"medicine": "treat a wound",
	"magic": "cast",
	"smithing": "work iron at a forge",
	"calligraphy": "write out a plan of something you know, on paper in ink",
	"farming": "sow and harvest a field",
	"animal_handling": "milk, shear, and tend animals",
	"oaksinging": "sing a felled tree's stump back into a sapling, and wake a glow-lantern",
	"dark_art": "draw a spell's price from someone beside you instead of paying it yourself",
}
## "apprentice <noun>": the title an apprenticeship gives.
const NOUNS := {"foraging": "forager", "forestry": "forester", "mining": "miner", "fishing": "fisher", "cooking": "cook", "construction": "builder", "crafting": "crafter", "hunting": "hunter",
		"melee": "fighter", "ranged": "archer", "social": "go-between", "medicine": "healer", "magic": "mage", "smithing": "smith",
		"calligraphy": "scribe", "farming": "farmer", "animal_handling": "herder", "oaksinging": "oaksinger"}
## 1.5 (appr_title_grows): the skill at which the title drops "apprentice", and at which it is a master's:
## the levels the roads' own titles come at (goals.json: a journeyman at 50, a master at 75).
const SKILLED := 50.0
const MASTERED := 75.0
const NONE := {}
const NO_LIST := []


# --- what can be chosen --------------------------------------------------------------------------

## The apprenticeships open to `e`: every skill (listed order) they are below LEVEL at, then the
## hollow art if they don't know it. Nothing once they have taken one.
static func choices(defs, e) -> Array:
	var out := []
	if e == null or e.ai.has(KEY):
		return out
	for sk in defs.listed("skills"):
		if float(e.skills.get(String(sk), 0.0)) < LEVEL and Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(String(sk)):
			out.append(String(sk))
	if defs.has("spells", ART) and not e.spells.has(ART):
		out.append(ART)
	return out


static func is_art(id: String) -> bool:
	return id == ART


## "Oaksinging", "The hollow art".
static func label(defs, id: String) -> String:
	if is_art(id):
		return String(defs.get_def("spells", ART).get("label", "The hollow art")) if defs.has("spells", ART) else "The hollow art"
	return String(defs.get_def("skills", id).get("label", id)) if defs.has("skills", id) else id


## "apprentice oaksinger", "apprentice of the hollow art".
static func title_for(defs, id: String) -> String:
	if is_art(id):
		return "apprentice of %s" % label(defs, id).to_lower()
	if NOUNS.has(id):
		return "apprentice " + String(NOUNS[id])
	return "apprentice of %s" % label(defs, id).to_lower()


## The title `e`'s apprenticeship gives ("" none). 1.5 (appr_title_grows; the designer: "As the apprentice
## skill improves, update that to "Smith" "Master Smith" etc, so i'm not forever labelled apprentice
## smith"): it grows with that skill, the player's and a villager's alike: "apprentice smith", then
## "smith" from SKILLED, then "master smith" from MASTERED.
static func title(defs, e) -> String:
	if e == null or not e.ai.has(KEY):
		return ""
	var id := String(e.ai[KEY])
	var level := float(e.skills.get(MAGIC if is_art(id) else id, 0.0))
	if level < SKILLED:
		return title_for(defs, id)
	var noun := "hollow mage" if is_art(id) else String(NOUNS.get(id, ""))
	if noun == "":
		return title_for(defs, id)
	return noun if level < MASTERED else "master " + noun


## "smithing", "the hollow art": what they were apprenticed in, inside a sentence.
static func craft_words(defs, e) -> String:
	return label(defs, taken(e)).to_lower()


static func taken(e) -> String:
	return String(e.ai.get(KEY, "")) if e != null else ""


static func due(e) -> bool:
	return e != null and e.alive and int(e.ai.get(DUE, 0)) == 1 and not e.ai.has(KEY)


## A new player character: the choice waits (the screen asks).
static func mark_due(e) -> void:
	if e != null and not e.ai.has(KEY):
		e.ai[DUE] = 1


# --- the first use -------------------------------------------------------------------------------

## What an apprenticeship in `id` would teach `e` ("process:<id>", "structure:<id>", "spell:<id>"),
## "" when the skill's works need nothing learned (or there is nothing at LEVEL to learn).
static func first(defs, e, id: String) -> String:
	var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
	var want := String(FIRST.get(id, ""))
	if want.begins_with("spell:"):
		var sp := want.get_slice(":", 1)
		if is_art(id) and _knows_a_spell(defs, e):
			return ""   # (the art's first use is a spell to draw for: one they know already will do)
		if defs.has("spells", sp) and not e.spells.has(sp):
			return want
		for s in defs.ids("spells"):   # (else the first spell to be had with nothing before it)
			var d: Dictionary = defs.get_def("spells", s)
			if not e.spells.has(s) and String(d.get("kind", "")) != "art" and not d.get("requires_art", false) and d.get("requires_spells", NO_LIST).is_empty() and d.has("cast_cost"):
				return "spell:" + String(s)
		return ""
	if want != "" and Knowledge.is_recipe(defs, want) and not Knowledge.knows(null, defs, e, want):
		return want
	if is_art(id) or not defs.has("skills", id):
		return ""
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("skill", "")) != id or float(d.get("requires", NONE).get("skill_level", 0.0)) > LEVEL:
			continue
		var key: String = Knowledge.process_key(String(pid))
		if Knowledge.is_recipe(defs, key) and not Knowledge.knows(null, defs, e, key) and not d.get("requires", NONE).has("lore"):
			return key
	return ""


static func _knows_a_spell(defs, e) -> bool:
	for s in e.spells:
		if not (defs.has("spells", s) and String(defs.get_def("spells", s).get("kind", "")) == "art"):
			return true
	return false


## "make a shield", "cast Glimmer", "build a storehouse", or the skill's own words.
static func use_words(defs, id: String, first_key: String) -> String:
	if first_key.begins_with("spell:"):
		var sp := first_key.get_slice(":", 1)
		var cast := "cast %s" % String(defs.get_def("spells", sp).get("label", sp)) if defs.has("spells", sp) else "cast"
		return ("%s, and %s" % [USE_WORDS[ART], cast]) if is_art(id) else cast
	if first_key.begins_with("structure:"):
		return "build %s" % Lazy.l("res://sim/systems/knowledge.gd").thing_words(defs, first_key)
	if first_key.begins_with("process:"):
		return "make %s" % Lazy.l("res://sim/systems/knowledge.gd").thing_words(defs, first_key)
	return String(USE_WORDS.get(id, "use it"))


# --- the master ----------------------------------------------------------------------------------

## The best living hand at `id` on the map with a village to be found in (the hollow art: the one who
## knows it with the most magic), at least MASTER_LEAST; nearest first among equals. {} none.
static func master(world, defs, e, id: String) -> Dictionary:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var best = null
	var best_v := -1.0
	var best_d := 1 << 30
	for o in world.living_people():
		if o == e or o.id == world.pc or o.ai.has("undead"):
			continue
		var v := 0.0
		if is_art(id):
			if not o.spells.has(ART):
				continue
			v = float(o.skills.get(MAGIC, 0.0))
		else:
			v = float(o.skills.get(id, 0.0))
			if v < MASTER_LEAST:
				continue
		var home: String = Places.home_id(world, o)
		if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
			continue
		var d := 1 << 29
		if e.pos != null and o.pos != null:
			d = maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y))
		if v > best_v + 0.0001 or (absf(v - best_v) <= 0.0001 and (d < best_d or (d == best_d and o.id < best.id))):
			best = o
			best_v = v
			best_d = d
	if best == null:
		return {}
	return {"id": int(best.id), "name": String(best.name), "place": Places.home_id(world, best), "level": best_v}


## The news piece of a master: carried and told like any.
static func master_piece(world, m: Dictionary, id: String) -> Dictionary:
	return {"k": "master", "p": String(m.place), "t": world.time, "h": 0, "by": -1, "a": int(m.id), "nm": String(m.name), "s": id, "x": -1, "y": -1}


# --- taking it -----------------------------------------------------------------------------------

## The `apprentice` command (and a coming of age): "" or why not. The skill to LEVEL, the first use,
## the master's word, the title.
static func take(world, defs, e, id: String) -> String:
	if e == null or e.kind != "person":
		return "Who?"
	if e.ai.has(KEY):
		return "%s has served an apprenticeship already." % e.name
	if not id in choices(defs, e):
		return "%s can't be apprenticed in that." % e.name
	var World = Lazy.l("res://sim/state/world.gd")
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
	var got := first(defs, e, id)
	if is_art(id):
		Magic.learn(world, defs, e, ART)   # (its lasting price on belonging; every god leaves them: Gods.learned_art)
		e.skills[MAGIC] = World.q(maxf(float(e.skills.get(MAGIC, 0.0)), LEVEL))
	else:
		e.skills[id] = World.q(maxf(float(e.skills.get(id, 0.0)), LEVEL))
	if got.begins_with("spell:"):
		Magic.learn(world, defs, e, got.get_slice(":", 1))
	elif got != "":
		Knowledge._add(e, got)   # (quietly: the apprenticeship's event says it)
	e.ai[KEY] = id
	e.ai.erase(DUE)
	var m := {} if (e.id != world.pc and world.skipping) else master(world, defs, e, id)   # (a skip's many comings of age: no pass over the living each)
	var data := {"skill": id, "first": got}
	var who := [e.id]
	if not m.is_empty():
		data["master"] = int(m.id)
		data["place"] = String(m.place)
		who.append(int(m.id))
		Lazy.l("res://sim/systems/news.gd").learn(world, e, master_piece(world, m, id))
	world.record("apprenticed", who, data, e.id == world.pc)
	return ""


## The screen's word on what an apprenticeship in `id` gives `e` (before it is taken).
## `now`: said after it is taken, with the first use it gave (`first_key`).
static func gives_words(defs, e, id: String, now := false, first_key := "") -> String:
	var f := first_key if now else first(defs, e, id)
	var lvl := "Magic %d and the art" % int(LEVEL) if is_art(id) else "%s %d" % [label(defs, id), int(LEVEL)]
	var price := ""
	if f.begins_with("spell:") and defs.has("spells", f.get_slice(":", 1)):   # 1.3 (magic_price_shown): a spell's price, before it is chosen
		var lw: String = Lazy.l("res://sim/systems/magic.gd").learn_words(defs, f.get_slice(":", 1))
		if lw != "nothing lasting":
			price = " Its price: %s." % lw
	return "%s. You can %s%s.%s" % [lvl, "now " if now else "", use_words(defs, id, f), price]


## The first use the apprenticeship gave `e` ("" none, or not taken): from its event.
static func first_given(world, e) -> String:
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if String(ev.kind) == "apprenticed" and int(ev.who[0]) == int(e.id):
			return String(ev.data.get("first", ""))
	return ""


# --- coming of age (parity) ----------------------------------------------------------------------

## A child come of age takes an apprenticeship as a villager chooses what to learn: by want (their
## leanings, what their household lacks, what their village is given to: Leanings.want), x1.5 for
## each parent who works at it (MASTER_LEAST+), drawn by a hash of the world, them and the skill (no
## draw on world.rng). The hollow art only for one who has come round to it. Returns the id ("" none).
static func come_of_age(world, defs, e) -> String:
	if e == null or e.ai.has(KEY):
		return ""
	var opts := choices(defs, e)
	if opts.is_empty():
		return ""
	var pick := choose(world, defs, e, opts)
	if pick == "":
		return ""
	return pick if take(world, defs, e, pick) == "" else ""


## The choice a villager would make (and "Choose for me" on the player's card): by want.
static func choose(world, defs, e, opts: Array) -> String:
	var Leanings = Lazy.l("res://sim/systems/leanings.gd")
	var Hollow = Lazy.l("res://sim/systems/hollow.gd")
	var Social = Lazy.l("res://sim/systems/social.gd")
	var cen: Dictionary = Leanings.census_of(world, defs, e)
	var parents := []
	for b in Social.bonds_of(world, e.id, "parent"):
		if int(b.b) == e.id and world.entities.has(int(b.a)):
			parents.append(world.entities[int(b.a)])
	var ws := []
	var total := 0.0
	for id in opts:
		var w := 0.0
		if is_art(id):
			if e.id != world.pc and Hollow.accept_of(e) < int(Hollow.cfg(defs).get("teach_at", Hollow.MOST + 1)):
				continue
			w = 0.5
		else:
			w = maxf(0.05, float(Leanings.want(world, defs, e, id, cen)))
			for p in parents:
				if float(p.skills.get(id, 0.0)) >= MASTER_LEAST:
					w *= 1.5
		ws.append([id, w])
		total += w
	if ws.is_empty() or total <= 0.0:
		return ""
	var r := float(absi(hash([int(world.world_seed), int(e.id), SALT])) % 100000) / 100000.0 * total
	for x in ws:
		r -= float(x[1])
		if r <= 0.0:
			return String(x[0])
	return String(ws[-1][0])
