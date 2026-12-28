extends SceneTree
## 1.3 (social_information; the designer: "Make ask what's new more effective with higher social level
## and less effective with lower. If we can make similar adjustments to other information gathering
## stuff - finding teachers, news, rumours (maybe high social skill can filter out false rumours and
## you get a toast saying so?) that would be cool, at the moment social is a pretty boring skill"; and
## "add an in-game help dream for social"). Every effect is a smooth function of Social.knack (the
## effective Social level over Social.KNACK_FULL), for anyone.
## - a_stranger_tells_more_with_social: Ask what's new of a stranger tells one thing at Social 0, more
##   at Social 10, everything at the top (News.stranger_tells).
## - a_friend_opens_up_sooner_with_social: someone at regard 20 tells all of it only to a good talker
##   (News.tell_all_at: 30 at Social 0, 10 at the top).
## - chats_draw_out_more_with_social: a chat brings the hearer 2 pieces at Social 0, 4 at the top
##   (News.chat_tells), and someone standing by mentions something twice a day to a good talker, once
##   to a poor one (News.mention_rest).
## - seekers_hear_of_teachers_and_are_taken_on: a home-folk regard of 6 for a teacher is word of them
##   for a seeker of good Social, not a poor one (Seek.acquainted_at); an NPC seeker at regard 24 is
##   taught at once with a good Social, after days of warming with a poor one (Seek.teach_at); a
##   teacher's yes to the player is likelier (Requests.teach_chance).
## - false_tales_seen_through_by_social: a false tale is seen through as told by about
##   Tales.SEE_THROUGH_BEST at the top, never at Social 0, and a true one never; seen through, it isn't
##   in their news, noted, or marked, the player is told once (tale_seen_through, its words), and a
##   villager doesn't carry it either.
## - the_social_dream_comes_the_morning_after: asking what's new, or seeing through a tale, meets the
##   Social help dream (HelpDreams "social"), with its page.
## tests/test_social130.py runs it.
##   godot --headless --path game --script res://tools/check_social130.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const News := preload("res://sim/systems/news.gd")
const Tales := preload("res://sim/systems/tales.gd")
const Seek := preload("res://sim/systems/seek.gd")
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Places := preload("res://sim/systems/places.gd")
const HelpDreams := preload("res://sim/systems/help_dreams.gd")
const EventText := preload("res://view/event_text.gd")
const BetweenScreens := preload("res://view/between_screens.gd")
const Duel := preload("res://tools/duel_lib.gd")
const Args := preload("res://tools/args.gd")

