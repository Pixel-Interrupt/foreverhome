extends RefCounted
## 0.50: magic's price falls on the world (design 4.2.2: "magic requires balance"; the player,
## after the century: "I'm not really challenged or pressured anymore... make sure it scales
## nicely"). A spell's price is still paid by the caster (Magic.pay); and now every cast also
## draws on the balance of the land it is cast in. One caster now and then never notices; a
## place that leans on magic for everything strains its land, and the strain is what the world
## keeps of how much casting there is there against how fast the land heals.
##
## The land: each map place's area and `reach` tiles round it (a cast further out, in the
## wilds, strains nobody's land: spreading it out is an answer). Its strain is a number on the
## place entity's `ai.strain` (thousandths, a whole number; no format change), `ai.strain_day`
## the day it last healed. A cast adds its price (every need it drains) x `per_drain`
## (`on_cast`, from Magic.pay: wherever casting already happens, in every tier). Each day
## (`day`, at the day's turn live, and in the day step) it heals by half every
## `half_life_days` (twice as fast with standing stones in its land) and `rest_per_day` more.
##
## Severity: 0 below `felt_from`, rising straight to 1 at `full_at`. Every effect is a
## continuous function of it, each `*_at_full` its value at severity 1 (config `balance`):
##  - casting goes awry: a cast's price x(1 + cost_at_full x sev) (`cost_mult`), and with chance
##    awry_at_full x sev it does nothing (price paid); past `draws_from` the land also draws on
##    someone near the caster (half the price's main need from them: they feel a drain and,
##    twice with the same one near, suspect them, as Dark's victims do).
##  - the land sours: a growing crop loses crop_slow_at_full x sev of each day's growth and
##    fails ("soured") with chance crop_fail_at_full x sev^2 a day; each kept animal sickens and
##    dies with chance animal_loss_at_full x sev^2 a day.
##  - the restless dead: past `restless_from`, a night's chance (rising to restless_at_full) that
##    the dead buried there walk, up to `restless_most` of them. Where the player is near they
##    rise from the graves as masterless undead (Undead.tick hunts the living) and go back into
##    the ground at dawn; away from the player each that walks hurts one of the household, or
##    kills them with chance restless_kill x sev.
## Answers (anyone, the player too): cast less, cast elsewhere, let it rest; tend the land
## (0.58: the spell `tend_land`, known to anyone with the magic skill, three quarters of an hour
## standing still and a little of everything: rite_restores off, more for a skilled mage, double
## beside standing stones; the one cast that strains nothing); raise standing stones (`shrine`). Someone at magic `read_level` reads the
## land before it shows (and the player's screen says it); they carry word of it (news
## `strained`), so a household that knows its land is strained casts only for need
## (`holds_back`), tends the land (AI goal `rite`), and raises stones.
##
## Draws on world.rng only where there is strain (severity > 0): a world that never strains
## runs as it did.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const NONE := {}
const MILLI := 1000.0
const TEND := "tend_land"   # 0.58: the spell that tends the land (was the process keep_rite, open to anyone)
const WORDS := ["at rest", "uneasy", "strained", "sour", "sick"]   # by severity: 0, <0.25, <0.5, <0.75, else
const NEAR_CASTER := 4    # tiles: who the land may draw on beside a caster (Dark.WITNESS_WITHIN's reach)
const RISEN_HP := 6
const DAWN_HOUR := 6
const SEEN_BY_ALL := 0.25   # 1.3: soured land past a quarter shows to anyone (reading_words' rule)


static func cfg(defs) -> Dictionary:
	return defs.config.get("balance", NONE)


# --- where, and how much -------------------------------------------------------------------

## The map place whose land holds `pos` (its area, then within `reach` of it, the nearest
## centre), or "".
static func place_at(world, defs, pos) -> String:
	if pos == null:
		return ""
	var reach := int(cfg(defs).get("reach", 0))
	var best := ""
	var best_d := 1 << 30
	for pl in world.map.places:
		var a: Rect2i = pl.area
		if a.has_point(pos):
			return String(pl.id)
		if reach > 0 and a.grow(reach).has_point(pos):
			var d: int = (a.get_center() - pos).length_squared()
			if d < best_d:
				best_d = d
				best = String(pl.id)
	return best


## Where `e`'s casting falls: where they stand, else (no position) their home.
static func place_of(world, defs, e) -> String:
	var p := place_at(world, defs, e.pos) if e.pos != null else ""
	if p == "":
		p = Lazy.l("res://sim/systems/places.gd").home_id(world, e) if e.pos == null else ""
	return p if world.place_ids.has(p) else ""


