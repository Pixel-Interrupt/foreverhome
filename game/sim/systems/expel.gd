extends RefCounted
## 0.96: telling someone to leave a village (the designer: "the notification was 'You've broken its
## covenant once too often. Ylliel told Mabel to leave Isolation'. I didn't break the covenant, Mabel
## did. And I didn't ask Mabel to leave."; "village leaders should be given the option of kicking
## people out").
##
##  - **Who tells** (`teller`): the player never speaks for themself. One of those who saw it who is
##    not the player, else the village's head when that is not the player, else anyone else of the
##    village. Covenant.act, Bent.on_cast, and Bent's day's turn all ask here.
##  - **The player heads the village** (`ask`): a villager who breaks its covenant once too often (or
##    is seen casting where magic is not wanted) is not told by anyone: the player gets a card, a
##    petition of kind "expel" (Petitions' modal sheet): "Mabel has broken Isolation's covenant three
##    times." Tell them to leave (Covenant.tell / Bent.tell, the player as the one who told), or Let
##    it go (their count starts again; they think LET_GO_THANKS better of the player, the rest of the
##    village's grown people LET_GO_GRUMBLE less). Left unanswered, it is let go, without the thanks.
##    Held on `pc.ai.expel_ask` while another petition waits (asked from Petitions.hour).
##  - **A head tells someone to leave** (`refusal`, `tell`; the `expel` command, a Talk row): any
##    grown member of the head's own village. Bent's UNWELCOME with `hd` and its leave_days: they
##    move out at the day's turn after (Bent._unwelcome_day → drive_out: a refuge, else wandering).
##    The one told thinks TOLD_REGARD less of the head, their partners, friends, and close kin
##    KIN_REGARD less (fading as any grudge does: Social.drift). NPC heads expel through the
##    covenant and Bent, and (0.97) by this same rule, rarely, one most of the village dislikes
##    (`day`, below).
## Ties and cost: Petitions (the card, the lapse), Covenant's breach count, Bent's UNWELCOME and
## drive_out, Social's regard and its drift, Trouble's decider. Nothing per tick; one dictionary
## read an hour while an ask is held.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")

const KIND := "expel"
const HELD := "expel_ask"       # pc.ai: {e, p, cov | spell, lives, n} while another petition waits
const UNEASE := "res://sim/systems/unease.gd"
const PRY_WORDS := {"study": "studying the buildings", "magic": "trying magic", "store": "hanging about the stores", "scout": "looking the stores over"}
const HOURS := 24               # the card waits a day
const LET_GO_THANKS := 8.0      # let go: the one let off thinks this much better of the head
const LET_GO_GRUMBLE := 2.0     # ...and each other grown one of the village this much less
const TOLD_REGARD := 25.0       # told to leave by the head: they think this much less of them
const KIN_REGARD := 10.0        # ...their partners, friends, and close kin this much less


static func _bent():
	return Lazy.l("res://sim/systems/bent.gd")


static func _trouble():
	return Lazy.l("res://sim/systems/trouble.gd")


## Who tells `e` to go from `pid`: one of `seen` who is not the player, else the village's head when
## not the player (nor `e`), else anyone else of the village; null when there is nobody.
static func teller(world, defs, pid: String, e, seen: Array = []):
	for o in seen:
		if o != null and o.id != world.pc and o != e:
			return o
	var dec = _trouble().decider(world, defs, pid) if world.place_ids.has(pid) else null
	if dec != null and dec.id != world.pc and dec != e:
		return dec
	for o in Places.members(world, pid):
		if o.kind == "person" and o.alive and o != e and o.id != world.pc:
			return o
	return null


## Whether the player is the one who decides for `pid` (and `e` is not the player).
static func player_decides(world, defs, pid: String, e) -> bool:
	if e == null or e.id == world.pc or not world.place_ids.has(pid):
		return false
	var dec = _trouble().decider(world, defs, pid)
	return dec != null and dec.id == world.pc


# --- the card --------------------------------------------------------------------------------------

