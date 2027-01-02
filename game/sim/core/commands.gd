extends RefCounted
## Everything the player (or a headless script) can do to the world, as plain data:
## the phone's buttons and a test scenario drive exactly the same code.
##   Commands.apply(world, defs, {"type": "walk_to", "x": 60, "y": 128}) -> "" or why not
##
##   walk_to {x, y}     plan a route; it is walked while time runs (hold to continue)
##   walk_dir {dx, dy}  one step that way (the d-pad); a walk with a "dir" keeps its time
##                      between steps, so the screen re-issues it each step while held
##   stop               forget the route
##   set_alight {structure}   0.77: put a building beside you to the torch (systems/burning.gd); fight_fire {structure}
##                      beats at one alight; raze {place?} burns every building of a village; salt_earth {place?} salts a
##                      razed one's ground (systems/salt.gd); charge_lantern {structure, spell?} casts into a glow-lantern;
##                      rebuild {structure} lays a plan to raise a burned building again on its ruin
##   pitch              0.62: put up the tent you carry where you stand (systems/tents.gd); strike {structure?} packs one beside you
##   hitch {cart, animal?}, unhitch {cart}   1.5: a cow to an oxcart beside you, or off it (systems/oxcarts.gd); then board
##   board {raft?}      0.62: onto a raft beside you (systems/rafts.gd): walk_dir/walk_to then go over the water; leave_raft steps off
##   take_aboard {of}   0.77: someone beside you aboard your boat; put_ashore {of} lets them off; set_heading {dx, dy} a longship off along the water
##   advance {seconds}  run time forward (holding the button); a multiple of Sim.TICK
##   sleep              the one clock jump: sleep where you stand until rested (or woken)
##   satisfy {need}     eat, drink...: use what's at hand for a need (its satisfied_by
##                      property): the ground (drink from a stream) or what you carry
##   work {process, repeat, target?}   start a process (gather, cook...); it runs while time runs,
##                      round after round if repeat, until stopped or no longer possible;
##                      target is the animal the work is for (milking or slaughtering one tapped)
##   store {item, qty}  put items into a store next to you (the hut); take {item, qty} back
##                      (0.38 playtest: `at` names the structure beside you, e.g. a nest: eggs only)
##   equip_tool {item}  0.54.2: hold that tool (one at a time; "" puts it away). Work takes up the best one carried
##   feed_fire {qty, fire?, from?, item?}   put fuel (firewood) on a fire next to you (0.79: `from`, a store of your home beside
##                      you: what the pack lacks comes from it; 0.85: `item`, that fuel only)
##   burn {item, qty}   0.57: writing (a plan, a poisoner's notes) put in a lit fire beside you: gone for good
##   place_plan {structure, x, y}   plan a building with its top-left there
##   upgrade {structure}            0.46: plan a standing building's raising to its better kind, where it stands (systems/upgrades.gd)
##   build {plan}       deliver materials from the pack and work on a plan next to you
##   cancel_plan {plan} remove a plan; delivered materials come back
##   ask {of, request}  ask someone next to you: chat, help, teach:<skill>, work, hand_over, treat, trade
##   end_partner {of}   0.56: end a partnership with someone who lives apart (beyond the map, or elsewhere), without blame
##   ask_stay {of}      0.49: "Could I stay the night?": let in to their household's dwellings until noon (systems/doors.gd)
##   trade {of, give, take}   offer someone next to you `give` ({item: qty} from the pack) for `take`
##                      ({item: qty} from their pack, and their home store when they're at home); they
##                      accept when it's worth it to them (systems/trade.gd) and the items move
##   stance {intent, method}   how to fight (data/intents, data/methods); the character does the rest
##   attack {target}    start a fight with an entity within reach of the stance (an animal to hunt it)
##   join_fight         0.62.1: into the fight of your side within sight (Combat.join): the foe your stance picks
##   treat {target}     treat someone's fresh injuries (needs Medicine); yourself without a target
##   cast {spell, target?, from?}   a spell you know (data/spells): a utility spell on yourself or someone within
##                      its range, paying its cost at once; a combat spell = method magic and attack the target;
##                      `from` (dark magic, knowing the dark art): the person within its reach who pays the price instead
##   experiment {spell} try to work out a spell alone (magic2): hours by a fire, the learn cost win or lose
##   choose_bolt {spell}   0.42: the bolt the Magic method throws while its price can be paid (else the hardest that can)
##   flee               the Flee button: intent flee, method kept
##   lead {do: leave}   leave the group you belong to, when someone else leads it (slice 6; 0.79: founding
##                      a company and leading it by hand are gone)
##   succeed {heir}     after the player character's death: an eligible heir takes over (0.51: of their
##                      home, an earlier character's, or a household they were bound to: Succession.heirs)
##   rename_place {place, name}   0.51: give the village you live in (or head) a new name (systems/villages.gd)
##   found_village {name}   0.83: a village of your own where you sleep, far from any other, once it draws enough
##                      (systems/strikeout.gd); {not_yet: true} puts the asking off for a week
##   declare_bent {theme}   0.54: the head of a village says what it is about ("We are farmers"); "" takes it back (systems/bent.gd)
##   set_covenant {covenant}   0.84: the head of a village sets the covenant it keeps; "" keeps none (systems/covenant.gd)
##   leave_village      0.84: leave your village and be homeless (systems/covenant.gd)
##   expel {of}            0.96: as your village's head, tell one of it to leave (systems/expel.gd)
##   challenge_head {of}   0.84: challenge your village's head by the test its ways set (systems/covenant.gd)
##   new_character {place?, name?, pc?} a new playthrough: a stranger arrives and is the player character from now (0.70: at `place`, one of its people with a bed)
##   skip_years {years} the years pass with no player (the day step), then a stranger arrives
##   wait {hours}       run time forward 1-24 hours (tools and tests)
##   feast              hold a feast at a lit hearth at home (0.39, systems/comfort.gd): varied food
##                      for everyone there, from the pack and the stores at home
##   name_animal {animal, name}   0.57: a name of your own for your household's cat, or your companion dog
##   pact {do, to, tithe?, pact?}   0.69: a head's pact with another village (systems/pacts.gd): do offer (we protect them, for
##                      a tithe), ask (they protect us), ally, demand (a tithe by threat), at `tithe` (5-25) of `to`'s
##                      head, who answers by their weighing (the player, when they head it, by petition); end or withhold {pact}
##   flag {x, y, note}  0.67: a flag on the map with a short note (systems/flags.gd); unflag {id} takes it away
##   lead_animal {animal, all?}   0.50.3: take an animal of your household beside you on a rope (all: every grown one
##                      of its kind in its pen); it follows, and is let go in the next pen of home you lead it to
##   let_go {animal}    0.50.3: off the rope where it stands
## Once the character is dead, the world is over (Vertical Slice 1) and nothing is accepted.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Places := preload("res://sim/systems/places.gd")   # 0.38: the soonest to spoil
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")
const Building := preload("res://sim/systems/building.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Light := preload("res://sim/systems/light.gd")
const Succession := preload("res://sim/systems/succession.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Kindness := preload("res://sim/systems/kindness.gd")   # 0.16: favours and gifts
const Theft := preload("res://sim/systems/theft.gd")   # 0.22: whose store it is
const Groups := preload("res://sim/systems/groups.gd")   # slice 6: leaving a group

## 0.67 (the designer: "In a fight I shouldn't be able to use the d-pad. I pick a stance, click
## fight, and everything at that point is automatic - the only two things I can do is toggle fight
## off to pause, and change stance"): what moves someone by hand, refused while they are in a fight
## (a command the AI gives, `ai`, is its own: a follower's walk is never mid-fight).
const FIGHT_STILL := ["walk_to", "walk_dir", "board", "leave_raft", "set_heading", "take_aboard"]
const IN_A_FIGHT := "In a fight your stance moves you: change it, or tap Fight to pause."

## How the screen talks about meeting a need through a property.
const VERBS := {"nutrition": ["eat", "to eat"], "hydration": ["drink", "to drink"]}


## `who` (an entity id) acts; without it, the player character. The NPCs' AI uses the very
## same commands (design pillar 2: same rules for everyone) and marks them "ai": true.
## Advancing time is the player's alone, and ends with the player character's life.
static func apply(world, defs, cmd: Dictionary) -> String:
	var player = world.pc_entity()
	var pc = world.entities.get(int(cmd.who), null) if cmd.has("who") else player
	if pc == null or pc.kind != "person":
		return "no such person"
	if cmd.get("type", "") == "new_character":  # a new playthrough: allowed alive or dead
		var at := String(cmd.get("place", ""))   # 0.70: the village they start in (none: the line's, as a stranger)
		if at != "":
			var why: String = Newcomer.start_refusal(world, defs, at)
			if why != "":
				return why
		Newcomer.arrive(world, defs, at, String(cmd.get("name", "")), cmd.get("pc") if cmd.get("pc") is Dictionary else {})   # 0.94: a name of the player's own (cleaned), and as they made them (people, look, aim)
		return ""
	if cmd.get("type", "") == "skip_years":  # the years pass, then a new character: allowed alive or dead
		var years = cmd.get("years", 100)
		if not _is_num(years) or int(years) < 1 or int(years) > 1000:
			return "skip_years: years should be 1 to 1000"
		Skip.skip_years(world, defs, int(years))
		return ""
	if cmd.get("type", "") == "succeed":  # the other thing the player can do once their character is dead
		var heir = world.entities.get(int(cmd.get("heir", -1)))
		if heir == null or heir.kind != "person":
			return "Succeed whom?"
		return Succession.succeed(world, defs, heir)
	if not pc.alive:
		return "%s is dead." % pc.name
	if cmd.get("type", "") in ["advance", "wait"] and not player.alive:
		return "%s is dead." % player.name
	if pc.get("in_break") and not cmd.get("ai", false) and cmd.get("type", "") not in ["advance", "wait"]:
		return "%s isn't listening: %s" % [pc.name, pc.break_state.get("why", "a mental break")]
	if cmd.get("type", "") in FIGHT_STILL and not cmd.get("ai", false) and not pc.combat.is_empty():
		return IN_A_FIGHT   # 0.67: in a fight nobody is walked by hand: the stance and the formation move them
	match cmd.get("type", ""):
		"walk_to":
			if not (_is_num(cmd.get("x")) and _is_num(cmd.get("y"))):
				return "walk_to needs x and y"
			var to := Vector2i(int(cmd.x), int(cmd.y))
			if not world.map.in_bounds(to):
				return "That's beyond the edge of the land."
			if not world.map.walkable(to) and not Lazy.l("res://sim/systems/rafts.gd").aboard(pc):
				return "You can't walk onto %s." % defs.get_def("terrain", world.map.terrain_at(to)).label.to_lower()
			if to == pc.pos:
				pc.action = null
				return ""
			if Lazy.l("res://sim/systems/rafts.gd").aboard(pc):   # 0.62: on a raft, a route over the water (systems/rafts.gd)
				return Lazy.l("res://sim/systems/rafts.gd").walk_to(world, defs, pc, to)
			var Roads = Lazy.l("res://sim/systems/roads.gd")
			if pc.action != null and pc.action.type == "walk" and not pc.action.path.is_empty() \
					and Roads.dest(pc.action) == to:
				return ""  # already on the way there: keep going (the step under way isn't lost)
			var Doors = Lazy.l("res://sim/systems/doors.gd")   # 0.49: not into a dwelling shut to them, nor through one
			var inside = world.dwelling_at(to)
			if inside != null and inside != world.dwelling_at(pc.pos) and Doors.is_shut(world, defs, inside, pc):
				return Doors.shut_words(world, defs, inside)
			var path: Array = Doors.route(world, defs, pc, pc.pos, to)
			if path.is_empty():
				return "There's no way there from here."
			if not cmd.get("ai", false):   # 0.62.1: a walk asked for by hand is the whole way, a stage after another
				var stages := 0
				while path[-1] != to and stages < Roads.MAX_STAGES:
					var more: Array = Doors.route(world, defs, pc, path[-1], to)
					if more.is_empty():
						break
					path.append_array(more)
					stages += 1
			var steps := []
			for p: Vector2i in path:
				steps.append([p.x, p.y])
			pc.action = {"type": "walk", "path": steps, "progress": 0}
			if path[-1] != to:   # 0.62.1: a stage of a longer way (systems/roads.gd): where it is going
				pc.action["to"] = [to.x, to.y]
			return ""
		"walk_dir":
			if not (_is_num(cmd.get("dx")) and _is_num(cmd.get("dy"))):
				return "walk_dir needs dx and dy"
			var dir := Vector2i(clampi(int(cmd.dx), -1, 1), clampi(int(cmd.dy), -1, 1))
			if dir == Vector2i.ZERO:
				return "walk_dir needs a direction"
			var next: Vector2i = pc.pos + dir
			var Rafts = Lazy.l("res://sim/systems/rafts.gd")   # 0.62: aboard a raft, the water is the way (systems/rafts.gd)
			var afloat := ""
			if Rafts.aboard(pc) and not Rafts.at_helm(pc):   # 0.77: one of a crew: the helm steers
				return "You're aboard: the helm steers."
			if Rafts.aboard(pc):
				afloat = Rafts.step_refusal(world, defs, pc, pc.pos, next)
				if afloat == Rafts.ASHORE and bool(cmd.get("stay_aboard", false)):
					# 0.63 (playtest: holding the pad down a channel, "when the water ended she stepped off
					# and walked on (raft left 2 tiles back) with no stop or word"): a step asked for while
					# the pad is still held from the water stops where the raft grounds; the next press steps off
					afloat = Rafts.AGROUND
				elif afloat == Rafts.ASHORE:   # on over land from a beached raft: step off it, and walk on
					afloat = Rafts.leave(world, defs, pc)
				elif afloat == "":
					afloat = "afloat"
			var ok: bool
			var shut := ""
			if afloat != "":
				ok = afloat == "afloat"
				shut = "" if ok else afloat
			else:
				ok = world.map.walkable(next) and (dir.x == 0 or dir.y == 0 \
						or (world.map.walkable(pc.pos + Vector2i(dir.x, 0)) and world.map.walkable(pc.pos + Vector2i(0, dir.y))))
				if ok:   # 0.49: a dwelling shut to them is walked round, not into (systems/doors.gd)
					shut = Lazy.l("res://sim/systems/doors.gd").step_refusal(world, defs, pc, pc.pos, next)
					ok = shut == ""
			var step := [[next.x, next.y]] if ok else []
			var a = pc.action
			if a != null and a.type == "walk" and a.has("dir"):
				a.dir = [dir.x, dir.y]
				a.path = step
			else:
				pc.action = {"type": "walk", "path": step, "progress": 0, "dir": [dir.x, dir.y]}
			if ok:
				pc.action.erase("blocked")
				pc.action.erase("why")
			else:
				pc.action["blocked"] = true
				pc.action["progress"] = 0
				if shut != "":
					pc.action["why"] = shut
				else:
					pc.action.erase("why")
			return "" if ok else (shut if shut != "" else "Can't go that way.")
		"stop":
			pc.action = null
			return ""
		"pitch":   # 0.62: a carried tent put up where you stand (systems/tents.gd)
			return Lazy.l("res://sim/systems/tents.gd").begin_pitch(world, defs, pc)
		"strike":   # 0.62: a tent beside you packed back into the pack
			return Lazy.l("res://sim/systems/tents.gd").begin_strike(world, defs, pc, int(cmd.get("structure", -1)) if _is_num(cmd.get("structure")) else -1)
		"board":   # 0.62: onto a raft beside you (systems/rafts.gd)
			var bw: String = Lazy.l("res://sim/systems/rafts.gd").board(world, defs, pc, int(cmd.get("raft", -1)) if _is_num(cmd.get("raft")) else -1, bool(cmd.get("steal", false)))   # 0.88: someone else's boat only with `steal`
			if bw == "":
				Lazy.l("res://sim/systems/rafts.gd").band_aboard(world, defs, pc)   # 0.83.1: your band comes aboard with you
			return bw
		"hitch", "unhitch":   # 1.5 (systems/oxcarts.gd): a cow of yours to a cart beside you, or off it
			var Cart = Lazy.l("res://sim/systems/oxcarts.gd")
			var hs = null
			for st in world.structures:
				if _is_num(cmd.get("cart")) and int(st.id) == int(cmd.cart):
					hs = st
			if hs == null:
				return "There's no cart here."
			if cmd.type == "unhitch":
				return Cart.unhitch(world, defs, pc, hs)
			return Cart.hitch(world, defs, pc, hs, world.entities.get(int(cmd.animal)) if _is_num(cmd.get("animal")) else Cart.hitchable(world, defs, pc, hs))
		"leave_raft":   # 0.62: off the raft, which stays where it is
			return Lazy.l("res://sim/systems/rafts.gd").leave(world, defs, pc)
		"take_aboard":   # 0.77: someone beside you aboard your boat (a housemate or one of your band who agrees)
			if not _is_num(cmd.get("of")):
				return "take_aboard needs of"
			return Lazy.l("res://sim/systems/rafts.gd").seat(world, defs, pc, world.entities.get(int(cmd.of)))
		"put_ashore":   # 0.77: one of your crew off onto the bank
			if not _is_num(cmd.get("of")):
				return "put_ashore needs of"
			return Lazy.l("res://sim/systems/rafts.gd").put_ashore(world, defs, pc, world.entities.get(int(cmd.of)))
		"set_heading":   # 0.77: a longship off that way along the water, steering itself
			if not (_is_num(cmd.get("dx")) and _is_num(cmd.get("dy"))):
				return "set_heading needs dx and dy"
			return Lazy.l("res://sim/systems/rafts.gd").set_heading(world, defs, pc, Vector2i(clampi(int(cmd.dx), -1, 1), clampi(int(cmd.dy), -1, 1)))
		"advance":
			var s = cmd.get("seconds")
			if not _is_num(s) or int(s) <= 0 or int(s) > Clock.DAY or int(s) % Sim.TICK != 0:
				return "advance: seconds should be a multiple of %d, up to a day" % Sim.TICK
			Sim.run(world, defs, int(s))
			return ""
		"relax":   # 0.31+ (playtest: "options to just rest a bit"): an hour or so sitting quietly, awake
			var why := sleep_refusal(world, defs, pc)
			if why != "":
				return why
			var hours: float = clampf(float(cmd.get("hours", 1.0)), 0.25, 4.0)
			pc.action = {"type": "relax", "since": world.time, "until": world.time + int(hours * Clock.HOUR)}
			if bool(cmd.get("begin", false)):
				return ""   # 0.46: the screen runs it a slice a frame (rest_some)
			rest_some(world, defs, pc, int(pc.action.until))
			return ""
		"sleep":
			var asleep: bool = pc.action != null and pc.action.type == "sleep"
			if not asleep:
				var why := sleep_refusal(world, defs, pc)
				if why != "":
					return why
				Sim.start_sleep(world, pc, false)
				Lazy.l("res://sim/systems/covenant.gd").on_sleep(world, defs, pc)   # 0.84: a village's covenant against sleeping out in winter
				if float(cmd.get("hours", 0.0)) > 0.0:   # 0.31+: a nap
					pc.action["until"] = world.time + int(float(cmd.hours) * Clock.HOUR)
				elif bool(cmd.get("morning", false)):   # 1.3 (sleep_until_morning): not woken rested before first light
					pc.action["morning"] = Sleep.next_morning(defs, world.time)
			if pc != player:
				return ""  # others just lie down; only the player's sleep jumps the clock
			if bool(cmd.get("begin", false)):
				return ""   # 0.46: the screen runs the night a slice a frame (rest_some, to night_limit)
			if Sleep.owing and bool(cmd.get("ai", false)):
				Sleep.owed = night_limit(world, defs)   # 0.74: their AI lay them down: the minute runs it on in parts (Sim.Minute)
				return ""
			rest_some(world, defs, pc, night_limit(world, defs))
			return ""
		"satisfy":
			return _satisfy(world, defs, pc, String(cmd.get("need", "")))
		"work":
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Work.start(world, defs, pc, String(cmd.get("process", "")), bool(cmd.get("repeat", false)), int(cmd.get("target", -1)))
		"equip_tool":  # 0.54.2: one tool held at a time (systems/tools.gd); item "" puts it away
			return Lazy.l("res://sim/systems/tools.gd").equip(defs, pc, String(cmd.get("item", "")))
		"drop":  # 0.15: put things down where you stand (a pile; it goes when it's empty)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			if Lazy.l("res://sim/systems/rafts.gd").aboard(pc):   # 0.62: a pile on the water would be no one's to reach
				return "Not from the raft: step off it first."
			var pile = pile_at(world, defs, pc.pos)
			if pile == null:
				var kind := loose_kind(defs)
				if kind == "":
					return "There's nowhere to put things down."
				if Inventory.count(pc.inventory, String(cmd.get("item", ""))) == 0:
					return "%s isn't carrying that." % pc.name
				pile = world.add_structure(defs, kind, pc.pos)
			var put := cmd.duplicate()
			put["type"] = "store"
			var why := _store_take(world, defs, pc, put)
			clear_empty_piles(world, defs)
			return why
		"store", "take":
			var st_why := _store_take(world, defs, pc, cmd)
			if st_why == "" and cmd.type == "store":
				Lazy.l("res://sim/systems/catching.gd").put_away(world, pc)   # 1.6 (success_catches): seen by those about
			return st_why
		"force_chest", "carry_chest", "set_chest":   # 0.99 (systems/chest.gd): break a chest open, take one up whole, set one down
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var Chest = Lazy.l("res://sim/systems/chest.gd")
			if cmd.type == "set_chest":
				return Chest.set_down(world, defs, pc)
			if not _is_num(cmd.get("at", null)):
				return "%s: at is a chest's id" % cmd.type
			var ch = Chest.by_id(world, int(cmd.at))
			if cmd.type == "force_chest":
				return Chest.force(world, defs, pc, ch, bool(cmd.get("steal", false)))
			return Chest.carry(world, defs, pc, ch, bool(cmd.get("steal", false)))
		"band_take", "band_give":   # 0.83.2: from or into a band-mate's pack beside you (Orders.band_mates)
			return _band_pass(world, defs, pc, cmd)
		"put_away":   # 0.58: the pack put away, each thing where it belongs (Buildings.put_away_all)
			Lazy.l("res://sim/systems/catching.gd").put_away(world, pc)
			return _put_away_all(world, defs, pc)
		"feed_fire":
			var q = cmd.get("qty", 1)
			if not _is_num(q) or int(q) < 1:
				return "feed_fire: qty should be 1 or more"
			var into = null  # slice 6: `fire` names the structure to feed (a forge beside a hut), else the nearest
			if cmd.has("fire"):
				for s in world.structures:
					if s.id == int(cmd.fire):
						into = s
				if into == null:
					return "That fire is gone."
			var pile = null   # 0.79: `from`, a store of their home beside them: what the pack lacks comes from it (a hut's woodpile)
			if cmd.has("from"):
				for s in world.structures:
					if s.id == int(cmd.from) and s.has("storage"):
						pile = s
				# (0.99.1: a store of home beside them, or any pile or store at hand that isn't someone else's)
				if pile == null or not Fire.touches(defs, pile, pc.pos) or (not Places.home_area(world, pc).has_point(Vector2i(int(pile.pos[0]), int(pile.pos[1]))) and not pile in Lazy.l("res://sim/systems/work.gd").at_hand(world, defs, pc)):
					return "That store isn't within reach."
			var fuel_item := String(cmd.get("item", ""))   # 0.85: one fuel only (firewood, or charcoal kept for smelting)
			if fuel_item != "" and not defs.has("items", fuel_item):
				return "That doesn't burn."   # (1.3: whether it burns on this fire is Fire.feed's: charcoal on a lantern only)
			return Fire.feed(world, defs, pc, int(q), into, pile, fuel_item)
		"burn":  # 0.57 (playtest: "I should be able to burn plans, and things like poisoners' notes, in the fire so no one else can get them")
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var bq = cmd.get("qty", 1)
			if not _is_num(bq) or int(bq) < 1:
				return "burn: qty should be 1 or more"
			return Fire.burn(world, defs, pc, String(cmd.get("item", "")), int(bq), String(cmd.plan) if cmd.get("plan") is String else null)   # (0.68: `plan`, which written plan)
		"place_plan":
			if not (_is_num(cmd.get("x")) and _is_num(cmd.get("y"))):
				return "place_plan needs structure, x and y"
			var unplanned: String = Lazy.l("res://sim/systems/plans.gd").place_refusal(defs, pc, String(cmd.get("structure", ""))) if defs.has("structures", String(cmd.get("structure", ""))) else ""
			if unplanned != "":   # 0.35: a building whose plan you don't know, or haven't the skill for
				return unplanned
			var placed_why: String = Building.place(world, defs, String(cmd.get("structure", "")), Vector2i(int(cmd.x), int(cmd.y)), pc.id)
			if placed_why == "" and String(cmd.get("structure", "")) == "shrine":
				Lazy.l("res://sim/systems/covenant.gd").act(world, defs, pc, "stones", Vector2i(int(cmd.x), int(cmd.y)))   # 0.84: a covenant against standing stones
			if placed_why == "" and bool(cmd.get("listed", false)):
				pc.ai["last_build"] = String(cmd.structure)   # 1.7.1 (last_building_first): Build lists it first
			return placed_why
		"upgrade":   # 0.46: a hut raised to a stone house where it stands (systems/upgrades.gd)
			if not _is_num(cmd.get("structure")):
				return "upgrade needs structure"
			var Upgrades = Lazy.l("res://sim/systems/upgrades.gd")
			return Upgrades.place(world, defs, pc, Upgrades.structure(world, int(cmd.structure)))
		"set_alight", "fight_fire", "charge_lantern", "rebuild":   # 0.77: a building put to the torch, a fire fought, a glow-lantern charged, a burned building raised again (systems/burning.gd)
			if not _is_num(cmd.get("structure")):
				return "%s needs structure" % String(cmd.type)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var Burning = Lazy.l("res://sim/systems/burning.gd")
			match String(cmd.type):
				"set_alight":
					return Burning.set_alight(world, defs, pc, int(cmd.structure))
				"fight_fire":
					return Burning.fight(world, defs, pc, int(cmd.structure))
				"charge_lantern":
					return Burning.charge(world, defs, pc, int(cmd.structure), String(cmd.get("spell", "")))
				_:
					var Wear = Lazy.l("res://sim/systems/wear.gd")
					return Wear.lay_rebuild(world, defs, pc, Wear.structure(world, int(cmd.structure)))
		"raze", "salt_earth":   # 0.77: every building of the village you stand in put to the torch; a razed village's ground salted
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var here := String(cmd.get("place", Lazy.l("res://sim/systems/burning.gd").place_near(world, pc.pos)))
			if String(cmd.type) == "raze":   # 1.3 (band_raze; the designer: the one-tap raze "a bit OP"): a raiding band's order now
				return "Burn it building by building with a torch, or lead a raiding band and order it razed."
			return Lazy.l("res://sim/systems/salt.gd").salt_place(world, defs, pc, here)
		"mend", "clear_ruin":   # 0.47: a worn building mended, a ruin cleared away (systems/wear.gd): a plan laid over it
			if not _is_num(cmd.get("structure")):
				return "%s needs structure" % String(cmd.type)
			var Wear = Lazy.l("res://sim/systems/wear.gd")
			var ws = Wear.structure(world, int(cmd.structure))
			return Wear.lay_mend(world, defs, pc, ws) if String(cmd.type) == "mend" else Wear.lay_clear(world, defs, pc, ws)
		"build":
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var pid = cmd.get("plan")
			if pid == null:
				var near: Array = Building.plans_near(world, defs, pc)   # 0.63: the newest beside them
				if near.is_empty():
					return "There's no building plan next to you."
				pid = near[0].id
			return Building.start(world, defs, pc, int(pid))
		"ask":
			var target = world.entities.get(int(cmd.get("of", -1)))
			if target == null or target.kind != "person" or target == pc:
				return "Ask whom?"
			return Requests.ask(world, defs, pc, target, String(cmd.get("request", "")))
		"set_open":   # 0.45: a building's hospitality (systems/hospitality.gd)
			if not _is_num(cmd.get("structure")):
				return "set_open needs structure, key and on"
			return Lazy.l("res://sim/systems/hospitality.gd").set_open(world, defs, pc, int(cmd.structure), String(cmd.get("key", "")), bool(cmd.get("on", false)))
		"ask_chore":   # 0.43: from the chore board, a housemate asked to see to a chore (systems/chore_list.gd)
			var target = world.entities.get(int(cmd.get("of", -1)))
			if target == null or target.kind != "person" or target == pc:
				return "Ask whom?"
			return Lazy.l("res://sim/systems/chore_list.gd").ask(world, defs, pc, target, String(cmd.get("chore", "")))
		"take_chore":   # 0.95: from the chore board, the player sees to a chore themselves (a flag marks it)
			if pc.id != world.pc:
				return "Only you take chores on from the board."
			return Lazy.l("res://sim/systems/chore_list.gd").take(world, defs, pc, String(cmd.get("place", "")), String(cmd.get("chore", "")))
		"drop_chore":
			Lazy.l("res://sim/systems/chore_list.gd").drop(world, pc)
			return ""
		"practise":  # 0.25: a round of a lesson's minigame: `score` 0..1 (Sim.practise)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var s = cmd.get("score", 0.0)
			if not _is_num(s):
				return "practise: score should be a number from 0 to 1"
			var res: Dictionary = Lazy.l("res://sim/sim.gd").practise(world, defs, pc, float(s))
			return "" if bool(res.ok) else String(res.why)
		"dismantle":  # 0.23: take down something built (systems/dismantle.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var target = null
			for st in world.structures:
				if int(st.id) == int(cmd.get("structure", -1)):
					target = st
			return Lazy.l("res://sim/systems/dismantle.gd").dismantle(world, defs, pc, target)
		"lay_to_rest", "pick_up", "set_down", "see_to_dead":  # 0.45: graves (systems/graves.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var Graves = Lazy.l("res://sim/systems/graves.gd")
			match String(cmd.type):
				"lay_to_rest":
					return Graves.lay(world, defs, pc, world.entities.get(int(cmd.get("body", -1))), String(cmd.get("marker", "headstone")), bool(cmd.get("here", false)))   # 0.83.3: `here`, where they lie
				"see_to_dead":
					var why: String = Graves.see_to_refusal(world, pc)
					if why == "" and Graves.see_to_all(world, defs, pc) == 0:
						why = "There's no open ground here for the graves."
					return why
				"pick_up":
					var thing = null
					for st in world.structures:
						if int(st.id) == int(cmd.get("structure", -1)):
							thing = st
					return Graves.pick_up(world, defs, pc, thing)
			return Graves.set_down(world, defs, pc)
		"move_graves":  # 0.96: the village's head moves its burial ground, its marker to x, y (systems/graves.gd)
			if not _is_num(cmd.get("x")) or not _is_num(cmd.get("y")):
				return "move_graves needs x and y"
			return Lazy.l("res://sim/systems/graves.gd").move_ground(world, defs, pc, String(cmd.get("place", "")), Vector2i(int(cmd.x), int(cmd.y)))
		"call_off_graves":  # 0.97: the head calls off the move of its burial ground (systems/graves.gd)
			return Lazy.l("res://sim/systems/graves.gd").call_off(world, defs, pc, String(cmd.get("place", "")))
		"favour", "gift":  # 0.16: something handed over for nothing (systems/kindness.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var target = world.entities.get(int(cmd.get("of", -1)))
			if target == null or target.kind != "person" or target == pc:
				return "Give it to whom?"
			if cmd.type == "favour":
				return Kindness.favour(world, defs, pc, target, String(cmd.get("what", "")))
			var grade = cmd.get("q", -1)  # 0.30: which grade of it; without, the plainest carried
			if not _is_num(grade) or int(grade) < -1 or int(grade) > 2:
				return "gift: q is a grade, 0 to 2"
			return Kindness.gift(world, defs, pc, target, String(cmd.get("item", "")), int(grade), _en_of(cmd))
		"ask_stance":  # 0.41: ask someone to fight differently (systems/stances.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var target = world.entities.get(int(cmd.get("of", -1)))
			if target == null or target.kind != "person" or target == pc or not target.alive:
				return "Ask whom?"
			if pc.pos == null or target.pos == null or (target.pos - pc.pos).length() > 1.5:
				return "Walk over to %s first." % target.name
			return Lazy.l("res://sim/systems/stances.gd").ask(world, defs, pc, target, String(cmd.get("intent", "")), String(cmd.get("method", "")))
		"end_partner":  # 0.56: a partner who lives apart, let go without blame (systems/settling.gd)
			var other = world.entities.get(int(cmd.get("of", -1)))
			return Lazy.l("res://sim/systems/settling.gd").let_go(world, defs, pc, other)
		"offer_service", "serve_hand":  # 0.59: services offered to a village (systems/services.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var target = world.entities.get(int(cmd.get("of", -1)))
			var Services = Lazy.l("res://sim/systems/services.gd")
			if cmd.type == "serve_hand":
				return Services.hand_over(world, defs, pc, target)
			var sw = cmd.get("for", -1)   # 0.60: the one the need is for (never "who": that names who acts)
			return Services.offer(world, defs, pc, target, String(cmd.get("kind", "")), String(cmd.get("task", "")), int(sw) if _is_num(sw) else -1)
		"ask_stay":  # 0.49: "Could I stay the night?" (systems/doors.gd; also `ask {request: "ask_stay"}`)
			var target = world.entities.get(int(cmd.get("of", -1)))
			if target == null or target.kind != "person" or target == pc:
				return "Ask whom?"
			return Requests.ask(world, defs, pc, target, "ask_stay")
		"offer_teach":  # 0.82: offering to teach (systems/tutor.gd): {of, what: "skill:<id>" | "spell:<id>" | "plan:<key>"}
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/tutor.gd").offer(world, defs, pc, world.entities.get(int(cmd.get("of", -1))), String(cmd.get("what", "")))
		"ask_news":  # 0.38: "Ask what's new" (systems/news.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var target = world.entities.get(int(cmd.get("of", -1)))
			if target == null or target.kind != "person" or target == pc or not target.alive:
				return "Ask whom?"
			if pc.pos == null or target.pos == null or (target.pos - pc.pos).length() > 1.5:
				return "Walk over to %s first." % target.name
			if _asleep(target):   # 1.7 (sleepers_not_asked)
				return "%s is asleep." % target.name
			world._defs = defs
			Lazy.l("res://sim/systems/news.gd").ask(world, defs, pc, target)
			return ""
		"trade":  # slice 5: barter (systems/trade.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var target = world.entities.get(int(cmd.get("of", -1)))
			if target == null or target.kind != "person" or target == pc:
				return "Trade with whom?"
			var Cart = Lazy.l("res://sim/systems/oxcarts.gd")   # 1.5: each side's cart at hand is dealt out of
			var mine: Dictionary = Cart.open(world, defs, pc)
			var theirs: Dictionary = Cart.open(world, defs, target)
			var said: String = Trade.offer(world, defs, pc, target, cmd.get("give", {}), cmd.get("take", {}))
			Cart.shut(world, defs, target, theirs)
			Cart.shut(world, defs, pc, mine)
			return said
		"cancel_plan":
			return Building.cancel(world, defs, pc, int(cmd.get("plan", -1)))
		"formation":   # 0.67: the formation the side someone leads fights in (systems/formations.gd); "" leaves it to them (an NPC's nature; the player's: Loose)
			var fk := String(cmd.get("key", ""))
			if fk != "" and not defs.has("formations", fk):
				return "no formation \"%s\"" % fk
			if fk == "":
				pc.ai.erase("formation")
			else:
				pc.ai["formation"] = fk
			Lazy.l("res://sim/systems/formations.gd").forget()
			return ""
		"stance":
			var st_why: String = Combat.set_stance(world, defs, pc, String(cmd.get("intent", pc.stance.get("intent", "defensive"))),
					String(cmd.get("method", pc.stance.get("method", "melee"))))
			if st_why == "":
				pc.ai.erase("card")   # 0.75: an intent or method chosen is a preset: the card is put by
			return st_why
		"flee":
			var fl_why: String = Combat.set_stance(world, defs, pc, "flee", String(pc.stance.get("method", "melee")))
			if fl_why == "":
				pc.ai.erase("card")
			return fl_why
		"card_save":   # 0.75 (systems/cards.gd): keep a stance card ({slot: -1 new, card: {...}})
			return Lazy.l("res://sim/systems/cards.gd").save(world, defs, pc, (int(cmd.slot) if _is_num(cmd.get("slot")) else -1), cmd.get("card"))
		"card_remove":
			return Lazy.l("res://sim/systems/cards.gd").remove(world, pc, (int(cmd.slot) if _is_num(cmd.get("slot")) else -1))
		"card_use":   # {slot}: fight by that card from now on (-1: by the bar's stance)
			return Lazy.l("res://sim/systems/cards.gd").use(world, defs, pc, (int(cmd.slot) if _is_num(cmd.get("slot")) else -1))
		"wake":   # 0.45 (systems/rouse.gd): shake a sleeper beside you awake
			var Rouse = Lazy.l("res://sim/systems/rouse.gd")
			var sleeper = world.entities.get(int(cmd.get("of", -1)))
			var why: String = Rouse.refusal(world, pc, sleeper)
			if why != "":
				return why
			Rouse.wake(world, defs, sleeper, pc)
			return ""
		"rouse":   # 0.45: a shout that wakes the household within earshot
			var Rouse = Lazy.l("res://sim/systems/rouse.gd")
			var why: String = Rouse.house_refusal(world, defs, pc)
			if why != "":
				return why
			Rouse.house(world, defs, pc)
			return ""
		"attack":
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var target = world.entities.get(int(cmd.get("target", -1)))
			if target == null or target == pc or not target.kind in ["person", "animal"]:
				return "Attack what?"
			if not target.alive:
				return "%s is already dead." % target.name
			if target.pos == null or target.tier != 1 or Combat.dist(target.pos, pc.pos) > Combat.NEAR:
				return "%s is too far away." % target.name
			Combat.engage(world, defs, pc, target)
			return ""
		"join_fight":   # 0.62.1: the Fight toggle with your side fighting within sight (Combat.side_fight)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Combat.join(world, defs, pc)
		"lead_out":   # 0.66: out against the band whose demand was refused, with whoever will come (systems/sally.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/sally.gd").lead_band(world, defs, pc, int(cmd.get("on", -1)) if _is_num(cmd.get("on", -1)) else -1)
		"order":   # 0.79: the band you lead out under one order: follow, feed, camp, break, wait, free (systems/orders.gd)
			if cmd.has("band"):   # 0.80: to a band sent to help your place: follow, defend, home (systems/defend.gd)
				return Lazy.l("res://sim/systems/defend.gd").aid_order(world, defs, pc, int(cmd.band) if _is_num(cmd.band) else -1, String(cmd.get("o", "")))
			return Lazy.l("res://sim/systems/orders.gd").give(world, defs, pc, String(cmd.get("o", "")))
		"sally_join":   # 0.98: a housemate's sally asks you along: go or stay (systems/sally.gd)
			return Lazy.l("res://sim/systems/sally.gd").answer_invite(world, defs, String(cmd.get("choice", "")))
		"recall":   # 0.66: called off: those led out go home
			if not pc.ai.has("sally"):
				return "Nobody is out with %s." % ("you" if pc.id == world.pc else pc.name)
			Lazy.l("res://sim/systems/sally.gd").end(world, defs, pc, "recalled")
			return ""
		"defend":   # 0.69: the head of a place called on answers: send fighters (`ids`), come yourself, or refuse (systems/defend.gd); a sleeping head is woken for it
			var dids: Array = cmd.get("ids", []) if cmd.get("ids", []) is Array else []
			return Lazy.l("res://sim/systems/defend.gd").answer(world, defs, pc, int(cmd.get("call", -1)) if _is_num(cmd.get("call", -1)) else -1,
					String(cmd.get("choice", "")), dids)
		"trip_set":   # 0.67: what you are going to do, a band of your own for it (systems/trip.gd)
			return Lazy.l("res://sim/systems/trip.gd").set_trip(world, defs, pc, String(cmd.get("k", "")), String(cmd.get("to", "")))
		"set_project":   # 1.0: the head of a village sets its project (systems/projects.gd)
			return Lazy.l("res://sim/systems/projects.gd").set_by(world, defs, pc, String(cmd.get("k", "")))
		"back_project":   # 1.6: what you would have your village do, in one you don't head (systems/backing.gd)
			return Lazy.l("res://sim/systems/backing.gd").back(world, defs, pc, String(cmd.get("k", "")))
		"settle_found":   # 1.7: a band that struck out with an oxcart founds its village here (systems/settlers.gd)
			var spid: String = Lazy.l("res://sim/systems/settlers.gd").found(world, defs, pc, String(cmd.get("name", "")))
			return "" if world.place_ids.has(spid) else spid
		"trip_where":   # 0.91: the band still gathering sent somewhere else of its kind
			return Lazy.l("res://sim/systems/trip.gd").set_where(world, defs, pc, String(cmd.get("to", "")))
		"band_permanent", "camp_move", "band_found", "band_join", "band_demand", "band_challenge", "band_ask":   # 0.92: the permanent band (systems/camp_band.gd)
			var CB = Lazy.l("res://sim/systems/camp_band.gd")
			match String(cmd.type):
				"band_permanent":
					return CB.make_permanent(world, defs, pc) if pc.id == world.pc else "Only you lead a band of your own for good."
				"camp_move":
					return CB.move_here(world, defs, pc)
				"band_found":
					var fpid = CB.found(world, defs, pc, String(cmd.get("name", "")))
					return "" if world.place_ids.has(String(fpid)) else String(fpid)
				"band_join":
					return CB.join_village(world, defs, pc, String(cmd.get("place", "")))
				"band_demand":
					return CB.demand(world, defs, pc, String(cmd.get("place", "")))
				"band_challenge":
					return CB.challenge(world, defs, pc)
				_:
					var bt = world.entities.get(int(cmd.get("of", -1))) if _is_num(cmd.get("of", -1)) else null
					return CB.ask(world, defs, pc, bt)
			return ""
		"take_kit":   # 0.92.1: the player's kit for the band's trip from home's stores, offered (systems/trip_kit.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/trip_kit.gd").take(world, defs, pc)
		"trip_cancel":   # 0.67: the band breaks up (or, out, goes home)
			return Lazy.l("res://sim/systems/trip.gd").cancel(world, defs, pc)
		"ask_join":   # 0.67: ask someone beside you to join your band (their answer: event trip_asked)
			var jt = world.entities.get(int(cmd.get("of", -1))) if _is_num(cmd.get("of", -1)) else null
			return Lazy.l("res://sim/systems/trip.gd").ask(world, defs, pc, jt)
		"join_party":   # 1.2 (work_parties): join the work party of someone beside you (systems/parties.gd)
			var jp = world.entities.get(int(cmd.get("of", -1))) if _is_num(cmd.get("of", -1)) else null
			if jp == null or not jp.alive:
				return "Nobody there."
			return Lazy.l("res://sim/systems/parties.gd").join(world, defs, pc, jp)
		"pay_healer":   # 1.7: what the player owes for healing (systems/cure.gd)
			return Lazy.l("res://sim/systems/cure.gd").player_pays(world, defs, pc, world.entities.get(int(cmd.get("of", -1)) if _is_num(cmd.get("of", -1)) else -1))
		"hire_guard":   # 1.6: a mercenary for the trading band the player gathers (systems/escort.gd)
			return Lazy.l("res://sim/systems/escort.gd").take_on(world, defs, int(cmd.get("of", -1)) if _is_num(cmd.get("of", -1)) else -1)
		"trip_drop":   # 0.67: let someone of your band go, before setting out
			var dt = world.entities.get(int(cmd.get("of", -1))) if _is_num(cmd.get("of", -1)) else null
			return Lazy.l("res://sim/systems/trip.gd").drop(world, defs, pc, dt)
		"set_out":   # 0.67: lead the band out; a head leaves `stand_in` (an id of the household) in charge
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/trip.gd").set_out(world, defs, pc, int(cmd.get("stand_in", -1)) if _is_num(cmd.get("stand_in", -1)) else -1)
		"pact":   # 0.69: a head's pact with another village's head (systems/pacts.gd): offer, ask, ally, demand; end, withhold
			var Pacts = Lazy.l("res://sim/systems/pacts.gd")
			var pdo := String(cmd.get("do", ""))
			if pdo == "end":
				return Pacts.end_by(world, defs, pc, int(cmd.get("pact", -1)) if _is_num(cmd.get("pact", -1)) else -1)
			if pdo == "withhold":
				return Pacts.withhold(world, defs, pc, int(cmd.get("pact", -1)) if _is_num(cmd.get("pact", -1)) else -1)
			if pdo == "reeve":   # 0.85: send a reeve for their dues (Pacts.send_reeve)
				return Pacts.send_reeve(world, defs, pc, String(cmd.get("to", "")))
			return Pacts.ask(world, defs, pc, pdo, String(cmd.get("to", "")), int(cmd.get("tithe", 0)) if _is_num(cmd.get("tithe", 0)) else 0)
		"light":  # 0.12: light a torch or lantern from the pack
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Light.light(world, defs, pc, String(cmd.get("item", "")))
		"douse":
			return Light.douse(world, pc)
		"answer":  # 0.12: the player's answer to an offer (systems/offers.gd)
			return Offers.answer(world, defs, bool(cmd.get("accept", false)))
		"petition":  # 0.39: the player's answer to a petition (systems/petitions.gd)
			return Lazy.l("res://sim/systems/petitions.gd").answer(world, defs, String(cmd.get("choice", "")))
		"call":  # 0.12: call someone over from across the yard; they may not come
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var called = world.entities.get(int(cmd.get("target", -1)))  # ("who" is the actor key)
			if called == null or called.kind != "person" or called == pc:
				return "Call whom?"
			return Requests.call_over(world, defs, pc, called)
		"treat":
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var patient = world.entities.get(int(cmd.get("target", pc.id)))
			if patient == null or patient.kind != "person":
				return "Treat whom?"
			var treated: String = Injuries.treat(world, defs, pc, patient)
			if treated == "" and patient.ai.has("cure") and Lazy.l("res://sim/systems/cure.gd").player_did(world, defs, pc, patient):
				pass   # 1.7: they came to be healed, and pay for it
			elif treated == "":
				Injuries.thank_healer(world, defs, pc, patient)   # 0.40: the travelling healer
			return treated
		"dose":  # 0.46: a remedy drunk or put on, yourself or someone beside you (systems/remedies.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var dosed = world.entities.get(int(cmd.get("target", pc.id)))
			var dose_err: String = Lazy.l("res://sim/systems/remedies.gd").give(world, defs, pc, dosed, String(cmd.get("item", "")))
			if dose_err == "" and not pc.combat.is_empty():   # 0.89: a dose given in a fight is the round (never needed: a hurt fighter drinks by themself)
				pc.combat["next"] = maxi(int(pc.combat.get("next", 0)), world.time) + int(defs.config.combat.round_seconds)
			return dose_err
		"take_apart":  # 0.46: a made thing taken apart for some of its materials (systems/unmake.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/unmake.gd").begin(world, defs, pc, String(cmd.get("item", "")), String(cmd.plan) if cmd.get("plan") is String else "")   # (0.72: `plan`, which written plan)
		"set_goal":  # 0.31+: what the player is living for (systems/purpose.gd)
			return Lazy.l("res://sim/systems/purpose.gd").take_up(world, defs, pc, String(cmd.get("goal", "")), String(cmd.get("skill", "")))
		"lead_animal":  # 0.50.3: an animal of your household on a rope, to another pen (Livestock.lead)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var led = Lazy.l("res://sim/systems/livestock.gd").lead(world, defs, pc, world.entities.get(int(cmd.get("animal", -1))), bool(cmd.get("all", false)))
			return led if led is String else ""
		"flag":  # 0.67: a flag on the map with a short note (systems/flags.gd)
			var Flags = Lazy.l("res://sim/systems/flags.gd")
			if pc.id != world.pc:
				return "Flags are the player's own marks."
			var why: String = Flags.refusal(world, int(cmd.get("x", -1)), int(cmd.get("y", -1)), String(cmd.get("note", "")))
			if why != "":
				return why
			Flags.place(world, int(cmd.x), int(cmd.y), String(cmd.note))
			return ""
		"unflag":  # 0.67: a flag taken away
			return "" if Lazy.l("res://sim/systems/flags.gd").remove(world, int(cmd.get("id", -1))) else "There's no such flag."
		"name_animal":  # 0.57: a name for your cat, or the dog that follows you (Livestock.give_name)
			return Lazy.l("res://sim/systems/livestock.gd").give_name(world, defs, pc, world.entities.get(int(cmd.get("animal", -1))), String(cmd.get("name", "")))
		"let_go":  # 0.50.3: off the rope, where it stands
			return Lazy.l("res://sim/systems/livestock.gd").let_go(world, defs, pc, world.entities.get(int(cmd.get("animal", -1))))
		"feed_pet":  # 0.72: a keeper feeds their hungry pet from the pack or the stores at home (systems/pets.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/pets.gd").feed(world, defs, pc, world.entities.get(int(cmd.get("animal", -1))))
		"spotted":  # 0.94: what the player does about a poisoning they saw (systems/parity.gd)
			if pc.id != world.pc:
				return "Only you can answer that."
			return Lazy.l("res://sim/systems/parity.gd").answer(world, defs, pc, String(cmd.get("choice", "")))
		"pet_call":  # 0.72: the player's answer to a starving pet calling on them (systems/pets.gd)
			return Lazy.l("res://sim/systems/pets.gd").answer(world, defs, String(cmd.get("choice", "")))
		"toss_food":  # 0.31: a meal tossed to a stray (systems/companion.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var stray = world.entities.get(int(cmd.get("target", -1)))
			if stray == null or stray.kind != "animal":
				return "There's no such animal."
			return Lazy.l("res://sim/systems/companion.gd").feed(world, defs, pc, stray)
		"cast":
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var spell := String(cmd.get("spell", ""))
			if not defs.has("spells", spell):
				return "unknown spell \"%s\"" % spell
			var target = world.entities.get(int(cmd.get("target", pc.id)))
			var payer = null  # dark magic (slice 6): someone else pays the price
			if cmd.has("from"):
				payer = world.entities.get(int(cmd.from))
				if payer == null or payer.kind != "person":
					return "Draw on whom?"
			if defs.get_def("spells", spell).kind == "enchant":   # 0.64: laid on a thing carried, by its holder's leave (systems/enchant.gd)
				if payer != null:
					return "An enchantment's price is the caster's own: it can't be drawn from %s." % payer.name
				if not _is_num(cmd.get("q", 0)) or int(cmd.get("q", 0)) < 0 or int(cmd.get("q", 0)) > 2:
					return "cast: q is a grade, 0 to 2"
				var holder = world.entities.get(int(cmd.get("holder", pc.id))) if _is_num(cmd.get("holder", pc.id)) else null
				if holder == null or holder.kind != "person":
					return "Lay it on whose?"
				return Lazy.l("res://sim/systems/enchant.gd").begin(world, defs, pc, spell, String(cmd.get("item", "")), int(cmd.get("q", 0)), holder)
			if defs.get_def("spells", spell).kind != "combat":
				return Magic.cast(world, defs, pc, spell, target, payer)
			# A bolt is thrown in a fight: fight with magic, and go for the target (Combat throws it).
			if not Magic.knows(pc, spell):
				return "%s doesn't know %s." % [pc.name, defs.get_def("spells", spell).label.to_lower()]
			if payer != null:
				return "A bolt's price is the thrower's own: it can't be drawn from %s." % payer.name
			if target == null or target == pc or not target.kind in ["person", "animal"]:
				return "Cast %s at what?" % defs.get_def("spells", spell).label.to_lower()
			if not target.alive:
				return "%s is already dead." % target.name
			if target.pos == null or target.tier != 1 or Combat.dist(target.pos, pc.pos) > Combat.NEAR:
				return "%s is too far away." % target.name
			var why := Combat.set_stance(world, defs, pc, String(pc.stance.get("intent", "defensive")), "magic")
			if why != "":
				return why
			Magic.choose_bolt(defs, pc, spell)   # 0.42: the bolt named is the one thrown, while it can be paid for
			Combat.engage(world, defs, pc, target)
			return ""
		"choose_bolt":  # 0.42: which bolt the Magic method throws, while its price can be paid
			return Magic.choose_bolt(defs, pc, String(cmd.get("spell", "")))
		"drop_aura":  # 0.64: let go of the aura held (systems/magic.gd)
			return Magic.drop_command(world, defs, pc)
		"hollow_pay":  # 0.99 (stance_hollow_cast): who pays for a bolt in a fight, by the hollow art ({mode})
			var Dark = Lazy.l("res://sim/systems/dark.gd")
			var mode := String(cmd.get("mode", "me"))
			if not Dark.FIGHT_PAY.has(mode):
				return "No such choice."
			if mode != "me" and Dark.art_of(defs, pc) == "":
				return "%s doesn't know the hollow art." % pc.name
			if mode == "me":
				pc.ai.erase("hollow_pay")
			else:
				pc.ai["hollow_pay"] = mode
			return ""
		"no_lessons":  # 1.7 (no_lessons_toggle): every offer to teach you turned down for you, as you would yourself (systems/offers.gd `make`) ({on: bool})
			if bool(cmd.get("on", true)):
				pc.ai["no_lessons"] = 1
			else:
				pc.ai.erase("no_lessons")
			return ""
		"unweave_auto":  # 0.64: whether a stance that unweaves does it for you ({on: bool})
			if bool(cmd.get("on", true)):
				pc.ai.erase("unweave_off")
			else:
				pc.ai["unweave_off"] = 1
			return ""
		"lay_path":  # 0.53: a tile of path where you stand (systems/paths.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/paths.gd").start(world, defs, pc, String(cmd.get("path", "")), not bool(cmd.get("ai", false)) or bool(cmd.get("plan", false)))   # (0.74: clearing the way first, but not the villagers' chore; 0.93: but a planned tile, yes)
		"pave":  # 0.53: lay a path on every tile you step onto ("" stops)
			var paved: String = Lazy.l("res://sim/systems/paths.gd").pave(world, defs, pc, String(cmd.get("path", "")))
			if paved == "" and String(cmd.get("path", "")) != "":
				pc.ai.erase("plan_pave")   # 0.93: laying as you walk or planning as you walk, one or the other
				pc.ai.erase("thorn_walk")   # 1.1: or singing a thornwall as you walk
			return paved
		"sing_walk":  # 1.1 (thornwall): sing a thornwall on every standing tree you step onto ("" stops; systems/oaksong.gd)
			return Lazy.l("res://sim/systems/oaksong.gd").sing_walk(world, defs, pc, String(cmd.get("wall", "")))
		"plan_pave":  # 0.93: plan a path on every tile you step onto, for the household to lay ("" stops)
			return Lazy.l("res://sim/systems/paths.gd").plan_pave(world, defs, pc, String(cmd.get("path", "")))
		"unplan_path":  # 0.93: take the path's plan off the tile where you stand
			return Lazy.l("res://sim/systems/paths.gd").unplan(world, pc)
		"take_up_path":  # 0.53: take up the laid path where you stand, half its materials back
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/paths.gd").take_up(world, defs, pc)
		"study":  # 0.35: work a building's plan out by looking, beside one
			if not _is_num(cmd.get("structure")):
				return "study needs structure"
			return Lazy.l("res://sim/systems/plans.gd").begin_study(world, defs, pc, int(cmd.structure), String(cmd.get("plan", "")))   # 0.54.2: `plan`, one a ruin holds
		"feast":  # 0.39: a feast at a lit hearth at home (systems/comfort.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/comfort.gd").hold(world, defs, pc)
		"keep_apart":  # 0.50: keep a sick person (or yourself) apart from the rest (systems/contagion.gd)
			var target = world.entities.get(int(cmd.get("of", pc.id)))
			if target != null and target != pc and _asleep(target):   # 1.7 (sleepers_not_asked)
				return "%s is asleep." % target.name
			return Lazy.l("res://sim/systems/contagion.gd").keep_apart(world, defs, pc, target)
		"keep_away":  # 0.50: stay away from the sick for `days` (0 ends it)
			var days = cmd.get("days", 3)
			if not _is_num(days) or float(days) < 0.0 or float(days) > 60.0:
				return "keep_away: days is a number from 0 to 60"
			Lazy.l("res://sim/systems/contagion.gd").keep_away(world, pc, float(days))
			return ""
		"wear":  # 0.60.1: wear this piece in its slot while carried (Needs.chosen); `auto` goes back to the warmest; 0.65: `none` leaves the slot bare
			return _wear(world, defs, pc, cmd)
		"wield":  # 0.65: hold this weapon or shield while carried (Arms.chosen); `none` empties that hand; `auto` goes back to the best
			return _wield(world, defs, pc, cmd)
		"leave_to_sell":  # 1.3 (leave_to_sell): leave goods with the keeper of the market stall beside you (systems/consign.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var lq = cmd.get("qty", 1)
			if not cmd.get("item") is String or not _is_num(lq):
				return "leave_to_sell: an item and a quantity"
			var Consign = Lazy.l("res://sim/systems/consign.gd")
			var Cart = Lazy.l("res://sim/systems/oxcarts.gd")   # 1.5 (sell_from_cart): out of your oxcart too, as any deal is
			var hold: Dictionary = Cart.open(world, defs, pc)
			var lsaid: String = Consign.leave(world, defs, pc, Consign.stall_beside(world, defs, pc), String(cmd.item), int(lq))
			Cart.shut(world, defs, pc, hold)
			return lsaid
		"collect_sales":  # 1.3: the coin your goods fetched, and what is unsold, back from the keeper beside you
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var Consign2 = Lazy.l("res://sim/systems/consign.gd")
			var at: String = Consign2.stall_beside(world, defs, pc)
			if at == "":
				return "There's no market stall here."
			var what := String(cmd.get("what", ""))   # 1.5 (collect_coin): "coin" or "goods" alone
			if not what in ["", "coin", "goods"]:
				return "collect_sales: what is coin or goods"
			var got: Dictionary = Consign2.collect(world, defs, pc, at, false, what)
			if int(got.coin) <= 0 and got.goods.is_empty():
				return "The keeper holds nothing of yours."
			return ""
		"settle":  # 0.38 playtest: make the empty village you stand in your home (as a passer-by does)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Newcomer.settle_here(world, defs, pc)
		"pray":  # 0.60: an hour's prayer alone at a shrine of your god (0.87: was a chapel), any day (systems/worship.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/worship.gd").pray(world, defs, pc, bool(cmd.get("begin", false)))
		"offer":  # 0.81: an offering by hand at a shrine of your god, from the pack (systems/gods.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/gods.gd").offer(world, defs, pc)
		"apprentice":  # 0.99: the apprenticeship a new character served before the story began (systems/apprentice.gd)
			if not cmd.get("skill", "") is String:
				return "apprentice: skill is a word"
			return Lazy.l("res://sim/systems/apprentice.gd").take(world, defs, pc, String(cmd.get("skill", "")))
		"set_god":  # 0.81: follow a god, or none ("") (systems/gods.gd): favour starts again
			if not cmd.get("god", "") is String:
				return "set_god: god is a word"
			return Lazy.l("res://sim/systems/gods.gd").set_god(world, defs, pc, String(cmd.get("god", "")))
		"declare_bent":  # 0.54: the head of a village says what it is about (systems/bent.gd)
			return Lazy.l("res://sim/systems/bent.gd").declare(world, defs, pc, String(cmd.get("theme", "")))
		"set_covenant":  # 0.84: the head of a village sets the covenant it keeps; "" keeps none (systems/covenant.gd)
			return Lazy.l("res://sim/systems/covenant.gd").set_covenant(world, defs, pc, String(cmd.get("covenant", "")))
		"step_down":  # 0.85: stand down as your village's head; it chooses again (systems/trouble.gd)
			return Lazy.l("res://sim/systems/trouble.gd").step_down(world, defs, pc)
		"leave_village":  # 0.84: leave your village, homeless (systems/covenant.gd)
			return Lazy.l("res://sim/systems/covenant.gd").leave(world, defs, pc)
		"expel":  # 0.96: as head of your village, tell one of it to leave (systems/expel.gd)
			if not _is_num(cmd.get("of")):
				return "expel needs of"
			return Lazy.l("res://sim/systems/expel.gd").tell(world, defs, pc, world.entities.get(int(cmd.of)))
		"challenge_head":  # 0.84: challenge your village's head, by the test its ways set (systems/covenant.gd)
			if not _is_num(cmd.get("of")):
				return "challenge_head needs of"
			return Lazy.l("res://sim/systems/covenant.gd").challenge(world, defs, pc, world.entities.get(int(cmd.of)))
		"found_village":  # 0.83: strike out: the spot you sleep at becomes a village of your own (systems/strikeout.gd); not_yet puts the asking off
			if pc.id != world.pc:
				return "Only you strike out on your own."
			var SO = Lazy.l("res://sim/systems/strikeout.gd")
			if bool(cmd.get("not_yet", false)):
				SO.not_yet(world, pc)
				return ""
			return SO.found(world, defs, pc, String(cmd.get("name", "")))
		"name_child":  # 0.84: a parent names their newborn (systems/children.gd; the birth card)
			var CH = Lazy.l("res://sim/systems/children.gd")
			var kid = world.entities.get(int(cmd.get("child", -1)))
			if pc.id != world.pc:
				return "Only you name your child here."
			var why: String = CH.name_refusal(world, kid, String(cmd.get("name", "")))
			if why != "":
				return why
			CH.name_child(world, kid, String(cmd.get("name", "")))
			return ""
		"rename_place":  # 0.51: name the village you live in (or head) (systems/villages.gd)
			var place := String(cmd.get("place", Places.home_id(world, pc)))
			return Lazy.l("res://sim/systems/villages.gd").rename(world, defs, pc, place, String(cmd.get("name", "")))
		"read":  # 0.35: a written plan, carried or in the store beside you
			if String(cmd.get("item", "")) in ["written_plan", "spell_scroll", "written_map"]:   # 0.68: a plan written in ink, by what it teaches (systems/calligraphy.gd); used up (0.69.1: or a spell scroll)
				return Lazy.l("res://sim/systems/calligraphy.gd").read(world, defs, pc, String(cmd.get("plan", "")))
			if String(defs.get_def("items", String(cmd.get("item", ""))).get("teaches_lore", "")) != "":   # 0.46: a poisoner's notes
				return Lazy.l("res://sim/systems/poison.gd").read(world, defs, pc, String(cmd.get("item", "")))
			return Lazy.l("res://sim/systems/plans.gd").read(world, defs, pc, String(cmd.get("item", "")))
		"write_plan":  # 0.68: a plan of something you know, on paper in ink (systems/calligraphy.gd)
			return Lazy.l("res://sim/systems/calligraphy.gd").begin(world, defs, pc, String(cmd.get("plan", "")))
		"hang", "post_map", "read_tower":  # 1.3: a wall hanging hung in a home of yours (systems/dyes.gd); a map posted on your village's watchtower, or the tower's maps read (systems/cartography.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			if not _is_num(cmd.get("structure")):
				return "%s: structure is an id" % String(cmd.type)
			var at = Lazy.l("res://sim/systems/piles.gd")._structure(world, int(cmd.structure))
			if String(cmd.type) == "hang":
				return Lazy.l("res://sim/systems/dyes.gd").hang(world, defs, pc, at)
			if String(cmd.type) == "post_map":
				return Lazy.l("res://sim/systems/cartography.gd").post_map(world, defs, pc, at)
			return Lazy.l("res://sim/systems/cartography.gd").read_tower(world, defs, pc, at)
		"ret":  # 0.68: hemp stalks laid in the water beside you to ret (systems/hemp.gd)
			var rq = cmd.get("qty", 1)
			if not _is_num(rq):
				return "ret: qty is a number"
			return Lazy.l("res://sim/systems/hemp.gd").lay(world, defs, pc, int(rq))
		"tidy_pile":  # 0.72: a pile beside you taken up for the stores of the place it lies at (systems/piles.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			if not _is_num(cmd.get("structure")):
				return "tidy_pile: structure is an id"
			var Piles = Lazy.l("res://sim/systems/piles.gd")
			return Piles.pick_up(world, defs, pc, Piles._structure(world, int(cmd.structure)))
		"haul_in":  # 0.72: what you took up from a pile, into that place's store beside you (systems/piles.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			if not _is_num(cmd.get("structure")):
				return "haul_in: structure is an id"
			var Piles = Lazy.l("res://sim/systems/piles.gd")
			return Piles.put_in(world, defs, pc, Piles._structure(world, int(cmd.structure)))
		"char":  # 1.3 (charcoal_unattended): a smelter beside you set charring its firewood by itself (`load`: firewood from the pack put in first), or `stop` (systems/charring.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			if not _is_num(cmd.get("structure")):
				return "char: structure is an id"
			var Charring = Lazy.l("res://sim/systems/charring.gd")
			var cs = Charring._structure(world, int(cmd.structure))
			if bool(cmd.get("stop", false)):
				return Charring.stop(world, defs, pc, cs)
			if bool(cmd.get("on", false)):   # 1.3.2 (smelter_sheet): the switch turned on, wood in it or not
				return Charring.switch_on(world, defs, pc, cs)
			if bool(cmd.get("put", false)):   # 1.3.2: all the firewood carried put in for charring, on or off
				return Charring.put_wood(world, defs, pc, cs)
			var cl = cmd.get("load", 0)
			if not _is_num(cl):
				return "char: load is a number"
			return Charring.start(world, defs, pc, cs, int(cl))
		"lift_hemp":  # 0.68: hemp lifted out of the water beside you (systems/hemp.gd)
			if not _is_num(cmd.get("structure")):
				return "lift_hemp: structure is an id"
			return Lazy.l("res://sim/systems/hemp.gd").lift(world, defs, pc, int(cmd.structure))
		"imbue":  # 0.58: a staff or idol imbued for a spell you know (systems/casting.gd)
			return Lazy.l("res://sim/systems/casting.gd").imbue(world, defs, pc, String(cmd.get("item", "")), String(cmd.get("spell", "")))
		"coat":  # 0.46: a weapon coated with poison (systems/poison.gd)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Lazy.l("res://sim/systems/poison.gd").coat(world, defs, pc, String(cmd.get("kind", "melee")))
		"taint":  # 0.46: a store or well beside you poisoned
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var ts = null
			for st in world.structures:
				if int(st.id) == int(cmd.get("structure", -1)):
					ts = st
			return Lazy.l("res://sim/systems/poison.gd").taint(world, defs, pc, ts)
		"ask_lore":  # 0.46: ask someone who knows the poisoner's craft to teach it
			if _asleep(pc):
				return "%s is asleep." % pc.name
			var knower = world.entities.get(int(cmd.get("of", -1)))
			if knower != null and _asleep(knower):   # 1.7 (sleepers_not_asked)
				return "%s is asleep." % knower.name
			return Lazy.l("res://sim/systems/poison.gd").ask(world, defs, pc, knower)
		"experiment":  # magic2: a spell worked out alone, at a price either way
			return Magic.begin_experiment(world, defs, pc, String(cmd.get("spell", "")))
		"lead":  # slice 6: a member leaves (0.79: the leader's by-hand orders went with the companies)
			if _asleep(pc):
				return "%s is asleep." % pc.name
			return Groups.decide(world, defs, pc, cmd)
		"wait":
			var h = cmd.get("hours", 1)
			if not _is_num(h) or int(h) < 1 or int(h) > 24:
				return "wait: hours should be 1 to 24"
			Sim.run(world, defs, int(h) * Clock.HOUR)
			return ""
	return "unknown command %s" % JSON.stringify(cmd)


static func _is_num(v) -> bool:
	return (v is int or v is float) and not v is bool


## Meets a need from what's at hand: first the ground around (a stream's hydration),
## else what's carried and in a store beside them, nearest to spoiling first, without
## overfilling.
## Whether an item's value for `prop` is the most it does for any need (water for thirst).
static func _mostly_for(d: Dictionary, prop: String) -> bool:
	var props: Dictionary = d.get("properties", {})
	var v: float = float(props.get(prop, 0.0))
	for k in props:
		if k in ["nutrition", "hydration"] and float(props[k]) > v:
			return false
	return true


static func _satisfy(world, defs, pc, need: String) -> String:
	if not defs.has("needs", need):
		return "unknown need \"%s\"" % need
	var d: Dictionary = defs.get_def("needs", need)
	var prop: String = d.get("satisfied_by", "")
	var verb: Array = VERBS.get(prop, ["use", "to use"])
	if prop == "" or d.change.driver == "exposure":
		return "Nothing at hand can help with %s directly." % d.label.to_lower()
	if pc.action != null and pc.action.type == "sleep":
		return "%s is asleep." % pc.name
	var level: float = pc.needs[need]
	if level >= 99.0:
		return "%s doesn't need %s." % [pc.name, verb[1]]
	# The ground: this tile or any next to it.
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var p: Vector2i = pc.pos + Vector2i(dx, dy)
			if not world.map.in_bounds(p):
				continue
			var t: Dictionary = defs.get_def("terrain", world.map.terrain_at(p))
			var v: float = t.get("properties", {}).get(prop, 0.0)
			if v > 0.0:
				pc.needs[need] = minf(100.0, level + v)
				world.record("satisfied", [pc.id], {"need": need, "from": t.id})
				return ""
			var ws = world.structure_at(p)   # 0.35: a well (a structure with the property) is ground water at home
			if ws != null and float(defs.get_def("structures", ws.type).get("properties", {}).get(prop, 0.0)) > 0.0:
				pc.needs[need] = minf(100.0, level + float(defs.get_def("structures", ws.type).properties[prop]))
				world.record("satisfied", [pc.id], {"need": need, "from": String(ws.type)})
				if int(ws.get("share_water", 0)) > 0:   # 0.45: a guest drinking at a well left open
					var Host = Lazy.l("res://sim/systems/hospitality.gd")
					var wplace: String = Host.place_of(world, ws)
					if Host.guest_of(world, pc, wplace):
						Host.credit(world, defs, pc, wplace, "water")
				return ""
	# What's carried, and what's in a store on or beside this tile (no need to take it out
	# first): perishable first, then the smallest portions.
	var stacks := []
	var store = store_near(world, defs, pc.pos)
	var Host = Lazy.l("res://sim/systems/hospitality.gd")   # 0.45: a store its household shares with passers-by
	if store != null and Theft.owner(world, defs, store, pc) != "" and not Host.shared_with(world, defs, store, pc):
		store = null  # 0.22: someone else's store: not yours to eat from (0.31: nor a villager's: it was a quiet theft)
	if store == null:   # 0.45: a shared store beside them, when the nearest is another's
		for st in world.structures:
			if st.has("storage") and Places.is_store(defs, st) and Fire.touches(defs, st, pc.pos) and Host.shared_with(world, defs, st, pc):
				store = st
				break
	# 0.40: and any other store of theirs beside them (a root cellar beside the hut)
	var here := [store] if store != null else []
	if store != null and not is_loose(defs, store):
		for st in world.structures:
			if st != store and st.has("storage") and Places.is_store(defs, st) and Fire.touches(defs, st, pc.pos) and (Theft.owner(world, defs, st, pc) == "" or Host.shared_with(world, defs, st, pc)):
				here.append(st)
	var wagon = Lazy.l("res://sim/systems/settlers.gd").larder(world, defs, pc) if pc.ai.has("follow") or pc.ai.has("sally") else null   # 1.7: a settling band's oxcart
	if wagon != null:
		here.append(wagon)
	if pc.ai.has("crew"):   # 1.7 (riders_get_off): a rider, from the hold of what they ride
		var ride = Lazy.l("res://sim/systems/rafts.gd").boat_of(world, pc)
		if ride != null and ride.has("storage"):
			here.append(ride)
	# 0.43 (playtest: "Eat and drink from stores before pack if standing in hut or store"): each
	# stack with where it is, 1 = a store beside you, 0 = the pack.
	var sources := [[pc.inventory, 0]]
	for st in here:
		sources.append([st.storage, 1])
	# 0.83.2 (the designer: "Bands should share storage. If I stand on top of Brida and hit eat, I should
	# use her food"): the packs of the band beside them (Orders.band_mates: on the tile or the next), after
	# their own pack and the stores; a move of what's eaten, never theft, nothing owed
	var mates: Array = Lazy.l("res://sim/systems/orders.gd").band_mates(world, pc, 1) if (pc.ai.has("follow") or pc.ai.has("sally")) else []
	for m in mates:
		sources.append([m.inventory, 2])
	var uncooked := ""   # 0.57: raw meat at hand, which isn't eaten as it is
	for source in sources:
		for s in source[0]:
			var v: float = Places.food_value(defs, String(s.item), prop)
			if v > 0.0:
				stacks.append([s, source[1]])
			elif uncooked == "" and int(s.qty) > 0 and float(defs.get_def("items", s.item).get("properties", {}).get(prop, 0.0)) > 0.0:
				uncooked = String(defs.get_def("items", s.item).label).to_lower()
	if stacks.is_empty() and uncooked != "":
		return "%s has only %s, which has to be cooked at a fire or dried first." % [pc.name, uncooked]
	if stacks.is_empty():
		return "%s has nothing %s%s." % [pc.name, verb[1], ", and there's none in the %s" % defs.get_def("structures", store.type).label.to_lower() if store != null else ""]
	# 0.50.3: what is for something else (stew when thirsty, milk when hungry) only when nothing
	# at hand is mostly for this need; it used to top up after the right things, so the sort's
	# first rule held only for the first portions.
	if stacks.any(func(es): return _mostly_for(defs.get_def("items", es[0].item), prop)):
		stacks = stacks.filter(func(es): return _mostly_for(defs.get_def("items", es[0].item), prop))
	stacks.sort_custom(func(ea, eb):
		var a: Dictionary = ea[0]
		var b: Dictionary = eb[0]
		var da: Dictionary = defs.get_def("items", a.item)
		var db: Dictionary = defs.get_def("items", b.item)
		# 0.35 (playtest: "Wren drinks 28 berries... especially not if the hut store has water"):
		# what is mostly for this need goes first (water before stew when thirsty; food before
		# milk when hungry), then what will spoil soonest, pack and store together (0.50.3,
		# playtest: "make sure 'eat' prioritises the closest to rotten food in both pack and
		# store": the 0.43 rule put the store you stand at before the pack outright, so nearly
		# rotten berries in the pack waited while dried ones came off the shelf), then (0.43)
		# the store before the pack, then the smallest portions.
		var pa := _mostly_for(da, prop)
		var pb := _mostly_for(db, prop)
		if pa != pb:
			return pa
		if (int(ea[1]) == 2) != (int(eb[1]) == 2):
			return int(eb[1]) == 2   # 0.83.2: a band-mate's pack after their own and the stores
		var fa: float = Places.spoil_left(defs, a)   # 0.38: what will spoil soonest, by how far gone it is
		var fb: float = Places.spoil_left(defs, b)
		if fa != fb:
			return fa < fb
		if int(ea[1]) != int(eb[1]):
			return int(ea[1]) > int(eb[1])
		return da.properties[prop] < db.properties[prop] or (da.properties[prop] == db.properties[prop] and a.item < b.item))
	var dreamt: String = "" if world.dreaming.is_empty() else Lazy.l("res://sim/systems/dreaming.gd").eats_first(world)   # 1.6: the first hunt's meat
	if dreamt != "" and stacks.any(func(es): return String(es[0].item) == dreamt):
		stacks = stacks.filter(func(es): return String(es[0].item) == dreamt)
	var used := {}
	var from_store := {}  # 0.23: how much of it came out of the store beside them, not the pack
	var data_store := ""  # 0.40: the first store it came from (there may be two beside them)
	var shared_from = null  # 0.45: a shared store a guest ate from
	var from_mate := {}   # 0.83.2: what came out of a band-mate's pack
	var mate_id := -1
	var helpings := []   # [stack, how many at the most]
	if prop == "nutrition":   # 1.7.1 (eat_varied): one each of what they haven't had lately, for whoever Comfort tells to look for it (never the player)
		var Comfort = Lazy.l("res://sim/systems/comfort.gd")
		var short: float = Comfort.looks_for(world, defs, pc)
		if short > 0.0:
			for item in Comfort.plate(world, defs, pc, stacks.map(func(es): return String(es[0].item)), short):
				helpings.append([stacks.filter(func(es): return String(es[0].item) == item)[0], 1])
	for es in stacks:
		helpings.append([es, 1 << 30])
	for helping in helpings:
		var es: Array = helping[0]
		var s: Dictionary = es[0]
		var left: int = int(helping[1])
		var v: float = defs.get_def("items", s.item).properties[prop]
		var stored := ""
		var mate = null
		if int(es[1]) == 2:
			for m in mates:
				if m.inventory.any(func(x): return is_same(x, s)):
					mate = m
					break
		if int(es[1]) == 1:   # (0.43: by the stack itself: a pack stack equal to a store's isn't from the store)
			for st in here:
				if st.storage.any(func(x): return is_same(x, s)):
					stored = String(st.type)
					if shared_from == null and Host.shared_with(world, defs, st, pc):
						shared_from = st
		while s.qty > 0 and left > 0 and pc.needs[need] + v / 2.0 <= 100.0:
			s.qty -= 1
			left -= 1
			world.ledger_change(s.item, -1)
			pc.needs[need] = minf(100.0, pc.needs[need] + v)
			used[s.item] = used.get(s.item, 0) + 1
			if stored != "":
				from_store[s.item] = int(from_store.get(s.item, 0)) + 1
				if data_store == "":
					data_store = stored
			elif mate != null and (mate_id < 0 or mate_id == mate.id):
				mate_id = mate.id
				from_mate[s.item] = int(from_mate.get(s.item, 0)) + 1
	pc.inventory = pc.inventory.filter(func(s): return s.qty > 0)
	for st in here:
		st.storage = st.storage.filter(func(s): return s.qty > 0)
	for m in mates:
		m.inventory = m.inventory.filter(func(s): return s.qty > 0)
	if used.is_empty():
		return "%s doesn't need %s." % [pc.name, verb[1]]
	if prop == "nutrition":   # 0.39: what they ate, for Comfort's variety (systems/comfort.gd)
		for item in used:
			Lazy.l("res://sim/systems/comfort.gd").ate(world, pc, String(item))
	var data := {"need": need, "used": used}
	if not from_store.is_empty():
		data["from_store"] = from_store
		data["store"] = data_store if data_store != "" else String(store.type)
	if not from_mate.is_empty():   # 0.83.2: "Yara eats Brida's dried fish" (two of the band's: the first named)
		data["from_mate"] = from_mate
		data["mate"] = mate_id
	world.record("satisfied", [pc.id], data)
	if shared_from != null and not from_store.is_empty():   # 0.45: a meal from a store left open to passers-by
		Host.credit(world, defs, pc, Host.place_of(world, shared_from), "water" if prop == "hydration" else "food")
	return ""


## 0.46 (playtest: "Lag when flipping last card in Right Remedy minigame... always the last
## one": a round's end ran half an hour of the whole world in one frame): the world run on to
## `end`, at most `budget_usec` at a time (-1: to the end), as Sim.run runs it (the same steps,
## so the same world however it is sliced). True when it is there.
static func advance_some(world, defs, end: int, budget_usec := -1) -> bool:
	var t0 := Time.get_ticks_usec()
	while world.time < end:
		Sim.skip_idle(world, end)
		Sim.step(world, defs)
		if budget_usec >= 0 and world.time < end and Time.get_ticks_usec() - t0 >= budget_usec:
			return false
	return true


## 0.46: the latest a night's sleep (begun now) runs to: max_sleep_hours and an hour.
static func night_limit(world, defs) -> int:
	return world.time + int(defs.config.person.max_sleep_hours * Clock.HOUR) + Clock.HOUR


## 0.46 (playtest: "Sleep took a good.. twelve seconds on the phone of just a black screen"): the
## player's sleep (up to `limit`) or quiet rest (to its `until`) run on, at most `budget_usec`
## of the CPU at a time (-1: to the end), so the screen can run it a slice a frame and draw
## between. True when it is over (woken, rested, the time up, or dead); a relax that ran its
## time gives its moodlet then. The same steps however it is sliced; ticks before a game minute
## that nobody in the bubble would use are skipped (Sim.skip_idle, as Sim.run always has).
static func rest_some(world, defs, pc, limit: int, budget_usec := -1) -> bool:
	var t0 := Time.get_ticks_usec()
	var kind: String = String(pc.action.type) if pc.action != null else ""
	while pc.alive and pc.action != null and pc.action.type == kind and world.time < limit:
		Sim.skip_idle(world, limit)
		Sim.step(world, defs)
		if budget_usec >= 0 and Time.get_ticks_usec() - t0 >= budget_usec \
				and pc.alive and pc.action != null and pc.action.type == kind and world.time < limit:
			return false
	if kind == "relax" and pc.action != null and pc.action.type == "relax":
		pc.action = null
		Lazy.l("res://sim/systems/social.gd").add_moodlet(world, pc, 2.0, 4.0, "a quiet rest")
	return true


## Why the character can't go to sleep now ("" if they can): not tired enough. Every
## need with the "awake" driver must be below 95.
static func sleep_refusal(world, defs, who = null) -> String:
	var pc = world.pc_entity() if who == null else who
	if not pc.alive:
		return "%s is dead." % pc.name
	var shut: String = Lazy.l("res://sim/systems/doors.gd").sleep_refusal(world, defs, pc)   # 0.49: not in a dwelling shut to you
	if shut != "":
		return shut
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).change.driver == "awake" and pc.needs.get(id, 100.0) < 95.0:
			return ""
	return "%s isn't tired." % pc.name


## The need a property satisfies ("nutrition" -> "food"), or "".
static func need_for(defs, prop: String) -> String:
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).get("satisfied_by", "") == prop:
			return id
	return ""


