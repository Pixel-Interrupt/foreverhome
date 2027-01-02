extends RefCounted
## Asking someone for something (design 4.6: requests). Whether they agree depends on
## their opinion of the one asking (Social.honour_chance). Agreeing to help or teach is a
## promise (ai.commit): kept, it warms both sides; broken (a mental break), it's a broken
## obligation. Work comes from someone who offers it (offers_work): asking forms an
## Employer bond and sets a task; handing over the work is when the wage is (or isn't) paid.
##
## Each answer is recorded as a "reply" event with the words, for the screen.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Dark := preload("res://sim/systems/dark.gd")     # slice 6: the dark art is taught only to someone the teacher trusts
const Trade := preload("res://sim/systems/trade.gd")
const Livestock := preload("res://sim/systems/livestock.gd")   # slice 5: buying an animal from someone whose place keeps them
const Groups := preload("res://sim/systems/groups.gd")   # slice 6: "join us" (a band in to settle)

const PROMISE_HOURS := 4.0
## 1.0 (designer: "Halve lesson length, the minigames get boring when I have to do like ten in a
## row"): a lesson the player or a villager is given (a skill, a spell, a plan, a writing) runs half
## its promised hours, and each hour of it (stood by, practised, or a round of the practice game)
## teaches twice as much: the same lesson in half the time and half the games.
const LESSON_PACE := 2.0

## A lesson of `hours` as promised, in game seconds (halved by LESSON_PACE).
static func lesson_seconds(hours: float) -> int:
	return int(hours / LESSON_PACE * Clock.HOUR)
## Someone thinking this much of you will consider being friends (slice 4: friendships
## can form, so the hermit's spells can be reached).
const FRIEND_OPINION := 30.0
const MOVE_IN_OPINION := 50.0            # someone thinking this much of you will consider coming to live at your home
const MOVE_IN_REST := 3 * Clock.DAY      # after a "not yet"
const BEFRIEND_REST := 2 * Clock.DAY     # after a "not sure", they won't be asked again for this long
const BEFRIEND_DECLINED := 4.0           # and think this much less of the asker


## Why `target` wouldn't hear being asked to come and live at `asker`'s home ("" if they
## would: it is then down to a roll on their regard, as every promise is).
## 0.56 (systems/settling.gd): the regard it takes grows with how far from home they'd be (a
## trader or someone of a distant village doesn't know these parts), and a trader can be asked.
static func move_in_refusal(world, defs, asker, target) -> String:
	var Settling = Lazy.l("res://sim/systems/settling.gd")
	var regard := Social.opinion(world, target.id, asker.id)
	var to := Places.home_id(world, asker)
	var needs: float = Settling.regard_needed(world, defs, target, to)
	if regard < needs:
		var far: String = Settling.far_words(world, defs, target, to)
		if far != "":
			return "%s would need to think more of you (regard %d, needs %d: %s)." % [target.name, roundi(regard), roundi(needs), far]
		return "%s would need to think more of you (regard %d, needs %d). A friend is at 30: this is more." % [target.name, roundi(regard), roundi(needs)]
	if world.time - int(target.ai.get("asked_move", {}).get(str(asker.id), -MOVE_IN_REST)) < MOVE_IN_REST:
		return "%s has said not yet. Ask again in a few days." % target.name
	if Places.free_bed(world, defs, Places.home_area(world, asker)).x < 0:
		return "There's no bed free at home: build a hut first."
	return ""


const PARTNER_REST := 5 * 86400
const ASK_FOOD_REST := 86400       # one ask a day of the same person
const ASK_FOOD_COST := 2.0         # what a refused (or a stranger's) asking costs in their regard

static func merge_stamp(d: Dictionary, id: int, t: int) -> Dictionary:
	d[str(id)] = t
	return d


## Why `target` wouldn't feed `asker` now ("" if they might): not hungry, asked today, or
## nothing to spare (their pack, and their home's store if standing at home).
static func food_refusal(world, defs, asker, target) -> String:
	if float(asker.needs.get("food", 100.0)) >= 70.0:
		return "You aren't hungry."
	if world.time - int(target.ai.get("asked_food", {}).get(str(asker.id), -ASK_FOOD_REST)) < ASK_FOOD_REST:
		return "%s has given what they'll give today." % target.name
	if _spare_food(world, defs, target).is_empty():
		return "%s has nothing to spare." % target.name
	return ""