static func _pe(world, place_id: String):
	if place_id == "" or not world.place_ids.has(place_id):
		return null
	return world.entities.get(int(world.place_ids[place_id]))


## The land's strain at a place (strain units; 0 for no place).
static func strain_of(world, place_id: String) -> float:
	var pe = _pe(world, place_id)
	return float(int(pe.ai.get("strain", 0))) / MILLI if pe != null else 0.0


## Whether any place's land bears strain at all (the thinks' quick way out: most of the time
## nowhere does).
static func any_strain(world) -> bool:
	for pl in world.map.places:
		var pe = world.entities.get(int(world.place_ids.get(pl.id, -1)))
		if pe != null and pe.ai.has("strain"):
			return true
	return false


static func severity_of(defs, strain: float) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	var lo := float(c.felt_from)
	var hi := maxf(lo + 0.001, float(c.full_at))
	return clampf((strain - lo) / (hi - lo), 0.0, 1.0)


static func severity(world, defs, place_id: String) -> float:
	return severity_of(defs, strain_of(world, place_id))


static func severity_at(world, defs, pos) -> float:
	return severity(world, defs, place_at(world, defs, pos))


static func word(sev: float, strain := 1.0) -> String:
	if sev <= 0.0:
		return WORDS[0] if strain <= 0.0 else "faintly worn"
	return WORDS[mini(4, 1 + int(sev * 4.0))]


## Everything a reader of the land would say of a place: {place, strain, severity, word}.
## (sight050 and the screen read this.)
static func of_place(world, defs, place_id: String) -> Dictionary:
	var s := strain_of(world, place_id)
	var sev := severity_of(defs, s)
	return {"place": place_id, "strain": s, "severity": sev, "word": word(sev, s)}


## How far past `from` a severity is, 0..1 (the far effects' ramp).
static func _past(sev: float, from: float) -> float:
	return clampf((sev - from) / maxf(0.001, 1.0 - from), 0.0, 1.0)


static func _add(world, place_id: String, amount: float) -> void:
	var pe = _pe(world, place_id)
	if pe == null or amount == 0.0:
		return
	pe.ai["strain"] = maxi(0, int(pe.ai.get("strain", 0)) + int(round(amount * MILLI)))
	if int(pe.ai.strain) == 0:
		pe.ai.erase("strain")


# --- casting -------------------------------------------------------------------------------

## The land's draw of one cast of `spell`: its whole price x per_drain.
static func draw_of(defs, spell: String) -> float:
	var total := 0.0
	for part in Lazy.l("res://sim/systems/magic.gd").costs(defs, spell):
		total += float(part.drain)
	# 0.64: a working that lasts (an enchantment) strains the land by `lasting_strain` more
	var lasting := float(defs.get_def("spells", spell).get("effect", NONE).get("lasting_strain", 0.0))
	return total * float(cfg(defs).get("per_drain", 0.0)) * (1.0 + lasting)


## A cast's price where `e` stands: x this.
static func cost_mult(world, defs, e) -> float:
	var sev := severity(world, defs, place_of(world, defs, e))
	return 1.0 + float(cfg(defs).get("cost_at_full", 0.0)) * sev


static func awry_chance(defs, sev: float) -> float:
	return float(cfg(defs).get("awry_at_full", 0.0)) * sev


## From Magic.pay, before the price is taken: the land's terms for this cast where it is cast
## (read before this cast's own draw), then the draw added. {mult, awry, sev, place}. The
## rolls (awry, the land drawing on a neighbour) only where there is strain.
static func on_cast(world, defs, e, spell: String) -> Dictionary:
	var c := cfg(defs)
	if c.is_empty():
		return {"mult": 1.0, "awry": false, "sev": 0.0, "place": ""}
	var place := place_of(world, defs, e)
	var sev := severity(world, defs, place)
	if tends(defs, spell):   # 0.58: tending the land is the one cast the land doesn't pay for: no strain, never awry, its plain price
		return {"mult": 1.0, "awry": false, "sev": sev, "place": place, "draw_on": false}
	var awry: bool = sev > 0.0 and world.rng.randf() < awry_chance(defs, sev)
	var scar: float = Lazy.l("res://sim/systems/spoil.gd").fails(world, e.pos)   # 1.5 (scarred_land_costs)
	var scarred: bool = not awry and scar > 0.0 and world.rng.randf() < scar
	awry = awry or scarred
	var draw_on: bool = sev > float(c.draws_from) and world.rng.randf() < float(c.draw_at_full) * _past(sev, float(c.draws_from))
	if not lays(defs, spell):   # 0.64: laying the land's own dead to rest puts no strain on it (it may still go awry)
		_add(world, place, draw_of(defs, spell) * (1.0 - Lazy.l("res://sim/systems/bent.gd").strain_guard(world, defs, place)))   # 0.54: land against magic takes little of its strain
	return {"mult": 1.0 + float(c.cost_at_full) * sev, "awry": awry, "sev": sev, "place": place, "draw_on": draw_on, "scar": scarred}


