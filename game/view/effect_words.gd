extends RefCounted
## 1.2 (health_effects_meaning; the designer, playtest of 1.1: the health sheet says what each effect
## on the player means, "Drenched and the like", only those affecting them now): for every status the
## HUD shows (main's `statuses`) and every lasting injury that still changes something (a lost eye),
## one short line in plain words (docs/WRITING.md: what it is and what it means for the player, no
## numbers, no workings). Read from the data's effects where it can be, so new injuries and
## sicknesses get a line of their own. [[label, meaning, how]]: shown "Label: meaning", the label
## coloured by `how` as main's statuses colour them.
## Ties and cost: the same state the status row reads; built when the Health sheet opens.

const Needs := preload("res://sim/systems/needs.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Light := preload("res://sim/systems/light.gd")
const Words := preload("res://sim/core/words.gd")

## An injury's own words, where its effects alone would say it less well.
const INJURY := {
	"lost_eye": "your shots go wide more often",
	"limp": "you walk slowly",
	"broken_arm": "you're slower at every task, and clumsy",
	"deep_cut": "you're slower at every task",
}
const ATTRIBUTE := {"strength": "weaker", "dexterity": "clumsy", "willpower": "less steady"}


static func lines(world, defs, pc) -> Array:
	var out := []
	if pc.ai.has(Needs.Drench.KEY):
		if Needs.Drench.level(pc) >= Needs.Drench.DRENCHED_AT:
			out.append(["Drenched", "soaked through, so the cold bites harder and you warm slowly. Dry off under a roof or by a fire.", "grave"])
		else:
			out.append(["Damp", "you feel the cold more until you dry off.", "bad"])
	for c in pc.conditions:
		var d: Dictionary = defs.get_def("diseases", String(c.id))
		var st: Dictionary = Disease.stage_def(defs, c)
		var treated: bool = c.get("treated", false)
		var kills: bool = float(st.get("effects", {}).get("kills_after_days", 0.0)) > 0.0
		out.append([String(d.get("label", "Sick")), _sick_words(st, treated) + ".", "neutral" if treated else ("grave" if kills else "bad")])
	for inj in pc.injuries:
		var idef: Dictionary = defs.get_def("injuries", String(inj.get("id", "")))
		var w := _injury_words(String(inj.get("id", "")), idef)
		if w == "":
			continue   # (a scar: it changes nothing)
		var treated: bool = inj.get("treated", false)
		var lasting := float(idef.get("heals_after_days", 0.0)) <= 0.0
		var tail := ""
		if not treated and float(idef.get("treat_within_hours", 0.0)) > 0.0:
			tail = " until it's seen to"
		elif treated and not lasting:
			tail = " until it heals"
		out.append([String(idef.get("label", "Hurt")), w + tail + ".", "neutral" if treated else "bad"])
	if Magic.warded(world, pc):
		out.append(["Warded", "a ward turns part of every blow aimed at you.", "good"])
	if not Light.lit(world, pc).is_empty():
		out.append(["Lit", "you carry a light, so you see further in the dark.", "neutral"])
	return out


static func _injury_words(id: String, idef: Dictionary) -> String:
	if INJURY.has(id):
		return String(INJURY[id])
	var eff: Dictionary = idef.get("effects", {})
	var bits := []
	if float(eff.get("capacity", 1.0)) < 1.0:
		bits.append("you're slower at every task")
	if float(eff.get("walk", 1.0)) < 1.0:
		bits.append("you walk slowly")
	if float(eff.get("ranged", 1.0)) < 1.0:
		bits.append("your shots go wide more often")
	for a in eff.get("attribute", {}):
		if int(eff.attribute[a]) < 0 and ATTRIBUTE.has(String(a)):
			bits.append("you're %s" % ATTRIBUTE[String(a)])
	return Words.and_list(bits)


static func _sick_words(st: Dictionary, treated: bool) -> String:
	var fx: Dictionary = st.get("effects", {})
	var bits := []
	if float(fx.get("capacity", 1.0)) < 1.0:
		bits.append("you're slower at everything")
	if float(fx.get("mood", 0.0)) < 0.0:
		bits.append("it wears on your spirits")
	var w := Words.and_list(bits) if not bits.is_empty() else "you feel unwell"
	if treated:
		return w + ", but it's been treated and will pass"
	if float(fx.get("kills_after_days", 0.0)) > 0.0:
		return w + ". Untreated, it can kill you"
	return w