## The player heads `pid`: `e` would be told to leave; ask the player (now, or once the petition slot
## is free). `why`: {cov: covenant id} or {spell: id}, and lives (whether `e` lives there), n.
static func ask(world, defs, e, pid: String, why: Dictionary) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.alive:
		return
	var p := {"kind": KIND, "need": KIND, "from": int(e.id), "nm": String(e.name), "who": int(e.id), "place": pid,
			"far_name": Places.label(world, pid), "lives": bool(why.get("lives", false)), "n": int(why.get("n", 1)), "hours": HOURS}
	if why.has("cov"):
		p["cov"] = String(why.cov)
	elif why.has("pry"):   # 1.6: a stranger prying (systems/unease.gd)
		p["pry"] = String(why.pry)
	else:
		p["spell"] = String(why.get("spell", ""))
	var Petitions = Lazy.l("res://sim/systems/petitions.gd")
	var waiting: Dictionary = Petitions.pending(world)
	if String(waiting.get("kind", "")) == KIND and int(waiting.get("who", -1)) == int(e.id):
		return   # (already asked about them: the answer waits)
	if world.skipping or not waiting.is_empty():
		pc.ai[HELD] = p
		return
	Petitions.arrive(world, defs, p)


## A held ask, once nothing else is being asked (Petitions.hour).
static func ask_held(world, defs) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.ai.has(HELD):
		return
	var Petitions = Lazy.l("res://sim/systems/petitions.gd")
	if world.skipping or not Petitions.pending(world).is_empty():
		return
	var p: Dictionary = pc.ai[HELD]
	pc.ai.erase(HELD)
	if pc.alive and stale(world, defs, p) == "":
		Petitions.arrive(world, defs, p)


static func owns(kind: String) -> bool:
	return kind == KIND


## Gone stale: they are dead or gone from it, the player no longer heads it, or someone told them already.
static func stale(world, defs, p: Dictionary) -> String:
	var e = world.entities.get(int(p.get("who", -1)))
	var pid := String(p.get("place", ""))
	if e == null or not e.alive:
		return "%s is dead." % String(p.get("nm", "They"))
	if not world.place_ids.has(pid):
		return "%s is no more." % String(p.get("far_name", "The village"))
	if bool(p.get("lives", false)) and Places.home_id(world, e) != pid:
		return "%s has left %s." % [String(e.name), Places.label(world, pid)]
	if not player_decides(world, defs, pid, e):
		return "You don't head %s now." % Places.label(world, pid)
	var u = e.ai.get(_bent().UNWELCOME)
	if u is Dictionary and String(u.get("p", "")) == pid:
		return "%s has been told to go already." % String(e.name)
	return ""


static func _times(n: int) -> String:
	return {1: "once", 2: "twice", 3: "three times", 4: "four times", 5: "five times"}.get(n, "%d times" % n)


static func words(world, _defs, p: Dictionary) -> String:
	var nm := String(p.get("nm", "Someone"))
	var at := String(p.get("far_name", "the village"))
	if p.has("cov"):
		var Covenant = Lazy.l("res://sim/systems/covenant.gd")
		var c: Dictionary = Covenant.LIST.get(String(p.cov), {})
		return "%s has broken %s's covenant %s%s. As its head, it is yours to say whether they go." % [nm, at, _times(int(p.get("n", 3))),
				(" (%s)" % String(c.words)) if c.has("words") else ""]
	if p.has("pry"):
		return "%s, a stranger, has been %s in %s, and people are uneasy about it. They've been asked their business already. As its head, it is yours to say whether they go." % [
				nm, PRY_WORDS.get(String(p.pry), "prying"), at]
	return "%s was seen casting in %s, which will have no magic. As its head, it is yours to say whether they go." % [nm, at]


static func lapse_words(_p: Dictionary) -> String:
	return "Leave it unanswered and it is let go."


static func options(world, defs, p: Dictionary) -> Array:
	var ok: bool = stale(world, defs, p) == ""
	var hc: Dictionary = _bent().cfg(defs).get("hostile", {})
	var nm := String(p.get("nm", "them"))
	var go: String
	if bool(p.get("lives", false)):
		go = "%s moves out within %d days. They think less of you for it." % [nm, int(hc.get("leave_days", 3))]
	else:
		go = "%s is barred from %s for %d days. They think less of you for it." % [nm, String(p.get("far_name", "it")), Lazy.l(UNEASE).BARRED_DAYS if p.has("pry") else int(hc.get("banished_days", 60))]
	var stay: String = ("Their count starts again. %s thinks better of you; the rest of the village a little less." % nm) if p.has("cov") \
			else ("%s stays. They think better of you; the rest of the village a little less." % nm)
	return [{"id": "tell", "label": "Tell them to leave", "can": ok, "sub": go},
			{"id": "let_go", "label": "Let it go", "can": true, "sub": stay}]