## What `giver` could spare: food beyond a day's worth for each of their household, from
## their pack and (at home) their store: [[stacks, item], ...] best keeping first.
static func _spare_food(world, defs, giver) -> Array:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var Raids_ = Lazy.l("res://sim/systems/raids.gd")
	var sources := [giver.inventory]
	var home := Places.home_id(world, giver)
	if home != "" and giver.pos != null and Places.area(world, home).has_point(giver.pos):
		for st in Places.stores(world, defs, Places.home_area(world, giver)):   # 0.38: every store at home
			sources.append(st.storage)
	var heads: int = maxi(1, Raids_.members(world, home).size()) if home != "" else 1
	var keep: float = Raids_.per_day_food(defs) * heads
	var have := 0.0
	for src in sources:
		have += AI.food_in(defs, src)
	if have <= keep:
		return []
	var out := []
	for src in sources:
		for s in src:
			if float(defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				out.append([src, s.item])
	return out


## A day's food at most, half of what they could spare: {item: qty}.
static func _give_food(world, defs, giver, to) -> Dictionary:
	var Raids_ = Lazy.l("res://sim/systems/raids.gd")
	var want: float = Raids_.per_day_food(defs)
	var gave := {}
	for pair in _spare_food(world, defs, giver):
		if want <= 0.0:
			break
		var nut: float = float(defs.get_def("items", pair[1]).properties.nutrition)
		var have: int = Inventory.count(pair[0], pair[1])
		var n: int = mini(maxi(1, have / 2), int(ceil(want / nut)))
		var got := Inventory.move(pair[0], to.inventory, pair[1], n)
		gave[pair[1]] = int(gave.get(pair[1], 0)) + int(got.qty)
		want -= got.qty * nut
	return gave

## Why `target` wouldn't be `asker`'s partner now ("" if they might): regard, someone else,
## or asked too lately. Age doesn't bar it; children come only to those of an age.
## 0.85 (the designer: "the player is free; no jealousy"): the player may have more than one
## partner, and asks whoever they like; someone who already has one says yes only with an open
## heart (Fellowship.may_take_another: very rare, by nature).
static func partner_refusal(world, defs, asker, target) -> String:
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	world._defs = defs
	var regard := Social.opinion(world, target.id, asker.id)
	var away = Lazy.l("res://sim/systems/settling.gd").partner_away(world, asker)   # 0.56: gone home beyond the map, still yours
	if away != null and not Fellowship.may_take_another(world, defs, asker):
		return "You are still %s's partner, though %s is away in %s. (Let it go from your Character sheet, or wait: it fades after a long time apart.)" % [away.name, away.name, String(away.ai.left.get("home", "far away"))]
	var taken: bool = Fellowship.partner_count(world, target) > 0 and not Fellowship.may_take_another(world, defs, target)
	if taken and Lazy.l("res://sim/systems/settling.gd").partner_away(world, target) != null:
		return "%s already has a partner, away beyond the map." % target.name
	if regard < Fellowship.PARTNER_AT:
		return "%s would need to think the world of you (regard %d, needs %d)." % [target.name, roundi(regard), int(Fellowship.PARTNER_AT)]
	if taken:
		return "%s already has a partner." % target.name
	if Fellowship.partner_of(world, asker) != null and not Fellowship.may_take_another(world, defs, asker):
		return "You already have a partner."
	if world.time - int(target.ai.get("asked_partner", {}).get(str(asker.id), -PARTNER_REST)) < PARTNER_REST:
		return "%s has said not yet. Ask again in a few days." % target.name
	return ""


## What `asker` could ask of `target` right now: [[request, label, why_not], ...].
static func options(world, defs, asker, target) -> Array:
	var out := []
	var free: String = _availability(asker, target)
	if free == "":
		free = Lazy.l("res://sim/systems/repute.gd").shun_words(world, defs, target, asker)   # 0.59: a stranger who has heard ill of you
	out.append(["chat", chat_label(world, asker, target), free if free != "" else Social.tired_words(world, asker, target)])   # 0.99: chats wear thin (Social.chatted)
	# 0.43 (playtest: "I want to be able to ask THEM to help"): "Help me with" whatever the asker
	# is at (a building plan, a gathering), second in the list; a friend or a housemate.
	var hj := help_job(world, defs, asker, target)
	if String(hj.get("kind", "")) == "band":   # 0.72.1: leading a band, the help asked is joining it (Sally.take_on)
		var bwhy: String = help_refusal(world, defs, asker, target, hj)
		var waking: bool = bwhy == "" and target.alive and target.action != null and target.action.type == "sleep"
		out.append(["help", "Help me: wake and join my band" if waking else "Help me: join my band",
				bwhy if bwhy != "" or waking or free == "" else free])
	else:
		out.append(["help", ("Help me with %s" % String(hj.what)) if not hj.is_empty() else "Help me with what I'm doing", free if free != "" else help_refusal(world, defs, asker, target, hj)])
	var may_teach: bool = _has_request(world, defs, target, asker, "teach_skill")
	# 0.40 (playtest: "make sure 'ask orrin to teach me smithing' button continues to be available
	# if I don't yet know smithing"): a skill that must be taught, which they know and you
	# don't, always has its row, with the hours so far and why not if not now.
	for sk in defs.listed("skills"):
		if not _can_teach(defs, target, asker, sk):
			continue
		var sd: Dictionary = defs.get_def("skills", sk)
		var gated: bool = bool(sd.get("taught_gated", false))
		if not may_teach and not gated:
			continue
		var so_far := ""
		if gated and float(asker.learning.get(sk, 0.0)) > 0.0:
			so_far = " (%d of %d hours)" % [mini(roundi(float(asker.learning[sk])), int(sd.teaching_hours_to_unlock) - 1), int(sd.teaching_hours_to_unlock)]
		var why: String = free
		var c = target.ai.get("commit")
		if why == "" and c != null and String(c.get("kind", "")) == "teach" and int(c.get("for", -1)) == asker.id and String(c.get("skill", "")) == sk and not lesson_over(world, c):
			why = "%s is teaching you now: stay beside them." % target.name
		elif why == "" and not may_teach:
			why = "%s teaches friends (regard %d; a friend at %d)." % [target.name, roundi(Social.opinion(world, target.id, asker.id)), int(FRIEND_OPINION)]
		out.append(["teach:" + sk, "Ask to be taught %s%s" % [String(sd.label).to_lower(), so_far], why])
	# 1.0 (systems/surplus.gd; parity with a household past enough): a lesson paid for, from anyone
	# who could teach it and doesn't think ill of you, friend or not
	if asker.id == world.pc and target.id != asker.id:
		var Surplus = Lazy.l("res://sim/systems/surplus.gd")
		for sk in Surplus.paid_skills(defs, target, asker):
			out.append(["pay_teach:" + sk, "Pay for a lesson in %s" % String(defs.get_def("skills", sk).label).to_lower(), free if free != "" else Surplus.pay_refusal(world, defs, asker, target, sk)])
	if may_teach:
		# Magic (slice 4): a friend's spells, each its own lesson once the skill is unlocked.
		for sp in Magic.teachable(defs, target, asker):
			var sd: Dictionary = defs.get_def("spells", sp)
			var why: String = free if free != "" else Magic.can_learn(defs, asker, sp)
			if why == "" and Dark.is_art(defs, sp) and Social.opinion(world, target.id, asker.id) < Dark.TEACH_OPINION:
				why = "%s doesn't trust you with that yet." % target.name  # dark magic (slice 6)
			out.append(["teach_spell:" + sp, "Ask to learn %s (%s)" % [sd.label.to_lower(), Magic.learn_words(defs, sp)], why])
		# 0.35: the building plans they know and you don't, each a lesson (systems/plans.gd).
		var Plans = Lazy.l("res://sim/systems/plans.gd")
		for t in Plans.teachable(target, asker):
			out.append(["teach_plan:" + t, "Ask how a %s is built" % String(defs.get_def("structures", t).label).to_lower(), free])
		# 0.68: the recipes they know and you don't, each a lesson (systems/knowledge.gd); a friend
		# teaches in person for nothing, as a skill or a plan
		var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
		for k in Knowledge.teachable(defs, target, asker):
			if String(k).begins_with(Knowledge.PROCESS):
				out.append(["teach_recipe:" + Knowledge.id_of(k), "Ask how to make %s" % Knowledge.thing_words(defs, k), free])
	if defs.has("bonds", "friend") and Social.bonds_between(world, target.id, asker.id, "friend").is_empty():
		var warm: bool = Social.opinion(world, target.id, asker.id) >= FRIEND_OPINION
		var rested: bool = world.time - int(target.ai.get("asked_friend", {}).get(str(asker.id), -BEFRIEND_REST)) >= BEFRIEND_REST
		out.append(["befriend", befriend_label(world, asker, target), free if free != "" else ("%s has given their answer for now. Ask again in a day or two." % target.name) if not rested else ("" if warm else "%s doesn't know you well enough yet (regard %d, needs %d). Chat, do them a kindness, or give something you made." % [target.name, roundi(Social.opinion(world, target.id, asker.id)), int(FRIEND_OPINION)])])
	# 0.31 (design 4.3: early food from begging): anyone going hungry can ask for something to
	# eat; whether they get it is the other's regard and what they can spare.
	if asker.id == world.pc and target.id != asker.id and float(asker.needs.get("food", 100.0)) < 70.0:   # (only offered when hungry)
		out.append(["ask_food", "Ask %s for something to eat" % target.name, free if free != "" else food_refusal(world, defs, asker, target)])
	# 0.31 (design 4.11: the player can have children): a friend can be asked to be partners;
	# the row says what's missing, as befriending does.
	if defs.has("bonds", "partner") and not Social.bonds_between(world, target.id, asker.id, "friend").is_empty() \
			and Social.bonds_between(world, target.id, asker.id, "partner").is_empty():
		out.append(["partner", "Ask %s to be partners" % target.name, free if free != "" else partner_refusal(world, defs, asker, target)])
	if target.skills.get("medicine", 0.0) >= 1.0 and (not asker.injuries.is_empty() or not asker.conditions.is_empty()):
		var fresh: Array = Injuries.treatable_by(world, defs, target, asker) + Disease.treatable_by(world, defs, target, asker)
		out.append(["treat", "Ask for treatment", free if free != "" else ("" if not fresh.is_empty() else ("Too late to treat: it has set." if Injuries.treatable(world, defs, asker).is_empty() and Disease.treatable(world, defs, asker).is_empty() else Disease.past_skill(target, (Injuries.treatable(world, defs, asker).map(func(j): return defs.get_def("injuries", j.id)) + Disease.treatable(world, defs, asker).map(func(c): return defs.get_def("diseases", c.id))))))])
	# magic2: a knitter can cure an injury that has set, and bears it a while for you.
	if Magic.spell_with(defs, target, "knit") != "" and not Injuries.set_in(world, defs, asker).is_empty():
		var hurt: String = String(defs.get_def("injuries", String(Injuries.set_in(world, defs, asker)[0].id)).label).to_lower()
		out.append(["knit", "Ask %s to knit your %s (%s bears it %s days)" % [target.name, hurt, target.name, Magic._num(float(defs.get_def("spells", Magic.spell_with(defs, target, "knit")).effect.days))],
				free if free != "" else Magic.knit_refusal(world, defs, target, asker, Magic.KNIT_ASKED)])
	# Trade (slice 5): anyone not hostile hears an offer; the offer itself is the `trade` command
	# (the Trade sheet), so the screen opens that sheet for this one rather than asking.
	if not target.hostile:
		out.append(["trade", "Trade", free if free != "" else Trade.refusal(world, defs, asker, target)])
	var their_home := Places.home_id(world, target)
	# 0.45 (playtest: talking to bandits, "ask to stay at group:270"): a band's camp isn't offered
	# (it is where raiders sleep), nor is staying with anyone hostile.
	if their_home != "" and Places.home_id(world, asker) != their_home and not Places.is_group_home(their_home) and not target.hostile:
		out.append(["stay", "Ask to live at %s" % Places.mid(world, their_home), free])   # 0.83.3 (the designer: "'Ask to live here' not 'ask to stay here'")
	# 0.49 (playtest: "I shouldn't be able to sleep in huts at villages unless they let me"): a
	# night under their roof, asked for; the row says what's missing (systems/doors.gd).
	# 0.50: a grudge they hold against you or yours can be made right (systems/grudges.gd).
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	var held: Dictionary = Grudges.to_settle(world, asker, target)
	if not held.is_empty():
		out.append(["make_peace", "Make it right (goods worth %d)" % Grudges.peace_price(defs, held),
				free if free != "" else Grudges.peace_refusal(world, defs, asker, target)])
	var Doors = Lazy.l("res://sim/systems/doors.gd")
	if asker.id == world.pc and Doors.stay_home(world, asker, target) != "":
		out.append(["ask_stay", "Could I stay the night?", free if free != "" else Doors.stay_refusal(world, defs, asker, target)])
	# 0.28 (playtest: "can I ask people to join the homestead? ... make it obvious what the
	# threshold is"): anyone who lives elsewhere and isn't of a band can be asked to come and
	# live at the asker's home. The row says what's missing: regard, a bed, or a rest.
	var my_home := Places.home_id(world, asker)
	# 0.56 (playtest: "I didn't have the option of asking her to stay at the homestead"): a trader
	# too, and anyone from far off, by Settling's rule (harder the further their home).
	if my_home != "" and their_home != my_home and world.place_ids.has(my_home) and Groups.group_of(world, target) == null and not target.hostile:
		var label := ("Ask %s to stay and live at %s" if target.ai.has("trader") else "Ask %s to come and live at %s") % [target.name, Places.mid(world, my_home)]
		out.append(["move_in", label, free if free != "" else move_in_refusal(world, defs, asker, target)])
	# 0.29 (playtest: "just bought my own hen from Hale"): not from your own household: its herd is yours already.
	# 0.50.3 (playtest: "just make them tradeable rather than a set cost of specific items"): the
	# row opens the trade sheet with one on the table; what it costs is barter, by its worth to them.
	# (0.71, systems/pricing.gd: the worth of the one they'd part with, as the sheet prices it)
	for kind in ([] if their_home == my_home else Livestock.for_sale(world, defs, target)):  # livestock (slice 5): one of what their place keeps
		var kw: String = Trade.keep_refusal(world, asker)
		out.append(["buy_animal:" + kind, "Buy a %s (worth %d to %s)" % [Livestock.label(defs, kind), roundi(float(Lazy.l("res://sim/systems/pricing.gd").lot(world, defs, target, Trade.ANIMAL + kind, 1, false, []).sum)), target.name],
				free if free != "" else ("You have nowhere to keep it." if kw != "" else "")])
	# 0.38 playtest ("Corwen... has moved in at brackenford but no option to buy goat"):
	# a place keeps its last of a kind; say so rather than leave the row out.
	if their_home != my_home and their_home != "" and not Places.is_group_home(their_home):
		var sells: Array = Livestock.for_sale(world, defs, target)
		var seen := {}
		for a in Livestock.owned(world, their_home):
			if a.alive and not sells.has(a.animal) and not seen.has(a.animal):
				seen[a.animal] = true
				var n: int = Livestock.owned(world, their_home).filter(func(o): return o.alive and o.animal == a.animal).size()
				out.append(["buy_animal:" + String(a.animal), "Buy a %s" % Livestock.label(defs, a.animal),
						("%s won't sell: %s keeps %s to breed from." % [target.name, Places.mid(world, their_home), ("its last %s" % Livestock.label(defs, a.animal).to_lower()) if n <= 1 else ("its last pair of %s" % Livestock.plural(defs, a.animal))]) if n <= Livestock.MIN_KEPT
						else "Ask at %s, with the animals in sight." % Places.mid(world, their_home)])
	var work_row := _work_row(world, defs, asker, target, free)   # 0.46: work from any household with a want, not only the map's employer
	if not work_row.is_empty():
		out.append(work_row)
	elif not target.offers_work.is_empty():
		var job := _job(world, target, asker)
		# 0.40 (the player's day-99 world: Orrin's teach row vanished): a job whose task was handed over
		# or ran out keeps its bond with no task, and reading it crashed the whole list of
		# requests (every row after it, the lessons with them). No task: ask for the next.
		if job.is_empty() or not job.get("state", {}).has("task"):
			out.append(["work", "Ask for work", free])
		else:
			var task: Dictionary = job.state.task
			var need := _task_items(defs, task)
			var have := Inventory.count(asker.inventory, need.item)
			out.append(["hand_over", "Hand over %s" % defs.count_words(String(need.item), int(need.qty)),
					"" if have >= need.qty else "You have %d of %d." % [have, need.qty]])
	var band_of = Groups.group_of(world, target)
	if band_of != null and Groups.leader_id(band_of) == target.id and Groups.kind_of(defs, band_of).camp:   # 0.72.1: a band's leader can be asked by anyone with a home
		var rb := Groups.join_us(world, defs, asker, target, false)
		out.append(["join_us", "Invite %s to settle at home" % band_of.name, free if free != "" else rb.why])
	return out


## 0.99 (befriend_odds; the designer: "'Ask to be friends' shows its chance (50% + half their
## regard)"): the chance the ask itself rolls, Social.honour_chance (0.5 + regard / 200, which is 50%
## plus half their regard in points, held between 5% and 97%), shown once they know you well enough
## to say yes at all (FRIEND_OPINION; below it the answer is no, whatever the roll).
## 1.3 (social_information; the designer: "finding teachers"): the chance `target` says yes to teaching
## `asker` (a skill, a spell, a plan, or a recipe): Social.honour_chance on their regard, plus up to
## TEACH_SOCIAL_BEST more with the asker's Social (Social.knack), held to honour_chance's bounds. Still
## the one draw it always was.
const TEACH_SOCIAL_BEST := 0.25   # the most a good Social adds to a teacher's yes (at Social.knack 1; none at Social 0)

static func teach_chance(world, defs, target, asker) -> float:
	return clampf(Social.honour_chance(world, target.id, asker.id) + TEACH_SOCIAL_BEST * Social.knack(defs, asker), 0.05, 0.97)


static func befriend_chance(world, asker, target) -> int:
	return roundi(100.0 * Social.honour_chance(world, target.id, asker.id))


static func befriend_label(world, asker, target) -> String:
	if Social.opinion(world, target.id, asker.id) < FRIEND_OPINION:
		return "Ask to be friends"
	return "Ask to be friends (%d%% chance)" % befriend_chance(world, asker, target)


## 0.99 (chat_wears): "Chat for a while", and what the next chat counts for once it is less.
static func chat_label(world, asker, target) -> String:
	match Social.chats_between(world, asker, target):
		1:
			return "Chat for a while (counts half)"
		2:
			return "Chat for a while (counts a quarter)"
	return "Chat for a while"


## 1.1 (social_lesson_chat): `target` is teaching `asker` Social: asked to chat, they talk as they
## teach (their `teach` action stands), and the chat is the lesson's practice (Sim.chatting_counts).
static func keeps_teaching(target, asker) -> bool:
	return target.action != null and String(target.action.get("type", "")) == "teach" and int(target.action.get("student", -1)) == asker.id \
			and Lazy.l("res://sim/sim.gd").chatting_counts(String(target.action.get("skill", "")))


static func ask(world, defs, asker, target, request: String) -> String:
	if (target.pos - asker.pos).length() > 1.5:
		return "Go up to %s first." % target.name
	var why := _availability(asker, target)
	if why != "" and request == "help" and String(help_job(world, defs, asker, target).get("kind", "")) == "band" \
			and target.alive and not target.in_break and help_refusal(world, defs, asker, target, {"kind": "band"}) == "":
		why = ""   # 0.72.1: a sleeper asked to join the band for a fight: the asking wakes them
	if why == "":
		why = Lazy.l("res://sim/systems/repute.gd").shun_words(world, defs, target, asker)   # 0.59
	if why != "":
		return why
	var kind := request.get_slice(":", 0)
	match kind:
		"chat":
			if Social.tired_of(world, asker, target):   # 0.99 (chat_wears): talked enough for today
				return Social.tired_words(world, asker, target)
			var until: int = world.time + int(defs.config.person.chat_minutes) * 60
			if Social.opinion(world, target.id, asker.id) < -20.0:
				return _reply(world, target, asker, "declined", "%s has nothing to say to you." % target.name)
			asker.action = {"type": "chat", "with": target.id, "since": world.time, "until": until, "lead": true}
			if not keeps_teaching(target, asker):
				target.action = {"type": "chat", "with": asker.id, "since": world.time, "until": until, "lead": false}
			return _reply(world, target, asker, "agreed", "%s stops to talk. Hold to pass the time." % target.name)
		"help":   # 0.43: with whatever the asker is at (help_job), by regard and what they're doing
			var hj := help_job(world, defs, asker, target)
			var no := help_refusal(world, defs, asker, target, hj)
			if no != "":
				return no
			if String(hj.kind) == "band":   # 0.72.1: leading a band: one more for it (sally.gd's take_on)
				var r: Dictionary = Lazy.l("res://sim/systems/sally.gd").take_on(world, defs, asker, target)
				if bool(r.get("hard", false)):
					return String(r.why)
				if not bool(r.yes):
					return _reply(world, target, asker, "declined", "%s won't come: %s." % [target.name, String(r.why)])
				return _reply(world, target, asker, "agreed", ("%s wakes and comes with you." if bool(r.get("woke", false)) else "%s joins your band.") % target.name)
			var busy := busy_words(world, defs, target)
			if busy != "":
				return _reply(world, target, asker, "declined", busy)
			if world.rng.randf() >= Social.honour_chance(world, target.id, asker.id):
				return _reply(world, target, asker, "declined", "%s can't spare the time." % target.name)
			var c := {"kind": "help", "for": asker.id, "since": world.time, "until": world.time + int(PROMISE_HOURS * Clock.HOUR), "left": int(PROMISE_HOURS * Clock.HOUR)}
			if String(hj.kind) == "plan":
				c["plan"] = int(hj.plan)
			else:
				c["process"] = String(hj.process)
			target.ai["commit"] = c
			Lazy.l("res://sim/systems/claims.gd").touched(target)   # 0.55: Claims.contenders
			target.ai["goal"] = "help"
			Lazy.l("res://sim/systems/claims.gd").take(world, target, {"name": "help"})   # the job is theirs too, at once
			if target.action != null and target.action.type in ["teach", "work", "build", "walk"]:
				target.action = null
			target.ai["next_think"] = 0
			target.ai["idle_until"] = 0
			return _reply(world, target, asker, "agreed", "%s will help with %s for a few hours." % [target.name, String(hj.what)])
		"teach":
			var sk := request.get_slice(":", 1)
			if not _can_teach(defs, target, asker, sk) or not _has_request(world, defs, target, asker, "teach_skill"):
				return "%s can't teach you that." % target.name
			if asker.id == world.pc:   # 0.62: asked for, a lesson put to rest by declining it is wanted again
				Lazy.l("res://sim/systems/offers.gd").wake(target, "teach:" + sk)
			if world.rng.randf() >= teach_chance(world, defs, target, asker):
				return _reply(world, target, asker, "declined", "%s says another time." % target.name)
			target.ai["commit"] = {"kind": "teach", "for": asker.id, "skill": sk, "since": world.time, "until": world.time + lesson_seconds(PROMISE_HOURS), "left": lesson_seconds(PROMISE_HOURS), "of": lesson_seconds(PROMISE_HOURS)}
			Lazy.l("res://sim/systems/claims.gd").touched(target)   # 0.55: Claims.contenders
			if target.action != null and target.action.type == "teach":
				target.action = null  # a lesson under way (another skill) ends: the new promise replaces it
			target.ai["next_think"] = 0
			target.ai["idle_until"] = 0
			return _reply(world, target, asker, "agreed", "%s will teach you %s: do it with them beside you, or just stay close and talk." % [target.name, defs.get_def("skills", sk).label.to_lower()])
		"pay_teach":   # 1.0 (systems/surplus.gd): a lesson paid for from the pack
			var psk := request.get_slice(":", 1)
			var told := []
			var pno: String = Lazy.l("res://sim/systems/surplus.gd").pay_lesson(world, defs, asker, target, psk, told)
			if pno != "":
				return pno
			return _reply(world, target, asker, "agreed", String(told[0]))   # 1.7 (paid_lesson_says)
		"teach_spell":
			var sp := request.get_slice(":", 1)
			if not _has_request(world, defs, target, asker, "teach_skill") or not Magic.knows(target, sp):
				return "%s can't teach you that." % target.name
			var cannot := Magic.can_learn(defs, asker, sp)
			if cannot != "":
				return cannot
			if Dark.is_art(defs, sp) and Social.opinion(world, target.id, asker.id) < Dark.TEACH_OPINION:
				return _reply(world, target, asker, "declined", "%s: \"Not that. Not yet.\"" % target.name)  # dark magic (slice 6): trust first
			if world.rng.randf() >= teach_chance(world, defs, target, asker):
				return _reply(world, target, asker, "declined", "%s says another time." % target.name)
			target.ai["commit"] = {"kind": "teach", "for": asker.id, "skill": Magic.SKILL, "spell": sp, "since": world.time,
					"until": world.time + lesson_seconds(Magic.LESSON_PROMISE_HOURS), "left": lesson_seconds(Magic.LESSON_PROMISE_HOURS), "of": lesson_seconds(Magic.LESSON_PROMISE_HOURS)}
			Lazy.l("res://sim/systems/claims.gd").touched(target)   # 0.55: Claims.contenders
			if target.action != null and target.action.type == "teach":
				target.action = null  # a lesson under way ends: the new promise replaces it
			target.ai["next_think"] = 0
			target.ai["idle_until"] = 0
			return _reply(world, target, asker, "agreed", "%s will teach you %s: stay close and talk. Knowing it, %s." % [
					target.name, defs.get_def("spells", sp).label.to_lower(), Magic.learn_words(defs, sp)])
		"teach_plan":   # 0.35: a building plan, taught as a spell is
			var t := request.get_slice(":", 1)
			var Plans = Lazy.l("res://sim/systems/plans.gd")
			if not _has_request(world, defs, target, asker, "teach_skill") or not Plans.knows(target, t):
				return "%s can't teach you that." % target.name
			if Plans.knows(asker, t):
				return "You know how a %s is built." % String(defs.get_def("structures", t).label).to_lower()
			if world.rng.randf() >= teach_chance(world, defs, target, asker):
				return _reply(world, target, asker, "declined", "%s says another time." % target.name)
			var sk := String(defs.get_def("structures", t).get("build", {}).get("skill", "construction"))
			target.ai["commit"] = {"kind": "teach", "for": asker.id, "skill": sk, "plan": t, "since": world.time,
					"until": world.time + lesson_seconds(Plans.LESSON_PROMISE_HOURS), "left": lesson_seconds(Plans.LESSON_PROMISE_HOURS), "of": lesson_seconds(Plans.LESSON_PROMISE_HOURS)}
			Lazy.l("res://sim/systems/claims.gd").touched(target)   # 0.55: Claims.contenders
			if target.action != null and target.action.type == "teach":
				target.action = null
			target.ai["next_think"] = 0
			target.ai["idle_until"] = 0
			return _reply(world, target, asker, "agreed", "%s will show you how a %s is built: stay close and talk." % [target.name, String(defs.get_def("structures", t).label).to_lower()])
		"teach_recipe":   # 0.68: a recipe, taught as a plan is (systems/knowledge.gd)
			var pid := request.get_slice(":", 1)
			var Knowledge = Lazy.l("res://sim/systems/knowledge.gd")
			var key: String = Knowledge.normal(Knowledge.PROCESS + pid)   # (1.6: an old dye recipe asked for is its colour)
			if not defs.has("processes", pid) or not _has_request(world, defs, target, asker, "teach_skill") or Knowledge.is_default(defs, key) or not Knowledge.knows(world, defs, target, key):
				return "%s can't teach you that." % target.name
			if Knowledge.knows(world, defs, asker, key):
				return "You know how to make %s." % Knowledge.thing_words(defs, key)
			if world.rng.randf() >= teach_chance(world, defs, target, asker):
				return _reply(world, target, asker, "declined", "%s says another time." % target.name)
			var rsk := String(defs.get_def("processes", pid).get("skill", "crafting"))
			target.ai["commit"] = {"kind": "teach", "for": asker.id, "skill": rsk if rsk != "" else "crafting", "plan": key, "since": world.time,
					"until": world.time + lesson_seconds(Knowledge.LESSON_PROMISE_HOURS), "left": lesson_seconds(Knowledge.LESSON_PROMISE_HOURS), "of": lesson_seconds(Knowledge.LESSON_PROMISE_HOURS)}
			Lazy.l("res://sim/systems/claims.gd").touched(target)
			if target.action != null and target.action.type == "teach":
				target.action = null
			target.ai["next_think"] = 0
			target.ai["idle_until"] = 0
			return _reply(world, target, asker, "agreed", "%s will show you how to make %s: stay close and talk." % [target.name, Knowledge.thing_words(defs, key)])
		"befriend":
			if not defs.has("bonds", "friend"):
				return "unknown request \"%s\"" % request
			if not Social.bonds_between(world, target.id, asker.id, "friend").is_empty():
				return "You're already friends with %s." % target.name
			if Social.opinion(world, target.id, asker.id) < FRIEND_OPINION:
				return _reply(world, target, asker, "declined", "%s doesn't know you well enough yet." % target.name)
			# 0.23 (playtest: "I shouldn't be able to just keep asking"): asked and turned down, they
			# won't hear it again for BEFRIEND_REST, and think a little less of being pressed.
			if world.time - int(target.ai.get("asked_friend", {}).get(str(asker.id), -BEFRIEND_REST)) < BEFRIEND_REST:
				return "%s has given their answer for now. Ask again another day." % target.name
			if world.rng.randf() >= Social.honour_chance(world, target.id, asker.id):
				var asked: Dictionary = target.ai.get("asked_friend", {})
				asked[str(asker.id)] = world.time
				target.ai["asked_friend"] = asked
				Social.shift(world, target.id, asker.id, -BEFRIEND_DECLINED)
				return _reply(world, target, asker, "declined", "%s isn't sure about that. (They think a little less of being asked; give it a day or two.)" % target.name)
			Social.form(world, "friend", target.id, asker.id)
			return _reply(world, target, asker, "agreed", "%s: \"I'd call you a friend.\"" % target.name)
		"ask_food":  # 0.31: begging
			var no := food_refusal(world, defs, asker, target)
			if no != "":
				return no
			target.ai["asked_food"] = merge_stamp(target.ai.get("asked_food", {}), asker.id, world.time)
			if world.rng.randf() >= Social.honour_chance(world, target.id, asker.id):
				Social.shift(world, target.id, asker.id, -ASK_FOOD_COST)
				return _reply(world, target, asker, "declined", "%s: \"I've nothing to spare for you.\"" % target.name)
			var gave := _give_food(world, defs, target, asker)
			if gave.is_empty():
				return _reply(world, target, asker, "declined", "%s has nothing to spare." % target.name)
			if Social.bonds_between(world, target.id, asker.id).is_empty():
				Social.shift(world, target.id, asker.id, -ASK_FOOD_COST)   # a stranger's asking is a small burden
			world.record("given_food", [target.id, asker.id], {"items": gave}, false)
			return _reply(world, target, asker, "agreed", "%s gives you %s." % [target.name, _items_words(defs, gave.keys().map(func(k): return {"item": k, "qty": gave[k]}))])
		"partner":  # 0.31
			var no := partner_refusal(world, defs, asker, target)
			if no != "":
				return no
			if world.rng.randf() >= Social.honour_chance(world, target.id, asker.id):
				var asked: Dictionary = target.ai.get("asked_partner", {})
				asked[str(asker.id)] = world.time
				target.ai["asked_partner"] = asked
				return _reply(world, target, asker, "declined", "%s: \"Not yet. Ask me again another time.\"" % target.name)
			Social.form(world, "partner", target.id, asker.id)
			return _reply(world, target, asker, "agreed", "%s takes your hand: you are partners." % target.name)
		"work":
			var offer := work_offer(world, defs, target, asker)
			if offer.is_empty():
				return "%s has no work to give." % target.name
			if Social.opinion(world, target.id, asker.id) < -20.0:
				return _reply(world, target, asker, "declined", "%s won't hire you." % target.name)
			var bond = _job(world, target, asker)
			if bond.is_empty():
				bond = Social.form(world, "employer", target.id, asker.id, {})
			var task := assign(world, bond, target, offer)
			var need := _task_items(defs, task)
			task["wage"] = wage_offer(world, defs, target, asker, offer.wage, [String(need.item)])  # 0.30: in what the worker needs
			return _reply(world, target, asker, "agreed", "%s: \"Bring me %d %s by this time tomorrow, and you'll have %s.\"" % [
					target.name, need.qty, defs.get_def("items", need.item).label.to_lower(), _items_words(defs, task.wage)])
		"hand_over":
			return hand_over(world, defs, asker, target)
		"buy_animal":  # livestock (slice 5); 0.50.3: bought by barter, on the trade sheet (Trade.offer, `animal:<kind>`)
			var animal := request.get_slice(":", 1)
			if Places.home_id(world, asker) != "" and Places.home_id(world, asker) == Places.home_id(world, target):
				return "The animals at home are your household's already."
			if not Livestock.for_sale(world, defs, target).has(animal):
				return "%s has no %s to sell." % [target.name, Livestock.label(defs, animal) if defs.has("animals", animal) else "such animal"]
			return "Offer for the %s on the trade sheet: %s takes what it's worth to them." % [Livestock.label(defs, animal), target.name]
		"move_in":  # 0.28
			var my_home := Places.home_id(world, asker)
			if my_home == "" or not world.place_ids.has(my_home) or Places.home_id(world, target) == my_home:
				return "%s already lives with you." % target.name
			var why_not := move_in_refusal(world, defs, asker, target)
			if why_not != "":
				return _reply(world, target, asker, "declined", why_not)
			# 0.56: the roll is Settling.chance: their honour, less for a home far off, and what draws
			# them here against what holds them there (a bed, food, the bond; their own home's).
			var Settling = Lazy.l("res://sim/systems/settling.gd")
			var far: bool = Settling.strangeness(world, defs, target, my_home) >= 0.1   # (words for a home well off, not the next village)
			if world.rng.randf() >= Settling.chance(world, defs, asker, target):
				var asked: Dictionary = target.ai.get("asked_move", {})
				asked[str(asker.id)] = world.time
				target.ai["asked_move"] = asked
				Social.shift(world, target.id, asker.id, -BEFRIEND_DECLINED)
				if far:
					return _reply(world, target, asker, "declined", "%s: \"It's a long way from everything I know. Not yet.\" (Ask again in a few days.)" % target.name)
				return _reply(world, target, asker, "declined", "%s thinks it over and says not yet. (Ask again in a few days.)" % target.name)
			Settling.settle(world, defs, asker, target)
			if far:
				return _reply(world, target, asker, "agreed", "%s: \"I'll stay. %s it is, though it will take some getting used to.\"" % [target.name, _place_label(world, my_home)])
			return _reply(world, target, asker, "agreed", "%s: \"I'll come. %s it is.\"" % [target.name, _place_label(world, my_home)])
		"ask_stay":   # 0.49: a night under their roof (systems/doors.gd)
			return Lazy.l("res://sim/systems/doors.gd").ask_stay(world, defs, asker, target)
		"make_peace":   # 0.50: a grudge made right with goods (systems/grudges.gd)
			var r: Dictionary = Lazy.l("res://sim/systems/grudges.gd").make_peace(world, defs, asker, target)
			return _reply(world, target, asker, "agreed" if bool(r.ok) else "declined", String(r.text))
		"stay":
			var r := Newcomer.ask_to_stay(world, defs, asker, target)
			return _reply(world, target, asker, "agreed" if r.ok else "declined", r.text, "stay")   # (1.3: "stay", for help_dream_own_village)
		"treat":
			if target.skills.get("medicine", 0.0) < 1.0:
				return "%s doesn't know medicine." % target.name
			if asker.injuries.is_empty() and asker.conditions.is_empty():
				return "%s has no injuries." % asker.name
			var Cure = Lazy.l("res://sim/systems/cure.gd")
			if Cure.asks_coin(world, defs, target, asker) > 0:   # 1.7 (healers_go_to): a healer of another village, for pay, or for what they make of you
				var no: String = Cure.treats_player(world, defs, target, asker)
				return _reply(world, target, asker, "declined" if no != "" else "agreed", no if no != "" else "%s sees to you." % target.name)
			if world.rng.randf() >= Social.honour_chance(world, target.id, asker.id):
				return _reply(world, target, asker, "declined", "%s won't see to it." % target.name)
			var could_not := Injuries.treat(world, defs, target, asker)
			if could_not != "":
				return _reply(world, target, asker, "declined", "%s looks at it. %s" % [target.name, could_not])
			return _reply(world, target, asker, "agreed", "%s sees to your injuries." % target.name)
		"knit":  # magic2: they take your set hurt on themselves for a while, if they think well enough of you
			var cannot := Magic.knit_refusal(world, defs, target, asker, Magic.KNIT_ASKED)
			if cannot != "":
				return _reply(world, target, asker, "declined", cannot)
			var hurt: String = String(defs.get_def("injuries", String(Injuries.set_in(world, defs, asker)[0].id)).label).to_lower()
			var failed := Magic.cast(world, defs, target, Magic.spell_with(defs, target, "knit"), asker)
			if failed != "":
				return _reply(world, target, asker, "declined", failed)
			if Magic.went_awry:   # 0.50 (systems/strain.gd)
				return _reply(world, target, asker, "agreed", "%s lays a hand on your %s, and the spell goes awry: the land here is worn thin by magic." % [target.name, hurt])
			return _reply(world, target, asker, "agreed", "%s lays a hand on your %s. It knits; %s will bear it for a few days." % [target.name, hurt, target.name])
		"trade":  # slice 5: will they hear an offer? The offer itself is the `trade` command.
			var cannot := Trade.refusal(world, defs, asker, target)
			if cannot != "":
				return _reply(world, target, asker, "declined", cannot)
			return _reply(world, target, asker, "agreed", "%s: \"What have you got?\"" % target.name)
		"join_us":  # slice 6: a band in to settle (its leader; 0.79: a company's invitation is gone)
			var r := Groups.join_us(world, defs, asker, target, true)
			if r.why != "":
				return r.why
			return _reply(world, target, asker, "agreed" if r.ok else "declined", r.text)
	return "unknown request \"%s\"" % request


## Calling someone over (0.12, playtest): from across the yard, by opinion. They come as a
## promise ("come": the AI walks to the caller and the promise is kept beside them), or
## they don't, and the reply says so; either way the floating words over their head tell.
const CALL_WITHIN := 30


static func call_over(world, defs, asker, target) -> String:
	if not target.alive:
		return "%s is dead." % target.name
	if target.tier != 1 or target.pos == null or asker.pos == null or Combat.dist(target.pos, asker.pos) > CALL_WITHIN:
		return "%s is too far off to hear." % target.name
	if target.action != null and target.action.type == "sleep":
		return "%s is asleep." % target.name
	if target.in_break:
		return _reply(world, target, asker, "declined", "%s isn't themselves and doesn't hear you." % target.name, "call")
	if not target.combat.is_empty():
		return _reply(world, target, asker, "declined", "%s has other things on their hands." % target.name, "call")
	if Combat.dist(target.pos, asker.pos) <= 1:
		return "%s is right here." % target.name
	if Social.opinion(world, target.id, asker.id) < -10.0 or world.rng.randf() >= Social.honour_chance(world, target.id, asker.id):
		return _reply(world, target, asker, "declined", "%s ignores you." % target.name, "call")
	target.ai["commit"] = {"kind": "come", "for": asker.id, "since": world.time, "until": world.time + 2 * Clock.HOUR}
	Lazy.l("res://sim/systems/claims.gd").touched(target)   # 0.55: Claims.contenders
	if target.action != null and target.action.type != "sleep":
		target.action = null
	target.ai["next_think"] = 0
	target.ai["idle_until"] = 0
	return _reply(world, target, asker, "agreed", "%s is coming." % target.name, "call")


## 0.46 (the player, a stranger at the homestead a century on: "Can't seem to ask anyone for
## work?"): work came only from someone with `offers_work`, which only the map gives (Orrin),
## and Orrin had been dead for ninety years: nobody born or come since could give any. Now
## anyone settled in a village can give a couple of hours' work toward what their household
## wants (Priorities): firewood when the fuel is short, water, what a plan at home lacks,
## food in season, else (wanting for nothing) firewood laid by; at the map employer's rate for the hours (`work_rate`), paid in what the
## worker needs (wage_offer, at the asking). Not to their own household (the chore board is
## that), and not from a band, a trader or the hostile. `offers_work` still comes first.
## {process, rounds, wage, want} or {}.
const WORK_HOURS := 2.0
const WORK_ROUNDS := 4   # (drawing water is ten minutes a round: a task of it stays a load you can carry)
const WORK_WANTS := ["fuel", "water", "plan", "food"]   # (ties go to the first)

static func work_offer(world, defs, e, asker = null) -> Dictionary:
	if not e.offers_work.is_empty():
		return e.offers_work
	if not could_employ(world, e, asker):
		return {}
	var rate := work_rate(world, defs)
	if rate.is_empty():
		return {}
	var wants: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
	var best := ""
	var best_u := -1.0
	var for_want := ""
	for k in WORK_WANTS:
		if not wants.has(k):
			continue
		var pid := _work_for(world, defs, e, k, wants[k])
		if pid != "" and float(wants[k].get("u", 0.0)) > best_u:
			best = pid
			best_u = float(wants[k].get("u", 0.0))
			for_want = k
	if best == "":   # wanting for nothing: a household with the means lays firewood by, as Orrin always did
		best = _work_for(world, defs, e, "fuel", {})
		for_want = "lay_by"
	if best == "":
		return {}
	var mins := maxf(1.0, float(defs.get_def("processes", best).labour_minutes))
	var rounds := clampi(roundi(WORK_HOURS * 60.0 / mins), 1, WORK_ROUNDS)
	var qty := maxi(1, roundi(float(rate.per_hour) * rounds * mins / 60.0))
	return {"process": best, "rounds": rounds, "wage": [{"item": String(rate.item), "qty": qty}], "want": for_want}


## Whether `e` is someone who could give work at all (settled in a village, not the asker's
## own household, not of a band, not a trader, not hostile, not risen).
static func could_employ(world, e, asker = null) -> bool:
	if e.kind != "person" or not e.alive or e.hostile or e.ai.has("trader") or e.ai.has("undead"):
		return false
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return false
	return asker == null or Places.home_id(world, asker) != home


## The going rate for work: the map employer's wage for their task's hours ({item, per_hour}), or {}.
static func work_rate(world, defs) -> Dictionary:
	for mp in world.map_meta().get("people", []):
		var ow: Dictionary = mp.get("offers_work", {})
		var pd: Dictionary = defs.get_def("processes", String(ow.get("process", "")))
		if ow.get("wage", []).is_empty() or pd.is_empty():
			continue
		var hours := maxf(0.1, int(ow.get("rounds", 1)) * float(pd.labour_minutes) / 60.0)
		return {"item": String(ow.wage[0].item), "per_hour": float(ow.wage[0].qty) / hours}
	return {}


## The gathering that brings what a want is short of, or "": a process of the land (no inputs,
## no tool, no taught or skill gate) in season, whose first output is the thing.
static func _work_for(world, defs, e, want: String, w: Dictionary) -> String:
	for pid in (Lazy.l("res://sim/systems/ai.gd").food_processes(world, defs, e) if want == "food" else defs.listed("processes")):
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", {})
		if String(d.get("kind", "")) != "gather" or not d.inputs.is_empty() or d.outputs.is_empty() \
				or req.has("tool") or req.has("tool_any") or req.has("ranged") or req.has("taught") or req.has("skill_level") or d.has("animal_work"):
			continue
		if req.has("season") and not Clock.season(world.time, defs.config.calendar) in req.season:
			continue
		var item := String(d.outputs[0].item)
		var props: Dictionary = defs.get_def("items", item).get("properties", {})
		match want:
			"fuel":
				if float(props.get("fuel", 0.0)) > 0.0:
					return pid
			"water", "plan":
				if item == String(w.get("item", "")):
					return pid
			"food":
				if float(props.get("nutrition", 0.0)) > 0.0:
					return pid
	return ""


## The Talk sheet's work row for someone with no `offers_work` of their own (0.46), or []
## (then the map employer's own rows, as before). A task given and not yet handed over is
## "Hand over"; else "Ask for work", greyed with why when there's none to give.
static func _work_row(world, defs, asker, target, free: String) -> Array:
	if not target.offers_work.is_empty() or not could_employ(world, target, asker):
		return []
	var bond := {}
	for b in Social.bonds_between(world, target.id, asker.id, "employer"):
		if b.a == target.id:
			bond = b
	if not bond.is_empty() and bond.get("state", {}).has("task"):
		var need := _task_items(defs, bond.state.task)
		var have := Inventory.count(asker.inventory, need.item)
		return ["hand_over", "Hand over %s" % defs.count_words(String(need.item), int(need.qty)),
				"" if have >= need.qty else "You have %d of %d." % [have, need.qty]]
	var offer := work_offer(world, defs, target, asker)
	if offer.is_empty():
		return ["work", "Ask for work", free if free != "" else "%s has no work a couple of hours could do just now." % target.name]
	var need := _task_items(defs, {"process": offer.process, "rounds": int(offer.rounds)})
	var pay := wage_offer(world, defs, target, asker, offer.wage, [String(need.item)])
	if not _can_pay(world, defs, target, pay):
		return ["work", "Ask for work", free if free != "" else "%s has nothing to pay with just now." % target.name]
	return ["work", "Ask for work (%s)" % defs.count_words(String(need.item), int(need.qty)), free]


## Gives an employee the employer's task (their offers_work, or `offer`: 0.46, work_offer), due in a day.
static func assign(world, bond: Dictionary, employer, offer := {}) -> Dictionary:
	var o: Dictionary = offer if not offer.is_empty() else employer.offers_work
	var task := {"process": o.process, "rounds": int(o.rounds), "due": world.time + Clock.DAY}
	bond.state["task"] = task
	return task


## The employee hands over the task's items; the wage is the employer's obligation.
## Used by the player's request and by NPC employees (in either tier).
static func hand_over(world, defs, asker, target) -> String:
	if true:
			var bond = _job(world, target, asker)
			if bond.is_empty() or not bond.get("state", {}).has("task"):
				return "You haven't been given any work."
			var need := _task_items(defs, bond.state.task)
			if Inventory.count(asker.inventory, need.item) < need.qty:
				return "You don't have %s." % defs.count_words(String(need.item), int(need.qty))
			var got := Inventory.take(asker.inventory, need.item, need.qty)
			# The work goes to the employer's store if they have one (the village woodpile), else their pack.
			var st = Places.store_for(world, defs, target, Places.home_area(world, target), String(need.item))   # 0.58: the store it belongs in
			Inventory.give(st.storage if st != null else target.inventory, need.item, got)
			# The wage: a leader's task carries its own (slice 6); an employer's is their offers_work.
			var wage: Array = bond.state.task.get("wage", target.offers_work.get("wage", []))
			bond.state.erase("task")
			Social.shift(world, target.id, asker.id, 4.0)
			if not _can_pay(world, defs, target, wage):
				# 0.30: what was agreed has been eaten or burned since: the same worth, made up
				# afresh from what there is now, before the word counts as broken.
				wage = wage_offer(world, defs, target, asker, wage, [String(need.item)])
			if not _can_pay(world, defs, target, wage):
				Social.broke(world, defs, bond, target.id, "pay_wage", asker.id)
				return _reply(world, target, asker, "unpaid", "%s takes the work but hasn't the means to pay." % target.name)
			# The player's own word is kept by the player: a wage they set is paid when the work comes.
			if target.id == world.pc or Social.honour(world, defs, bond, target.id, "pay_wage", asker.id):
				_pay(world, defs, target, asker, wage)
				return _reply(world, target, asker, "paid", "%s pays you %s." % [target.name, _items_words(defs, wage)])
			return _reply(world, target, asker, "unpaid", "%s takes the work and doesn't pay." % target.name)
	return ""


## Employers' tasks that are overdue are broken obligations (the employee's). Once a day.
static func check_overdue(world, defs) -> void:
	for b in world.bonds.duplicate():
		var task = b.state.get("task")
		if b.type == "employer" and task != null and world.time > int(task.due):
			b.state.erase("task")
			Social.broke(world, defs, b, b.b, "work_assigned_task")


static func _availability(asker, target) -> String:
	if not target.alive:
		return "%s is dead." % target.name
	if target.in_break:
		return "%s isn't listening: %s." % [target.name, target.break_state.get("why", "a bad spell")]
	if target.action != null and target.action.type == "sleep":
		return "%s is asleep." % target.name
	return ""


## 0.43: what `asker` is at that another pair of hands could share: {kind: "plan", plan, what}
## (a building plan beside them with labour left), {kind: "gather", process, what} (a
## gathering under way), {kind: "short", what} (a chore that is one person's: milking, a
## field's round), or {} (nothing). `target`: the one asked, when there is one.
static func help_job(world, defs, asker, target = null) -> Dictionary:
	# 0.72.1 (playtest: "'Help me with what I'm doing' should let me ask people to join my band"):
	# leading a band out (a sally, or a trip's band on the map), the band is what they're at; a
	# trip's band still gathering is, when they aren't at a building or a gathering
	var Sally = Lazy.l("res://sim/systems/sally.gd")
	var band: String = Sally.band_kind(world, asker)
	# 0.83.2 (the designer, camped on a trip with Brida in the band and a drying rack placed: the row
	# was always "Help me: join my band"): one already in it is asked for a hand with what the leader is
	# at, as anyone at home would be (Sally.follow_tick lets the promise be kept, then the band's order)
	if band != "" and target != null and Sally.in_band_of(world, asker, target, band):
		band = ""
	if band != "" and asker.ai.has("sally"):
		return {"kind": "band", "what": "my band"}
	var pl = Building.plan_near(world, defs, asker)
	if pl != null and Building.hours_left(defs, pl) > 0.0:
		return {"kind": "plan", "plan": int(pl.id), "what": "the %s" % String(defs.get_def("structures", pl.type).label).to_lower(), "hours": Building.hours_left(defs, pl)}
	if asker.action != null and String(asker.action.type) == "work":
		var pid := String(asker.action.process)
		var d: Dictionary = defs.get_def("processes", pid)
		var what := String(d.get("label", pid)).to_lower()
		if String(d.get("kind", "")) == "gather" and not d.has("animal_work"):
			return {"kind": "gather", "process": pid, "what": what}
		return {"kind": "short", "what": what}
	if band != "":
		return {"kind": "band", "what": "my band"}
	return {}


## Why `target` can't be asked to help `asker` with `hj` ("" if they can be: then it's down
## to what they're doing and a roll on their regard).
static func help_refusal(world, defs, asker, target, hj: Dictionary) -> String:
	if String(hj.get("kind", "")) == "band":   # 0.72.1: the band's own rules (Sally.take_on_refusal)
		return Lazy.l("res://sim/systems/sally.gd").take_on_refusal(world, defs, asker, target)
	var Claims = Lazy.l("res://sim/systems/claims.gd")
	var home := Places.home_id(world, asker)
	if not _has_request(world, defs, target, asker, "help_with_task") and (home == "" or Places.home_id(world, target) != home):
		return "%s helps friends and housemates (regard %d; a friend at %d)." % [target.name, roundi(Social.opinion(world, target.id, asker.id)), int(FRIEND_OPINION)]
	if hj.is_empty():
		return "Start on something first: stand by a building plan, or start gathering."
	if String(hj.kind) == "short":
		return "%s is one person's job: nothing there for two." % _cap(String(hj.what))
	var c = target.ai.get("commit")
	if c is Dictionary and String(c.get("kind", "")) == "help" and int(c.get("for", -1)) == asker.id and world.time < int(c.get("until", 0)):
		return "%s is helping you already." % target.name
	if String(hj.kind) == "plan":
		var k := "plan:%d" % int(hj.plan)
		if Claims.job_of(world, defs, target) == k:
			return "%s is at it already." % target.name
		if Claims.full(Claims.board(world, defs, target), k, float(hj.hours)):
			return "The %s has all the hands it takes just now." % String(hj.what).trim_prefix("the ")
	return ""


## 0.43: why someone can't leave what they're doing now ("" if they could): a need past its
## first stage, bed, the cold, a promise to someone else, a fire nearly out. In their words.
static func busy_words(world, defs, target) -> String:
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var goal := String(target.ai.get("goal", ""))
	var c = target.ai.get("commit")
	if c is Dictionary and int(c.get("for", -1)) != world.pc and String(c.get("kind", "")) in ["help", "teach", "come"]:
		var who = world.entities.get(int(c.get("for", -1)))
		return "%s: \"I've promised %s. Another time.\"" % [target.name, who.name if who != null else "someone"]
	for id in defs.ids("needs"):
		var st: Dictionary = Needs.stage_of(defs, target, id)
		if st.is_empty() or int(defs.get_def("needs", id).get("tier", 1)) > 1:
			continue
		var stages: Array = defs.get_def("needs", id).get("stages", [])
		if not stages.is_empty() and String(st.get("id", "")) != String(stages[0].id):
			return "%s: \"Not now, I'm %s.\"" % [target.name, String(st.get("label", st.get("id", "in a bad way"))).to_lower()]
	if goal in ["raid", "calling", "trader"]:
		return "%s: \"I'm on my way somewhere. Another time.\"" % target.name
	if goal == "tend_fire":
		var fire = Places.fire(world, defs, Places.home_area(world, target))
		if fire != null and Lazy.l("res://sim/systems/fire.gd").hours_left(defs, fire) < 4.0:
			return "%s: \"The fire's nearly out. Let me see to it first.\"" % target.name
	return ""


static func _cap(s: String) -> String:
	return s if s.is_empty() else s.substr(0, 1).to_upper() + s.substr(1)


## Whether a bond between them gives `asker` this request toward `target` (by role).
static func _has_request(world, defs, target, asker, request: String) -> bool:
	for b in Social.bonds_between(world, target.id, asker.id):
		var d: Dictionary = defs.get_def("bonds", b.type)
		var roles: Array = d.roles.keys()
		var asker_role: String = roles[0] if d.symmetric else (roles[0] if b.a == asker.id else roles[1])
		if request in d.roles[asker_role].get("requests", []):
			return true
	return false


## A skill the target knows better (or, if taught-gated, knows and the asker doesn't).
## 0.40 (playtest: Orrin's smithing lesson ended at 19 of 24 hours, "maybe it got interrupted by
## orrin going to sleep"): a lesson is promised as hours of teaching (`left`, game seconds),
## not a stretch of the clock: the teacher's sleep, meals and errands don't use it up. It ends
## when they've been taught, or at LESSON_DEADLINE after it was promised whatever happens.
## (A promise without `left`, from an older save, ends at its `until` as before.)
const LESSON_DEADLINE := 2 * Clock.DAY


static func lesson_over(world, c: Dictionary) -> bool:
	if world.time < int(c.get("round_until", 0)):
		return false   # 0.51.2: a practice round under way is seen out (Sim.practise)
	if c.has("left"):
		return int(c.left) <= 0 or world.time >= int(c.since) + LESSON_DEADLINE
	return world.time >= int(c.until)


static func _can_teach(defs, target, asker, sk: String) -> bool:
	var theirs: float = target.skills.get(sk, -1.0)
	if theirs < 1.0 or not Lazy.l("res://sim/systems/skill_split.gd").taught_by_people(sk):
		return false
	if defs.get_def("skills", sk).get("taught_gated", false):
		return not asker.skills.has(sk)
	return theirs >= asker.skills.get(sk, 0.0) + 2.0


## The employer bond in which `employee` works for `employer`, or {}.
static func job(world, employer, employee) -> Dictionary:
	return _job(world, employer, employee)


## Someone's employment as an employee: [bond, employer] or []. (0.79: a company leader's task
## on a member's bond went with the companies.)
static func employment(world, e) -> Array:
	for b in Social.bonds_of(world, e.id, "employer"):
		if b.b == e.id and world.entities.has(b.a):
			return [b, world.entities[b.a]]
	return []


## What a task asks for (public).
static func task_items(defs, task: Dictionary) -> Dictionary:
	return _task_items(defs, task)


static func _job(world, target, asker) -> Dictionary:
	for b in Social.bonds_between(world, target.id, asker.id, "employer"):
		if b.a == target.id:
			return b
	return {}


## What a task asks for: the process's first output x rounds.
static func _task_items(defs, task: Dictionary) -> Dictionary:
	var o: Dictionary = defs.get_def("processes", task.process).outputs[0]
	return {"item": o.item, "qty": int(o.qty) * int(task.rounds)}


static func _items_words(defs, stacks: Array) -> String:
	var bits := PackedStringArray()
	for s in stacks:
		bits.append(defs.count_words(String(s.item), int(s.qty)))
	return ", ".join(bits)


static func _reply(world, target, asker, kind: String, text: String, about := "") -> String:
	var data := {"kind": kind, "text": text}
	if about != "":
		data["about"] = about
	world.record("reply", [target.id, asker.id], data)
	return ""


## 0.30 (playtest: wages by need, as trade is). The wage for `worker`, worth what `nominal`
## ([{item, qty}], the wage as written) is worth at the plentiful price, but made up of
## what `worker` needs most now among what the payer can spare (food, fuel, coin; never
## more than half of what they hold of a thing, and never the thing the work is to bring,
## `not_in`): a hungry worker is paid in food, one whose home is short of fuel in firewood.
## Where the need is the same, the wage as written comes first; when the payer can't make
## it up otherwise, the wage as written.
const WAGE_KINDS := ["nutrition", "fuel"]
static func wage_offer(world, defs, payer, worker, nominal: Array, not_in := []) -> Array:
	var written := nominal.map(func(w): return String(w.item))
	var target := 0.0
	for w in nominal:
		target += Trade.base_worth(defs, String(w.item)) * int(w.qty)
	if target <= 0.0:
		return nominal
	var have := {}
	for src in _sources(world, defs, payer):
		for st in src:
			have[st.item] = int(have.get(st.item, 0)) + int(st.qty)
	var picks := []
	var ids: Array = have.keys()
	ids.sort()
	for item in ids:
		var d: Dictionary = defs.get_def("items", item)
		var base := Trade.base_worth(defs, item)
		var payable: bool = Trade.COIN_TAG in d.get("tags", [])
		for prop in WAGE_KINDS:
			if float(d.get("properties", {}).get(prop, 0.0)) > 0.0:
				payable = true
		if item in not_in:
			payable = false
		var spare: int = int(have[item]) / 2
		if not payable or base <= 0.0 or spare <= 0:
			continue
		picks.append({"item": item, "base": base, "want": snappedf(Trade.value(world, defs, worker, item) / base, 0.01), "spare": spare, "written": item in written})
	picks.sort_custom(func(a, b):
		if a.want != b.want:
			return a.want > b.want
		if a.written != b.written:
			return a.written
		return a.item < b.item)
	var out := []
	var left := target
	for p in picks:
		if left <= 0.0001:
			break
		var n: int = mini(int(p.spare), int(ceil(left / float(p.base) - 0.0001)))
		if n > 0:
			out.append({"item": p.item, "qty": n})
			left -= n * float(p.base)
	return out if left <= 0.0001 else nominal


## What a wage is worth to the one paid, now (their needs, their stores), and at the plentiful price.
static func wage_worth(world, defs, worker, wage: Array) -> Dictionary:
	var theirs := 0.0
	var base := 0.0
	for w in wage:
		theirs += Trade.value(world, defs, worker, String(w.item)) * int(w.qty)
		base += Trade.base_worth(defs, String(w.item)) * int(w.qty)
	return {"theirs": theirs, "base": base}


## A wage comes out of the payer's pack, then their home's store: it isn't made from nothing.
## 0.46: every store at home (Places.stores, as food is counted since 0.38), not only the first:
## The player's homestead, ten huts and six stone houses, couldn't pay a wage from its first store.
static func _sources(world, defs, payer) -> Array:
	var out := [payer.inventory]
	for st in Places.stores(world, defs, Places.home_area(world, payer)):
		out.append(st.storage)
	return out


static func _can_pay(world, defs, payer, wage: Array) -> bool:
	for w in wage:
		var have := 0
		for src in _sources(world, defs, payer):
			have += Inventory.count(src, w.item)
		if have < int(w.qty):
			return false
	return true


static func _pay(world, defs, payer, to, wage: Array) -> void:
	for w in wage:
		var left := int(w.qty)
		for src in _sources(world, defs, payer):
			if left <= 0:
				break
			var got := Inventory.take(src, w.item, left)
			Inventory.give(to.inventory, w.item, got)
			left -= got.qty


static func _place_label(world, id: String) -> String:
	return Places.label(world, id)   # 0.45: a band's camp by its name, never "group:270"
