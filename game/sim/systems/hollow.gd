extends RefCounted
## 0.86 "Hollow" (the designer approved the proposal: "a dark village can be lived in"; then: "call
## it Hollow, not pale", and "Dark magic is a bit cliche": the art is the hollow art on the
## screen, its ids unchanged). Hollow magic (the art: a spell's price paid by someone else, and
## the thralls) leaves something on the land and on the people that ordinary magic doesn't.
##
## **Taint** (the land). Each map place's land (Strain.place_at: its area and `balance.reach`
## round it) carries `ai.taint` on its place entity (thousandths of a taint unit, a whole number;
## no format bump). It is fed by hollow casts (Magic.pay with a payer, or a spell that
## `requires_art`: `on_cast`, x `per_drain` of the price, + `raise_taint` for a raising), and by
## each thrall's daily draw on its master (`thrall_day`, from Undead.day). It fades slowly, over
## years (`half_life_days`, then `rest_per_day`: `land_day`), and rites don't touch it. Severity
## `sev` = taint / `full_at`, 0..1, and every effect is a smooth function of it (nothing switches
## on at a threshold):
##  - more blight: + `blight_at_full` x sev on a field's daily chance (Blight.day);
##  - a lean push on yields: harvests and wild gatherings in the land x (1 - `yield_at_full` x sev)
##    (Farming._harvest; Work._complete in the bubble and hourly tier);
##  - game drifts away: each day `game_at_full` x sev of the rabbits and deer on its squares go
##    (Wildlife.take); a feral herd whose ground lies in it moves off `feral_push` x sev tiles;
##  - dimmer light and greyed land round the player (the view: `view_band`, in fifths: the nearest
##    grey land's, fading over `view_fade` tiles outside it; the map's seasonal recolour and its
##    lights redrawn only when the band changes, asked once a game hour or 8 tiles walked).
##
## **The descent** (people). Two hidden numbers on `ai`, 0..MOST (ten-thousandths):
##  - `hollow`: the mark. + `live_hollow` x sev a day lived in taint (home's land), + `cast_hollow`
##    a hollow cast (the caster), + `drained_hollow` a drain suffered, + `thrall_hollow` a thrall's
##    day (its master); fades `hollow_fade` a day out of taint. Shown on the sprite (skin and hair
##    toward grey: TileArt `_folk`'s `hollow`) and in the needs: food, water and warmth run down
##    x (1 - `less_at_full` x hollow) (a `modifiers` entry, source "hollow", as hardening's).
##  - `accept` (NPCs; the player decides for themselves): like hardening, it rises with each day
##    lived in taint (`live_accept` x sev), with the pull of housemates they think `pull_regard`+
##    of who accept it (`pull_per` each, to `pull_most`: as a god's following spreads), with a
##    village that keeps the hollow way (`covenant_accept`), with word of the old ways from
##    someone trusted (`news_accept`, news `old_ways`), and at once when hollow magic did them good
##    (`good_accept`: `on_cast`). x the traits' `trait_mult` (curious, ambitious faster; caring,
##    timid slower) x 1 / (1 + favour / `faith_slow`). With no push it fades `accept_fade`.
##    What it changes: witnessing a hollow cast or a raising costs x (1 - accept) regard (Dark,
##    Undead); suspicion stops forming from `suspect_from` (Dark.day); their god's taboo goes on
##    costing favour (`taboo_daily` x accept from `taboo_from`) until, at `let_go_at` with no favour
##    left, they let the god go (event `let_god_go`); their grumble about the land turns from "sick"
##    to "resting" (Bent's sayings); from `teach_at` friends pass the art on (Fellowship lessons).
##  - The unwilling leave: Moving weighs a push of `move_push` x sev x (1 - accept) against home
##    (and against a hollowed place they might go to).
##
## **A hollow village lives.** The tithe (`tithe_of`, Magic.pay): a hollow cast drawn from one of
## the accepting, in a household with others who accept, is spread over up to `tithe_most` of them,
## each giving a little rest, and is no crime there (no drain, no witnesses, no suspicion: event
## `tithed`). Accepting casters reach for it in their reflexes (Magic.reflex). The hollow need less
## (above). A master's thralls weed the fields of the master's home (`thrall_day`: `thrall_fields`
## tendings a day). Ash crops (a crop with `hollow`: the severity it needs) grow only in taint:
## sowing is refused elsewhere (Soil.sow_refusal), they stand still where the land has healed
## (Farming.day), they feel neither the taint's blight nor its lean push, and a dead crop cleared
## from hollowed ground leaves `ash_seed_most` x sev of the seed, in Farming.complete.
##
## **Persuading** (no button): regard pulls, help remembered, the old ways told among the trusting,
## and the hollow way as a village's covenant (Covenant `hollow_way`: a head who accepts it to
## `head_at` keeps it; the player as head can set it).
##
## **History**: `hollow_land` (a place's land first hollowed to `land_told_at`), `ash_sown` (the
## first ash crop a place sows), `let_god_go`; kept in the home village's history.
##
## Ties and cost: magic-needs-balance (taint is the art's own price on the land, beside Strain's;
## the hollow's lighter needs are hardening's modifiers; the tithe moves the price, it doesn't
## remove it), needs & intents (Moving's push, the AI's reflex tithe, Farming's sowing choice,
## Blight, Land/Work yields, Wildlife, Feral), bonds (regard's pull, witnesses, suspicion, Fellowship
## lessons, gods' favour and taboos, covenants, news among the trusting). Cost: one whole number a
## place and two a person; `land_day` once a day (places with taint only), `day` once a day a person
## (only while anything is hollow: `active`, a stamp on the homestead entity, set the first time
## anything is; a world without it returns at once). Asked elsewhere: `sev_at` (a place lookup)
## only at a harvest, a gathering, a blight roll or a hollow cast, and only once something is
## tainted (`any`). The view's band once a game hour or 8 tiles walked. No world.rng anywhere:
## a world where nothing is hollow runs exactly as before.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")