static func answered(world, defs, p: Dictionary, choice: String) -> void:
	if stale(world, defs, p) != "":
		return
	var e = world.entities.get(int(p.get("who", -1)))
	var pid := String(p.get("place", ""))
	var pc = world.pc_entity()
	var lives: bool = bool(p.get("lives", false))
	if choice == "tell":
		if p.has("cov"):
			Lazy.l("res://sim/systems/covenant.gd").tell(world, defs, e, pid, String(p.cov), pc, lives, true)
		elif p.has("pry"):
			Lazy.l(UNEASE).tell(world, defs, e, pid, String(p.pry), pc)
		else:
			_bent().tell(world, defs, e, pid, String(p.get("spell", "")), pc, lives, true)
		return
	# let go (or left unanswered): their count starts again
	var Covenant = Lazy.l("res://sim/systems/covenant.gd")
	var b = e.ai.get(Covenant.BROKE)
	if b is Dictionary and String(b.get("p", "")) == pid:
		b["n"] = 0
	if choice != "let_go":
		return
	Social.shift(world, e.id, pc.id, LET_GO_THANKS)
	for o in Places.members(world, pid):
		if o.kind == "person" and o.alive and o != e and o != pc and _trouble()._grown(world, defs, o):
			Social.shift(world, o.id, pc.id, -LET_GO_GRUMBLE)
	world.record("let_go", [pc.id, e.id], {"place": pid, "cov": String(p.get("cov", "")), "spell": String(p.get("spell", ""))}, true)


# --- a head tells someone to leave -------------------------------------------------------------------

## Why `head` can't tell `e` to leave their village ("" when they can).
static func refusal(world, defs, head, e) -> String:
	if head == null or e == null or e.kind != "person" or not e.alive or e == head:
		return "There's nobody to send away."
	var home := Places.home_id(world, head)
	if home == "" or not world.place_ids.has(home) or Places.is_group_home(home):
		return "You have no village to send them from."
	if _trouble().decider(world, defs, home) != head:
		return "Only the head of %s can tell anyone to leave it." % Places.label(world, home)
	if Places.home_id(world, e) != home:
		return "%s doesn't live in %s." % [String(e.name), Places.label(world, home)]
	if e.ai.has("undead") or e.ai.has("trader"):
		return "%s isn't one of the village." % String(e.name)
	if not _trouble()._grown(world, defs, e):
		return "A child goes where their family goes."
	var u = e.ai.get(_bent().UNWELCOME)
	if u is Dictionary and String(u.get("p", "")) == home:
		return "%s has been told to go already." % String(e.name)
	return ""


## Those who take it ill along with `e`: their partners, friends, and close kin, living.
static func near_ones(world, e) -> Array:
	var out := []
	var ids := {}
	for t in ["partner", "friend"]:
		for b in Social.bonds_of(world, e.id, t):
			var o = world.entities.get(Social.other(b, e.id))
			if o != null and o.kind == "person" and o.alive and not ids.has(o.id):
				ids[o.id] = true
				out.append(o)
	var Couples = Lazy.l("res://sim/systems/couples.gd")
	for o in Places.members(world, Places.home_id(world, e)):
		if o.kind == "person" and o.alive and o != e and not ids.has(o.id) and Couples.kin(world, e, o):
			ids[o.id] = true
			out.append(o)
	return out


## `head` tells `e` to leave their village: Bent's UNWELCOME with `hd` and its leave_days. "" or why not.
## `extra`: more for the event (0.97: `disliked` when a head sends away one most of the village dislikes).
static func tell(world, defs, head, e, extra := {}) -> String:
	var why := refusal(world, defs, head, e)
	if why != "":
		return why
	var home := Places.home_id(world, head)
	var hc: Dictionary = _bent().cfg(defs).get("hostile", {})
	e.ai[_bent().UNWELCOME] = {"p": home, "n": 1, "t": world.time, "hd": 1,
			"until": world.time + int(hc.get("leave_days", 3)) * Clock.DAY}
	Social.shift(world, e.id, head.id, -TOLD_REGARD)
	for o in near_ones(world, e):
		if o != head:
			Social.shift(world, o.id, head.id, -KIN_REGARD)
	var pc = world.pc_entity()
	var mine: bool = head.id == world.pc or e.id == world.pc or (pc != null and Places.home_id(world, pc) == home)
	var data := {"place": home, "lives": true, "hd": 1}
	data.merge(extra)
	world.record("told_to_leave", [head.id, e.id], data, mine)
	return ""