static func _asleep(e) -> bool:
	return e.action != null and e.action.type == "sleep"


## Whether `pos` is on a store or beside it (1.6, cart_beside: an oxcart by the whole of its length).
static func _by_store(defs, s: Dictionary, pos: Vector2i) -> bool:
	return Lazy.l("res://sim/systems/oxcarts.gd").beside(s, pos) if String(s.type) == "oxcart" else Fire.touches(defs, s, pos)


## The store (a structure with storage) on or next to a tile, or null.
## 0.88 (playtest: "If I'm standing on the storehouse but adjacent to the hut, and I hit pack, I get
## the hut store. I should get the storehouse store"): one you stand on comes before one beside you;
## among those beside, the first in the world's order, as before.
static func store_near(world, defs, pos: Vector2i):
	var underfoot = pile_at(world, defs, pos)
	if underfoot != null:
		return underfoot  # standing on a pile, it's the pile you mean
	var beside = null
	var cart = null
	for s in world.structures:
		if s.has("storage") and _by_store(defs, s, pos) and not bool(defs.get_def("structures", s.type).get("nest", false)) and not bool(defs.get_def("structures", s.type).get("soak", false)) and not bool(defs.get_def("structures", s.type).get("chest", false)):
			# (0.38 playtest: a nest is reached by its id, `at`: never the store you mean; 0.68: nor hemp in the water, lifted by `lift_hemp`; 0.99: nor a chest)
			if String(s.type) == "oxcart":   # 1.5 (cart_tab): a cart parked by a store: the store is what you mean, the cart has `at`
				cart = s if cart == null else cart
				continue
			var fp: Array = defs.get_def("structures", s.type).footprint
			if Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])).has_point(pos):
				return s
			if beside == null:
				beside = s
	return beside if beside != null else cart