## 0.64: Lay to rest, which adds no strain of its own (on_cast) and eases it where the dead go down.
static func lays(defs, spell: String) -> bool:
	return String(defs.get_def("spells", spell).get("effect", NONE).get("type", "")) == "lay_to_rest"


## 0.64: an aura held for an hour: the land of where `e` stands takes that hour's price x per_drain,
## as a cast's does (`drain`: the hour's whole price over every need it draws on).
static func on_hold(world, defs, e, drain: float) -> void:
	var c := cfg(defs)
	if c.is_empty() or drain <= 0.0:
		return
	var place := place_of(world, defs, e)
	_add(world, place, drain * float(c.get("per_drain", 0.0)) * (1.0 - Lazy.l("res://sim/systems/bent.gd").strain_guard(world, defs, place)))


## 0.95 (systems/oaksong.gd): a round of Oaksinging, `rest` its price: the land of where `e`
## stands takes it x per_drain, as a cast of that price does.
static func on_song(world, defs, e, rest: float) -> void:
	var c := cfg(defs)
	if c.is_empty() or rest <= 0.0:
		return
	var place := place_of(world, defs, e)
	_add(world, place, rest * float(c.get("per_drain", 0.0)) * (1.0 - Lazy.l("res://sim/systems/bent.gd").strain_guard(world, defs, place)))


## 0.64: the land eased where `e` stands by `amount` (Lay to rest: well under a tending), never below
## none. Returns what it took.
static func ease(world, defs, e, amount: float) -> float:
	var place := place_of(world, defs, e)
	if place == "" or amount <= 0.0:
		return 0.0
	var took := minf(amount, strain_of(world, place))
	_add(world, place, -took)
	return took


## After the caster has paid: a cast that went awry is told, and the land drawing on someone
## near is done (`terms` from on_cast).
static func after_cast(world, defs, e, spell: String, need: String, drain: float, terms: Dictionary) -> void:
	if bool(terms.get("awry", false)) and not terms.has("unwoven"):   # 0.64: an unweaving's is its own event (Magic.unweave_for)
		# (1.5: `cast_failed` when it is the dug-out ground's doing, not the strain of magic: nobody's repute)
		var scarred: bool = bool(terms.get("scar", false))
		world.record("cast_failed" if scarred else "cast_awry", [e.id], {"spell": spell, "place": String(terms.place)}, e.id == world.pc)
	if bool(terms.get("draw_on", false)):
		var victim = _beside(world, e)
		if victim != null:
			_land_draws(world, defs, e, victim, need, drain * float(cfg(defs).draw_share), String(terms.place))


## The one the land draws on: the nearest other living person within NEAR_CASTER tiles in
## the bubble (nearest, then id); away from the player, a housemate at home, by the rng.
static func _beside(world, e):
	if e.tier == 1 and e.pos != null:
		var best = null
		var bd := NEAR_CASTER + 1
		for o in world.living_people():
			if o == e or o.kind != "person" or o.tier != 1 or o.pos == null or o.ai.has("undead"):
				continue
			var d: int = maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y))
			if d < bd:
				bd = d
				best = o
		return best
	var home := String(Lazy.l("res://sim/systems/places.gd").home_id(world, e))
	if home == "":
		return null
	var mates: Array = Lazy.l("res://sim/systems/places.gd").members(world, home).filter(func(o): return o != e and o.kind == "person" and o.alive and not o.ai.has("undead"))
	return mates[world.rng.randi_range(0, mates.size() - 1)] if not mates.is_empty() else null


