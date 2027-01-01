extends SceneTree
## 1.6 (teaching_regard): what somebody thinks of whoever taught them something (sim/systems/gratitude.gd). Check names
## (`check_gratitude160.gd::<name>`) are the asks ledger's proof:
##  - what_home_lacks_is_worth_most: medicine is worth most where somebody is sick and nobody heals, less with a healer,
##    least with several;
##  - nothing_against_their_ways: the forge is worth nothing where no iron is worked, or to people set against it; magic
##    nothing to those who won't have it; and both something to people who would use them;
##  - learned_from_you: taught it by the player to the end, they think that much better of the player, once, and
##    Regard says why; a lesson short of the end is a small kindness;
##  - villagers_too: the same from one villager to another, for a skill, a spell, a recipe, and a plan.
##   godot --headless --path game --script res://tools/check_gratitude160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Args := preload("res://tools/args.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Fellowship := preload("res://sim/systems/fellowship.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Regard := preload("res://sim/systems/regard.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
const Gratitude := preload("res://sim/systems/gratitude.gd")
const RegardText := preload("res://view/regard_text.gd")

const UTC := "2026-12-31T00:00:00Z"
const NAMES := ["what_home_lacks_is_worth_most", "nothing_against_their_ways", "learned_from_you", "villagers_too"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in NAMES:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A village not the player's, its people grown, and knowing neither `skills` nor anything of them.
func _there(skills: Array) -> Array:
	var w := World.new()
	w.found(defs, 5, UTC)
	w._defs = defs
	var home := Places.home_id(w, w.pc_entity())
	var best := ""
	for p in w.map.places:
		var pid := String(p.id)
		if pid != home and w.place_ids.has(pid) and (best == "" or Places.members(w, pid).size() > Places.members(w, best).size()):
			best = pid
	var folk: Array = Places.members(w, best).filter(func(m): return m.kind == "person")
	for o in folk:
		for sk in skills:
			o.skills.erase(sk)
		w.opinions.erase(Vector2i(o.id, w.pc))
	_fresh()
	return [w, best, folk]


func _fresh() -> void:
	Fellowship._need_memo = {}
	Bent._memo = {}
	Bent._rev += 1


func what_home_lacks_is_worth_most() -> String:
	var t := _there(["medicine"])
	var w = t[0]
	var folk: Array = t[2]
	if folk.size() < 3:
		return "too few there: %d" % folk.size()
	folk[1].injuries.append({"id": "cut", "at": w.time, "treated": false})
	_fresh()
	var x = folk[0]
	var said := [Gratitude.worth(w, defs, x, "skill:medicine")]
	for i in [2, 1]:
		folk[i].skills["medicine"] = 30.0
		_fresh()
		said.append(Gratitude.worth(w, defs, x, "skill:medicine"))
	print("  medicine: nobody heals and somebody is hurt %.1f, one healer %.1f, two %.1f" % said)
	if not (said[0] > said[1] and said[1] > said[2] and said[2] > 0.0):
		return "%s" % [said]
	return "" if said[0] == Gratitude.MOST or absf(said[0] - Gratitude.KIND.skill * Gratitude.SCARCE[0] * Gratitude.NEEDED) < 0.01 else "needed badly, %.1f" % said[0]


func nothing_against_their_ways() -> String:
	var t := _there(["smithing", "magic"])
	var w = t[0]
	var x = t[2][0]
	var plain := Gratitude.worth(w, defs, x, "skill:smithing")
	if plain <= 0.0:
		return "the forge is worth nothing to anybody"
	var pe = w.entities[int(w.place_ids[t[1]])]
	pe.ai[Covenant.KEY] = {"id": "no_iron", "by": x.id}
	_fresh()
	if Gratitude.worth(w, defs, x, "skill:smithing") != 0.0:
		return "where no iron is worked the forge is worth %.1f" % Gratitude.worth(w, defs, x, "skill:smithing")
	pe.ai.erase(Covenant.KEY)
	# a village wholly given to each theme in turn: what the forge and magic are worth there
	var seen := {}
	for th in Bent.ids(defs):
		_given(w, t[1], String(th))
		seen[String(th)] = [Gratitude.worth(w, defs, x, "skill:smithing"), Gratitude.worth(w, defs, x, "skill:magic")]
	print("  the forge and magic, by what a village is given to: %s" % [seen])
	if not (float(seen.mining[0]) > float(seen.mercantile[0]) and float(seen.mercantile[0]) > 0.0 and float(seen.hunting[0]) == 0.0):
		return "the forge: miners %.1f, traders %.1f, woodland hunters %.1f" % [seen.mining[0], seen.mercantile[0], seen.hunting[0]]
	if float(seen.anti_magic[1]) != 0.0 or float(seen.magic[1]) <= 0.0:
		return "magic to those against it %.1f, to those for it %.1f" % [seen.anti_magic[1], seen.magic[1]]
	return ""


## Makes `pid` given to a theme alone.
func _given(w, pid: String, th: String) -> void:
	w.entities[int(w.place_ids[pid])].ai[Bent.KEY] = {th: 1000}
	_fresh()


func learned_from_you() -> String:
	var t := _there(["medicine"])
	var w = t[0]
	var pc = w.pc_entity()
	var x = t[2][0]
	var worth := roundf(Gratitude.worth(w, defs, x, "skill:medicine"))
	var d: Dictionary = defs.get_def("skills", "medicine")
	pc.skills["medicine"] = 60.0
	var was := Social.opinion(w, x.id, pc.id)
	Fellowship.give(w, defs, pc, x, {"skill": "medicine"}, 1.0)
	var little := Social.opinion(w, x.id, pc.id) - was
	if x.skills.has("medicine") or absf(little - 1.0) > 0.01:
		return "an hour of it: %.1f, knows it %s" % [little, x.skills.has("medicine")]
	was = Social.opinion(w, x.id, pc.id)
	Fellowship.give(w, defs, pc, x, {"skill": "medicine"}, 4.0 * float(d.teaching_hours_to_unlock))
	if not x.skills.has("medicine"):
		return "never learned it"
	var got := Social.opinion(w, x.id, pc.id) - was
	if absf(got - worth - 1.0) > 0.01:
		return "taught it, %.1f better, not %.1f" % [got, worth + 1.0]
	was = Social.opinion(w, x.id, pc.id)
	Fellowship.give(w, defs, pc, x, {"skill": "medicine"}, 4.0)
	if absf(Social.opinion(w, x.id, pc.id) - was - 1.0) > 0.01:
		return "thanked for it twice"
	var why: Array = w.events.filter(func(e): return String(e.kind) == "learned" and int(e.who[0]) == x.id)
	var deed: Dictionary = Regard._deed(w, defs, why[0], x.id, pc.id, t[1], 0.0, {})
	if String(deed.get("k", "")) != "learned" or absf(float(deed.v) - worth) > 0.01:
		return "Regard says %s" % [deed]
	# the player's own lesson, ended: a kindness
	was = Social.opinion(w, x.id, pc.id)
	Tutor.end(w, pc, "improve:medicine", {"type": "tutor", "student": x.id, "since": w.time - 2 * Clock.HOUR, "key": "improve:medicine"})
	return "" if absf(Social.opinion(w, x.id, pc.id) - was - Gratitude.LESSON) < 0.01 else "the player's lesson: %.1f" % (Social.opinion(w, x.id, pc.id) - was)


func villagers_too() -> String:
	var t := _there(["smithing", "magic"])
	var w = t[0]
	var a = t[2][0]
	var b = t[2][1]
	var bits := []
	for sort in [Knowledge.STRUCTURE, Knowledge.PROCESS]:
		for key in Knowledge.learnable(defs):
			if String(key).begins_with(sort) and not Knowledge.knows(w, defs, b, key) and Gratitude.worth(w, defs, b, "plan:" + key) >= 1.0:
				bits.append(key)
				break
	for key in bits:
		var worth := roundf(Gratitude.worth(w, defs, b, "plan:" + key))
		var was := Social.opinion(w, b.id, a.id)
		Knowledge.learn(w, defs, b, key, "taught", a.id)
		if absf(Social.opinion(w, b.id, a.id) - was - worth) > 0.01:
			return "%s: %.1f, not %.1f" % [key, Social.opinion(w, b.id, a.id) - was, worth]
	if bits.size() < 2:
		return "no plan and recipe to teach: %s" % [bits]
	var sp := "light" if defs.has("spells", "light") else String(defs.ids("spells")[0])
	for id in defs.ids("spells"):
		if not Tutor._is_dark(defs, id):
			sp = id
			break
	var worth := roundf(Gratitude.worth(w, defs, b, "spell:" + sp))
	var was := Social.opinion(w, b.id, a.id)
	Magic.learn(w, defs, b, sp, a.id)
	var got := Social.opinion(w, b.id, a.id) - was
	print("  %s, and the spell %s: %.0f" % [bits, sp, got])
	if absf(got - worth) > 0.01:
		return "a spell: %.1f, not %.1f" % [got, worth]
	was = Social.opinion(w, a.id, b.id)
	Knowledge.learn(w, defs, a, String(bits[0]), "studied")
	return "" if Social.opinion(w, a.id, b.id) == was else "thanked for nothing"