## 0.83.2 (the designer: "Bands should share storage"): `band_take` {item, qty, q?, en?, mate} takes from
## the pack of one of your band beside you (on your tile or the next), `band_give` puts into it. What
## they wear or hold (Pack's Equipped: clothing, weapons in hand, the shield, the tool, the pouch) stays
## theirs; the one taking in needs the room. A move, never a theft, nothing owed: `passed` {item, qty, from, to}.
static func _band_pass(world, defs, pc, cmd: Dictionary) -> String:
	var item: String = String(cmd.get("item", ""))
	var q = cmd.get("qty", 1)
	if not defs.has("items", item) or not _is_num(q) or int(q) < 1 or not _is_num(cmd.get("mate", null)):
		return "%s needs an item, a qty of 1 or more and a mate" % cmd.type
	if _asleep(pc):
		return "%s is asleep." % pc.name
	var mate = null
	for m in Lazy.l("res://sim/systems/orders.gd").band_mates(world, pc, 1):
		if int(m.id) == int(cmd.mate):
			mate = m
	if mate == null:
		return "They aren't beside you, or aren't of your band."
	var taking: bool = cmd.type == "band_take"
	var from = mate if taking else pc
	var to = pc if taking else mate
	var which: int = int(cmd.q) if _is_num(cmd.get("q", null)) else Inventory.LOWEST
	var en = _en_of(cmd)
	var have: int = Inventory.count(from.inventory, item) if which < 0 else Inventory.count_grade(from.inventory, item, which)
	if en != null:
		have = _count_en(from.inventory, item, which, en)
	if taking:
		have -= int(band_kept(defs, mate).get(item, 0))
	var label: String = String(defs.get_def("items", item).label).to_lower()
	if have <= 0:
		return "%s has no %s to spare." % [from.name, label] if taking else "%s isn't carrying any %s." % [pc.name, label]
	var n := mini(mini(int(q), have), Inventory.room_for(defs, to, item))
	if n <= 0:
		return "%s can't carry any more." % to.name
	var got := Inventory.move(from.inventory, to.inventory, item, n, which, en)
	world.record("passed", [from.id, to.id], {"item": item, "qty": int(got.qty)})
	return ""