## The land takes `amount` of `need` from `victim`: they feel it as Dark's victims do (a
## symptom, no cause named, a memory of who was near: twice with the same one near and they
## suspect them, Dark.day). No witness sees a deed: nobody chose it.
static func _land_draws(world, defs, caster, victim, need: String, amount: float, place: String) -> void:
	if not victim.needs.has(need) or amount <= 0.0:
		return
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var nd: Dictionary = defs.get_def("needs", need)
	var before := float(victim.needs[need])
	var level := clampf(before - amount, 0.0, 100.0)
	victim.needs[need] = level
	var was: Dictionary = Needs.stage(nd, before)
	var now: Dictionary = Needs.stage(nd, level)
	if now.get("id", "") != was.get("id", ""):
		Needs._record_stage(world, victim, need, was, now, nd)
	world.record("drained", [victim.id], {"need": need, "amount": amount, "land": true, "place": place})
	var near := [caster.id]
	if victim.tier == 1 and victim.pos != null:
		near = []
		for o in world.living_people():
			if o != victim and o.kind == "person" and o.tier == 1 and o.pos != null and maxi(absi(o.pos.x - victim.pos.x), absi(o.pos.y - victim.pos.y)) <= NEAR_CASTER:
				near.append(o.id)
	var memory: Array = victim.ai.get("drained", [])
	memory.append({"t": world.time, "need": need, "near": near})
	victim.ai["drained"] = memory


## Whether `e` reads the land (sees strain before it shows): magic at read_level or better.
static func reads(defs, e) -> bool:
	return e != null and float(e.skills.get("magic", 0.0)) >= float(cfg(defs).get("read_level", 999.0))


## How strained `e` knows the land of `place_id` to be: what they read there themselves (a
## reader), else the freshest word they carry of it (news `strained`), else 0.
static func known_severity(world, defs, e, place_id: String) -> float:
	if place_id == "":
		return 0.0
	if reads(defs, e):
		return severity(world, defs, place_id)
	var News = Lazy.l("res://sim/systems/news.gd")
	var best := 0.0
	for it in e.ai.get("news", []):
		if String(it.get("k", "")) == "strained" and String(it.get("p", "")) == place_id and News.fresh(world, it):
			best = maxf(best, float(int(it.get("n", 0))) / 100.0)
	return best


## 1.5 (stones_seen): how sour `e`, who lives there, knows their land to be: what they read or were told, or,
## once it has soured past a quarter, what anyone can see for themselves.
static func seen_severity(world, defs, e, place_id: String) -> float:
	var seen := severity(world, defs, place_id)
	return maxf(known_severity(world, defs, e, place_id), seen if seen >= SEEN_BY_ALL else 0.0)


## 1.3 (century_strain): how much strain `e` knows the land of `place_id` to bear, in strain units:
## a reader reads it whole, from the first ("faintly worn" counts, before anything is felt); anyone
## else knows it from the word they carry (`known_severity`) or, once the land has soured past a
## quarter, from what anyone can see (as `reading_words` shows it): felt_from and on, by severity.
static func known_strain(world, defs, e, place_id: String) -> float:
	if place_id == "" or e == null:
		return 0.0
	if reads(defs, e):
		return strain_of(world, place_id)
	var sev := seen_severity(world, defs, e, place_id)
	if sev <= 0.0:
		return 0.0
	var c := cfg(defs)
	return float(c.felt_from) + sev * (float(c.full_at) - float(c.felt_from))


## A household that knows its land strained casts only for need (a hurt, a fight): not
## Keep, a quickening, a glow or a light. The player decides for themselves.
static func holds_back(world, defs, e) -> bool:
	if e != null and Lazy.l("res://sim/systems/bent.gd").holds_back(world, defs, e):
		return true   # 0.54: a caster at home in a village against magic keeps it to themselves
	if e != null and Lazy.l("res://sim/systems/covenant.gd").keeps(world, defs, e, "cast"):
		return true   # 0.84: ...or one whose village keeps a covenant against casting
	if e != null and e.id != world.pc and Lazy.l("res://sim/systems/spoil.gd").scarred(world, e.pos) >= 0.5:
		return true   # 1.5 (scarred_land_costs): a quarter and more of what they cast here fails: only for need
	if e == null or e.id == world.pc or not any_strain(world):
		return false
	var place := place_of(world, defs, e)
	if place == "" or strain_of(world, place) <= 0.0:
		return false   # (land at rest: old word of it doesn't hold anyone back)
	return known_severity(world, defs, e, place) >= float(cfg(defs).cut_back_from)


# --- tending the land ----------------------------------------------------------------------

## 0.58: whether a spell is the one that tends the land (its effect `tend`).
static func tends(defs, spell: String) -> bool:
	return String(defs.get_def("spells", spell).get("effect", NONE).get("type", "")) == "tend"


