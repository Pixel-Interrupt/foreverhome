extends SceneTree
## 1.6 (fewer_free_extras, pikau_pack, dyes_by_colour): what making does to a made world left alone, over
## skipped years: what was made and how much of it for nothing (a second one, a material saved), what the
## villages hold of it, what it is worth to them, and who has a pack of pelts. It uses only what 1.5 already had,
## so the same script measures an older build beside this one: give an older checkout's --path and this file's
## absolute path as --script. A line a group a year.
## `can save` counts only rounds with something to save (most are cooking, with nothing), with the makers' mean
## level at it and the chance that gives before a run of saves lowers it. LIVE DAYS runs that many days as played,
## the player idle at home, in place of skipped years: only then do bands go out, and packs are wanted.
##   godot-4.8 --headless --path game --script res://tools/census_making160.gd -- SEED YEARS [LABEL] [LIVE_DAYS]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Work := preload("res://sim/systems/work.gd")
const Sim := preload("res://sim/sim.gd")
const Quality := preload("res://sim/systems/quality.gd")

const PRICED := ["peasant_clothes", "wool_cloak", "wool_tunic", "hide_cloak", "club", "spear", "axe", "stone_axe", "knife", "iron",
		"charcoal", "rope", "yarn", "wool_cloth", "linen", "hide", "rabbit_pelt", "torch", "dried_meat", "firewood"]

var defs: Defs


func _group(item: String) -> String:
	var d: Dictionary = defs.get_def("items", item)
	if "food" in d.get("tags", []):
		return "food"
	if String(d.get("slot", "")) != "":
		return "clothes"
	if d.has("weapon") and not d.has("light"):
		return "weapons"
	if "tool" in d.get("tags", []) and not d.has("light"):
		return "tools"
	return "stuffs"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	defs = Defs.new()
	if a.size() < 2 or not defs.load_dir("res://data"):
		print("give SEED YEARS [LABEL]\n" + "\n".join(defs.errors))
		quit(1)
		return
	var w := World.new()
	w.found(defs, int(a[0]), "2026-12-30T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	var live := int(a[3]) if a.size() > 3 else 0
	if live == 0:
		Skip.begin(w, defs)
	var label: String = a[2] if a.size() > 2 else ""
	var made := {}      # group -> pieces made by a craft
	var extra := {}     # group -> of those, more than the recipe says
	var rounds := 0
	var saved := 0
	var packs := {}
	var could := 0      # rounds with something to save, the makers' levels at it, and the chances
	var levels := 0.0
	var chances := 0.0
	var sent := {}      # the homes that sent a band out
	var pelts := 0      # rabbit pelts come by
	for y in (1 if live > 0 else int(a[1])):
		for day in (live if live > 0 else Clock.year_days(defs.config.calendar)):
			var last: int = w.events_purged + w.events.size()
			if live > 0:
				var pc = w.pc_entity()
				for k in pc.needs:
					pc.needs[k] = 90.0
				for h in 24:
					Sim.run(w, defs, Clock.HOUR)
			else:
				Chronicle.day(w, defs)
			for p in w.map.places:
				var pe = load("res://sim/systems/trouble.gd").place_entity(w, String(p.id))
				if pe != null and int(pe.ai.get("trip_at", 0)) > int(w.time) - Clock.DAY:
					sent[String(p.id)] = int(sent.get(String(p.id), 0)) + 1
			for ev in w.events.slice(maxi(0, last - w.events_purged)):
				if String(ev.kind) == "made":
					pelts += int(ev.data.get("made", {}).get("rabbit_pelt", 0))
				if String(ev.kind) != "made" or not defs.has("processes", String(ev.data.get("process", ""))):
					continue
				var d: Dictionary = defs.get_def("processes", String(ev.data.process))
				if String(d.get("kind", "")) != "craft" or d.has("animal_work") or d.has("crop_work"):
					continue
				rounds += 1
				var maker = w.entities.get(int(ev.who[0])) if not ev.who.is_empty() else null
				if maker != null and not Quality.saveable(defs, d).is_empty():
					var lv: float = Work.effective_level(defs, float(maker.skills.get(String(d.get("skill", "")), 0.0)))
					could += 1
					levels += lv
					chances += Quality.chance_saved(lv)
				if String(ev.data.get("saved", "")) != "":
					saved += 1
				for o in d.outputs:
					var g := _group(String(o.item))
					var n := int(ev.data.made.get(o.item, 0))
					made[g] = int(made.get(g, 0)) + n
					if n > int(o.qty) and not d.has("batch"):
						extra[g] = int(extra.get(g, 0)) + n - int(o.qty)
					if float(defs.get_def("items", String(o.item)).get("carry_mult", 1.0)) > 1.0:
						packs[String(o.item)] = int(packs.get(String(o.item), 0)) + n
		# what there is, and what it is worth
		var held := {}
		var worth := {}
		var heads := 0
		var villages := 0
		var item_n := {}
		for p in w.map.places:
			var folk: Array = Places.members(w, String(p.id))
			if folk.is_empty():
				continue
			villages += 1
			heads += folk.size()
			var lots: Array = [Places.stock(w, defs, Places.area(w, String(p.id)))]
			for e in folk:
				lots.append(e.inventory)
			for lot in lots:
				for st in lot:
					var g := _group(String(st.item))
					held[g] = int(held.get(g, 0)) + int(st.qty)
					item_n[String(st.item)] = int(item_n.get(String(st.item), 0)) + int(st.qty)
			for it in PRICED:
				worth[it] = float(worth.get(it, 0.0)) + Trade.value(w, defs, folk[0], it)
		var prices := PackedStringArray()
		for it in PRICED:
			prices.append("%s %.2f" % [it, float(worth.get(it, 0.0)) / maxf(1.0, villages)])
		var some := PackedStringArray()
		for it in ["rabbit_pelt", "hide", "leather", "handcart", "sumpter_pack", "pikau", "woad", "madder", "weld", "blue_wool_cloth", "red_wool_cloth", "yellow_wool_cloth", "blue_linen", "red_linen", "yellow_linen", "wall_hanging"]:
			some.append("%s %d" % [it, int(item_n.get(it, 0))])
		print("YEAR %d %s seed %s: %d people, %d villages; %d rounds of craft, %d saved a material; made %s, of it extra %s; packs made %s" % [y + 1, label, a[0], heads, villages, rounds, saved, made, extra, packs])
		print("  can save: %d rounds, mean level %.1f, chance %.1f%%, saved %.1f%%; pelts come by %d; days a band went out %s" % [could,
				levels / maxf(1.0, could), 100.0 * chances / maxf(1.0, could), 100.0 * saved / maxf(1.0, could), pelts, sent])
		print("  held %s; %s" % [held, ", ".join(some)])
		print("  worth %s" % ", ".join(prices))
	quit()