## What of `e`'s pack is worn or in hand, by item ({item: n}): never passed from it (_band_pass).
static func band_kept(defs, e) -> Dictionary:
	var out := {}
	var on: Dictionary = Needs.worn(defs, e)
	for slot in on:
		var it := String(on[slot])
		if it != "":
			out[it] = int(out.get(it, 0)) + 1
	var Arms = Lazy.l("res://sim/systems/arms.gd")
	for kind in ["melee", "ranged"]:
		var h: Dictionary = Arms.hand(defs, e, kind)
		if String(h.get("item", "")) != "":
			out[String(h.item)] = int(out.get(String(h.item), 0)) + 1
	var th: String = Lazy.l("res://sim/systems/tools.gd").held(defs, e)
	if th != "":
		out[th] = int(out.get(th, 0)) + 1
	var Pouch = Lazy.l("res://sim/systems/pouch.gd")
	for st in e.inventory:   # a pouch, and the coin in it, are on them
		if Pouch.is_pouch(defs, String(st.item)):
			out[String(st.item)] = int(out.get(String(st.item), 0)) + int(st.qty)
	var purse: Dictionary = Pouch.held(defs, e)
	for c in purse:
		out[String(c)] = int(out.get(String(c), 0)) + int(purse[c])
	return out


static func _store_take(world, defs, pc, cmd: Dictionary) -> String:
	var item: String = String(cmd.get("item", ""))
	var q = cmd.get("qty", 1)
	if not defs.has("items", item) or not _is_num(q) or int(q) < 1:
		return "%s needs an item and a qty of 1 or more" % cmd.type
	var s = store_near(world, defs, pc.pos)
	var Rafts = Lazy.l("res://sim/systems/rafts.gd")
	if Rafts.aboard(pc) and not cmd.has("at"):   # 0.77: aboard, the boat's hold is the store at hand (none in a raft or a coracle)
		s = Rafts.hold(world, pc)
		if s == null:
			return "There's nowhere to keep things aboard."
	if cmd.has("at"):   # 0.38 playtest: a store named by id (a nest beside the pen), beside you
		if not _is_num(cmd.at):
			return "%s: at is a structure id" % cmd.type
		s = null
		for st in world.structures:
			if int(st.id) == int(cmd.at) and st.has("storage") and _by_store(defs, st, pc.pos):
				s = st
		if s == null:
			return "That isn't beside you."
	if s == null:
		return "There's nowhere to keep things here."
	var Chest = Lazy.l("res://sim/systems/chest.gd")
	var in_chest: bool = Chest.is_chest(defs, s)
	if in_chest:   # 0.99: only its holder opens a chest, `steal` or not (it is broken open or carried off: force_chest, carry_chest)
		var cw: String = Chest.open_refusal(world, defs, s, pc)
		if cw != "":
			return cw
	if not cmd.has("at") and not is_loose(defs, s) and not Rafts.aboard(pc):
		s = _store_beside(world, defs, pc.pos, s, item, cmd.type == "store")   # 0.40: the granary beside the hut takes the barley; the hut, the rest
	var label: String = defs.get_def("items", item).label.to_lower()
	# 0.30: `q` names a grade (the fine spear, not the plain one); without it, the plainest first.
	var which: int = Inventory.LOWEST
	if cmd.has("q"):
		if not _is_num(cmd.q) or int(cmd.q) < 0 or int(cmd.q) > 2:
			return "%s: q is a grade, 0 to 2" % cmd.type
		which = int(cmd.q)
	elif bool(cmd.get("best", false)):   # 1.5: the finest first (a sower's seed)
		which = Inventory.BEST
	var en = _en_of(cmd)   # 0.64: which enchantment ("" none; a spell id); without, any (the unenchanted first)
	var pl = String(cmd.plan) if cmd.get("plan") is String and String(cmd.plan) != "" else null   # 0.68: which written plan (a knowledge key); without, any
	if cmd.type == "store":
		var have := Inventory.count(pc.inventory, item) if which < 0 else Inventory.count_grade(pc.inventory, item, which)
		if en != null:
			have = _count_en(pc.inventory, item, which, en)
		if pl != null:
			have = Inventory.count_plan(pc.inventory, item, pl)
		if have == 0:
			return "%s isn't carrying any %s." % [pc.name, label]
		if not Places.accepts(defs, s, item):   # 0.40: a granary takes field crops and seed only (Buildings)
			var B = Lazy.l("res://sim/systems/buildings.gd")
			var kw: String = B.keeps_words(defs, String(s.type))   # 0.58: a craft's store, what it keeps
			var ow: String = B.only_words(defs, Places.only_tags(defs, s))
			return "The %s takes only %s." % [defs.get_def("structures", s.type).label.to_lower(), (ow + (" and " + kw if kw != "" else "")) if ow != "" else kw]
		var slots: int = defs.get_def("structures", s.type).storage.slots
		if Inventory.count(s.storage, item) == 0 and s.storage.size() >= slots:
			return "The %s is full." % defs.get_def("structures", s.type).label.to_lower()
		var room := have
		if bool(defs.get_def("structures", s.type).get("nest", false)):   # 0.38 playtest: eggs to hatch, and only so many
			var Livestock = Lazy.l("res://sim/systems/livestock.gd")
			var why_not: String = Livestock.nest_refusal(world, defs, s, item)
			if why_not != "":
				return why_not
			room = mini(have, Livestock.nest_room(defs, s))
		if String(s.type) == "oxcart":   # 1.5: a hold bears only so much
			room = mini(have, Lazy.l("res://sim/systems/oxcarts.gd").room(defs, s, item))
			if room <= 0:
				return "The cart can't bear any more."
		var got := Inventory.move(pc.inventory, s.storage, item, mini(int(q), room), which, en, pl)
		var their_store: String = "" if in_chest else Theft.owner(world, defs, s, pc)   # (a chest is its holder's, never a household's store)
		if their_store != "" and Kindness.chore_of(world, defs, their_store, item) != "":   # 0.99 (chores_regard; designer 2026-12-22: "always theirs"): water, firewood, food, or their animals' feed put there is theirs, a hand lent
			Kindness.stored_for(world, defs, pc, their_store, item, int(got.qty))
		elif their_store != "":  # 0.22: left in someone else's store, it's kept for you
			Theft.keep(s, pc, item, got.qty)
		world.record("stored", [pc.id], {"item": item, "qty": got.qty, "in": s.id})
		if not in_chest:
			Lazy.l("res://sim/systems/kill_share.gd").stored(world, defs, pc, s, item, int(got.qty))   # 1.1 (hf_share_kill): big game brought home
	else:
		var there := Inventory.count(s.storage, item) if which < 0 else Inventory.count_grade(s.storage, item, which)
		if en != null:
			there = _count_en(s.storage, item, which, en)
		if pl != null:
			there = Inventory.count_plan(s.storage, item, pl)
		if there == 0:
			return "There's no %s here." % label
		var n := mini(mini(int(q), there), Inventory.room_for(defs, pc, item))
		if n == 0:
			return "%s can't carry any more." % pc.name
		# 0.22: another household's store. What was kept there for you is yours; the rest is
		# theirs, and taking it is stealing: never without the command saying so.
		# (A villager's take is the AI's own business, except a theft in a bad spell: `thief`, 0.31.)
		var theirs: String = "" if (cmd.get("ai", false) and not cmd.get("thief", false)) or in_chest else Theft.owner(world, defs, s, pc)
		var not_mine: int = 0
		if theirs != "":
			var mine: int = mini(Theft.kept(s, pc, item), there)
			if not bool(cmd.get("steal", false)):
				if mine == 0:
					return "That belongs to the people of %s. Taking it would be stealing." % String(world.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("label", "this place"))
				n = mini(n, mine)
			not_mine = Theft.unkeep(s, pc, item, n)
		var got := Inventory.move(s.storage, pc.inventory, item, n, which, en, pl)
		world.record("took", [pc.id], {"item": item, "qty": got.qty, "from": s.id})
		if not_mine > 0:
			Theft.stolen(world, defs, pc, s, theirs, {item: not_mine})
		clear_empty_piles(world, defs)
	return ""


