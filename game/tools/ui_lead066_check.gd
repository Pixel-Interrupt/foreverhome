extends SceneTree
## Lead them out on the real screen (0.66, sim/systems/sally.gd; view/main.gd `_open_band_card`,
## `_sally_rows`): a band camps and asks; the petition's Refuse is tapped; the band's card opens with
## a "Lead them out" row (how many come, the odds); a band member's Talk sheet has it too; tapped,
## the household follows; Do → Here then has Go home, and tapping it lets them go.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_lead066_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run, not headless): the card, the band's sheet, the followers on the map.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Story := preload("res://sim/systems/story.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Rows := preload("res://tools/ui_rows065.gd")

var m
var n := 0
var failed := 0
var on := {}
var fs := []
var walk := 0


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _shot(name: String) -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i < 0 or i + 1 >= args.size() or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(String(args[i + 1]).path_join(name + ".png"))


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The sheet's button whose text begins with `words` (a compact row's text is its words · time).
func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and b.is_visible_in_tree():
			return b
	return null


## The household by the player, awake, able, in the bubble (as a household called together is).
func _gather(w, defs, pc) -> void:
	for mm in Places.members(w, Places.home_id(w, pc)):
		if mm != pc and mm.alive and Sally.why_not(w, defs, mm, pc) in ["", "too far off", "asleep", "in a fight"]:
			if mm.pos == null or maxi(absi(mm.pos.x - pc.pos.x), absi(mm.pos.y - pc.pos.y)) > 3:
				mm.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
			mm.tier = 1
			mm.action = null
			mm.combat = {}
			mm.stance = {"intent": "defensive", "method": "melee"}


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	match n:
		5:
			if is_instance_valid(m.title):
				m.title.queue_free()
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = 1 << 40
			if m.sheet.visible:
				m.sheet.close()
			var home := Places.home_id(w, pc)
			var st = Places.stores(w, defs, Places.area(w, home))[0]
			Inventory.add(st.storage, "coin", 300)
			w.ledger_change("coin", 300)
			Prosperity._memo = {}
			pc.ai.erase("petition")
			var hr: int = Clock.hour(w.time)
			if hr < 8 or hr > 17:   # (by day: a band is gone out to by daylight, and the pictures read)
				w.time += ((24 + 10 - hr) % 24) * Clock.HOUR - w.time % Clock.HOUR
			check("no band refused yet: no Lead them out", Sally.refused_band(w, pc).is_empty())
			if not Story._fire_greedy(w, defs, home, "greedy", {"n": 3}):
				check("a band camps", false, "none")
				_finish()
				return true
			for o in Story.state(w, home).on:
				if o.has("g") and String(o.get("stage", "")) == "camped":
					on = o
			var g = w.entities.get(int(on.g))
			Petitions.arrive(w, defs, {"kind": "greedy", "from": int(on.get("lead", -1)), "nm": String(g.name), "on": int(on.id), "want": int(on.want),
					"group": String(g.name), "log": int(on.id), "n": int(on.n), "place": home})
			_gather(w, defs, pc)
			m._open_petition()
		8:
			check("the petition is open", m.sheet.visible and _button("Refuse") != null, m.sheet._title.text if m.sheet.visible else "closed")
			_shot("demand_before")
			var rf = _button("Refuse")
			rf.pressed.emit()
			rf.pressed.emit()   # (0.69.1: a second tap decides it)
		13:
			_gather(w, defs, pc)
		14:
			check("refused: the band's card opens", m.sheet.visible and m.sheet._title.text.begins_with("Refused"), m.sheet._title.text if m.sheet.visible else "closed")
			var b = _button("Lead them out")
			fs = Sally.followers_for(w, defs, pc)
			check("the card has Lead them out", b != null and not b.disabled, "%s" % b)
			check("its chips: how many come and the odds", b != null and Rows.has_chip(b, "belonging", str(fs.size()), "") and Rows.chips(b).size() == 2
					and Rows.chips(b)[1][1].ends_with("%"), "%s, %d come" % [Rows.chips(b), fs.size()])
			check("some of the household would come", fs.size() >= 1, "%d: %s" % [fs.size(), Places.members(w, Places.home_id(w, pc)).map(func(x): return "%s %s" % [x.name, Sally.why_not(w, defs, x, pc)])])
			_shot("demand_card_lead")
			m.sheet.close()
		17:
			var one = w.entities.get(int(on.members[0]))
			m._open_talk(one, "about")   # (1.3, talk_sheet_redo: a refused band's rows are on the About tab)
		19:
			_gather(w, defs, pc)
		20:
			check("a band member's sheet has Lead them out too", _button("Lead them out") != null, m.sheet._title.text)
			_shot("band_sheet")
			var lo = _button("Lead them out")
			lo.pressed.emit()
			lo.pressed.emit()   # (0.69.1: a second tap sets out)
		24:
			check("tapped: the sally is under way", not pc.ai.get("sally", {}).is_empty(), "%s" % pc.ai.get("sally", {}))
			var following := fs.filter(func(f): return int(f.ai.get("follow", {}).get("l", -1)) == pc.id)
			check("the household follows", following.size() == fs.size() and fs.size() > 0, "%d of %d" % [following.size(), fs.size()])
			if m.sheet.visible:
				m.sheet.close()
			# walk the player toward the camp, the followers with them
			var at := Sally.band_spot(w, on, pc.pos)
			var to: Vector2i = pc.pos + (at - pc.pos) / 2
			to = Places.free_beside(w, Rect2i(to, Vector2i.ONE), pc.pos)
			m._command({"type": "walk_to", "x": to.x, "y": to.y})
		_:
			if n > 24 and walk < 20:
				walk += 1
				Sim.run(w, defs, 60)
				for id in defs.ids("needs"):
					pc.needs[id] = 100.0
				return false
			if walk == 20 and n < 1000:
				walk += 1
				m.map_view.refresh()
				return false
			if walk == 21:
				walk += 1
				var near := fs.filter(func(f): return f.pos != null and maxi(absi(f.pos.x - pc.pos.x), absi(f.pos.y - pc.pos.y)) <= Sally.FOLLOW_NEAR + 3)
				check("on the way, they keep near", near.size() == fs.size(), "%s at %s" % [fs.map(func(f): return f.pos), pc.pos])
				return false
			if walk >= 22 and walk < 30:
				walk += 1
				return false
			if walk == 30:
				walk += 1
				_shot("followers_map")
				m._open_do_menu()
				return false
			if walk >= 31 and walk < 36:
				walk += 1
				return false
			if walk == 36:
				walk += 1
				var gh = _button("Go home")
				check("Do → Here has Go home", gh != null, m.sheet._title.text if m.sheet.visible else "closed")
				_shot("here_go_home")
				if gh != null:
					gh.pressed.emit()
				return false
			if walk >= 37 and walk < 40:
				walk += 1
				return false
			if walk == 40:
				check("Go home: nobody out", pc.ai.get("sally", {}).is_empty() and fs.all(func(f): return not f.ai.has("follow") and f.ai.has("homeward")),
						"%s" % pc.ai.get("sally", {}))
				_finish()
				return true
	return false
