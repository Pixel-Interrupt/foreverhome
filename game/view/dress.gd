extends RefCounted
## 0.73: what a person shows on the map: the pieces they have on and in hand now, read from the
## same rules the simulation fights and dresses by (view/gear_art.gd draws them).
##  - In hand: the tool their work is going at (Tools.used), while they work; else what the way
##    they'd strike now draws (Combat.effective_method): the staff or idol a Magic stance holds
##    (Casting.held), the bow or sling to shoot (Arms.hand "ranged"), the melee weapon (Arms.hand
##    "melee": what the stance's grip takes up, or what they chose to wield); bare hands draw none.
##  - On the arm: the shield that way of fighting leaves a hand for (Arms.shield_held), not at work.
##  - Worn: each slot's piece (Needs.worn: the warmest carried, or the one chosen; none left bare),
##    the pack on the back (Inventory.carrier: a sumpter pack or a pikau), and the pouch (Pouch.worn). Clothes that are their own shirt draw nothing (`plain`).
##  - Asleep, nothing in hand or on the arm.
##  - Enchanted (a working not yet run out on that very stack): the spell's `glow`.
## `of` is worked out only when `sig` changes or a working shown runs out (MapView), never a frame.

const Arms := preload("res://sim/systems/arms.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Casting := preload("res://sim/systems/casting.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Pouch := preload("res://sim/systems/pouch.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Belt := preload("res://sim/systems/belt.gd")   # 0.92: the potion belt
const GearArt := preload("res://view/gear_art.gd")
const Hollow := preload("res://sim/systems/hollow.gd")   # 0.86: the hollow mark shows on the figure
const Dyes := preload("res://sim/systems/dyes.gd")   # 1.3: a dyed tunic
const ScreenSettings := preload("res://view/screen_settings.gd")   # 0.99: the player's head gear hidden, if they choose

const NO_GLOW := Color(0, 0, 0, 0)
const SLOTS := ["body", "head", "cloak", "feet", "hands"]
const AI_KEYS := ["hand", "wear", "tool"]

static var sigs := 0    # fingerprints taken, dresses read (the screen check counts them)
static var reads := 0


## A cheap fingerprint of everything `of` reads: what is in the pack (each stack's item and any
## working on it: not how many, nor how far food has spoiled, which change all day and show
## nothing), the stance, what they chose to hold and wear, the tool, what they're doing, a fight
## (and the time in one, finely: the way they strike turns with the foe's distance); and the game
## hour, a net for anything else the rules weigh. A working running out is MapView's (`until`).
## Nothing is allocated.
static func sig(world, e) -> int:
	sigs += 1
	var h := 17
	for st in e.inventory:
		h = h * 31 + hash(st.item)
		if st.has("en"):
			h = h * 31 + st.en.hash()
	if e.stance is Dictionary:
		h = h * 31 + e.stance.hash()
	for k in AI_KEYS:
		var v = e.ai.get(k)
		if v != null:
			h = h * 31 + hash(v)
	if e.action != null:
		h = h * 31 + String(e.action.type).hash()
		if e.action.has("process"):
			h = h * 31 + String(e.action.process).hash()
	if not e.combat.is_empty():
		h = h * 31 + e.combat.hash() + int(world.time) / 30
	if e.id == world.pc and ScreenSettings.is_helmet_hidden():   # 0.99: the switch turned, the player's dress read again
		h = h * 31 + 1
	return h * 31 + int(world.time) / 3600


## {"key": String (GearArt.key_of), "parts": [[layer, item, glow]], "until": the game time the
## soonest working shown runs out (0: none)} for a person; empty parts for nothing shown.
static func of(world, defs, e) -> Dictionary:
	reads += 1
	var parts := []
	var ctx := {"until": 0, "stacks": null}
	if e.kind == "person":
		var asleep: bool = e.action != null and String(e.action.type) == "sleep"
		var working: bool = e.action != null and String(e.action.type) == "work"
		if not asleep:
			var in_hand := ""
			var on_arm := ""
			var tool := ""
			if working and defs.has("processes", String(e.action.get("process", ""))):
				tool = Tools.used(defs, e, defs.get_def("processes", String(e.action.process)))
			if tool != "":
				in_hand = tool
			else:
				var method: String = Combat.effective_method(world if not e.combat.is_empty() else null, defs, e)
				if method == "magic":
					in_hand = String(Casting.held(defs, e).get("item", ""))
				else:
					var kind := String(defs.get_def("methods", method).get("needs_weapon_kind", "melee"))
					in_hand = String(Arms.hand(defs, e, kind if kind in ["melee", "ranged"] else "melee").get("item", ""))
				on_arm = String(Arms.shield_held(defs, e, method).get("item", ""))
			if in_hand != "":
				_add(world, defs, e, parts, ctx, in_hand)
			if on_arm != "":
				_add(world, defs, e, parts, ctx, on_arm)
		var on: Dictionary = Needs.worn(defs, e)
		var bare_head: bool = e.id == world.pc and ScreenSettings.is_helmet_hidden()   # 0.99 (hide_helmets): drawing only
		for slot in SLOTS:
			if on.has(slot) and not (bare_head and slot == "head"):
				if ctx.stacks == null:
					ctx.stacks = Needs.worn_stacks(defs, e)
				_add(world, defs, e, parts, ctx, String(on[slot]), slot)
		var pack := Inventory.carrier(defs, e.inventory)   # 1.6 (pikau_pack): the pack on their back, over a cloak (a handcart is pushed: no look, not drawn)
		if pack != "":
			_add(world, defs, e, parts, ctx, pack)
		var purse := Pouch.worn(defs, e)
		if purse != "":
			_add(world, defs, e, parts, ctx, purse)
		var belt := Belt.worn(defs, e)   # 0.92: the potion belt, a strap and a flask
		if belt != "":
			_add(world, defs, e, parts, ctx, belt)
	var hb: int = Hollow.band(e) if e.kind == "person" else 0   # 0.86: greyed by the hollow (skin and hair), redrawn as it deepens
	var dyed: String = Dyes.tunic_hex(defs, e) if e.kind == "person" else ""   # 1.3: a dyed tunic is drawn afresh (Pictures.figure)
	return {"key": GearArt.key_of(parts) + ("|h%d" % hb if hb > 0 else "") + ("|d" + dyed if dyed != "" else ""), "parts": parts, "until": int(ctx.until)}


## One piece, if anything of it is drawn, with its glow when the stack it is (the worn one for a
## slot; else the first that carries a working) is enchanted.
static func _add(world, defs, e, parts: Array, ctx: Dictionary, item: String, slot := "") -> void:
	var lk: Dictionary = GearArt.look_of(defs, item)
	if lk.is_empty() or (not GearArt.SHAPES[String(lk.shape)].has("cell") and String(GearArt.SHAPES[String(lk.shape)].get("draw", "")) == ""):
		return
	var glow := NO_GLOW
	var st = ctx.stacks.get(slot) if slot != "" else null
	if st == null or String(st.item) != item:
		st = null
		for s in e.inventory:
			if String(s.item) == item and s.has("en"):
				st = s
				break
	if st != null and st.get("en") is Dictionary and int(st.en.get("until", 0)) > int(world.time):
		var sp := String(st.en.get("id", ""))
		if defs.has("spells", sp):
			glow = Color(String(defs.get_def("spells", sp).get("glow", "#ffffff")))
			var u := int(st.en.until)
			ctx.until = u if int(ctx.until) == 0 else mini(int(ctx.until), u)
	parts.append([String(lk.layer), item, glow])