## 0.58 (everything in its place): standing at a store at home, everything in the pack but what
## is worn and held goes into the store at home it belongs in, by the villagers' own rule
## (Places.store_for: the craft's store, the granary or cellar or storehouse, the huts). 0.61
## (playtest: "Nearby stores only"): only into stores within Buildings.PUT_AWAY_REACH of you;
## what belongs further off stays in the pack (one tap for a few steps, not the round of the
## stores a villager walks).
static func _put_away_all(world, defs, pc) -> String:
	var B = Lazy.l("res://sim/systems/buildings.gd")
	var home: Rect2i = Places.home_area(world, pc)
	var s = store_near(world, defs, pc.pos)
	if home.size == Vector2i.ZERO or s == null or is_loose(defs, s) or not Places.on_outskirts(world, home, Vector2i(int(s.pos[0]), int(s.pos[1]))):
		return "Stand at a store at home to put things away."
	if B.put_away_list(defs, pc).is_empty():
		return "There's nothing to put away: what's left is worn or in hand."
	var got: Dictionary = B.put_away_all(world, defs, pc)
	for sid in got.moved:
		for item in got.moved[sid]:
			world.record("stored", [pc.id], {"item": item, "qty": int(got.moved[sid][item]), "in": int(sid)})
			Lazy.l("res://sim/systems/kill_share.gd").stored_at(world, defs, pc, int(sid), item, int(got.moved[sid][item]))   # 1.1 (hf_share_kill)
	if got.moved.is_empty():
		if not got.far.is_empty():
			return "Nothing in your pack belongs in the stores here. " + B.far_words(world, defs, pc, got.far) + ((" " + B.no_room_words(world, defs, pc)) if not got.left.is_empty() else "")
		return B.no_room_words(world, defs, pc) if B.no_room_words(world, defs, pc) != "" else "No store at home has room for any of it."
	return ""


