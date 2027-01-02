extends RefCounted
## 0.65 (playtest: "Cast, craft and build buttons carry all the info on the button itself... Club:
## [club icon] 'Craft club' '1hr' [melee icon] [damage icon]d8"): the stats that matter for a kind
## of thing, as chips for a compact row (view/rows.gd): weapons melee or ranged, range or reach,
## damage, two hands; clothes warmth and armour; a shield its block; food and drink what they
## give; a light its reach and hours; a tool the work it is for; a building its beds and warmth.
## With `e`, a piece of gear's chips carry a small arrow: better (up) or worse (down) than what
## `e` wears or holds now (GearWords' comparison, a figure at a time).

const Needs := preload("res://sim/systems/needs.gd")
const Arms := preload("res://sim/systems/arms.gd")
const GearWords := preload("res://view/gear_words.gd")
const Rows := preload("res://view/rows.gd")
const Lazy := preload("res://sim/core/lazy.gd")


static func of(defs, e, item: String, q := 0) -> Array:
	var d: Dictionary = defs.get_def("items", item)
	if d.is_empty():
		return []
	var props: Dictionary = d.get("properties", {})
	var out := []
	if d.has("weapon") and not d.has("light"):
		var w: Dictionary = d.weapon
		var ranged := String(w.get("kind", "melee")) == "ranged"
		var reach := int(w.get("range", 1))
		if ranged:
			out.append({"id": "ranged", "text": str(reach)})
		else:
			out.append({"id": "melee", "text": ""})
			if reach > 1:
				out.append({"id": "reach", "text": str(reach)})
		var dmg := String(w.get("damage", "d4")) + ("+%d" % (Needs.GRADE_DAMAGE * q) if q > 0 else "")
		var c := {"id": "damage", "text": dmg, "tone": ""}
		if e != null:
			var hand: Dictionary = Arms.hand(defs, e, "ranged" if ranged else "melee")
			var had := String(hand.get("item", ""))
			if had == "":
				c["mark"] = "up"
			elif had != item:
				var hw: Dictionary = hand.get("weapon", {})
				var dn: float = Arms.avg(String(w.get("damage", "d4"))) + Needs.GRADE_DAMAGE * q
				var dw: float = Arms.avg(String(hw.get("damage", "d4"))) + float(hw.get("bonus", 0))
				if dn > dw + 0.01:
					c["mark"] = "up"
				elif dn < dw - 0.01:
					c["mark"] = "down"
		out.append(c)
		if Arms.hands(w) == 2:
			out.append({"id": "two_handed", "text": ""})
		return out
	var slot := String(d.get("slot", ""))
	var warm := float(props.get("insulation", 0.0)) + (Needs.GRADE_INSULATION * q if slot != "" else 0.0)
	var arm := int(d.get("armour", 0))
	if slot != "" or warm > 0.0 or arm > 0:
		var worn := ""
		var wq := 0
		if e != null and slot != "":
			worn = String(Needs.worn(defs, e).get(slot, ""))
			wq = int(Needs.worn_grades(defs, e).get(slot, 0))
		if warm > 0.0:
			var c := {"id": "warmth", "text": Rows.signed(warm).trim_prefix("+"), "tone": ""}
			if e != null and slot != "" and not (worn == item and wq == q):
				var was: float = Needs._warmth(defs, worn, wq) if worn != "" else 0.0
				var now: float = Needs._warmth(defs, item, q)
				c["mark"] = "up" if now > was + 0.01 else ("down" if now < was - 0.01 else "")
			out.append(c)
		var a_was := int(defs.get_def("items", worn).get("armour", 0)) if worn != "" else 0
		if arm > 0 or (e != null and slot != "" and worn != item and a_was > 0):   # (none, against armour worn: shown, and marked down)
			var c := {"id": "armour", "text": str(arm), "tone": ""}
			if e != null and slot != "" and worn != item:
				c["mark"] = "up" if arm > a_was else ("down" if arm < a_was else "")
			out.append(c)
		return out
	if int(d.get("block", 0)) > 0:
		var c := {"id": "block", "text": str(Arms.block_of(defs, item, q)), "tone": ""}   # 1.7 (fine_shields): by its grade
		var on_arm: Dictionary = Arms.shield(defs, e) if e != null else {}
		if e != null and not (String(on_arm.get("item", "")) == item and int(on_arm.get("q", 0)) == q):
			var gain := Arms.block_of(defs, item, q) - int(on_arm.get("block", 0))
			c["mark"] = "up" if gain > 0 else ("down" if gain < 0 else "")
		return [c]
	if d.has("light"):
		var lt: Dictionary = d.light
		return [{"id": "light", "text": str(int(lt.get("radius", 0))), "tone": ""}, {"id": "time", "text": Rows.duration(roundi(float(lt.get("hours", 0.0)) * 60.0)), "tone": ""}]
	if float(props.get("nutrition", 0.0)) > 0.0:
		out.append({"id": "food", "text": Rows.signed(float(props.nutrition))})
	if float(props.get("hydration", 0.0)) > 0.0:
		out.append({"id": "water", "text": Rows.signed(float(props.hydration))})
	if not out.is_empty():
		return out
	var jobs: Array = GearWords._tool_jobs(defs, item)
	if not jobs.is_empty() and "tool" in d.get("tags", []):
		var job := String(jobs[0]).trim_prefix("quicker ")
		for art in ["the ", "a ", "an "]:
			job = job.replace(" " + art, " ")
		return [{"id": "tool", "text": job.get_slice(" ", 0), "tone": ""}]
	return []