# --- 0.97: an NPC head sends away one most of the village dislikes -------------------------------------
# The designer (2026-12-21): "NPC heads send away someone most of the village dislikes, rarely, by the
# player's rule." Once a day (Bands.day, live and in a skip) each lived village not headed by the
# player has a hash of the place and the day under CHANCE (a tenth: about ten days after it turns
# against someone), and none sent away in the last REST_DAYS (a year): then each grown member is
# weighed by the others' regard of them (world.opinions, the grown of the village, the head among
# them): at least MIN_OTHERS others (in a household of three a quarrel is not a verdict), their mean
# regard DISLIKE_MEAN or less, more than half of them at DISLIKE_EACH or less, and the head one of
# those. The worst so judged (lowest mean; the lowest id breaks a tie) is told to leave by the head
# through `tell`, the player's own rule: Bent's UNWELCOME `hd` with its leave_days, the regard it
# costs the head, and the event `told_to_leave` (`disliked`). Why -20: regard runs -100..100 and
# drifts half a point a day to nothing, a chat is +3, a broken word or a theft seen -10 to -20, being
# told to leave -25; a mean of -20 across most of a village is a dislike held by many and kept, not
# one quarrel. The player too may be the one sent away (parity), told by a toast, with the same days
# to go; a village the player heads is never judged for them (the Talk row is theirs).
# Ties and cost: Trouble.decider, the regard table, `tell` (Bent's UNWELCOME and drive_out), the
# place entity's `ai.expel_day`. Cost: a hash a village a day; a tenth of villages a day read
# n x (n - 1) regards (a dozen grown people: 132 dictionary reads).
const CHANCE := 0.1
const REST_DAYS := 60          # a year between one village's sendings away
const MIN_OTHERS := 3
const DISLIKE_MEAN := -20.0
const DISLIKE_EACH := -10.0
const LAST := "expel_day"      # the place entity's ai: the day it last sent someone away


## Once a day (Bands.day).
static func day(world, defs) -> void:
	var d := Clock.day(world.time)
	var chance := roundi(CHANCE * 1000.0)
	for p in world.map.places:
		var pid := String(p.id)
		if not world.place_ids.has(pid) or Places.is_group_home(pid):
			continue
		if absi(hash([pid, d, "expel"])) % 1000 >= chance:
			continue   # (not today: the cheap test first)
		judge(world, defs, pid)


## One village weighed today (the day passed its hash): the one sent away, or null.
static func judge(world, defs, pid: String):
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	var d := Clock.day(world.time)
	if pe == null or (pe.ai.has(LAST) and d - int(pe.ai[LAST]) < REST_DAYS):
		return null
	var head = _trouble().decider(world, defs, pid)
	if head == null or head.id == world.pc or not head.alive:
		return null
	var e = disliked(world, defs, pid, head)
	if e == null or tell(world, defs, head, e, {"disliked": 1}) != "":
		return null
	pe.ai[LAST] = d
	return e


## The grown member of `pid` most of the rest dislike (see above), or null.
static func disliked(world, defs, pid: String, head):
	var grown: Array = Places.members(world, pid).filter(func(m): return m.kind == "person" and m.alive and not m.ai.has("undead") and not m.ai.has("trader") and _trouble()._grown(world, defs, m))
	if grown.size() < MIN_OTHERS + 1:
		return null
	var best = null
	var best_mean := 0.0
	for e in grown:
		if e == head:
			continue
		var low := 0
		var sum := 0.0
		for o in grown:
			if o == e:
				continue
			var v: float = Social.opinion(world, o.id, e.id)
			sum += v
			if v <= DISLIKE_EACH:
				low += 1
		var mean := sum / float(grown.size() - 1)
		if mean > DISLIKE_MEAN or low * 2 <= grown.size() - 1 or Social.opinion(world, head.id, e.id) > DISLIKE_EACH:
			continue
		if best == null or mean < best_mean or (mean == best_mean and e.id < best.id):
			best = e
			best_mean = mean
	return best