## 0.40: of the stores beside `pos`, the one that can take (or has, for a take) the item:
## `first` (store_near's) when it can, else another, else `first` (which then says why not).
static func _store_beside(world, defs, pos: Vector2i, first: Dictionary, item: String, storing: bool) -> Dictionary:
	var ok := func(st: Dictionary) -> bool:
		return Places.room_for(defs, st, item) if storing else Inventory.count(st.storage, item) > 0
	if ok.call(first):
		return first
	for st in world.structures:
		if st != first and st.has("storage") and Places.is_store(defs, st) and Fire.touches(defs, st, pos) and ok.call(st):
			return st
	return first


## Loose piles (0.15): the structure kind marked `loose`, the pile on a tile, and tidying.
static func loose_kind(defs) -> String:
	for id in defs.listed("structures"):
		if bool(defs.get_def("structures", id).get("loose", false)):
			return id
	return ""


static func is_loose(defs, s: Dictionary) -> bool:
	return bool(defs.get_def("structures", s.type).get("loose", false))


static func pile_at(world, defs, pos: Vector2i):
	for s in world.structures:
		if s.has("storage") and s.pos[0] == pos.x and s.pos[1] == pos.y and is_loose(defs, s) and not bool(defs.get_def("structures", s.type).get("soak", false)):
			return s
	return null