## "" if the land where `e` stands could be tended now, else why not (Magic.can_cast asks it of
## Tend the land, after whether `e` knows magic).
static func rite_refusal(world, defs, e) -> String:
	var place := place_of(world, defs, e)
	if place == "":
		return "This is nobody's land: the wilds heal themselves."
	if strain_of(world, place) <= 0.0:
		return "The land here is at rest: there's nothing to tend."
	if tended_today(world, place):
		return "The land here has been tended today: it takes only so much in a day."
	return ""


## The land takes one rite a day (`tended` on the place entity: the day it was last kept).
static func tended_today(world, place_id: String) -> bool:
	var pe = _pe(world, place_id)
	return pe != null and int(pe.ai.get("tended", -1)) == Clock.day(world.time)


## The land tended (the spell's effect, Magic._effect, once paid): strain off the land where it
## was cast. Returns what it took.
static func rite(world, defs, e) -> float:
	return rite_at(world, defs, e, place_of(world, defs, e))


## 0.59: the land of `place` tended by `e` (systems/services.gd: a villager tending a neighbour's
## land, off the map: standing stones in that land count, as they do for anyone away).
static func rite_at(world, defs, e, place: String) -> float:
	var c := cfg(defs)
	if place == "":
		return 0.0
	var Work = Lazy.l("res://sim/systems/work.gd")
	var amount: float = float(c.rite_restores) * (1.0 + float(c.rite_per_level) * Work.effective_level(defs, float(e.skills.get("magic", 0.0))))
	var own: bool = place == place_of(world, defs, e)
	if (own and _shrine_beside(world, defs, e)) or (not own and has_shrine(world, defs, place)):
		amount *= float(c.shrine_rite_mult)
	amount = minf(amount, strain_of(world, place))
	_add(world, place, -amount)
	_pe(world, place).ai["tended"] = Clock.day(world.time)
	world.record("tended_land", [e.id], {"place": place, "took": int(round(amount * 10.0))}, e.id == world.pc)
	return amount


static func _shrine_beside(world, defs, e) -> bool:
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var Buildings = Lazy.l("res://sim/systems/buildings.gd")
	var sid := String(cfg(defs).get("shrine", ""))
	for s in world.structures:
		if String(s.type) == sid:
			if e.tier == 1 and e.pos != null:
				if Fire.touches(defs, s, e.pos):
					return true
			elif place_at(world, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))) == place_of(world, defs, e):
				return true   # away from the player (positions abstract): stones in their land count
	return false


static func has_shrine(world, defs, place_id: String) -> bool:
	var sid := String(cfg(defs).get("shrine", ""))
	for s in world.structures:
		if String(s.type) == sid and place_at(world, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))) == place_id:
			return true
	return false


static func _shrine_planned(world, defs, place_id: String) -> bool:
	var sid := String(cfg(defs).get("shrine", ""))
	for pl in world.plans:
		if String(pl.get("type", "")) == sid and place_at(world, defs, Vector2i(int(pl.pos[0]), int(pl.pos[1]))) == place_id:
			return true
	return false


## Whether `e` should tend their household's land now (AI goal `rite`): they know magic (0.58:
## only they can), can pay for it short of the weak stage, and know the land strained to
## `rite_from`. Returns the severity they know (0 = no).
static func rite_wanted(world, defs, e) -> float:
	if e.id == world.pc or not e.skills.has("magic") or not any_strain(world):
		return 0.0
	if not defs.has("spells", TEND) or not Lazy.l("res://sim/systems/magic.gd").affordable(defs, e, TEND):
		return 0.0
	var place := String(Lazy.l("res://sim/systems/places.gd").home_id(world, e))
	if place == "" or not world.place_ids.has(place) or strain_of(world, place) <= 0.0 or tended_today(world, place):
		return 0.0
	var k := known_severity(world, defs, e, place)
	return k if k >= float(cfg(defs).rite_from) else 0.0


## Priorities' and the day step's building want: standing stones, when a household knows its
## land strained to `shrine_from`, has none in its land and none planned. {u, type, by} or {}.
static func shrine_want(world, defs, home_id: String, people: Array) -> Dictionary:
	var c := cfg(defs)
	if c.is_empty() or not world.place_ids.has(home_id) or strain_of(world, home_id) <= 0.0:
		return NONE
	var by = null
	for o in people:
		if o.id != world.pc and seen_severity(world, defs, o, home_id) >= float(c.shrine_from):   # (1.5: seen by anyone once it is sour enough; it asked only readers and those told)
			by = o
			break
	if by == null or has_shrine(world, defs, home_id) or _shrine_planned(world, defs, home_id):
		return NONE
	return {"u": 0.5, "type": String(c.shrine), "by": int(by.id)}