const NONE := {}
const MILLI := 1000.0
const MOST := 10000          # a person's `hollow` and `accept` run 0..MOST
const KEY := "taint"         # a place entity's ai: thousandths of taint
const TOLD := "taint_told"   # ...the day its land was first told hollowed (history once)
const ASH := "ash_sown"      # ...the day its first ash crop went in (history once)
const HOLLOW := "hollow"     # a person's ai: their mark
const ACCEPT := "accept"     # a person's ai: how far they've come round
const GOOD := "hollow_good"  # a person's ai: times hollow magic did them good (remembered)
const ON := "hollow_on"      # the homestead entity's ai: 1 once anything has been hollow
const SOURCE := "hollow"     # the needs' modifier source
const LESS_NEEDS := ["food", "water", "warmth"]
const NEWS := "old_ways"     # a standing news piece: {k, p, t}: the old ways keep them fed at p


static func cfg(defs) -> Dictionary:
	return defs.config.get("hollow", NONE)


static func _pe(world, place_id: String):
	if place_id == "" or not world.place_ids.has(place_id):
		return null
	return world.entities.get(int(world.place_ids[place_id]))


## Whether anything in the world has ever been hollow (a quick way out for everything here).
static func active(world) -> bool:
	var home = world.entities.get(world.homestead)
	return home != null and home.ai.has(ON)