static func clear_empty_piles(world, defs) -> void:
	var gone := false
	for s in world.structures.duplicate():
		if s.has("storage") and s.storage.is_empty() and is_loose(defs, s):
			world.structures.erase(s)
			gone = true
	if gone:
		world.index_structures(defs)


## 0.64: a command's `en` (which enchantment: "" none, a spell id), or null for any.
static func _en_of(cmd: Dictionary):
	return String(cmd.en) if cmd.get("en") is String else null


static func _count_en(stacks: Array, item: String, which: int, en) -> int:
	var n := 0
	for s in stacks:
		if String(s.item) == item and (which < 0 or int(s.get("q", 0)) == which) and Inventory.en_matches(Inventory.en_of(s), en):
			n += int(s.qty)
	return n


## 0.60.1: `wear {item, q}` chooses the piece worn in that item's slot (kept on `ai.wear` while
## it is carried: Needs.chosen); `wear {slot, auto: true}` goes back to the warmest carried.
## 0.65: `wear {slot, none: true}` takes off what is worn there: the slot stays bare
## (`ai.wear` slot -> ["", 0], Needs.bare) while the pieces stay in the pack, until one is chosen
## or `auto`.
static func _wear(world, defs, pc, cmd: Dictionary) -> String:
	if cmd.get("none", false):
		var slot := String(cmd.get("slot", ""))
		if not slot in _slots(defs):
			return "wear: no such place to wear something"
		var w = pc.ai.get("wear")
		if not (w is Dictionary):
			w = {}
			pc.ai["wear"] = w
		w[slot] = ["", 0]
		return ""
	if cmd.get("auto", false):
		var slot := String(cmd.get("slot", ""))
		var w = pc.ai.get("wear")
		if w is Dictionary:
			w.erase(slot)
			if w.is_empty():
				pc.ai.erase("wear")
		return ""
	var item := String(cmd.get("item", ""))
	if not defs.has("items", item):
		return "wear: no such item"
	var d: Dictionary = defs.get_def("items", item)
	var slot := String(d.get("slot", ""))
	if not ("clothing" in d.get("tags", []) or int(d.get("pouch", 0)) > 0 or int(d.get("belt", 0)) > 0) or slot == "":   # 0.68: or a coin pouch (systems/pouch.gd); 0.92: or a potion belt (systems/belt.gd)
		return "That isn't something to wear in a place of its own."
	var q := int(cmd.get("q", 0))
	var have := false
	for s in pc.inventory:
		if String(s.item) == item and int(s.get("q", 0)) == q:
			have = true
	if not have:
		return "You aren't carrying that."
	var w = pc.ai.get("wear")
	if not (w is Dictionary):
		w = {}
		pc.ai["wear"] = w
	w[slot] = [item, q]
	return ""