## The day step (Chronicle._member_day, tier 3 too): a member who knows magic, whose household
## wants the land tended, gives the spell's time of their day to it. Returns the hours used.
static func member_day(world, defs, e, hours: float) -> float:
	var need: float = float(Lazy.l("res://sim/systems/magic.gd").channel_seconds(defs, TEND)) / 3600.0 if defs.has("spells", TEND) else 0.0
	if need <= 0.0 or hours < need or rite_wanted(world, defs, e) <= 0.0:
		return 0.0
	return need if tend_now(world, defs, e) else 0.0


## 0.58: away from the player (tier 2's hour, the day step) the spell is cast whole at once: the
## price, then the land eased. True if it was.
static func tend_now(world, defs, e) -> bool:
	var Magic = Lazy.l("res://sim/systems/magic.gd")
	if not defs.has("spells", TEND) or not Magic.knows_spell(defs, e, TEND) or rite_refusal(world, defs, e) != "":
		return false
	if not Magic.pay(world, defs, e, TEND, e.id):
		return false
	rite(world, defs, e)
	return true


# --- the day --------------------------------------------------------------------------------

## The day's turn (Sim.step live, Chronicle.day in the day step), after the crops have grown:
## each place's land does what its strain does today, then heals. Word goes round from those
## who read it.
static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	var heal := pow(0.5, 1.0 / float(c.half_life_days))
	var today := Clock.day(world.time)
	var strained := {}
	for pl in world.map.places:
		var pe = _pe(world, String(pl.id))
		if pe != null and pe.ai.has("strain"):
			strained[String(pl.id)] = true
	if strained.is_empty():
		return   # (a land at rest everywhere: nothing to look at)
	# One pass over what stands: fields, standing stones and graves, by whose land they're in.
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var Graves = Lazy.l("res://sim/systems/graves.gd")
	var sid := String(c.get("shrine", ""))
	var fields := {}
	var stones := {}
	var graves := {}
	for s in world.structures:
		var kind := 0
		if s.has("crop") and Farming.is_field(defs, s):
			kind = 1
		elif String(s.type) == sid:
			kind = 2
		elif s.has("of") and Graves.is_grave(defs, s):
			kind = 3
		if kind == 0:
			continue
		var p := place_at(world, defs, Vector2i(int(s.pos[0]), int(s.pos[1])))
		if not strained.has(p):
			continue
		match kind:
			1:
				if not fields.has(p):
					fields[p] = []
				fields[p].append(s)
			2:
				stones[p] = true
			3:
				if not graves.has(p):
					graves[p] = []
				graves[p].append(s)
	for pl in world.map.places:
		var id := String(pl.id)
		if not strained.has(id):
			continue
		var pe = _pe(world, id)
		var s := strain_of(world, id)
		var sev := severity_of(defs, s)
		if sev > 0.0:
			_sour_crops(world, defs, id, sev, fields.get(id, []))
			_sour_herd(world, defs, id, sev)
			if sev >= float(c.restless_from):
				_restless(world, defs, pl, sev, graves.get(id, []))
		_tell(world, defs, id, s, sev)
		var h := heal
		if stones.has(id):
			h = pow(0.5, float(c.shrine_recovery_mult) / float(c.half_life_days))
		var hm: float = Lazy.l("res://sim/systems/culture.gd").heal_mult(world, id)   # 0.78: a wide border's land heals faster
		if hm > 1.0:
			h = pow(h, hm)
		var after := maxf(0.0, s * h - float(c.rest_per_day))
		_add(world, id, after - s)
		pe.ai["strain_day"] = today
		var peak := int(pe.ai.get("strain_peak", 0))
		if int(round(s * MILLI)) > peak:
			pe.ai["strain_peak"] = int(round(s * MILLI))


static func _sour_crops(world, defs, place_id: String, sev: float, fields: Array) -> void:
	var c := cfg(defs)
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	for s in fields:
		var crop: Dictionary = s.crop
		if crop.is_empty() or String(crop.get("failed", "")) != "" or Farming.is_ripe(defs, crop):
			continue
		crop["progress"] = maxf(0.0, float(crop.get("progress", 0.0)) - float(c.crop_slow_at_full) * sev)
		if world.rng.randf() < float(c.crop_fail_at_full) * sev * sev:
			crop["failed"] = "soured"
			world.record("crop_failed", [s.id], {"crop": crop.get("id", ""), "field": s.id, "why": "soured", "place": place_id})


