extends RefCounted
## 1.5 (item_screen; the designer: "it should show a big picture of the item, its type, what it does,
## how to make it, any unique properties of this specific instance of it (e.g. fine, and what that
## means)"): a thing's own screen, as Sheet.page draws it. The picture at the side at one size with
## the facts beside it, what it does under them, then "This one" in a box of its own, and at the
## foot how another is made, over Close. Everything here is read from the definitions and the one
## stack, once, as the page opens. `m` is the play screen (main.gd), whose words these are.
##
## A page is {"title", "tex", "type", "figures": [{"tex", "text"}], "lead", "does": [[words, colour]],
## "mine_title", "mine": [{"head", "text", "share"}], "besides": [[words, colour]], "make": {"title", "note", "inputs": [{"tex",
## "text", "have", "enough", "act"}], "line", "or"}}: a part that is empty isn't drawn.

const UI := preload("res://view/ui_theme.gd")
const Palette := preload("res://view/palette.gd")
const Pictures := preload("res://view/pictures.gd")
const GearWords := preload("res://view/gear_words.gd")
const PlainNotes := preload("res://view/plain_notes.gd")
const Words := preload("res://sim/core/words.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Enchant := preload("res://sim/systems/enchant.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Remedies := preload("res://sim/systems/remedies.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Work := preload("res://sim/systems/work.gd")
const NewsFind := preload("res://sim/systems/news_find.gd")
const Seeds := preload("res://sim/systems/seeds.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Finery := preload("res://sim/systems/finery.gd")

## The lines of main's `_item_lines` that say what a thing does, in the order they're read. The rest
## are said elsewhere on the page: the figures (its weight, how long it keeps, what armour it is),
## "This one" (its grade, its enchantment, its wear), and the foot (how it is made).
const DOES := ["notes", "weapon", "against", "focus", "shield", "remedy", "clothing", "finery", "burden", "light", "cart", "jobs", "quicker",
		"more", "teaches", "fuel"]
## And those read last, under "This one": what it goes into, what comes back from it, where it's found.
const BESIDES := ["used", "apart", "found"]
const USED_MOST := 6
const WORN_AS := {"body": "worn on the body", "cloak": "worn as a cloak", "head": "worn on the head", "feet": "worn on the feet",
		"hands": "worn on the hands", "pouch": "worn on the belt", "belt": "worn round the waist"}
const MORE_WORTH := {1: "a quarter", 2: "half"}


## The page for `item`. `st`: the very stack looked at ({} when it is the kind and not one of them: a
## recipe's, the ground's); one known only by its grade and enchantment has no "spoil", and its wear
## and freshness go unsaid. `lead`: why it is shown here ("Worn over the shoulders").
static func of(m, item: String, st := {}, lead := "") -> Dictionary:
	var defs = m.defs
	var q := int(st.get("q", 0))
	var en: Dictionary = Inventory.en_of(st)
	var by := {}
	for l in m._item_lines(item, q, en):
		by[String(l[0])] = String(l[1])
		if String(l[0]) == "used" and l[2].size() > USED_MOST:   # (poles go into thirty things)
			by["used"] = "Used for: %s." % Words.and_more(l[2].slice(0, USED_MOST), l[2].size() - USED_MOST)
	return {"title": m._cap(Quality.words(defs, item, q)) + m._en_mark(st), "tex": UI.icon(defs, item), "type": type_words(defs, item),
			"figures": figures(m, item, st), "lead": lead, "does": does(m, item, by), "besides": lines_of(by, BESIDES),
			"mine_title": "This one" if int(st.get("qty", 1)) == 1 else "These", "mine": mine(m, item, st) if not st.is_empty() else [],
			"make": make(m, item, not st.is_empty())}


static func type_words(defs, item: String) -> String:
	var d: Dictionary = defs.get_def("items", item)
	var tags: Array = d.get("tags", [])
	var props: Dictionary = d.get("properties", {})
	var slot := String(d.get("slot", ""))
	if d.has("weapon") and not d.has("light"):
		var kind := "Staff or idol" if d.has("caster") else ("Tool and weapon" if Tools.takes_slot(defs, item) else "Weapon")
		return "%s, %s" % [kind, Arms.hands_word(d.weapon)]
	if int(d.get("block", 0)) > 0:
		return "Shield, held in the other hand"
	if float(d.get("carry_mult", 1.0)) > 1.0:
		return "For carrying more"
	if slot != "":
		return "%s, %s" % ["Coin pouch" if slot == "pouch" else ("Potion belt" if slot == "belt" else "Clothing"), WORN_AS.get(slot, "worn")]
	if d.has("remedy"):
		return "Remedy"
	if d.has("light"):
		return "Light"
	if "writing" in tags or "plan" in tags:
		return "Writing"
	if float(props.get("nutrition", 0.0)) > 0.0:
		return "Food" if not bool(d.get("must_cook", false)) else "Food, once cooked or dried"
	if "seed" in tags:
		return "Seed"
	if float(props.get("hydration", 0.0)) > 0.0:
		return "Drink"
	if "tool" in tags:
		return "Tool"
	if "furniture" in tags or "camp" in tags:
		return "To set down"
	return "Material"


## The numbers beside the picture, each with its own: what it is for first, what it weighs last.
static func figures(m, item: String, st: Dictionary) -> Array:
	var defs = m.defs
	var d: Dictionary = defs.get_def("items", item)
	var props: Dictionary = d.get("properties", {})
	var q := int(st.get("q", 0))
	var ench := {"en": st.en} if st.has("en") else {}
	var out := []
	if d.has("weapon"):
		var w: Dictionary = d.weapon
		var far := String(w.get("kind", "melee")) == "ranged"
		out.append(_fig("damage", "%s%s damage" % [String(w.get("damage", "d4")), ("+%d" % (Quality.DAMAGE_PER_GRADE * q)) if q > 0 else ""]))
		if int(w.get("range", 1)) > 1:
			out.append(_fig("range" if far else "reach", "%s %d tiles" % ["Up to" if far else "Reaches", int(w.range)]))
		if Arms.hands(w) == 2:
			out.append(_fig("two_handed", "Both hands"))
	var warm := roundi(m._item_warmth(item, q)) + (roundi(Enchant.insulation(defs, ench)) if not ench.is_empty() else 0)
	if warm > 0:
		out.append(_fig("warmth", "%d warmth" % warm))
	if Finery.piece(defs, item, q) > 0:   # (fine_clothes_social)
		out.append(_fig("esteem", "%d finery" % Finery.piece(defs, item, q)))
	var arm := maxi(int(d.get("armour", 0)), Arms.block_of(defs, item, q))
	if arm > 0 and not ench.is_empty():
		arm += Enchant.armour(defs, ench)
	if arm > 0:
		out.append(_fig("block" if int(d.get("block", 0)) > 0 else "armour", "%d armour" % arm))
	if float(d.get("block_shot", 0.0)) > 0.0:   # 1.7 (fine_shields): what its grade does for it
		out.append(_fig("block", "Stops %d in 100 shots" % roundi(Arms.shot_block(defs, item, q) * 100.0)))
	if float(props.get("nutrition", 0.0)) > 0.0:
		out.append(_fig("food", "%s food" % m._num(float(props.nutrition))))
	if float(props.get("hydration", 0.0)) > 0.0:
		out.append(_fig("water", "%s water" % m._num(float(props.hydration))))
	if d.has("light"):
		out.append(_fig("light", "Lights %d tiles" % int(d.light.get("radius", 0))))
	if int(d.get("pouch", 0)) > 0:
		out.append({"tex": UI.icon(defs, "coin"), "text": "Holds %d coin" % int(d.pouch)})
	if int(d.get("belt", 0)) > 0:
		out.append(_fig("heal", "Holds %d potion%s" % [int(d.belt), "" if int(d.belt) == 1 else "s"]))
	if float(d.get("carry_mult", 1.0)) > 1.0:
		out.append(_fig("pack", "%s times the load" % m._num(float(d.carry_mult))))
	out.append(_fig("load", "%s kg%s" % [m._num(float(d.get("weight", 0.0))), " each" if int(st.get("qty", 1)) > 1 else ""]))
	if d.has("spoilage"):
		out.append(_fig("time", "Keeps %s" % m._days_words(float(d.spoilage.fresh_for_hours) / 24.0)))
	return out


static func _fig(stat: String, text: String) -> Dictionary:
	return {"tex": Pictures.stat(stat), "text": text}


static func lines_of(by: Dictionary, keys: Array) -> Array:
	return keys.filter(func(k): return by.has(k)).map(func(k): return [by[k], Palette.TEXT])


## `by`: main's `_item_lines`, by what each is about. What the figures and the type have said already
## (its damage, its hands, its warmth, where it's worn) isn't said again here.
static func does(m, item: String, by: Dictionary) -> Array:
	var d: Dictionary = m.defs.get_def("items", item)
	var out := []
	for k in DOES:
		if not by.has(k):
			continue
		match k:
			"weapon":
				for t in trait_lines(d.weapon):
					out.append([t, Palette.TEXT])
			"clothing":
				if float(d.get("properties", {}).get("weatherproofing", 0.0)) > 0.0:
					out.append(["Keeps the rain off.", Palette.TEXT])
			"finery":
				out.append(["People think better of you for wearing it.", Palette.TEXT])
			"against":   # (green when better than what you have, orange when not: never a warning's red)
				var g: Dictionary = GearWords.of(m.defs, m.world.pc_entity(), item)
				if String(g.tone) != "same":
					out.append([m._cap(String(g.vs).trim_prefix("+ ").trim_prefix("− ")) + ".", Palette.GOOD if String(g.tone) == "up" else Palette.HEARTH])
			_:
				out.append([by[k], Palette.TEXT])
	return out


## What sets a weapon apart, a line each: "Crushing: each blow ignores 2 points of armour."
static func trait_lines(w: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if int(w.get("pierce", 0)) > 0:
		out.append("Crushing: each blow ignores %d point%s of armour." % [int(w.pierce), "" if int(w.pierce) == 1 else "s"])
	if String(w.get("kind", "melee")) != "ranged" and int(w.get("range", 1)) > 1:
		out.append("Reach: strikes from %d tiles off, so first at a charge." % int(w.range))
	for t in w.get("traits", []):
		if Arms.TRAIT_WORDS.has(t):
			out.append("%s: %s." % [String(t).capitalize(), String(Arms.TRAIT_WORDS[t])])
	return out


## What is particular to this very one, each with what it means; none for a plain, new thing.
static func mine(m, item: String, st: Dictionary) -> Array:
	var defs = m.defs
	var out := []
	var q := clampi(int(st.get("q", 0)), 0, Quality.FINE)
	if q > 0:
		out.append({"head": m._cap(String(Quality.WORDS[q])), "text": grade_words(defs, item, q)})
	if st.has("en"):
		var sp := String(st.en.get("id", ""))
		var n: int = Enchant.days_left(m.world, st.en)
		out.append({"head": m._cap(Enchant.mark(defs, sp)), "text": "%s. %s." % [Enchant.gives_words(defs, sp), ("It fades in %d days" % n) if n > 1 else "It fades tonight"],
				"share": Enchant.share_left(m.world, defs, st.en)})
	if st.has("spoil"):
		var whole := Tools.life(defs, item)
		if whole > 0:
			var bits: PackedStringArray = Tools.wear_words(defs, item, st).split(": ")
			out.append({"head": bits[0], "text": bits[1], "share": clampf(1.0 - float(st.spoil) / float(whole), 0.0, 1.0)})
		var fresh: float = Spoilage.freshness(defs, st)
		if fresh >= 0.0:
			out.append({"head": fresh_word(fresh), "text": spoils_words(m, item, fresh), "share": fresh})
	return out


## 1.5 (kept_icons_open): the page for everything of a kind in one store, which may be several lots: its
## box says how many are fine, good, and plain, what is on or in them, and the soonest to spoil or
## the most worn. `store`: the store's label.
static func of_store(m, item: String, stacks: Array, store: String) -> Dictionary:
	var total := 0
	for st in stacks:
		total += int(st.qty)
	var p := of(m, item, {"item": item, "qty": total})
	p.mine_title = "In the %s" % store.to_lower()
	p.mine = lots(m, item, stacks, total)
	return p


static func lots(m, item: String, stacks: Array, total: int) -> Array:
	var defs = m.defs
	var by := [0, 0, 0]
	var writings := []
	var spells := []
	var next: Dictionary = {}   # (the soonest to spoil, or the most worn)
	for st in stacks:
		by[clampi(int(st.get("q", 0)), 0, Quality.FINE)] += int(st.qty)
		var plan := Inventory.plan_of(st)
		if plan != "":
			writings.append(Calligraphy.label(defs, plan) + ((" ×%d" % int(st.qty)) if int(st.qty) > 1 else ""))
		if st.has("en"):
			var left: int = Enchant.days_left(m.world, st.en)
			spells.append("%d %s (%s)" % [int(st.qty), Enchant.mark(defs, String(st.en.get("id", ""))), "fading tonight" if left <= 1 else "%d days left" % left])
		if next.is_empty() or float(st.get("spoil", 0.0)) > float(next.get("spoil", 0.0)):
			next = st
	var out := []
	if by[Quality.GOOD] + by[Quality.FINE] == 0:
		out.append({"text": "%s." % defs.count_words(item, total)})
	else:
		var parts := PackedStringArray()
		for q in [Quality.FINE, Quality.GOOD, Quality.PLAIN]:
			if by[q] > 0:
				parts.append("%d %s" % [by[q], Quality.WORDS[q] if String(Quality.WORDS[q]) != "" else "plain"])
		out.append({"text": Words.and_list(parts) + "."})
		for q in [Quality.FINE, Quality.GOOD]:
			if by[q] > 0:
				out.append({"head": m._cap(String(Quality.WORDS[q])), "text": grade_words(defs, item, q)})
	if not writings.is_empty():
		out.append({"text": Words.and_more(writings.slice(0, 6), maxi(0, writings.size() - 6)) + "."})
	if not spells.is_empty():
		out.append({"head": "With a spell on", "text": Words.and_list(spells) + "."})
	if total > 0 and Tools.life(defs, item) > 0 and float(next.get("spoil", 0.0)) >= 0.5:
		var whole := Tools.life(defs, item)
		var left := maxi(1, roundi(float(whole) - float(next.spoil)))
		out.append({"head": "The most worn", "text": "about %d use%s left." % [left, "" if left == 1 else "s"], "share": clampf(float(left) / float(whole), 0.0, 1.0)})
	var fresh: float = Spoilage.freshness(defs, next) if next.has("spoil") else -1.0
	if fresh >= 0.0:
		out.append({"head": "The soonest to spoil" if stacks.size() > 1 else fresh_word(fresh), "text": spoils_words(m, item, fresh), "share": fresh})
	return out


static func fresh_word(share: float) -> String:   # (the pack row's words: main's `_stack_words`)
	return "Fresh" if share >= 0.66 else ("Going off" if share >= 0.33 else "Nearly rotten")


static func spoils_words(m, item: String, share: float) -> String:
	var left: float = float(m.defs.get_def("items", item).spoilage.fresh_for_hours) * share / 24.0
	return "%s before it spoils." % (("about " + m._days_words(left)) if left >= 1.0 else "less than a day")


## What good or fine work gives a thing: "hits 2 harder than a plain one, and is worth half as much
## again in trade."
static func grade_words(defs, item: String, q: int) -> String:
	var d: Dictionary = defs.get_def("items", item)
	var bits := PackedStringArray()
	if d.has("weapon"):
		bits.append("hits %d harder than a plain one" % (Quality.DAMAGE_PER_GRADE * q))
	if String(d.get("slot", "")) != "":
		bits.append("is %d warmer than a plain one" % roundi(Quality.INSULATION_PER_GRADE * q))
	if int(d.get("block", 0)) > 0:   # 1.7 (fine_shields)
		var more := Arms.block_of(defs, item, q) - int(d.block)
		bits.append("stops more shots than a plain one" + (", and turns %d more of every blow" % more if more > 0 else ""))
	if d.has("remedy"):
		bits.append("works %d%% better than a plain one" % roundi(Remedies.GRADE_POTENCY * 100.0 * q))
	if not Quality.gradable(defs, item):   # (seed: bred, not made: systems/seeds.gd)
		return "a field sown with it bears %d%% more than one sown with plain seed." % roundi(float(Seeds.cfg(defs).yield_per_grade) * 100.0 * q)
	return "%s, and is worth %s as much again in trade." % [", ".join(bits), MORE_WORTH.get(q, "half")] if not bits.is_empty() \
			else "worth %s as much again in trade as a plain one." % MORE_WORTH.get(q, "half")


# --- how another is made --------------------------------------------------------------------

## The ways to come by it that you'd know of, those you can do first.
static func ways(m, item: String) -> Array:
	var pc = m.world.pc_entity()
	var can := []
	var cannot := []
	for pid in m.defs.listed("processes"):
		var p: Dictionary = m.defs.get_def("processes", pid)
		if not p.get("outputs", []).any(func(o): return String(o.item) == item) or Livestock.is_feed(p) or not m._knows_lore(pc, pid):
			continue
		if Knowledge.can_make(m.defs, pc, String(pid)):
			can.append(String(pid))
		else:
			cannot.append(String(pid))
	return can + cannot


static func make(m, item: String, another: bool) -> Dictionary:
	var defs = m.defs
	var pc = m.world.pc_entity()
	var all := ways(m, item)
	if all.is_empty():
		for cid in defs.listed("crops"):
			var c: Dictionary = defs.get_def("crops", cid)
			if c.get("yields", []).any(func(y): return String(y.item) == item):
				return {"title": "Grow more" if another else "To grow it", "inputs": [], "untimed": true, "line": "A field of %s, ripe %d days after it is sown." % [String(c.label).to_lower(), int(c.grow_days)]}
		var from := PackedStringArray()
		for aid in defs.listed("animals"):
			var a: Dictionary = defs.get_def("animals", aid)
			if String(a.get("livestock", {}).get("product", {}).get("item", "")) == item:
				from.append(String(a.label).to_lower())
		if not from.is_empty():
			return {"title": "Get more" if another else "To come by it", "inputs": [], "untimed": true, "line": "From a %s kept in a pen." % Words.or_list(from)}
		return {}
	var pid := String(all[0])
	var d: Dictionary = defs.get_def("processes", pid)
	var craft := String(d.get("kind", "")) == "craft" and not d.has("animal_work") and not d.has("crop_work")
	var n := 1
	for o in d.outputs:
		if String(o.item) == item:
			n = int(o.qty)
	var out := {"title": "To come by it" if not another else "Get more", "inputs": [], "pid": pid}
	if craft:
		var verb := String(d.label).get_slice(" ", 0)
		out.title = "%s %s" % [verb, (("another" if n == 1 else "%d more" % n) if another else ("one" if n == 1 else str(n)))]
	if not Knowledge.can_make(defs, pc, pid):
		var who: String = m._known_to(NewsFind.who_knows(m.world, defs, pc).get(Knowledge.process_key(pid), [])).strip_edges()   # 1.5 (recipe_teachers)
		out["note"] = "You don't know how to make it yet. " + (who if who != "" else "Nobody you know of does, either.")
	for inp in d.get("inputs", []):
		var it := String(inp.item)
		var have: int = m.at_hand(pc, d, it)
		out.inputs.append({"item": it, "tex": UI.icon(defs, it), "text": defs.count_words(it, int(inp.qty)), "have": have, "enough": have >= int(inp.qty)})
	var bits := PackedStringArray()
	if not craft:
		bits.append(String(d.label))
	bits.append(long_time(int(d.labour_minutes)))
	bits.append(m._where_words(d))
	if String(d.get("skill", "")) != "" and not bool(d.get("requires", {}).get("taught", false)):   # (`_where_words` says a taught one)
		bits.append("with %s" % String(defs.get_def("skills", String(d.skill)).label).to_lower())
	out["line"] = ", ".join(bits) + "."
	if all.size() > 1:
		var others := PackedStringArray()
		for k in range(1, mini(all.size(), 4)):
			var w := String(defs.get_def("processes", String(all[k])).label).to_lower()
			if not w in others:
				others.append(w)
		out["or"] = "Or %s." % Words.or_list(others)
	return out


static func long_time(minutes: int) -> String:
	if minutes < 60:
		return "%d minutes" % maxi(1, minutes)
	var h := minutes / 60
	var over := minutes % 60
	return "%d hour%s%s" % [h, "" if h == 1 else "s", (" and %d minutes" % over) if over > 0 else ""]


## Everything on the page as plain words (the checks read it; the screen draws the page).
static func plain(p: Dictionary) -> String:
	var out := PackedStringArray([String(p.get("type", ""))])
	for f in p.get("figures", []):
		out.append(String(f.text))
	out.append(String(p.get("lead", "")))
	for l in p.get("does", []):
		out.append(String(l[0]))
	if not p.get("mine", []).is_empty():
		out.append(String(p.get("mine_title", "This one")))
	for l in p.get("mine", []):
		out.append((("%s: " % l.head) if String(l.get("head", "")) != "" else "") + String(l.text))
	for l in p.get("besides", []):
		out.append(String(l[0]))
	var mk: Dictionary = p.get("make", {})
	for k in ["title", "note"]:
		out.append(String(mk.get(k, "")))
	for i in mk.get("inputs", []):
		out.append("%s, you have %d" % [i.text, i.have])
	for k in ["line", "or"]:
		out.append(String(mk.get(k, "")))
	return "\n".join(Array(out).filter(func(l): return l != ""))