## The places clothing is worn (the items' `slot`s), from the data.
static func _slots(defs) -> Array:
	var out := []
	for id in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		var slot := String(d.get("slot", ""))
		if slot != "" and ("clothing" in d.get("tags", []) or int(d.get("pouch", 0)) > 0 or int(d.get("belt", 0)) > 0) and not slot in out:   # 0.68: the pouch's place too
			out.append(slot)
	return out


## 0.65 (playtest, agreed: an Unequip leaves the hand empty while the piece stays carried, until
## something is taken up): what someone holds to fight with, kept on `ai.hand` kind -> [item, q]
## (Arms.chosen; kinds "melee", "ranged", "shield"):
##   `wield {item, q}`           hold that carried weapon (its kind) or shield, over the best;
##   `wield {kind, none: true}`  empty that hand: fists for melee, nothing to shoot, no shield;
##   `wield {kind, auto: true}`  back to the best carried, as before anything was chosen.
## A chosen piece no longer carried counts for nothing: the best carried is held again.
const WIELD_KINDS := ["melee", "ranged", "shield"]

static func _wield(_world, defs, pc, cmd: Dictionary) -> String:
	var kind := String(cmd.get("kind", ""))
	var item := String(cmd.get("item", ""))
	var q := int(cmd.get("q", 0)) if _is_num(cmd.get("q", 0)) else -1
	if item != "":
		if not defs.has("items", item):
			return "wield: no such item"
		var d: Dictionary = defs.get_def("items", item)
		var its := String(d.weapon.get("kind", "")) if d.has("weapon") else ("shield" if int(d.get("block", 0)) > 0 else "")
		if not its in WIELD_KINDS:
			return "That isn't something to fight with."
		if kind != "" and kind != its:
			return "That isn't a %s weapon." % kind if kind != "shield" else "That isn't a shield."
		kind = its
	if not kind in WIELD_KINDS:
		return "wield: kind is melee, ranged or shield"
	var h = pc.ai.get("hand")
	if cmd.get("auto", false):
		if h is Dictionary:
			h.erase(kind)
			if h.is_empty():
				pc.ai.erase("hand")
		return ""
	var pick := ["", 0]
	if not cmd.get("none", false):
		if item == "":
			return "wield: which item (or none, or auto)?"
		var have := false
		for s in pc.inventory:
			if String(s.item) == item and int(s.get("q", 0)) == q:
				have = true
		if not have:
			return "You aren't carrying that."
		pick = [item, q]
	if not (h is Dictionary):
		h = {}
		pc.ai["hand"] = h
	h[kind] = pick
	return ""