static func _sour_herd(world, defs, place_id: String, sev: float) -> void:
	var c := cfg(defs)
	var p := float(c.animal_loss_at_full) * sev * sev
	if p <= 0.0:
		return
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	for a in Livestock.owned(world, place_id):
		if not a.alive or world.rng.randf() >= p:
			continue
		Combat.leave_combat(world, a)
		a.alive = false
		a.action = null
		a.died = world.time
		a.cause = "soured"
		world.record("livestock_soured", [a.id], {"animal": a.animal, "place": place_id},
				place_id == String(Lazy.l("res://sim/systems/places.gd").home_id(world, world.pc_entity())))


## A night of the restless dead at a place, at its chance (`graves`: those in its land with
## someone under them; none, nobody walks and nothing is drawn).
static func _restless(world, defs, pl: Dictionary, sev: float, graves: Array) -> void:
	var c := cfg(defs)
	if graves.is_empty():
		return   # nobody lies here to walk
	var ramp := _past(sev, float(c.restless_from))
	if world.rng.randf() >= float(c.restless_at_full) * ramp:
		return
	var id := String(pl.id)
	var n: int = mini(graves.size(), 1 + int(floor(ramp * float(int(c.restless_most) - 1) + 0.5)))
	var Places = Lazy.l("res://sim/systems/places.gd")
	var members: Array = Places.members(world, id).filter(func(o): return o.kind == "person" and o.alive and not o.ai.has("undead"))
	if _player_near(world, defs, graves) and not world.skipping:
		var risen := []
		for i in n:
			var g: Dictionary = graves[world.rng.randi_range(0, graves.size() - 1)]
			risen.append(_rise(world, defs, g, id).id)
		world.record("restless_dead", risen, {"place": id, "n": risen.size(), "risen": true}, true)
		_word_of_night(world, defs, id, members, risen.size())
		return
	var hurt := []
	var killed := []
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var Injuries = Lazy.l("res://sim/systems/injuries.gd")
	for i in n:
		var living := members.filter(func(o): return o.alive)   # (away from the player: whoever the night finds)
		if living.is_empty():
			break
		var who = living[world.rng.randi_range(0, living.size() - 1)]
		if world.rng.randf() < float(c.restless_kill) * sev:
			Needs.die(world, defs, who, "restless_dead")
			killed.append(who.id)
		else:
			who.hp = maxi(1, int(who.hp) - world.rng.randi_range(2, 5))
			if defs.has("injuries", "deep_cut") and not Injuries.has(who, "deep_cut"):
				Injuries.inflict(world, defs, who, "deep_cut")
			if who.needs.has("rest"):
				who.needs["rest"] = maxf(0.0, float(who.needs.rest) - 30.0)
			hurt.append(who.id)
	if hurt.is_empty() and killed.is_empty():
		return
	var at_home: bool = id == String(Places.home_id(world, world.pc_entity()))
	world.record("restless_dead", hurt + killed, {"place": id, "n": n, "hurt": hurt, "killed": killed}, at_home or not killed.is_empty())
	_word_of_night(world, defs, id, members, n)


static func _player_near(world, defs, graves: Array) -> bool:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null:
		return false
	var r := int(defs.config.tiers.bubble_radius)
	for g in graves:
		if maxi(absi(int(g.pos[0]) - pc.pos.x), absi(int(g.pos[1]) - pc.pos.y)) <= r:
			return true
	return false


## One of the dead walks from its grave: masterless, it goes for the living (Undead.tick), and
## goes back into the ground at dawn (`dawn`). Named for who lies there.
static func _rise(world, defs, grave: Dictionary, place_id: String):
	var Entity = Lazy.l("res://sim/state/entity.gd")
	var dead = world.entities.get(int(grave.of))
	var g = Entity.new()
	g.id = world.new_id()
	g.kind = "person"
	g.name = ("%s, risen" % dead.name) if dead != null else "The restless dead"
	g.born = int(dead.born) if dead != null else world.time
	for n in defs.ids("needs"):
		g.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		g.attributes[a] = 10
	g.hp_max = RISEN_HP
	g.hp = RISEN_HP
	g.hostile = true
	g.persistent = true
	g.ai = {"undead": {"master": -1, "since": world.time, "spell": ""}, "restless": {"place": place_id, "grave": int(grave.id)}}
	var spot := Vector2i(int(grave.pos[0]), int(grave.pos[1]))
	for off in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		if world.map.walkable(spot + off) and world.structure_at(spot + off) == null:
			spot = spot + off
			break
	g.pos = spot
	g.tier = 1
	world._defs = defs
	world.add(g)
	return g