const TOP := 30.0   # a Social level whose knack is the best (effective level past Social.KNACK_FULL)

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["a_stranger_tells_more_with_social", "a_friend_opens_up_sooner_with_social",
			"chats_draw_out_more_with_social", "seekers_hear_of_teachers_and_are_taken_on",
			"false_tales_seen_through_by_social", "the_social_dream_comes_the_morning_after"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-06-01T00:00:00Z")
	w._defs = defs
	return w


## Someone of the player's home (a housemate), else anyone else.
func _mate(w: World):
	var pc = w.pc_entity()
	for o in Places.members(w, Places.home_id(w, pc)):
		if o.id != pc.id:
			return o
	return w.living_people().filter(func(o): return o.id != pc.id)[0]


## Someone of another village than the player's.
func _stranger(w: World):
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	for o in w.living_people():
		if o.id != pc.id and o.kind == "person" and Places.home_id(w, o) != home and Places.home_id(w, o) != "" and not o.ai.has("trader"):
			return o
	return null


## `e` carries `n` fresh pieces nobody else has (joined news, "a" from 900): the freshest first.
func _give(w: World, e, n: int) -> void:
	var p := String(w.map.places[0].id)
	for i in n:
		News.learn(w, e, {"k": "joined", "p": p, "t": w.time - i * 60, "a": 900 + i, "nm": "Someone %d" % i})


func _ours(e) -> int:
	return e.ai.get("news", []).filter(func(x): return String(x.k) == "joined" and int(x.get("a", -1)) >= 900).size()


## Asked of `target` at regard `regard`, the pieces the player of Social `lv` hears (of 12 they carry).
func _asked(lv: float, regard: float) -> int:
	var w := _world()
	var pc = w.pc_entity()
	var t = _stranger(w)
	pc.skills["social"] = lv
	_give(w, t, 12)
	w.opinions[Vector2i(t.id, pc.id)] = regard
	News.ask(w, defs, pc, t)
	return _ours(pc)


func a_stranger_tells_more_with_social() -> String:
	var low := _asked(0.0, 5.0)
	var mid := _asked(10.0, 5.0)
	var top := _asked(TOP, 5.0)
	print("  a stranger tells, of twelve: %d at Social 0, %d at 10, %d at %d" % [low, mid, top, int(TOP)])
	if low != 1:
		return "at Social 0 a stranger tells one thing: %d" % low
	if mid <= low or mid >= top:
		return "at Social 10 a stranger tells more than at 0 and less than at the top: %d" % mid
	if top != 12:
		return "at the top a stranger tells all of it: %d" % top
	return ""


func a_friend_opens_up_sooner_with_social() -> String:
	var low := _asked(0.0, 20.0)
	var top := _asked(TOP, 20.0)
	var low_friend := _asked(0.0, 30.0)
	print("  at regard 20: %d at Social 0, %d at the top; at regard 30 and Social 0: %d" % [low, top, low_friend])
	if low != 1:
		return "regard 20 isn't enough at Social 0: %d told" % low
	if top != 12:
		return "regard 20 is enough at the top: %d told" % top
	if low_friend != 12:
		return "regard 30 is enough at any Social: %d told" % low_friend
	var w := _world()
	var pc = w.pc_entity()
	var t = _stranger(w)
	w.opinions[Vector2i(t.id, pc.id)] = 12.0
	pc.skills["social"] = 0.0
	var shut := News.opens_up(w, defs, t, pc)
	pc.skills["social"] = TOP
	if shut or not News.opens_up(w, defs, t, pc):
		return "the Talk sheet's count (News.opens_up) doesn't follow Social"
	return ""


## A chat with a housemate who carries 10 pieces: what the player of Social `lv` hears.
func _chatted(lv: float) -> int:
	var w := _world()
	var pc = w.pc_entity()
	var m = _mate(w)
	pc.skills["social"] = lv
	_give(w, m, 10)
	News.chatted(w, defs, pc, m, 1.0)
	return _ours(pc)


## Someone stands by the player with five pieces; after `hours`, a second look: what the player of Social `lv` has heard.
func _mentioned(lv: float, hours: int) -> int:
	var w := _world()
	var pc = w.pc_entity()
	var m = _mate(w)
	pc.skills["social"] = lv
	var at := Duel.wild_tile(w, pc.pos, 14, 5)
	pc.pos = at
	pc.action = null
	m.pos = at + Vector2i(1, 0)
	m.action = null
	m.tier = 1
	w.opinions[Vector2i(m.id, pc.id)] = 10.0
	_give(w, m, 5)
	News._mention(w, defs)
	w.time += hours * Clock.HOUR
	News._mention(w, defs)
	return _ours(pc)


func chats_draw_out_more_with_social() -> String:
	var low := _chatted(0.0)
	var top := _chatted(TOP)
	print("  a chat brings %d at Social 0, %d at the top" % [low, top])
	if low != News.CHAT_TELLS or top != News.CHAT_TELLS_BEST:
		return "a chat brings %d and %d, not %d and %d" % [low, top, News.CHAT_TELLS, News.CHAT_TELLS_BEST]
	var ml := _mentioned(0.0, 13)
	var mt := _mentioned(TOP, 13)
	print("  mentioned over 13 hours: %d at Social 0, %d at the top" % [ml, mt])
	if ml != 1 or mt != 2:
		return "someone standing by mentions %d at Social 0 and %d at the top over 13 hours, not 1 and 2" % [ml, mt]
	return ""


func seekers_hear_of_teachers_and_are_taken_on() -> String:
	# hearing of a teacher: someone at home thinks 6 of every teacher of a skill the player could seek
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var m = _mate(w)
	pc.skills["social"] = 0.0
	var row := {}
	for r in Seek.targets(w, defs, pc):
		if int(r.get("hd", 0)) == 0:
			row = r
			break
	if row.is_empty():
		return "no skill to seek that nobody at home has heard of a teacher of"
	var sk := String(row.to)
	for t in Seek.teachers(w, defs, sk, home):
		w.opinions[Vector2i(m.id, t.id)] = 6.0
	var low := Seek.target_for(w, defs, pc, sk)
	pc.skills["social"] = TOP
	var top := Seek.target_for(w, defs, pc, sk)
	print("  seeking %s: heard of a teacher %d at Social 0, %d at the top (%s)" % [sk, int(low.get("hd", 0)), int(top.get("hd", 0)), String(top.get("nm", ""))])
	if int(low.get("hd", 0)) != 0 or int(top.get("hd", 0)) != 1:
		return "a regard of 6 at home is word of a teacher of %s only at a good Social: %s, %s" % [sk, low, top]
	# taken on: an NPC seeker the teacher thinks 24 of
	var l = _stranger(w)
	var lrow := {}
	l.skills["social"] = 0.0
	for r in Seek.targets(w, defs, l):
		lrow = r
		break
	if lrow.is_empty():
		return "no skill for a villager to seek"
	var lsk := String(lrow.to)
	for t in Seek.teachers(w, defs, lsk, Places.home_id(w, l)):
		w.opinions[Vector2i(t.id, l.id)] = 24.0
	var r0 := Seek.reckon(w, defs, l, lsk, 0)
	l.skills["social"] = TOP
	var r1 := Seek.reckon(w, defs, l, lsk, 0)
	print("  %s seeking %s: %d days at Social 0, %d at the top (road %d)" % [l.name, lsk, int(r0.get("days", 0)), int(r1.get("days", 0)), int(r1.get("road", 0))])
	if not r0.has("road") or not r1.has("road"):
		return "the reckoning found no teacher: %s, %s" % [r0, r1]
	if int(r0.days) - int(r0.road) <= int(r1.days) - int(r1.road):
		return "a good Social is taken on sooner: %s against %s" % [r1, r0]
	# the player's ask to be taught
	var t0 = Seek.teachers(w, defs, sk, home)[0]
	w.opinions[Vector2i(t0.id, pc.id)] = 20.0
	pc.skills["social"] = 0.0
	var c0 := Requests.teach_chance(w, defs, t0, pc)
	pc.skills["social"] = TOP
	var c1 := Requests.teach_chance(w, defs, t0, pc)
	print("  a teacher at regard 20 says yes: %d%% at Social 0, %d%% at the top" % [roundi(c0 * 100.0), roundi(c1 * 100.0)])
	if not is_equal_approx(c0, Social.honour_chance(w, t0.id, pc.id)) or c1 <= c0 + 0.2:
		return "a teacher's yes: %.2f at Social 0, %.2f at the top" % [c0, c1]
	return ""


## `n` false site tales (spots apart), told to `e` by `by`; and the count of them `e` took in.
func _tell_tales(w: World, e, by: int, n: int, false_one := true, from := 0) -> int:
	var c: Vector2i = e.pos
	var took := 0
	for i in n:
		var at := Vector2i(clampi(c.x - 40 + (i + from) * 3, 0, w.map.width - 1), clampi(c.y - 50, 0, w.map.height - 1))
		var it := {"k": "site", "p": News._nearest_place(w, at), "t": w.time, "s": "hunters_lodge", "x": at.x, "y": at.y}
		if false_one:
			it["f"] = 1
		if News.learn(w, e, it, by):
			took += 1
	return took


func false_tales_seen_through_by_social() -> String:
	var n := 20   # (within MAX_CARRIED, so none is crowded out of a head)
	# Social 0: never
	var w := _world()
	var pc = w.pc_entity()
	var m = _mate(w)
	pc.skills["social"] = 0.0
	pc.ai["news"] = []
	var took := _tell_tales(w, pc, m.id, n)
	if took != n or w.events.any(func(ev): return ev.kind == "tale_seen_through"):
		return "at Social 0 every false tale is taken in: %d of %d" % [took, n]
	# the top: about SEE_THROUGH_BEST of them
	w = _world()
	pc = w.pc_entity()
	m = _mate(w)
	pc.skills["social"] = TOP
	pc.ai["news"] = []
	took = _tell_tales(w, pc, m.id, n)
	var seen := w.events.filter(func(ev): return ev.kind == "tale_seen_through")
	print("  at the top, %d of %d false tales seen through (best %d%%)" % [seen.size(), n, roundi(Tales.SEE_THROUGH_BEST * 100.0)])
	if seen.size() + took != n or seen.size() < roundi(n * (Tales.SEE_THROUGH_BEST - 0.3)) or seen.size() > roundi(n * (Tales.SEE_THROUGH_BEST + 0.3)):
		return "at the top, about %d%% seen through: %d of %d (took in %d)" % [roundi(Tales.SEE_THROUGH_BEST * 100.0), seen.size(), n, took]
	Tales.note(w, defs, pc)
	var noted := Tales.unseen(w)
	for ev in seen:
		if int(ev.who[0]) != pc.id or ev.who.size() < 2 or int(ev.who[1]) != m.id:
			return "the event names the hearer and the teller: %s" % [ev]
		var x := int(ev.data.x)
		var y := int(ev.data.y)
		if pc.ai.news.any(func(it): return String(it.k) == "site" and int(it.get("x", -1)) == x and int(it.get("y", -1)) == y):
			return "a tale seen through is in the player's news"
		if noted.any(func(r): return int(r[0]) == x and int(r[1]) == y):
			return "a tale seen through is noted (and marked on the map)"
	if noted.size() != took:
		return "the tales taken in are noted: %d of %d" % [noted.size(), took]
	var words := EventText.told(seen[0], w, defs)
	print("  (\"%s\")" % words)
	if not words.contains("doesn't ring true") or not words.contains(m.name) or not words.contains("hunters' lodge") or words.length() > 110:
		return "the toast's words: \"%s\"" % words
	# told again, by anyone: not taken in, and not toasted again
	var before := seen.size()
	_tell_tales(w, pc, m.id, n)
	if w.events.filter(func(ev): return ev.kind == "tale_seen_through").size() != before:
		return "a tale retold was seen through (and toasted) again"
	if pc.ai.news.filter(func(it): return String(it.k) == "site" and int(it.get("f", 0)) == 1).size() != took:
		return "retold, a tale seen through came back into the news"
	# a true tale is never seen through
	pc.ai["news"] = []
	var trues := _tell_tales(w, pc, m.id, n, false, 100)
	if trues != n or w.events.filter(func(ev): return ev.kind == "tale_seen_through").size() != before:
		return "a true tale was seen through: took in %d of %d" % [trues, n]
	# a villager too: seen through, not carried, and no toast
	w = _world()
	var o = _stranger(w)
	o.skills["social"] = TOP
	o.ai["news"] = []
	took = _tell_tales(w, o, -1, n)
	if took >= n or took <= 0 or w.events.any(func(ev): return ev.kind == "tale_seen_through"):
		return "a villager good with people sees through some, without a toast: took in %d of %d" % [took, n]
	# the same tale, the same hearer: the same answer (a hash, not world.rng)
	var w2 := _world()
	var o2 = w2.entities[o.id]
	o2.skills["social"] = TOP
	o2.ai["news"] = []
	var rng0: int = w2.rng.state
	if _tell_tales(w2, o2, -1, n) != took or w2.rng.state != rng0:
		return "seeing through isn't the same each time, or draws on world.rng"
	return ""


func the_social_dream_comes_the_morning_after() -> String:
	if not "social" in HelpDreams.TOPICS or not BetweenScreens.HELP.has("social"):
		return "no Social help dream, or no page for it"
	for how in ["asked", "seen"]:
		var w := _world()
		var pc = w.pc_entity()
		w.entities[w.homestead].ai["almanac"] = {}
		w.events.clear()
		w.time += 3 * Clock.DAY
		if HelpDreams.due(w, defs) != "":
			return "(a fresh world dreams of %s)" % HelpDreams.due(w, defs)
		if how == "asked":
			News.ask(w, defs, pc, _mate(w))
		else:
			pc.skills["social"] = TOP
			_tell_tales(w, pc, _mate(w).id, 10)
			if not w.events.any(func(ev): return ev.kind == "tale_seen_through"):
				return "no tale seen through in ten at the top"
		w.time += 8 * Clock.HOUR
		var due := HelpDreams.due(w, defs)
		print("  %s: the morning's dream is %s" % [how, due])
		if due != "social":
			return "after %s, the Social dream is due: %s" % ["asking what's new" if how == "asked" else "seeing through a tale", due]
	return ""
