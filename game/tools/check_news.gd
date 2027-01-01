extends SceneTree
## Word gets around (0.38, sim/systems/news.gd): news people carry, how it travels, what it
## does, and the prices people tell each other. tests/test_news.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const News := preload("res://sim/systems/news.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const NewsText := preload("res://view/news_text.gd")
const EventText := preload("res://view/event_text.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["a_death_is_known_at_home_and_passes_in_a_chat", "housemates_tell_the_player_of_an_evening",
			"a_stranger_tells_a_little_a_friend_all_of_it", "asking_needs_you_beside_them",
			"word_of_a_band_near_home_unsettles_and_arms_the_household", "hard_times_heard_make_food_dearer",
			"each_place_knows_its_prices_and_a_trade_shows_them", "a_trader_tells_a_place_what_they_carry",
			"a_standing_condition_is_one_piece_kept_current", "someone_beside_you_mentions_something_once_a_day",
			"three_said_aloud_a_day", "old_news_ages_out_and_a_skip_says_nothing", "news_survives_a_save",
			"every_kind_has_words", "an_hour_of_news_is_cheap"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	_season(w, 0)   # spring: no wolves this season or next
	return w


func _season(w: World, index: int, day_in := 2, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _heard(w: World) -> Array:
	return w.events.filter(func(e): return e.kind == "heard")


## 1.6 (village_whereabouts): those but where a village is, which anybody near may say when they have no other news.
func _heard_news(w: World) -> Array:
	return _heard(w).filter(func(e): return String(e.data.k) != "way")


func _knows_kind(e, k: String) -> bool:
	return e.ai.get("news", []).any(func(it): return it.k == k)


func a_death_is_known_at_home_and_passes_in_a_chat() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	var hale = _who(w, "Hale")
	bree.alive = false
	w.record("died", [bree.id], {"cause": "food", "stage": ""}, true)
	News.hour(w, defs)
	if not _knows_kind(orrin, "died"):
		return "Bree's housemate should know: %s" % [orrin.ai.get("news", [])]
	if _knows_kind(hale, "died") or _knows_kind(w.pc_entity(), "died"):
		return "nobody at the homestead saw it"
	Social.chatted(w, defs, orrin.id, hale.id)
	var it: Array = hale.ai.get("news", []).filter(func(x): return x.k == "died")
	if it.is_empty():
		return "a chat passes it on"
	if int(it[0].by) != orrin.id or int(it[0].h) != 1:
		return "told by Orrin, one hop: %s" % [it[0]]
	return "" if _heard_news(w).is_empty() else "the player wasn't there"


func housemates_tell_the_player_of_an_evening() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var pc = w.pc_entity()
	News.learn(w, hale, {"k": "wolves", "p": "hermitage", "t": w.time, "s": "wolf", "n": 3, "x": 78, "y": 72})
	_season(w, 0, 2, News.EVENING_HOUR)
	w.entities[w.homestead].ai["news_seen"] = w.time - Clock.HOUR
	News.hour(w, defs)
	var h := _heard(w)
	if h.is_empty() or int(h[0].who[1]) != hale.id:
		return "Hale tells Wren of an evening: %s" % [h]
	if not _knows_kind(_who(w, "Tamsin"), "wolves"):
		return "and the household shares among itself"
	return "" if bool(h[0].data.get("loud", false)) else "wolves near home are said aloud"


func a_stranger_tells_a_little_a_friend_all_of_it() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var pc = w.pc_entity()
	for i in 6:
		News.learn(w, orrin, {"k": "joined", "p": "eastmere", "t": w.time - i * Clock.HOUR, "a": 900 + i, "nm": "Someone %d" % i})
	w.opinions[Vector2i(orrin.id, pc.id)] = 5.0
	News.ask(w, defs, pc, orrin)
	var joined: int = pc.ai.get("news", []).filter(func(x): return x.k == "joined").size()
	if joined != News.stranger_tells(defs, pc):   # 1.3 (social_information): by the asker's Social
		return "a stranger tells %d, not %d" % [joined, News.stranger_tells(defs, pc)]
	if not _knows_kind(pc, "prices"):
		return "anyone says what things cost where they live"
	w.opinions[Vector2i(orrin.id, pc.id)] = 40.0
	News.ask(w, defs, pc, orrin)
	joined = pc.ai.get("news", []).filter(func(x): return x.k == "joined").size()
	return "" if joined == 6 else "someone who thinks well of you tells all of it: %d" % joined


func asking_needs_you_beside_them() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var pc = w.pc_entity()
	var err: String = Commands.apply(w, defs, {"type": "ask_news", "of": orrin.id})
	if err == "":
		return "Orrin is in Brackenford; Wren at home"
	orrin.pos = pc.pos + Vector2i(1, 0)
	err = Commands.apply(w, defs, {"type": "ask_news", "of": orrin.id})
	if err != "":
		return err
	return "" if w.events.any(func(e): return e.kind == "asked_news") else "the asking is in the log"


func word_of_a_band_near_home_unsettles_and_arms_the_household() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var c: Dictionary = defs.get_def("needs", "safety").change
	var before: Dictionary = Standing.safety(w, defs, hale, c)
	if before.has("word"):
		return "nothing heard yet"
	# Hale has no weapon? Take any away, so arms come only from the word.
	var Inventory = load("res://sim/systems/inventory.gd")
	for st in hale.inventory.duplicate():
		if defs.get_def("items", st.item).has("weapon"):
			w.ledger_change(st.item, -Inventory.take(hale.inventory, st.item, 999).qty)
	var p0: Dictionary = Priorities._work_out(w, defs, "homestead")
	if p0.has("arms"):
		return "spring: no wolves, no arms wanted yet: %s" % [p0]
	News.learn(w, hale, {"k": "band", "p": "hermitage", "t": w.time, "n": 4, "nm": "the Hungry", "x": 70, "y": 90})
	var after: Dictionary = Standing.safety(w, defs, hale, c)
	if float(after.get("word", 0.0)) != -float(c.word):
		return "word of a band near home costs safety: %s" % [after]
	if not Priorities._work_out(w, defs, "homestead").has("arms"):
		return "and the household arms itself"
	var far = _who(w, "Wynn")
	News.learn(w, far, {"k": "band", "p": "hermitage", "t": w.time, "n": 4, "x": 70, "y": 90})
	if Standing.safety(w, defs, far, c).has("word"):
		return "a band by the hermitage is nothing to Eastmere"
	w.time += 5 * Clock.DAY
	return "" if not Standing.safety(w, defs, hale, c).has("word") else "the fright passes after a few days"


func hard_times_heard_make_food_dearer() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var v0 := Trade.value(w, defs, hale, "dried_meat")
	var p0: Dictionary = Priorities._work_out(w, defs, "homestead")
	News.learn(w, hale, {"k": "far_hard", "p": "far:1", "t": w.time, "s": "drought", "nm": "Somewhere"})
	var v1 := Trade.value(w, defs, hale, "dried_meat")
	if absf(v1 / v0 - News.DREAD) > 0.01:
		return "food is worth %.2f x as much to someone who's heard of hard times: %.2f -> %.2f" % [News.DREAD, v0, v1]
	if absf(Trade.value(w, defs, hale, "hide") - Trade.value(w, defs, _who(w, "Tamsin"), "hide")) > 0.01:
		return "only food"
	var p1: Dictionary = Priorities._work_out(w, defs, "homestead")
	if p0.has("food") and p1.has("food") and float(p1.food.want) <= float(p0.food.want):
		return "and the household wants more put by: %s -> %s" % [p0.food, p1.food]
	if not p1.has("food"):
		return "spring with an empty-ish store should want food: %s" % [p1]
	return ""


func each_place_knows_its_prices_and_a_trade_shows_them() -> String:
	var w := _world()
	News.day(w, defs)
	var orrin = _who(w, "Orrin")
	var mine: Array = orrin.ai.get("news", []).filter(func(x): return x.k == "prices")
	if mine.size() != 1 or mine[0].p != "brackenford":
		return "Orrin knows Brackenford's prices: %s" % [mine]
	for item in defs.config.news.price_items:
		if not mine[0].w.has(item) or typeof(mine[0].w[item]) != TYPE_INT:
			return "a whole-number price for %s: %s" % [item, mine[0].w]
	if w.pc_entity().ai.get("news", []).any(func(x): return x.k == "prices" and x.p == "brackenford"):
		return "Wren hasn't been told Brackenford's"
	w.record("traded", [w.pc, orrin.id], {"give": {}, "take": {}})
	w.entities[w.homestead].ai["news_seen"] = w.time - 60
	News.hour(w, defs)
	var pcs: Array = w.pc_entity().ai.get("news", []).filter(func(x): return x.k == "prices" and x.p == "brackenford")
	if pcs.is_empty():
		return "a trade shows you what things cost there"
	if not _heard_news(w).is_empty():
		return "you saw it yourself: nobody told you"
	var rows := NewsText.price_rows(defs, pcs[0])
	return "" if rows.size() == defs.config.news.price_items.size() else "every staple in the Prices tab: %s" % [rows]


func a_trader_tells_a_place_what_they_carry() -> String:
	var w := _world()
	var hale = _who(w, "Hale")   # stands in for a trader: anyone who arrives at a place shares there
	News.learn(w, hale, {"k": "far_hard", "p": "far:1", "t": w.time, "s": "blight", "nm": "Somewhere"})
	w.record("trader_at", [hale.id], {"place": "brackenford", "home": "Somewhere"})
	w.entities[w.homestead].ai["news_seen"] = w.time - 60
	News.hour(w, defs)
	if not _knows_kind(_who(w, "Orrin"), "far_hard") or not _knows_kind(_who(w, "Bree"), "far_hard"):
		return "everyone at the stop hears it"
	return "" if hale.ai.news.any(func(x): return x.k == "prices" and x.p == "brackenford") else "and the trader learns its prices"


func a_standing_condition_is_one_piece_kept_current() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var pc = w.pc_entity()
	for d in 4:
		News.learn(w, orrin, {"k": "store_empty", "p": "brackenford", "t": w.time + d * Clock.DAY})
	var n: int = orrin.ai.news.filter(func(x): return x.k == "store_empty").size()
	if n != 1:
		return "one empty-store piece, kept current: %d" % n
	if int(orrin.ai.news.filter(func(x): return x.k == "store_empty")[0].t) != w.time + 3 * Clock.DAY:
		return "the latest reading"
	w.time += 3 * Clock.DAY
	News.tell(w, defs, orrin, pc, 5)
	News.learn(w, orrin, {"k": "store_empty", "p": "brackenford", "t": w.time + Clock.HOUR})
	News.tell(w, defs, orrin, pc, 5)
	return "" if _heard(w).filter(func(e): return e.data.k == "store_empty").size() == 1 else "news only the first time"


func someone_beside_you_mentions_something_once_a_day() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var pc = w.pc_entity()
	hale.pos = pc.pos + Vector2i(1, 0)
	hale.tier = 1
	hale.action = null
	for i in 3:
		News.learn(w, hale, {"k": "joined", "p": "eastmere", "t": w.time - i * Clock.HOUR, "a": 900 + i, "nm": "Someone %d" % i})
	_season(w, 0, 2, 11)
	News.hour(w, defs)
	var n := _heard(w).size()
	if n != 1:
		return "one mentioned: %d" % n
	w.time += Clock.HOUR
	News.hour(w, defs)
	if _heard_news(w).size() != 1:
		return "once a day each"
	var by := {}
	for ev in _heard(w):   # (each of them, where a village is counted too)
		by[int(ev.who[1])] = int(by.get(int(ev.who[1]), 0)) + 1
	return "" if by.values().all(func(c): return int(c) == 1) else "somebody spoke up twice in a day: %s" % [by]


func three_said_aloud_a_day() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var pc = w.pc_entity()
	for i in 5:
		News.learn(w, hale, {"k": "raided", "p": "homestead", "t": w.time - i * 60, "a": 800 + i, "n": 1, "nm": "x%d" % i})
	News.tell(w, defs, hale, pc, 5)
	var loud: int = _heard(w).filter(func(e): return bool(e.data.loud)).size()
	if loud != News.TOASTS_A_DAY:
		return "%d aloud, not %d" % [loud, News.TOASTS_A_DAY]
	var n := News.unread(w, pc).size()
	if n != 5 - News.TOASTS_A_DAY:
		return "the rest wait in the sheet: %d" % n
	# 1.5 (news_count): prices, what the player saw, and what is forgotten are not in the number
	News.learn(w, pc, {"k": "raided", "p": "homestead", "t": w.time, "a": 900, "n": 1, "nm": "seen"})
	News.learn(w, hale, News.prices_of(w, defs, "brackenford"))
	News.tell(w, defs, hale, pc, 9)
	var now := News.unread(w, pc).filter(func(it): return String(it.k) != "way").size()   # (1.6: Hale, out of other news, says where a village is: told, so it counts)
	if now != n or News.unread_prices(w, pc).is_empty():
		return "prices, or what they saw, counted: %d, not %d (prices %d)" % [now, n, News.unread_prices(w, pc).size()]
	pc.ai["news"] = pc.ai.news.filter(func(it): return not String(it.k) in ["raided", "way"])
	return "" if News.unread(w, pc).is_empty() else "forgotten pieces still count"


func old_news_ages_out_and_a_skip_says_nothing() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	News.learn(w, hale, {"k": "wolves", "p": "hermitage", "t": w.time, "s": "wolf", "n": 2, "x": 78, "y": 72})
	w.time += (int(News.KEEP_DAYS.wolves) + 1) * Clock.DAY
	if not News.carried(w, hale).is_empty():
		return "a stale piece isn't told"
	if News.learn(w, _who(w, "Tamsin"), {"k": "wolves", "p": "hermitage", "t": w.time - 30 * Clock.DAY}):
		return "nor learned"
	w.skipping = true
	_who(w, "Bree").alive = false
	w.record("died", [_who(w, "Bree").id], {"cause": "food", "stage": ""}, true)
	News.hour(w, defs)
	w.skipping = false
	return "" if not _knows_kind(_who(w, "Orrin"), "died") else "a skip carries no news"


func news_survives_a_save() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	News.day(w, defs)
	News.learn(w, hale, {"k": "band", "p": "hermitage", "t": w.time, "n": 4, "nm": "the Hungry", "x": 70, "y": 90})
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var h2 = null
	for id in r.world.entity_ids():
		if r.world.entities[id].name == "Hale":
			h2 = r.world.entities[id]
	if JSON.stringify(h2.ai.news) != JSON.stringify(hale.ai.news):
		return "exact across a save:\n%s\n%s" % [JSON.stringify(hale.ai.news), JSON.stringify(h2.ai.news)]
	var p := Invariants.check(r.world, defs)
	return "" if p.is_empty() else "%s" % [p]


func every_kind_has_words() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var samples := [
		{"k": "died", "p": "brackenford", "nm": "Bree", "s": "old_age"}, {"k": "fell_ill", "p": "eastmere", "nm": "Wynn", "s": defs.ids("diseases")[0]},
		{"k": "raided", "p": "brackenford", "n": 3}, {"k": "band", "p": "hermitage", "n": 4, "x": 70, "y": 90},
		{"k": "far_band", "nm": "Somewhere", "n": 4, "s": "east"}, {"k": "wolves", "p": "hermitage", "s": "wolf", "n": 3, "x": 78, "y": 72},
		{"k": "livestock_killed", "p": "brackenford", "s": "goat"}, {"k": "crop_failed", "p": "homestead", "s": defs.ids("crops")[0], "nm": "frost"},
		{"k": "born", "p": "brackenford", "nm": "Orrin and Bree", "s": "Kit"}, {"k": "joined", "p": "eastmere", "nm": "Lark", "s": "Somewhere"},
		{"k": "store_empty", "p": "brackenford"}, {"k": "trader", "s": "Somewhere"},
		{"k": "far_hard", "nm": "Somewhere", "s": "drought", "gate": "east"}, {"k": "far_empty", "nm": "Somewhere", "s": "east"},
		{"k": "far_abandoned", "nm": "Somewhere", "s": "east"}, {"k": "prices", "p": "brackenford", "w": {"hide": 40}, "f": 25}]
	for it in samples:
		it["t"] = w.time
		var s := NewsText.words(w, defs, it, pc)
		if s == "" or s.begins_with("Word of") or "%" in s:
			return "%s: %s" % [it.k, s]
		var line := EventText.sentence({"kind": "heard", "who": [pc.id, _who(w, "Hale").id], "data": it, "t": w.time}, w, defs)
		if not line.begins_with("Hale: "):
			return "a heard line names the teller: %s" % line
	return ""


func an_hour_of_news_is_cheap() -> String:
	var w := _world()
	News.day(w, defs)
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person":
			for i in News.MAX_CARRIED:
				News.learn(w, e, {"k": "joined", "p": "eastmere", "t": w.time - i * 60, "a": 1000 + i, "nm": "n%d" % i})
	_season(w, 0, 2, News.EVENING_HOUR)
	load("res://sim/systems/explore.gd").grid(w, defs)   # (1.6: the land seen is unpacked once, by the first step taken; telling the player where villages are reads it)
	var t0 := Time.get_ticks_usec()
	News.hour(w, defs)
	var us := Time.get_ticks_usec() - t0
	print("  an evening's news with full heads: %d us" % us)
	return "" if us < 25000 else "an evening's sharing took %d us" % us