## A building's chips: beds, the warmth its hearth gives, how many kinds it keeps.
static func structure(defs, id: String) -> Array:
	var d: Dictionary = defs.get_def("structures", id)
	var out := []
	if int(d.get("capacity", 0)) > 0:
		out.append({"id": "rest", "text": str(int(d.capacity)), "tone": ""})
	if d.has("burns") and float(d.burns.get("warmth_c", 0.0)) > 0.0:
		out.append({"id": "need_warmth", "text": "+%d°" % roundi(float(d.burns.warmth_c))})
	elif float(d.get("properties", {}).get("insulation", 0.0)) > 0.0 and int(d.get("capacity", 0)) > 0:
		out.append({"id": "warmth", "text": str(roundi(float(d.properties.insulation))), "tone": ""})
	return out


## A price paid from a need, as a chip: [food]−20, red (a spell's cost; phase 2's Cast rows).
static func cost(need: String, drain: float) -> Dictionary:
	return {"id": "need_warmth" if need == "warmth" else need, "text": Rows.signed(-absf(drain))}


## An effect in a few words, as a chip with no picture: "Warmth +12C 4hr" (a gain reads green,
## a loss red, from its sign: Rows.tone_of).
static func words(text: String) -> Dictionary:
	return {"text": text}


## Every need a spell's casting draws on, as cost chips (Magic.costs: each {need, drain}); with a
## caster `e`, as they'd pay it now (a staff or idol held for it costs less); HP last (Knit).
## `mult` scales the needs (the land's strain on an enchanting's price).
static func spell_costs(defs, spell: String, e = null, mult := 1.0) -> Array:
	var out := []
	var M = Lazy.l("res://sim/systems/magic.gd")
	for p in M.costs(defs, spell, e):
		out.append(cost(String(p.need), float(p.drain) * mult))
	if M.hp_cost(defs, spell) > 0:
		out.append({"id": "hp", "text": Rows.signed(-float(M.hp_cost(defs, spell)))})
	return out


