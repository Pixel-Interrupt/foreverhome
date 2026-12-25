extends SceneTree
## 0.68: one Arena match replayed headless, the timeline printed (who stands where every minute,
## the blows), to read a phone match against its log.
##   godot --headless --path game --script res://tools/arena_replay068.gd -- --playtest /abs/world.json
##       [--bout 3] [--foe band] [--ground field] [--formation shield_wall] [--side 36,41,...]
##       [--stance defensive/magic] [--every 60]

const Defs := preload("res://sim/defs/defs.gd")
const Store := preload("res://sim/save/store.gd")
const Sim := preload("res://sim/sim.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var r := Store.read_world_file(String(args.get("playtest", "")), defs)
	if r.world == null:
		print("FAIL no world")
		quit(1)
		return
	var real = r.world
	var setup := {"ground": String(args.get("ground", "field")), "foe": String(args.get("foe", "band")), "bout": int(args.get("bout", 1)),
			"formation": String(args.get("formation", ""))}
	if args.has("even"):
		setup["even"] = {"band": float(args.even), "caster": float(args.even)}
	if args.has("even_scale"):
		setup["even"] = {"scale": float(args.even_scale)}
	if args.has("side"):
		setup["side"] = Array(String(args.side).split(",")).map(func(s): return int(s))
	var a = Arena.build(real, defs, setup)
	var pc = a.pc_entity()
	if args.has("stance"):
		var st := String(args.stance).split("/")
		pc.stance = {"intent": st[0], "method": st[1]}
	var names := {}
	for f in a.arena.roster:
		names[int(f.id)] = String(f.name)
	print("matching: ", a.arena.matching)
	for f in a.arena.roster:
		print("  %s %s %s/%s arm %d hp %d %s shield %s" % [f.side, f.name, f.get("stance", {}).get("intent", ""), f.get("stance", {}).get("method", ""), int(f.armour), int(f.hp), JSON.stringify(f.get("weapon", {})), f.get("shield", "")])
	var every := int(args.get("every", 60))
	var seen: int = a.events.size()
	var why := ""
	var t := 0
	while t < Arena.BOUT_MOST:
		Sim.run(a, defs, every)
		t += every
		for i in range(seen, a.events.size()):
			var ev: Dictionary = a.events[i]
			if String(ev.kind) in ["attacked", "morale_broke", "killed", "held_back", "fled", "rallied", "gave_ground"]:
				print("  %4d %s %s %s" % [int(ev.t) - int(a.arena.start), ev.kind, ev.who.map(func(x): return names.get(int(x), str(x))), JSON.stringify(ev.data).substr(0, 90)])
		seen = a.events.size()
		var line := "t=%d " % t
		for which in ["you", "foe"]:
			var bits := []
			for id in a.arena.sides[which]:
				var e = a.entities.get(int(id))
				if e != null and e.alive and e.pos != null:
					bits.append("%s(%d,%d)%s%s" % [String(e.name).substr(0, 4), e.pos.x, e.pos.y, "h" if e.combat.get("hold", false) else "", "!" if e.combat.get("panic", false) or e.combat.get("flight", false) else ""])
			line += which + ": " + " ".join(bits) + " | "
		print(line)
		if args.has("debug"):
			var Formations = load("res://sim/systems/formations.gd")
			for id in a.arena.sides.foe:
				var e = a.entities.get(int(id))
				if e == null or not e.alive:
					continue
				var c := {}
				for k in ["target", "hold", "waited", "pressing", "guard", "form", "panic", "flight", "move"]:
					if e.combat.has(k):
						c[k] = e.combat[k]
				var lead = Formations.leader_of(a, defs, e)
				print("    %s %s/%s role %s lead %s form %s place %s fm %s %s" % [e.name, e.stance.intent, e.stance.method, Formations.role(a, defs, e), lead.name if lead != null else "-",
						Formations.formation_of(a, defs, lead), Formations.place_of(a, defs, e), lead.combat.get("fm", {}) if lead != null else {}, JSON.stringify(c)])
		why = Arena.over(a, defs)
		if why != "":
			break
	var s: Dictionary = Arena.summary(a, defs)
	print("OUTCOME ", why, " winner ", s.winner, " secs ", s.seconds)
	for p in s.people:
		print("  %s %s dealt %d taken %d blows %d/%d %s%s" % [p.side, p.name, int(p.dealt), int(p.taken), int(p.landed), int(p.blows), "fell " if p.fell else "", "broke" if p.broke else ""])
	quit(0)
