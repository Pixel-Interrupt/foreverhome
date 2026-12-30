extends RefCounted
## 1.0 (startup_8s; the designer: "Start-up under 8 seconds"): the world loaded while the game's
## scripts are still compiling.
##
## On the phone the scripts took 8.2 s to compile, and only then did main.gd load the data and the
## world (1.7 s) and the route grid and terrain plan (0.7 s), one after the other. This script
## needs only the few scripts that work does, so the loading screen (view/boot.gd) compiles it
## first, runs `run` on a worker thread, and compiles the rest of the game at the same time. main's
## `_load_world` then takes what was loaded here (`main.early`) instead of loading it again, and
## does the rest as before. It touches no nodes, and it saves nothing: a world that needs saving
## (problems in its data, a first start) is saved by main as before.

const Defs := preload("res://sim/defs/defs.gd")
const Store := preload("res://sim/save/store.gd")
const Trial := preload("res://sim/save/trial.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const TileArt := preload("res://view/tile_art.gd")

## Everything the game reaches through Lazy (Lazy.WARM, which holds every Lazy.l path in sim/, and
## what sim/save/ reaches), compiled with this script. Reached at run time instead, each waited for
## the rest of the game's scripts to finish compiling (the phone: the world took 6 s instead of 1.7,
## stalled on one of them), and the screen's last building step compiled them again (Lazy.warm,
## 1 s on the phone): now cache hits. tests/test_startup100.py holds that it covers Lazy.WARM.
const LOAD_TIME := [
	preload("res://sim/core/clock.gd"),
	preload("res://sim/core/commands.gd"),
	preload("res://sim/core/words.gd"),
	preload("res://sim/sim.gd"),
	preload("res://sim/state/entity.gd"),
	preload("res://sim/state/world.gd"),
	preload("res://sim/systems/ai.gd"),
	preload("res://sim/systems/aims.gd"),
	preload("res://sim/systems/almanac.gd"),
	preload("res://sim/systems/animals.gd"),
	preload("res://sim/systems/apprentice.gd"),
	preload("res://sim/systems/arena.gd"),
	preload("res://sim/systems/arms.gd"),
	preload("res://sim/systems/asks.gd"),
	preload("res://sim/systems/atlas.gd"),
	preload("res://sim/systems/bands.gd"),
	preload("res://sim/systems/belt.gd"),
	preload("res://sim/systems/bent.gd"),
	preload("res://sim/systems/blight.gd"),
	preload("res://sim/systems/body.gd"),
	preload("res://sim/systems/breaks.gd"),
	preload("res://sim/systems/bridges.gd"),
	preload("res://sim/systems/building.gd"),
	preload("res://sim/systems/buildings.gd"),
	preload("res://sim/systems/burning.gd"),
	preload("res://sim/systems/calligraphy.gd"),
	preload("res://sim/systems/camp_band.gd"),
	preload("res://sim/systems/cards.gd"),
	preload("res://sim/systems/cartography.gd"),
	preload("res://sim/systems/carts.gd"),
	preload("res://sim/systems/casting.gd"),
	preload("res://sim/systems/cattle.gd"),
	preload("res://sim/systems/charring.gd"),
	preload("res://sim/systems/crossings.gd"),
	preload("res://sim/systems/droving.gd"),
	preload("res://sim/systems/haulage.gd"),
	preload("res://sim/systems/outlaws.gd"),
	preload("res://sim/systems/oxcarts.gd"),
	preload("res://sim/systems/seeds.gd"),
	preload("res://sim/systems/smelter_heat.gd"),
	preload("res://sim/systems/finery.gd"),
	preload("res://sim/systems/stone.gd"),
	preload("res://sim/systems/village_lights.gd"),
	preload("res://sim/systems/chest.gd"),
	preload("res://sim/systems/children.gd"),
	preload("res://sim/systems/chore_list.gd"),
	preload("res://sim/systems/chronicle.gd"),
	preload("res://sim/systems/claims.gd"),
	preload("res://sim/systems/climate.gd"),
	preload("res://sim/systems/clothes.gd"),
	preload("res://sim/systems/cold.gd"),
	preload("res://sim/systems/combat.gd"),
	preload("res://sim/systems/comfort.gd"),
	preload("res://sim/systems/companion.gd"),
	preload("res://sim/systems/consign.gd"),
	preload("res://sim/systems/contagion.gd"),
	preload("res://sim/systems/couples.gd"),
	preload("res://sim/systems/covenant.gd"),
	preload("res://sim/systems/cover.gd"),
	preload("res://sim/systems/culture.gd"),
	preload("res://sim/systems/dark.gd"),
	preload("res://sim/systems/defend.gd"),
	preload("res://sim/systems/disease.gd"),
	preload("res://sim/systems/dismantle.gd"),
	preload("res://sim/systems/doors.gd"),
	preload("res://sim/systems/dreaming.gd"),
	preload("res://sim/systems/dyes.gd"),
	preload("res://sim/systems/elders.gd"),
	preload("res://sim/systems/enchant.gd"),
	preload("res://sim/systems/exodus.gd"),
	preload("res://sim/systems/expel.gd"),
	preload("res://sim/systems/explore.gd"),
	preload("res://sim/systems/explore_trip.gd"),
	preload("res://sim/systems/far.gd"),
	preload("res://sim/systems/farming.gd"),
	preload("res://sim/systems/fellowship.gd"),
	preload("res://sim/systems/feral.gd"),
	preload("res://sim/systems/fights.gd"),
	preload("res://sim/systems/fire.gd"),
	preload("res://sim/systems/flags.gd"),
	preload("res://sim/systems/forays.gd"),
	preload("res://sim/systems/fords.gd"),
	preload("res://sim/systems/formations.gd"),
	preload("res://sim/systems/gates.gd"),
	preload("res://sim/systems/age_skills.gd"),   # 1.3 (skill_pace_retrofit)
	preload("res://sim/systems/gods.gd"),
	preload("res://sim/systems/graves.gd"),
	preload("res://sim/systems/groups.gd"),
	preload("res://sim/systems/grudges.gd"),
	preload("res://sim/systems/hardening.gd"),
	preload("res://sim/systems/help_dreams.gd"),
	preload("res://sim/systems/hemp.gd"),
	preload("res://sim/systems/herds.gd"),
	preload("res://sim/systems/history.gd"),
	preload("res://sim/systems/hollow.gd"),
	preload("res://sim/systems/home_crafts.gd"),
	preload("res://sim/systems/hospitality.gd"),
	preload("res://sim/systems/hunt_chore.gd"),
	preload("res://sim/systems/injuries.gd"),
	preload("res://sim/systems/inventory.gd"),
	preload("res://sim/systems/kill_share.gd"),
	preload("res://sim/systems/kin.gd"),
	preload("res://sim/systems/kindness.gd"),
	preload("res://sim/systems/knowledge.gd"),
	preload("res://sim/systems/known.gd"),
	preload("res://sim/systems/land.gd"),
	preload("res://sim/systems/lands.gd"),
	preload("res://sim/systems/layout.gd"),
	preload("res://sim/systems/leanings.gd"),
	preload("res://sim/systems/legacy.gd"),
	preload("res://sim/systems/light.gd"),
	preload("res://sim/systems/livestock.gd"),
	preload("res://sim/systems/magic.gd"),
	preload("res://sim/systems/mapgen.gd"),
	preload("res://sim/systems/maps.gd"),
	preload("res://sim/systems/march.gd"),
	preload("res://sim/systems/mercantile.gd"),
	preload("res://sim/systems/market_notice.gd"),   # 1.5: its first look is as the hour turns, walking
	preload("res://sim/systems/mint.gd"),
	preload("res://sim/systems/movement.gd"),
	preload("res://sim/systems/moving.gd"),
	preload("res://sim/systems/names.gd"),
	preload("res://sim/systems/nature.gd"),
	preload("res://sim/systems/needs.gd"),
	preload("res://sim/systems/newcomer.gd"),
	preload("res://sim/systems/news.gd"),
	preload("res://sim/systems/night.gd"),
	preload("res://sim/systems/oaksong.gd"),
	preload("res://sim/systems/offers.gd"),
	preload("res://sim/systems/omens.gd"),
	preload("res://sim/systems/orders.gd"),
	preload("res://sim/systems/pacts.gd"),
	preload("res://sim/systems/parity.gd"),
	preload("res://sim/systems/parties.gd"),
	preload("res://sim/systems/pathing.gd"),
	preload("res://sim/systems/paths.gd"),
	preload("res://sim/systems/pens.gd"),
	preload("res://sim/systems/peoples.gd"),
	preload("res://sim/systems/petitions.gd"),
	preload("res://sim/systems/pets.gd"),
	preload("res://sim/systems/piles.gd"),
	preload("res://sim/systems/places.gd"),
	preload("res://sim/systems/plans.gd"),
	preload("res://sim/systems/poison.gd"),
	preload("res://sim/systems/pouch.gd"),
	preload("res://sim/systems/preserve.gd"),
	preload("res://sim/systems/pricing.gd"),
	preload("res://sim/systems/priorities.gd"),
	preload("res://sim/systems/projects.gd"),
	preload("res://sim/systems/prospect.gd"),
	preload("res://sim/systems/prosperity.gd"),
	preload("res://sim/systems/purpose.gd"),
	preload("res://sim/systems/quality.gd"),
	preload("res://sim/systems/rafts.gd"),
	preload("res://sim/systems/raids.gd"),
	preload("res://sim/systems/regrass.gd"),
	preload("res://sim/systems/remedies.gd"),
	preload("res://sim/systems/repute.gd"),
	preload("res://sim/systems/requests.gd"),
	preload("res://sim/systems/rings.gd"),
	preload("res://sim/systems/roads.gd"),
	preload("res://sim/systems/rounds.gd"),
	preload("res://sim/systems/rouse.gd"),
	preload("res://sim/systems/ruins.gd"),
	preload("res://sim/systems/sally.gd"),
	preload("res://sim/systems/salt.gd"),
	preload("res://sim/systems/saplings.gd"),
	preload("res://sim/systems/orchard.gd"),
	preload("res://sim/systems/sea.gd"),
	preload("res://sim/systems/seams.gd"),
	preload("res://sim/systems/seek.gd"),
	preload("res://sim/systems/selling.gd"),
	preload("res://sim/systems/services.gd"),
	preload("res://sim/systems/settling.gd"),
	preload("res://sim/systems/share.gd"),
	preload("res://sim/systems/sight.gd"),
	preload("res://sim/systems/siting.gd"),
	preload("res://sim/systems/sleep.gd"),
	preload("res://sim/systems/slumber.gd"),
	preload("res://sim/systems/smithing.gd"),
	preload("res://sim/systems/snares.gd"),
	preload("res://sim/systems/social.gd"),
	preload("res://sim/systems/soil.gd"),
	preload("res://sim/systems/spoil.gd"),
	preload("res://sim/systems/spoilage.gd"),
	preload("res://sim/systems/stances.gd"),
	preload("res://sim/systems/standing.gd"),
	preload("res://sim/systems/start_cards.gd"),
	preload("res://sim/systems/story.gd"),
	preload("res://sim/systems/strain.gd"),
	preload("res://sim/systems/strays.gd"),
	preload("res://sim/systems/strike.gd"),
	preload("res://sim/systems/strikeout.gd"),
	preload("res://sim/systems/supply.gd"),
	preload("res://sim/systems/surplus.gd"),
	preload("res://sim/systems/sward.gd"),
	preload("res://sim/systems/tailoring.gd"),
	preload("res://sim/systems/tales.gd"),
	preload("res://sim/systems/team.gd"),
	preload("res://sim/systems/tend.gd"),
	preload("res://sim/systems/tents.gd"),
	preload("res://sim/systems/textiles.gd"),
	preload("res://sim/systems/theft.gd"),
	preload("res://sim/systems/threat.gd"),
	preload("res://sim/systems/tier3.gd"),
	preload("res://sim/systems/tiers.gd"),
	preload("res://sim/systems/tongues.gd"),
	preload("res://sim/systems/tools.gd"),
	preload("res://sim/systems/tracks.gd"),
	preload("res://sim/systems/trade.gd"),
	preload("res://sim/systems/training.gd"),
	preload("res://sim/systems/traits.gd"),
	preload("res://sim/systems/trip.gd"),
	preload("res://sim/systems/trip_end.gd"),
	preload("res://sim/systems/trip_kit.gd"),
	preload("res://sim/systems/trouble.gd"),
	preload("res://sim/systems/tutor.gd"),
	preload("res://sim/systems/undead.gd"),
	preload("res://sim/systems/unmake.gd"),
	preload("res://sim/systems/upgrades.gd"),
	preload("res://sim/systems/vermin.gd"),
	preload("res://sim/systems/villages.gd"),
	preload("res://sim/systems/ways.gd"),
	preload("res://sim/systems/wear.gd"),
	preload("res://sim/systems/weather.gd"),
	preload("res://sim/systems/welcome.gd"),
	preload("res://sim/systems/wilding.gd"),
	preload("res://sim/systems/wildlife.gd"),
	preload("res://sim/systems/work.gd"),
	preload("res://sim/systems/worship.gd"),
	preload("res://sim/systems/years.gd"),
]

var defs = null
var store = null
var trial := false
var recovered := ""       # what Trial.recover finished, if anything (main prints it)
var result := {}          # Store.load_world's answer
var data_fatal := []      # the game's own data failed to load: [heading, detail]
var terrain_plan := {}    # TileArt.plan_coords, when there was a world to plan
var ms := [0, 0]          # data + world, routes (ms)
var done := false


## The world folder main will use (its `--world-dir`, or user://world).
static func world_dir() -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find("--world-dir")
	return a[i + 1] if i >= 0 and i + 1 < a.size() else "user://world"


func run() -> void:
	var t0 := Time.get_ticks_msec()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		data_fatal = ["The game's data has problems", "\n".join(defs.errors)]
		done = true
		return
	recovered = Trial.recover(ProjectSettings.globalize_path(world_dir()))
	store = Store.new(world_dir())
	trial = Trial.active(store.dir)
	result = store.load_world(defs)
	var t1 := Time.get_ticks_msec()
	var world = result.get("world")
	if String(result.get("fatal", "")) == "" and world != null:
		Pathing.grid(world.map)   # (kept by Pathing: main's own call finds it built)
		terrain_plan = TileArt.plan_coords(defs, world.map)
	ms = [t1 - t0, Time.get_ticks_msec() - t1]
	done = true