## 0.65 (phase 2; playtest: "Hearthglow: [icon] 'Hearthglow' [food]−20 'Warmth +12C 4hr'"): what a
## spell does, in a chip or two read from its data: a bolt's damage and reach, a mend's HP, how long
## a keeping or a light holds, an aura's effect and the land it covers, an enchantment's gift and
## its days. Green (a gain), but for a bolt's stats, which are the weapon's ink.
static func spell_effect(defs, spell: String) -> Array:
	var d: Dictionary = defs.get_def("spells", spell)
	var fx: Dictionary = d.get("effect", {})
	match String(fx.get("type", "")):
		"bolt":
			var out := [{"id": "damage", "text": String(fx.get("damage", "")), "tone": ""}]
			out.append({"id": "range", "text": str(int(d.get("range", 1))), "tone": ""} if int(d.get("range", 1)) > 1 else {"id": "melee", "text": "", "tone": ""})
			if int(fx.get("chill_rounds", 0)) > 0:
				out.append(good("Chill %d rounds" % int(fx.chill_rounds)))
			return out
		"warmth":
			return [good("Warmth +%d°C %s" % [roundi(float(fx.get("c", 0))), Rows.duration(roundi(float(fx.get("hours", 0)) * 60.0))])]
		"mend":
			return [{"id": "hp", "text": "+%d" % int(fx.get("hp", 0)), "tone": "good"}, good("Heal injury")]
		"keep":
			return [good("No spoiling %s" % Rows.duration(roundi(float(fx.get("hours", 0)) * 60.0)))]
		"light":
			return [{"id": "light", "text": str(int(fx.get("radius", 0))), "tone": "good"}, {"id": "time", "text": Rows.duration(roundi(float(fx.get("hours", 0)) * 60.0)), "tone": "good"}]
		"knit":
			return [good("Cure set injury")]
		"ward":
			return [good("Absorb %d damage %d rounds" % [int(fx.get("armour", 0)), int(fx.get("rounds", 0))])]
		"quicken":
			return [good("Crop +%s days" % _n(float(fx.get("days", 0))))]
		"calm":
			return [good("Calm beasts %d tiles %s" % [int(fx.get("radius", 0)), Rows.duration(roundi(float(fx.get("hours", 0)) * 60.0))])]
		"sight":
			return [good("See %d tiles" % int(fx.get("radius", 0)))]
		"unweave":
			return [good("Counter spells %d tiles" % int(fx.get("radius", 0)))]
		"dispel":
			return [good("End spells")]
		"lay_to_rest":
			return [good("Lay undead %d tiles" % int(fx.get("radius", 0)))]
		"tend":
			return []   # (its name says it; its five prices fill the row)
		"raise":
			return [good("Raise thrall")]
		"aura":
			return [good(aura_words(fx))]
		"enchant":
			return [good(enchant_words(fx))]
	return []


## An aura's effect in a few words: "+1 armour 3 tiles", "Foes −3 nerve 4 tiles".
static func aura_words(fx: Dictionary) -> String:
	var r := int(fx.get("radius", 0))
	match String(fx.get("aura", "")):
		"bulwark":
			return "+%d armour %d tiles" % [int(fx.get("armour", 1)), r]
		"steadfast":
			return "+%d nerve %d tiles" % [int(fx.get("willpower", 3)), r]
		"dread":
			return "Foes %s nerve %d tiles" % [Rows.signed(-float(fx.get("willpower", 3))), r]
	return "%d tiles" % r


## An enchantment's gift and how long it holds: "+4 warmth 30 days".
static func enchant_words(fx: Dictionary) -> String:
	var bits := PackedStringArray()
	if fx.has("insulation"):
		bits.append("+%d warmth" % int(fx.insulation))
	if fx.has("armour"):
		bits.append("+%d armour" % int(fx.armour))
	if fx.has("blow"):
		bits.append("+%s burn" % String(fx.blow))
	if fx.has("work_pace"):
		bits.append("+%d%% pace" % roundi(float(fx.work_pace) * 100.0))
	return "%s %d days" % [" ".join(bits), roundi(float(fx.get("days", 0)))]


## An aura's price while it is held, as red chips: [rest]−10/hr.
static func aura_hourly(defs, spell: String, e = null) -> Array:
	var out := []
	for p in Lazy.l("res://sim/systems/magic.gd").aura_hourly(defs, spell, e):
		var c := cost(String(p.need), float(p.drain))
		c["text"] = String(c.text) + "/hr"
		out.append(c)
	return out


## A chip of words that reads green whatever its signs (an effect gained).
static func good(text: String) -> Dictionary:
	return {"text": text, "tone": "good"}


static func _n(x: float) -> String:
	return str(int(x)) if x == floorf(x) else str(x)