static func _switch_on(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null and not home.ai.has(ON):
		home.ai[ON] = 1


# --- the land ----------------------------------------------------------------------------------

## The land's taint at a place (taint units).
static func taint_of(world, place_id: String) -> float:
	var pe = _pe(world, place_id)
	return float(int(pe.ai.get(KEY, 0))) / MILLI if pe != null else 0.0


## Whether any place's land is tainted now.
static func any(world) -> bool:
	if not active(world):
		return false
	for pl in world.map.places:
		var pe = world.entities.get(int(world.place_ids.get(pl.id, -1)))
		if pe != null and pe.ai.has(KEY):
			return true
	return false


## How hollowed a place's land is, 0..1.
static func sev(world, defs, place_id: String) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	return clampf(taint_of(world, place_id) / maxf(0.001, float(c.full_at)), 0.0, 1.0)


## The same where `pos` lies (0 outside every place's land, or with nothing tainted).
static func sev_at(world, defs, pos) -> float:
	if pos == null or not any(world):
		return 0.0
	return sev(world, defs, Lazy.l("res://sim/systems/strain.gd").place_at(world, defs, pos))


## The view's band where `pos` lies: 0..4 (fifths of the way, rounded down; 4 from 0.8).
static func band_at(world, defs, pos) -> int:
	return mini(4, int(floor(sev_at(world, defs, pos) * 5.0)))


static func add(world, defs, place_id: String, amount: float) -> void:
	var pe = _pe(world, place_id)
	if pe == null or amount == 0.0:
		return
	_switch_on(world)
	pe.ai[KEY] = maxi(0, int(pe.ai.get(KEY, 0)) + int(round(amount * MILLI)))
	if int(pe.ai[KEY]) == 0:
		pe.ai.erase(KEY)
		return
	var c := cfg(defs)
	if not pe.ai.has(TOLD) and not c.is_empty() and sev(world, defs, place_id) >= float(c.land_told_at):
		pe.ai[TOLD] = Clock.day(world.time)
		world.record("hollow_land", [], {"place": place_id}, true)   # (the history keeps it for home: History.AT_HOME)


## The yield of a harvest or a gathering at `pos` x this (an ash crop, `ash`, feels none of it).
static func yield_mult_at(world, defs, pos, ash := false) -> float:
	if ash:
		return 1.0
	var s := sev_at(world, defs, pos)
	return 1.0 - float(cfg(defs).get("yield_at_full", 0.0)) * s if s > 0.0 else 1.0


## What taint adds to a field's daily chance of blight (Blight.day): nothing for an ash crop.
static func blight_add(world, defs, s: Dictionary) -> float:
	if not any(world) or is_ash(defs, String(s.get("crop", NONE).get("id", ""))):
		return 0.0
	var v := sev_at(world, defs, Vector2i(int(s.pos[0]), int(s.pos[1])))
	return float(cfg(defs).get("blight_at_full", 0.0)) * v


## The view's grey round the player, 0..4 (the designer: "its strength follows how near the player
## is to tainted land"): the strongest of each tainted place's severity x a falloff with the
## distance from `pos` to that place's land (its area and Strain's reach: full inside, easing to
## nothing `view_fade` tiles out), in fifths as `band_at`. The map asks it when the player's
## 8-tile cell or the game hour changes, and redraws only when the answer does.
static func view_band(world, defs, pos) -> int:
	if pos == null or not any(world):
		return 0
	var fade := maxf(1.0, float(cfg(defs).get("view_fade", 36.0)))
	var reach := int(Lazy.l("res://sim/systems/strain.gd").cfg(defs).get("reach", 0))
	var p := Vector2i(pos)
	var best := 0.0
	for pl in world.map.places:
		var v := sev(world, defs, String(pl.id))
		if v <= best:
			continue
		var a: Rect2i = (pl.area as Rect2i).grow(reach)
		var dx := maxi(0, maxi(a.position.x - p.x, p.x - (a.end.x - 1)))
		var dy := maxi(0, maxi(a.position.y - p.y, p.y - (a.end.y - 1)))
		var d := sqrt(float(dx * dx + dy * dy))
		best = maxf(best, v * clampf(1.0 - d / fade, 0.0, 1.0))
	return mini(4, int(floor(best * 5.0 + 0.000001)))


## The view: light shining at `pos` x this.
static func light_mult(defs, band: int) -> float:
	return 1.0 - float(cfg(defs).get("dim_at_full", 0.0)) * float(band) / 4.0


## Once a day (the night's strain minute live; Sim's old turn; Chronicle.day): each tainted place's
## game drifts off and its taint fades.
static func land_day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty() or not any(world):
		return
	var heal := pow(0.5, 1.0 / float(c.half_life_days))
	var tainted := []
	for pl in world.map.places:
		var id := String(pl.id)
		var s := taint_of(world, id)
		if s <= 0.0:
			continue
		var v := sev(world, defs, id)
		tainted.append([pl, v])
		_game_leaves(world, defs, pl, v)
		add(world, defs, id, maxf(0.0, s * heal - float(c.rest_per_day)) - s)
	if not tainted.is_empty():
		_ferals_leave(world, defs, tainted)


static func _game_leaves(world, defs, pl, v: float) -> void:
	var share := float(cfg(defs).get("game_at_full", 0.0)) * v
	if share <= 0.0:
		return
	var Wildlife = Lazy.l("res://sim/systems/wildlife.gd")
	var Land = Lazy.l("res://sim/systems/land.gd")
	if Wildlife.cfg(defs).is_empty():
		return
	var reach := int(Lazy.l("res://sim/systems/strain.gd").cfg(defs).get("reach", 0))
	var a: Rect2i = (pl.area as Rect2i).grow(reach)
	var size: int = Land.cell_size(defs)
	var seen := {}
	for y in range(a.position.y, a.end.y + size, size):
		for x in range(a.position.x, a.end.x + size, size):
			var p := Vector2i(clampi(x, a.position.x, a.end.x - 1), clampi(y, a.position.y, a.end.y - 1))
			if p.x < 0 or p.y < 0 or p.x >= int(world.map.width) or p.y >= int(world.map.height):
				continue
			var cell: int = Land.cell_of(world, defs, p)
			if seen.has(cell):
				continue
			seen[cell] = true
			for kind in Wildlife.kinds(defs):
				var n: float = Wildlife.number(world, defs, kind, cell)
				if n > 0.0:
					Wildlife.take(world, defs, kind, cell, n * share)


## A feral herd whose ground lies in a hollowed place's land moves off it (its range's centre
## pushed away from the place).
static func _ferals_leave(world, defs, tainted: Array) -> void:
	var push := float(cfg(defs).get("feral_push", 0.0))
	if push <= 0.0:
		return
	var reach := int(Lazy.l("res://sim/systems/strain.gd").cfg(defs).get("reach", 0))
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind != "animal" or not e.alive or not e.ai.has("range") or int(e.owner) >= 0:
			continue
		var r: Array = e.ai.range
		var at := Vector2i(int(r[0]), int(r[1]))
		for t in tainted:
			var area: Rect2i = (t[0].area as Rect2i)
			if not area.grow(reach).has_point(at):
				continue
			var away: Vector2 = Vector2(at - area.get_center())
			if away == Vector2.ZERO:
				away = Vector2(1, 0)
			var to := at + Vector2i((away.normalized() * push * float(t[1])).round())
			to = Vector2i(clampi(to.x, 0, int(world.map.width) - 1), clampi(to.y, 0, int(world.map.height) - 1))
			e.ai["range"] = [to.x, to.y]
			break


# --- casting -----------------------------------------------------------------------------------

## Whether a spell is the hollow art's own work (raising a thrall): `requires_art`.
static func is_hollow_spell(defs, spell: String) -> bool:
	return bool(defs.get_def("spells", spell).get("requires_art", false))


## From Magic.pay, once a hollow cast is paid (`payer` the one it was drawn from, or a spell of the
## art's own): the land where it is cast takes `per_drain` of its price (a raising `raise_taint`
## more); the caster and the payer are marked; someone it did good to remembers it (`target`).
## `tithe`: the willing it was spread over (they are marked a little, not drained).
static func on_cast(world, defs, caster, spell: String, drain: float, payer, target, tithe: Array) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	var amount := drain * float(c.per_drain)
	if String(defs.get_def("spells", spell).get("effect", NONE).get("type", "")) == "raise":
		amount += float(c.raise_taint)
	add(world, defs, Strain.place_of(world, defs, caster), amount)
	mark(world, caster, int(c.cast_hollow))
	if not tithe.is_empty():
		for o in tithe:
			mark(world, o, int(c.drained_hollow) / maxi(1, tithe.size()))
	elif payer != null:
		mark(world, payer, int(c.drained_hollow))
	if target != null and target != caster and target != payer and target.kind == "person" and target.alive \
			and String(defs.get_def("spells", spell).get("kind", "")) != "combat":
		target.ai[GOOD] = int(target.ai.get(GOOD, 0)) + 1
		if target.id != world.pc:
			_accept_by(world, target, int(c.good_accept))


static func mark(world, e, by: int) -> void:
	if e == null or e.kind != "person" or by == 0:
		return
	_switch_on(world)
	e.ai[HOLLOW] = clampi(int(e.ai.get(HOLLOW, 0)) + by, 0, MOST)
	if int(e.ai[HOLLOW]) == 0:
		e.ai.erase(HOLLOW)


static func _accept_by(world, e, by: int) -> void:
	if e == null or by == 0:
		return
	_switch_on(world)
	e.ai[ACCEPT] = clampi(int(e.ai.get(ACCEPT, 0)) + by, 0, MOST)
	if int(e.ai[ACCEPT]) == 0:
		e.ai.erase(ACCEPT)


static func hollow_of(e) -> int:
	return int(e.ai.get(HOLLOW, 0)) if e != null else 0


static func accept_of(e) -> int:
	return int(e.ai.get(ACCEPT, 0)) if e != null else 0


## 0..1: how much of a witness's anger at a hollow deed is left (1 for anyone who hasn't come round).
static func unwilling(e) -> float:
	return 1.0 - float(accept_of(e)) / float(MOST)


## The sprite's band, 0..4.
static func band(e) -> int:
	return mini(4, hollow_of(e) * 5 / (MOST + 1))


## The tithe: if `payer` accepts the art (`tithe_at`) and lives with others who do, the willing of
## their household it is spread over (the payer first, then by id; at most `tithe_most`); else [].
static func tithe_of(world, defs, caster, payer) -> Array:
	var c := cfg(defs)
	if c.is_empty() or payer == null or not active(world) or accept_of(payer) < int(c.tithe_at):
		return []
	var home := String(Places.home_id(world, payer))
	if home == "" or not world.place_ids.has(home):
		return []
	var out := [payer]
	for o in Places.members(world, home):
		if out.size() >= int(c.tithe_most):
			break
		if o == payer or o == caster or o.kind != "person" or not o.alive or o.ai.has("undead") or accept_of(o) < int(c.tithe_at):
			continue
		out.append(o)
	return out if out.size() >= 2 else []


## The tithe paid: each of the willing gives an even share of `price` in rest. Returns their ids.
static func pay_tithe(world, defs, willing: Array, price: float) -> Array:
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var nd: Dictionary = defs.get_def("needs", "rest")
	var share := price / float(maxi(1, willing.size()))
	var ids := []
	for o in willing:
		ids.append(o.id)
		if not o.needs.has("rest"):
			continue
		var before := float(o.needs.rest)
		var level := clampf(before - share, 0.0, 100.0)
		o.needs["rest"] = level
		var was: Dictionary = Needs.stage(nd, before)
		var now: Dictionary = Needs.stage(nd, level)
		if now.get("id", "") != was.get("id", ""):
			Needs._record_stage(world, o, "rest", was, now, nd)
	return ids


## Magic.reflex: an accepting caster who knows the art reaches for the tithe: the willing within
## the art's reach, nearest first ([] for anyone else).
static func willing_payers(world, defs, e) -> Array:
	var c := cfg(defs)
	if c.is_empty() or e.id == world.pc or not active(world) or accept_of(e) < int(c.tithe_at):
		return []
	return Lazy.l("res://sim/systems/dark.gd").payers(world, defs, e).filter(func(o): return accept_of(o) >= int(c.tithe_at))


## Once a day: a thrall draws on its master (Undead.day): the land of the master's home is tainted,
## the master marked, and the thrall weeds up to `thrall_fields` fields there that want tending.
static func thrall_day(world, defs, thrall, master) -> void:
	var c := cfg(defs)
	if c.is_empty() or master == null:
		return
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	add(world, defs, Strain.place_of(world, defs, master), float(c.thrall_taint))
	mark(world, master, int(c.thrall_hollow))
	var home := String(Places.home_id(world, master))
	if home == "" or not world.place_ids.has(home) or int(c.get("thrall_fields", 0)) <= 0:
		return
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var n := 0
	for f in Farming.fields_in(world, defs, Places.area(world, home)):
		if n >= int(c.thrall_fields):
			break
		var crop: Dictionary = Farming.crop_of(f)
		if crop.is_empty() or String(crop.get("failed", "")) != "" or Farming.is_ripe(defs, crop) or not Farming.tending_due(world, defs, crop):
			continue
		crop.tended = world.time
		Lazy.l("res://sim/systems/blight.gd").tended(world, crop)
		world.record("tended", [thrall.id], {"crop": crop.id, "field": f.id, "thrall": 1})
		n += 1


# --- ash crops ---------------------------------------------------------------------------------

## Whether a crop is an ash crop (grows only where the land is hollowed): its `hollow`.
static func is_ash(defs, crop_id: String) -> bool:
	return crop_id != "" and float(defs.get_def("crops", crop_id).get("hollow", 0.0)) > 0.0


## "" if `crop_id` may be sown on field `f` as far as the land goes, else why not.
static func sow_refusal(world, defs, f: Dictionary, crop_id: String) -> String:
	var need := float(defs.get_def("crops", crop_id).get("hollow", 0.0))
	if need <= 0.0:
		return ""
	if sev_at(world, defs, Vector2i(int(f.pos[0]), int(f.pos[1]))) < need:
		return "%s takes only in hollowed ground." % String(defs.get_def("crops", crop_id).get("label", crop_id))
	return ""


## Farming.day: an ash crop grows only while its ground stays hollowed.
static func ash_stands(world, defs, s: Dictionary, crop_id: String) -> bool:
	var need := float(defs.get_def("crops", crop_id).get("hollow", 0.0))
	return need > 0.0 and sev_at(world, defs, Vector2i(int(s.pos[0]), int(s.pos[1]))) < need


## Farming._sow: the first ash crop a place sows is history.
static func sown(world, defs, e, f: Dictionary, crop_id: String) -> void:
	if not is_ash(defs, crop_id):
		return
	var Strain = Lazy.l("res://sim/systems/strain.gd")
	var pid: String = Strain.place_at(world, defs, Vector2i(int(f.pos[0]), int(f.pos[1])))
	var pe = _pe(world, pid)
	if pe == null or pe.ai.has(ASH):
		return
	pe.ai[ASH] = Clock.day(world.time)
	world.record("ash_sown", [e.id], {"place": pid, "crop": crop_id}, true)


## Farming.complete: a dead crop cleared from hollowed ground leaves ash seed behind (`ash_seed_most`
## x severity, of the first ash crop's seed) in the worker's pack, through the ledger. Returns how many.
static func cleared(world, defs, e, f: Dictionary) -> int:
	var c := cfg(defs)
	if c.is_empty() or not any(world):
		return 0
	var v := sev_at(world, defs, Vector2i(int(f.pos[0]), int(f.pos[1])))
	for cid in defs.ids("crops"):
		var cd: Dictionary = defs.get_def("crops", cid)
		if float(cd.get("hollow", 0.0)) <= 0.0 or v < float(cd.hollow):
			continue
		var n := int(floor(float(c.ash_seed_most) * v))
		if n <= 0:
			return 0
		Lazy.l("res://sim/systems/inventory.gd").add(e.inventory, String(cd.seed), n)
		world.ledger_change(String(cd.seed), n)
		return n
	return 0


# --- the descent -------------------------------------------------------------------------------

## Once a day for everyone of a part (the night's parts, `Night.mine`; Sim's life day; the day step):
## the mark and the coming round. Nothing at all until something has been hollow.
static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty() or not active(world):
		return
	var Night = Lazy.l("res://sim/systems/night.gd")
	var Gods = Lazy.l("res://sim/systems/gods.gd")
	var Covenant = Lazy.l("res://sim/systems/covenant.gd")
	var News = Lazy.l("res://sim/systems/news.gd")
	var places := {}   # home -> [sev, the accepting there, keeps the hollow way]
	for e in world.living_people():
		if e.kind != "person" or not e.alive or e.ai.has("undead") or e.ai.has("trader") or not Night.mine(e):
			continue
		var home := String(Places.home_id(world, e))
		if not places.has(home):
			places[home] = _place(world, defs, home, Covenant)
		var pl: Array = places[home]
		var v: float = pl[0]
		var h := hollow_of(e)
		var a := accept_of(e)
		var heard := _heard(world, e, int(c.news_trust), News) if e.id != world.pc else false
		if v <= 0.0 and h == 0 and a == 0 and not heard and (pl[1] as Array).is_empty() and not bool(pl[2]):
			continue
		# the mark
		if v > 0.0:
			h += roundi(float(c.live_hollow) * v)
		elif h > 0:
			h -= int(c.hollow_fade)
		h = clampi(h, 0, MOST)
		if h > 0:
			e.ai[HOLLOW] = h
		else:
			e.ai.erase(HOLLOW)
		_needs(defs, e, h)
		if e.id == world.pc:
			continue
		# coming round
		var rise := float(c.live_accept) * v
		var n := 0
		for o in pl[1]:
			if o != e and Social.opinion(world, e.id, o.id) >= float(c.pull_regard):
				n += 1
		rise += minf(float(c.pull_most), float(c.pull_per) * n)
		if heard:
			rise += float(c.news_accept)
		if bool(pl[2]):
			rise += float(c.covenant_accept)
		if rise > 0.0:
			rise *= _trait_mult(defs, e) / (1.0 + float(Gods.favour(e)) / maxf(1.0, float(c.faith_slow)))
			a += maxi(1, roundi(rise))
		elif a > 0:
			a -= int(c.accept_fade)
		a = clampi(a, 0, MOST)
		if a > 0:
			e.ai[ACCEPT] = a
		else:
			e.ai.erase(ACCEPT)
		_faith(world, defs, e, a, home, Gods)
		if a >= int(c.tell_at) and not world.skipping and home != "" and world.place_ids.has(home):
			News.learn(world, e, {"k": NEWS, "p": home, "t": world.time})


static func _place(world, defs, home: String, Covenant) -> Array:
	var c := cfg(defs)
	var v := sev(world, defs, home) if home != "" else 0.0
	var acc := []
	var keeps := false
	if home != "" and world.place_ids.has(home):
		for o in Places.members(world, home):
			if o.kind == "person" and o.alive and accept_of(o) >= MOST / 2:
				acc.append(o)
		keeps = Covenant.of(world, home) == "hollow_way"
	return [v, acc, keeps]


## Whether `e` carries word of the old ways from someone they trust (`trust` regard).
static func _heard(world, e, trust: int, News) -> bool:
	for it in e.ai.get("news", []):
		if String(it.get("k", "")) == NEWS and int(it.get("by", -1)) >= 0 and News.fresh(world, it) \
				and Social.opinion(world, e.id, int(it.by)) >= float(trust):
			return true
	return false


static func _trait_mult(defs, e) -> float:
	var m := 1.0
	var table: Dictionary = cfg(defs).get("trait_mult", NONE)
	for t in Lazy.l("res://sim/systems/traits.gd").of(defs, e):
		m *= float(table.get(String(t), 1.0))
	return m


## The hollow need less: food, water and warmth run down x (1 - less_at_full x hollow), in hundredths.
static func _needs(defs, e, h: int) -> void:
	var m := snappedf(1.0 - float(cfg(defs).get("less_at_full", 0.0)) * float(h) / float(MOST), 0.01)
	for need in LESS_NEEDS:
		var found = null
		for mod in e.modifiers:
			if mod.get("source", "") == SOURCE and mod.get("need", "") == need:
				found = mod
				break
		if m >= 1.0:
			if found != null:
				e.modifiers.erase(found)
		elif found != null:
			found["rate_mult"] = m
		elif e.needs.has(need):
			e.modifiers.append({"need": need, "rate_mult": m, "source": SOURCE})


## Their god's taboo goes on costing favour while they come round; with none left, far enough
## round, they let the god go.
static func _faith(world, defs, e, a: int, home: String, Gods) -> void:
	var c := cfg(defs)
	var f = e.ai.get(Gods.KEY)
	if a < int(c.taboo_from) or not f is Dictionary or String(f.get("g", "")) == "":
		return
	f["f"] = maxi(0, int(f.get("f", 0)) - roundi(float(c.taboo_daily) * float(a) / float(MOST)))
	if a >= int(c.let_go_at) and int(f.f) <= 0:
		var g := String(f.g)
		e.ai[Gods.KEY] = {"g": "", "f": 0, "d": Clock.day(world.time)}   # (as Gods.turn to none, told as letting go)
		e.ai.erase(Gods.BLESS)
		world.record("let_god_go", [e.id], {"g": g, "place": home}, true)


# --- what else reads it ------------------------------------------------------------------------

## Moving: how much hollowed land at `place_id` pushes `e` away (0 when they've come round).
static func move_push(world, defs, e, place_id: String) -> float:
	if not active(world):
		return 0.0
	var v := sev(world, defs, place_id)
	return float(cfg(defs).get("move_push", 0.0)) * v * unwilling(e) if v > 0.0 else 0.0


## Fellowship: friends far enough round pass the art on.
static func teaches_art(world, defs, teacher, student) -> bool:
	var c := cfg(defs)
	if c.is_empty() or not active(world):
		return false
	var Dark = Lazy.l("res://sim/systems/dark.gd")
	return Dark.art_of(defs, teacher) != "" and accept_of(teacher) >= int(c.teach_at) and accept_of(student) >= int(c.teach_at)


## Dark.day: someone far enough round doesn't come to suspect.
static func suspects(defs, e) -> bool:
	return accept_of(e) < int(cfg(defs).get("suspect_from", MOST + 1))


## Covenant.pick: a head far enough round keeps the hollow way ("" otherwise).
static func head_covenant(defs, head) -> String:
	var c := cfg(defs)
	if c.is_empty() or head == null or accept_of(head) < int(c.head_at):
		return ""
	return "hollow_way"


## Bent's sayings: what someone says of hollowed land about home: ["g", words] (not come round) or
## ["c", words] (come round), or [] (land at rest, or nothing to say yet).
static func saying(world, defs, e, plural := false) -> Array:
	var c := cfg(defs)
	if c.is_empty() or not any(world):
		return []
	var home := String(Places.home_id(world, e))
	if home == "" or sev(world, defs, home) < float(c.say_from):
		return []
	var kind := "c" if accept_of(e) >= int(c.say_accept) else "g"
	return [kind, say_words(kind, plural)]


static func say_words(kind: String, plural := false) -> String:
	if kind == "c":
		return "say the land is only resting, and the old ways will see them through" if plural else "says the land is only resting, and the old ways will see them through"
	return "say the land here is sick, and grey, and it's the hollow art's doing" if plural else "says the land here is sick, and grey, and it's the hollow art's doing"


## For the chore board and the inspector: "" until the land is hollowed to `say_from`.
static func land_words(world, defs, place_id: String) -> String:
	var c := cfg(defs)
	if c.is_empty() or not any(world):
		return ""
	var v := sev(world, defs, place_id)
	if v < float(c.say_from):
		return ""
	var how := "greying" if v < 0.4 else ("grey and still" if v < 0.8 else "hollow")
	return "The land about %s is %s: crops come thin and blight easily, the game keeps away, and ash crops take." % [Places.label(world, place_id), how]


## A summary for tools: "homestead 12.3 (0.12), ...".
static func summary(world, defs) -> String:
	var out := []
	for pl in world.map.places:
		var t := taint_of(world, String(pl.id))
		if t > 0.0:
			out.append("%s %.1f (%.2f)" % [pl.id, t, sev(world, defs, String(pl.id))])
	return ", ".join(out)