## Hourly, live: at dawn the restless dead go back into the ground (any not in a fight; one
## in a fight goes when it's over).
static func hour(world, defs) -> void:
	if Clock.hour(world.time) < DAWN_HOUR or Clock.hour(world.time) >= 20:
		return
	var Animals = Lazy.l("res://sim/systems/animals.gd")
	for e in world.hostiles().duplicate():   # (the risen are hostile: a quiet world looks at nobody)
		if e != null and e.kind == "person" and e.ai.has("restless") and e.combat.is_empty():
			world.record("restless_gone", [e.id], {"place": String(e.ai.restless.get("place", ""))}, false)
			Animals.remove(world, e)


## Word of the land goes round: those of the place who read it know how it is (a standing
## piece of news, kept current), from when it is first felt.
static func _tell(world, defs, place_id: String, s: float, sev: float) -> void:
	if world.skipping or sev <= 0.0:
		return
	var News = Lazy.l("res://sim/systems/news.gd")
	var it := {"k": "strained", "p": place_id, "t": world.time, "s": word(sev, s), "n": int(round(sev * 100.0))}
	for o in Lazy.l("res://sim/systems/places.gd").members(world, place_id):
		if o.kind == "person" and o.alive and reads(defs, o):
			News.learn(world, o, it)


static func _word_of_night(world, _defs, place_id: String, members: Array, n: int) -> void:
	if world.skipping:
		return
	var News = Lazy.l("res://sim/systems/news.gd")
	for o in members:
		if o.alive:
			News.learn(world, o, {"k": "restless", "p": place_id, "t": world.time, "n": n})


# --- words ------------------------------------------------------------------------------------

## What `e` can say of the land where they stand, for the screen: "" when there's nothing to
## say. A reader sees it from the first strain, with numbers; anyone who casts feels it once it
## is felt; anyone sees the soured land once it's past a quarter.
static func reading_words(world, defs, e, place_id := "-") -> String:
	var c := cfg(defs)
	var place := place_of(world, defs, e) if place_id == "-" else place_id
	if c.is_empty() or place == "" or not world.place_ids.has(place):
		return ""
	var s := strain_of(world, place)
	var sev := severity_of(defs, s)
	var reader := reads(defs, e)
	if s <= 0.0 or (not reader and sev <= 0.0) or (not reader and e.spells.is_empty() and sev < 0.25):
		return ""
	return effect_words(world, defs, place, reader)


## "The land about the homestead is strained: spells cost a third more, one in eight goes
## awry; crops grow slower." (`exact`: a reader's numbers).
static func effect_words(world, defs, place_id: String, exact: bool) -> String:
	var c := cfg(defs)
	var s := strain_of(world, place_id)
	var sev := severity_of(defs, s)
	var name: String = Lazy.l("res://sim/systems/places.gd").label(world, place_id)
	var head := "The land about %s is %s" % [name, word(sev, s)]
	if exact:
		head += " (%d%%)" % int(round(sev * 100.0))
	if sev <= 0.0:
		return head + ": casting here wears on it, but nothing shows yet."
	var parts := ["spells cost %d%% more" % int(round(float(c.cost_at_full) * sev * 100.0))]
	parts.append("about one in %d goes awry" % maxi(2, int(round(1.0 / maxf(0.01, awry_chance(defs, sev))))))
	if sev > float(c.draws_from):
		parts.append("it draws on whoever stands near")
	parts.append("crops grow slower" if sev < 0.5 else "crops and animals sicken")
	if sev >= float(c.restless_from):
		parts.append("the dead are restless")
	return "%s: %s." % [head, ", ".join(parts)]


## A summary of every place's land (tools): "homestead 12.3 (0.21), ...".
static func summary(world, defs) -> String:
	var out := []
	for pl in world.map.places:
		var id := String(pl.id)
		var pe = _pe(world, id)
		if pe == null:
			continue
		out.append("%s %.1f (%.2f, peak %.1f)" % [id, strain_of(world, id), severity(world, defs, id), float(int(pe.ai.get("strain_peak", 0))) / MILLI])
	return ", ".join(out)
