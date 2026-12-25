extends SceneTree
## 0.50.3: what things fetch in trade, for the before/after of coin's worth, gear's scarcity and
## animals bought by barter. A fresh world (seed 7), Orrin at Brackenford by his store, Wren
## beside him: each line is what Orrin would take or give, by Trade's own rules (Trade.appraise).
##   godot --headless --path game --script res://tools/measure_trade0503.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Livestock := preload("res://sim/systems/livestock.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	var orrin = _who(w, "Orrin")
	var wren = w.pc_entity()
	var home := Places.home_area(w, orrin)
	orrin.pos = Places.beside(w, defs, Places.store(w, defs, orrin, home), home.get_center())
	wren.pos = orrin.pos + Vector2i(1, 0)
	if not w.map.walkable(wren.pos):
		wren.pos = orrin.pos + Vector2i(-1, 0)
	print("coin_value %s; Brackenford %d people" % [str(defs.config.trade.coin_value), Places.members(w, "brackenford").size()])
	for item in ["coin", "dried_berries", "roots", "raw_meat", "cooked_meat", "spear", "club", "hide_cloak"]:
		if defs.has("items", item):
			print("  worth to Orrin: %-14s %6.2f   (plentiful %6.2f)" % [item, Trade.value(w, defs, orrin, item), Trade.base_worth(defs, item)])
	var day := 100.0 / float(defs.get_def("needs", "food").change.empty_after_hours) * 24.0
	print("  a day's food (%.1f nutrition) in dried berries: %.1f worth = %.2f coin" % [day, day / 1.5 * Trade.value(w, defs, orrin, "dried_berries"), day / 1.5 * Trade.value(w, defs, orrin, "dried_berries") / Trade.value(w, defs, orrin, "coin")])
	# Spears: Orrin's worth of one more as his household holds 0, 1, 3 and 6 a head.
	var st = Places.store(w, defs, orrin, home)
	var n := Places.members(w, "brackenford").size()
	for per in [0, 1, 3, 6]:
		_clear(st.storage, "spear")
		for m in Places.members(w, "brackenford"):
			_clear(m.inventory, "spear")
		for i in per * n:
			st.storage.append({"item": "spear", "qty": 1, "spoil": 0.0})
		print("  a spear, Brackenford holding %d a head: worth %.2f to Orrin; 2 spears buy %d dried berries" % [per, Trade.value(w, defs, orrin, "spear"), _most(w, orrin, wren, {"spear": 2}, "dried_berries")])
	_clear(st.storage, "spear")
	print("  5 coin buy %d dried berries; 20 coin buy %d" % [_most(w, orrin, wren, {"coin": 5}, "dried_berries"), _most(w, orrin, wren, {"coin": 20}, "dried_berries")])
	# Animals: the fixed price (before) or the barter worth (after).
	for kind in ["goat", "hen", "cat"]:
		var lv: Dictionary = defs.get_def("animals", kind).get("livestock", {})
		if lv.has("price"):
			var pw := 0.0
			var words := PackedStringArray()
			for s in lv.price:
				pw += Trade.value(w, defs, orrin, String(s.item)) * int(s.qty)
				words.append("%d %s" % [int(s.qty), s.item])
			print("  a %s: fixed price %s (worth %.1f to Orrin = %.1f coin)" % [kind, ", ".join(words), pw, pw / Trade.value(w, defs, orrin, "coin")])
		if true:   # 0.50.3: bartered at their worth (the lines above are for a build before it)
			var key: String = Trade.ANIMAL + kind
			var aw: float = Trade.value(w, defs, orrin, key)
			var coin := Trade.value(w, defs, orrin, "coin")
			print("  a %s: worth %.1f to Orrin (plentiful %.1f) = %.1f coin = %.1f dried berries = %.1f spears (none held)" % [kind, aw, Trade.base_worth(defs, key), aw / coin, aw / Trade.value(w, defs, orrin, "dried_berries"), aw / Trade.value(w, defs, orrin, "spear")])
	quit(0)


func _most(w, target, asker, give: Dictionary, item: String) -> int:
	var lo := 0
	var hi := 2000
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if Trade.appraise(w, defs, asker, target, give, {item: mid}).ok:
			lo = mid
		else:
			hi = mid - 1
	return lo


func _clear(stacks: Array, item: String) -> void:
	for i in range(stacks.size() - 1, -1, -1):
		if stacks[i].item == item:
			stacks.remove_at(i)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null
