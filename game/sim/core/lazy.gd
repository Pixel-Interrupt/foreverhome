extends RefCounted
## A script looked up by path once and kept (0.32+). `load()` takes about 40 µs a call on
## the dev PC, and the simulation used it in its hottest loops to reach a system without a
## preload cycle; through here it's a dictionary lookup.

static var _cache := {}


static func l(path: String):
	var s = _cache.get(path)
	if s == null:
		s = load(path)
		_cache[path] = s
	return s


## 0.47 (speed): every script the simulation reaches through here, loaded once at start-up
## (`warm`, from the screen's boot) rather than the first time a villager's turn needs it: a
## script's first load is its compiling, 30 to 250 ms on the dev PC each (fellowship, standing,
## purpose, traits...), and those came as hitches in the first minutes of play.
## tests/test_snap047.py holds that every Lazy.l path in sim/ is listed here.
const WARM := [
	"res://sim/systems/restless.gd",   # 1.6: who walks on a sour night (systems/restless.gd)
	"res://sim/systems/skill_split.gd",   # 1.6: the gathering skills everyone has (systems/skill_split.gd)
	"res://sim/systems/regard.gd",   # 1.6: why someone likes or dislikes you (systems/regard.gd)
	"res://sim/systems/cold.gd",   # 1.3.2: chilled through away from home (systems/cold.gd)
	"res://sim/systems/age_skills.gd",   # 1.3 (skill_pace_retrofit): older worlds' villagers lifted to their years, once
	"res://sim/systems/help_dreams.gd",   # 1.2: help dreams on waking (systems/help_dreams.gd)
	"res://sim/systems/kill_share.gd",   # 1.1: big game brought home (systems/kill_share.gd); missed from the list in 1.1
	"res://sim/systems/stone.gd",   # 1.5: rubble that runs out, and a ruin's stone
	"res://sim/systems/rustle.gd",   # 1.7: animals robbers take (systems/rustle.gd)
	"res://sim/systems/droving.gd",   # 1.5: animals driven to market
	"res://sim/systems/seeds.gd",   # 1.5: good seed
	"res://sim/systems/haulage.gd",   # 1.5: villagers' oxcarts (systems/haulage.gd)
	"res://sim/systems/crossings.gd",   # 1.5: bridges a village's carts want (systems/crossings.gd)
	"res://sim/systems/parties.gd",   # 1.2: work parties (systems/parties.gd)
	"res://sim/systems/seams.gd",   # 1.2: new seams (systems/seams.gd)
	"res://sim/systems/selling.gd",   # 1.2: making to sell (systems/selling.gd)
	"res://sim/systems/spoil.gd",   # 1.2: ground dug out (systems/spoil.gd)
	"res://sim/systems/trip_end.gd",   # 1.2: the player's band never ends unseen (systems/trip_end.gd)
	"res://sim/systems/surplus.gd",   # 1.0: villages beyond subsisting (systems/surplus.gd)
	"res://sim/systems/backing.gd",   # 1.6: a village's project chosen by who is behind it (systems/backing.gd)
	"res://sim/systems/habits.gd",   # 1.6: who at home is quickest to a chore (systems/habits.gd)
	"res://sim/systems/catching.gd",   # 1.6: what somebody was seen to bring home (systems/catching.gd)
	"res://sim/systems/doings.gd",   # 1.6: what only the player did, done by villagers (systems/doings.gd)
	"res://sim/systems/undertakings.gd",   # 1.6: a village's projects of its own trade (systems/undertakings.gd)
	"res://sim/systems/projects.gd",   # 1.0: a village's project (systems/projects.gd)
	"res://sim/systems/apprentice.gd",   # 0.99: apprenticeships
	"res://sim/systems/legacy.gd",   # 0.98: a life's mark, tallied as deeds are written
	"res://sim/systems/strays.gd",   # 0.96: fed strays keep a patch and raid stores
	"res://sim/systems/welcome.gd",   # 0.96: asking the head to move in
	"res://sim/systems/gates.gd",   # 0.95: walls and gates
	"res://sim/core/clock.gd",
	"res://sim/core/commands.gd",
	"res://sim/sim.gd",
	"res://sim/systems/regrass.gd",   # 0.93: the one-off grassing of empty villages
	"res://sim/systems/cover.gd",   # 0.94: palisade stretches (raiders routed to the gate, Doors.route)
	"res://sim/systems/trench.gd",   # 1.6: a ditch before a wall
	"res://sim/systems/rings.gd",   # 0.94: older lands' guard villages closed into a ring, once
	"res://sim/systems/atlas.gd",   # 0.79: the cylinder of maps (systems/atlas.gd)
	"res://sim/systems/lands.gd",   # 0.84: the player's records across the lands (systems/lands.gd)
	"res://sim/state/world.gd",   # 0.85: lands.gd reads World.KEEP_DAYS through Lazy (already loaded by then: a cache entry)
	"res://sim/systems/enchant.gd",   # 0.64: enchantments (systems/enchant.gd)
	"res://sim/systems/knowledge.gd",   # 0.68: what someone knows how to make or build (systems/knowledge.gd)
	"res://sim/systems/carts.gd",   # 0.65: the household's handcart (systems/carts.gd)
	"res://sim/systems/piles.gd",   # 0.72: tidying loose piles into the stores (systems/piles.gd)
	"res://sim/systems/pets.gd",   # 0.72: hungry pets come to their keeper (systems/pets.gd)
	"res://sim/systems/elders.gd",   # 0.72: the sliding age penalty (systems/elders.gd)
	"res://sim/systems/known.gd",   # 0.72: what the household has heard of each village (systems/known.gd)
	"res://sim/systems/sally.gd",   # 0.66: lead them out (systems/sally.gd)
	"res://sim/systems/orders.gd",   # 0.79: band orders (systems/orders.gd)
	"res://sim/systems/march.gd",   # 0.80: a band's loose marching order (systems/march.gd)
	"res://sim/systems/gods.gd",   # 0.81: faith, favour, offerings and shrines (systems/gods.gd)
	"res://sim/systems/parity.gd",   # 0.94: villagers experiment and poison (systems/parity.gd)
	"res://sim/systems/chest.gd",   # 0.99: personal chests (systems/chest.gd)
	"res://sim/systems/breaks.gd",   # 0.82: reached through Lazy now (systems/magic.gd)
	"res://sim/systems/tutor.gd",   # 0.82: offering to teach (systems/tutor.gd)
	"res://sim/systems/history.gd",   # 0.82: what the homestead's history keeps (systems/history.gd)
	"res://sim/systems/strikeout.gd",   # 0.83: founding a village where the player slept (systems/strikeout.gd)
	"res://sim/systems/children.gd",   # 0.84: children at home (systems/children.gd)
	"res://sim/systems/strike.gd",   # 0.67: when a refused band strikes, and the watch (systems/strike.gd)
	"res://sim/systems/flags.gd",   # 0.67: flags on the map (systems/flags.gd)
	"res://sim/systems/calligraphy.gd", "res://sim/systems/hemp.gd",   # 0.68: written plans, the scribes; hemp retted in water
	"res://sim/systems/dyes.gd", "res://sim/systems/cartography.gd",   # 1.3: dyes and hangings; the cartographer and the tower's maps
	"res://sim/systems/pricing.gd",   # 0.71: pricing by need, a lot unit by unit (systems/pricing.gd)
	"res://sim/systems/cards.gd",   # 0.75: the player's stance cards (systems/cards.gd)
	"res://sim/systems/culture.gd",   # 0.78: draw, borders, a village eaten (systems/culture.gd)
	"res://sim/systems/bands.gd",   # 0.77: bands grow teeth (systems/bands.gd)
	"res://sim/systems/arena.gd",   # 0.67.1: an Arena match fought out, a minute at a time (Sim.step_begin)
	"res://sim/systems/pouch.gd",   # 0.68: coin pouches (systems/pouch.gd)
	"res://sim/systems/belt.gd",   # 0.92: the potion belt
	"res://sim/systems/slumber.gd", "res://sim/systems/herds.gd",   # 0.70: beasts sleep; herds huddle, flee or stand
	"res://sim/systems/soil.gd",   # 0.70: a field's heart, rotation, paddies (systems/soil.gd)
	"res://sim/systems/trip.gd",   # 0.67: bands for your own endeavours (systems/trip.gd)
	"res://sim/systems/explore_trip.gd",   # 0.92: the exploring band (systems/explore_trip.gd)
	"res://sim/systems/trip_kit.gd",       # 0.92: kit drawn for a trip (systems/trip_kit.gd)
	"res://sim/systems/camp_band.gd",   # 0.92: the permanent band
	"res://sim/systems/settlers.gd",   # 1.7: a band that strikes out with an oxcart
	"res://sim/systems/tend.gd",   # 0.92: a healer's trip
	"res://sim/systems/pacts.gd",   # 0.69: pacts and fealty between villages, tithes (systems/pacts.gd)
	"res://sim/systems/rounds.gd",   # 0.85: villages' own traders (systems/rounds.gd)
	"res://sim/systems/mercantile.gd", "res://sim/systems/consign.gd",   # 1.3: market day, the carrying trade, partners, the warehouse; goods left to sell
	"res://sim/systems/couples.gd", "res://sim/systems/start_cards.gd", "res://sim/systems/kin.gd",   # 0.70: a couple in every village (kin: never paired); the villages a new character may start in
	"res://sim/systems/defend.gd",   # 0.69: defending pact partners, and levies (systems/defend.gd)
	"res://sim/systems/sleep.gd",   # 0.67: (trip.gd: a band out sleeps where it is)
	"res://sim/systems/night.gd", "res://sim/systems/hardening.gd",
	"res://sim/systems/tiers.gd", "res://sim/systems/wear.gd", "res://sim/systems/tier3.gd",
	"res://sim/systems/trouble.gd", "res://sim/systems/grudges.gd", "res://sim/systems/groups.gd",   # 0.50
	"res://sim/systems/forays.gd",   # 0.84 (folk)
	"res://sim/systems/covenant.gd",   # 0.84 (covenants)
	"res://sim/systems/dreaming.gd",   # 0.84 (dream)
	"res://sim/systems/villages.gd",   # 0.51
	"res://sim/systems/tongues.gd",   # 0.93
	"res://sim/systems/bent.gd",   # 0.54
	"res://sim/systems/tools.gd",   # 0.54.2
	"res://sim/systems/exodus.gd", "res://sim/systems/land.gd",   # 0.52 (land: exodus reads its yields)
	"res://sim/systems/paths.gd",   # 0.53
	"res://sim/systems/layout.gd",   # 0.85: where a village builds
	"res://sim/systems/cure.gd",   # 1.7: gone to be healed
	"res://sim/systems/escort.gd",   # 1.6: guards hired for the road
	"res://sim/systems/waylay.gd",   # 1.6: robbed on the road
	"res://sim/systems/stand_by.gd",   # 1.6: a defending band, waiting
	"res://sim/systems/indoors.gd",   # 1.6: idle under one roof, they talk or teach
	"res://sim/systems/practice.gd",   # 1.6: what is practised, and a full pack home
	"res://sim/systems/textiles.gd",   # 0.54
	"res://sim/systems/home_crafts.gd",   # 0.61: pelts stitched into hides
	"res://sim/systems/tailoring.gd",   # 0.74: the better clothes made for the household
	"res://sim/systems/saplings.gd",   # 0.54
	"res://sim/systems/orchard.gd",   # 1.5
	"res://sim/systems/oxcarts.gd",   # 1.5
	"res://sim/systems/ways.gd",   # 1.5
	"res://sim/systems/oaksong.gd",   # 0.95: Oaksinging
	"res://sim/systems/sward.gd",   # 0.68: fescue sown in pens
	"res://sim/systems/wilding.gd",   # 0.95: nature takes back what is left empty
	"res://sim/systems/snares.gd",   # 0.96: snares set on the map
	"res://sim/systems/tracks.gd",   # 1.1: tracks read on the ground
	"res://sim/systems/seek.gd",   # 0.96: bands seeking a teacher
	"res://sim/systems/prospect.gd",   # 0.96: villagers chase ore tales
	"res://sim/systems/expel.gd",   # 0.96: a head decides who is sent away
	"res://sim/core/words.gd",   # 0.96: the one joiner, now looked up at run time
	"res://sim/systems/tales.gd",   # 0.96: tall tales of ruins and ore
	"res://sim/systems/scouts.gd",   # 1.6: a band looks before it robs
	"res://sim/systems/gratitude.gd",   # 1.6: what a lesson is worth to whoever learns
	"res://sim/systems/unease.gd",   # 1.6: strangers whose business nobody can explain
	"res://sim/systems/whereabouts.gd",   # 1.6: where the villages are, as people know it
	"res://sim/systems/herd_tales.gd",   # 1.6: word of the feral herds
	"res://sim/systems/cattle.gd",   # 0.70: cows and pigs
	"res://sim/systems/settling.gd",   # 0.56
	"res://sim/systems/pens.gd", "res://sim/systems/wildlife.gd",   # 0.57: room in a pen; the rabbits and deer
	"res://sim/systems/nature.gd", "res://sim/systems/share.gd",   # 0.54.2: the player's nature (and the work it reads)
	"res://sim/systems/mapgen.gd",   # 0.56: a world's map made from its seed: founding, loading
	"res://sim/systems/siting.gd",   # 0.93: what each village kind wants of its site (mapgen, founders, the Strike Out hint)
	"res://sim/systems/tents.gd", "res://sim/systems/rafts.gd", "res://sim/systems/sea.gd",   # 0.62: tents and rafts; 0.77: raiders by longship
	"res://sim/state/entity.gd",
	"res://sim/systems/ai.gd",
	"res://sim/systems/almanac.gd",
	"res://sim/systems/animals.gd",
	"res://sim/systems/arms.gd",
	"res://sim/systems/casting.gd",   # 0.58: staves and idols
	"res://sim/systems/body.gd",
	"res://sim/systems/bridges.gd",
	"res://sim/systems/fords.gd",   # 0.72.1: fords broken up for bridges (systems/fords.gd)
	"res://sim/systems/building.gd",
	"res://sim/systems/buildings.gd",
	"res://sim/systems/chore_list.gd",
	"res://sim/systems/chronicle.gd",
	"res://sim/systems/claims.gd",
	"res://sim/systems/clothes.gd",
	"res://sim/systems/combat.gd",
	"res://sim/systems/formations.gd",   # 0.67: formations (Combat looks it up by a const path)
	"res://sim/systems/team.gd",   # 0.66: Combat's fighting together (looked up by a const path, so the warm check never listed it: the first fight of a session compiled it)
	"res://sim/systems/contagion.gd", "res://sim/systems/vermin.gd", "res://sim/systems/blight.gd",
	"res://sim/systems/comfort.gd",
	"res://sim/systems/companion.gd",
	"res://sim/systems/dark.gd",
	"res://sim/systems/disease.gd",
	"res://sim/systems/dismantle.gd",
	"res://sim/systems/doors.gd",
	"res://sim/systems/explore.gd",
	"res://sim/systems/far.gd",
	"res://sim/systems/feral.gd",
	"res://sim/systems/farming.gd",
	"res://sim/systems/fellowship.gd",
	"res://sim/systems/fights.gd",
	"res://sim/systems/fire.gd",
	"res://sim/systems/graves.gd",
	"res://sim/systems/hospitality.gd",
	"res://sim/systems/injuries.gd",
	"res://sim/systems/inventory.gd",
	"res://sim/systems/kindness.gd",
	"res://sim/systems/leanings.gd",
	"res://sim/systems/livestock.gd",
	"res://sim/systems/magic.gd",
	"res://sim/systems/movement.gd",
	"res://sim/systems/moving.gd",
	"res://sim/systems/names.gd",
	"res://sim/systems/needs.gd",
	"res://sim/systems/newcomer.gd",
	"res://sim/systems/news.gd",
	"res://sim/systems/offers.gd",
	"res://sim/systems/pathing.gd", "res://sim/systems/roads.gd",   # 0.62.1
	"res://sim/systems/peoples.gd",
	"res://sim/systems/petitions.gd",
	"res://sim/systems/places.gd",
	"res://sim/systems/plans.gd",
	"res://sim/systems/poison.gd",
	"res://sim/systems/preserve.gd",
	"res://sim/systems/priorities.gd",
	"res://sim/systems/prosperity.gd",
	"res://sim/systems/purpose.gd",
	"res://sim/systems/aims.gd", "res://sim/systems/maps.gd", "res://sim/systems/omens.gd",   # 0.76: life's paths, the Explorer and maps, omens and dreams
	"res://sim/systems/quality.gd",
	"res://sim/systems/raids.gd",
	"res://sim/systems/remedies.gd",
	"res://sim/systems/requests.gd",
	"res://sim/systems/rouse.gd",
	"res://sim/systems/ruins.gd",
	"res://sim/systems/smithing.gd",
	"res://sim/systems/social.gd",
	"res://sim/systems/spoilage.gd",
	"res://sim/systems/stances.gd",
	"res://sim/systems/standing.gd",
	"res://sim/systems/story.gd",
	"res://sim/systems/strain.gd",   # 0.50: magic's price on the land
	"res://sim/systems/hollow.gd",   # 0.86: hollow magic: taint on the land, and the descent
	"res://sim/systems/hunt_chore.gd",   # 0.86: game loose in a village, hunted (systems/hunt_chore.gd)
	"res://sim/systems/supply.gd",   # 0.86: the stone chain's supply rules (systems/supply.gd)
	"res://sim/systems/burning.gd",   # 0.77: buildings alight, fought, burned down; villages razed
	"res://sim/systems/salt.gd",   # 0.77: salted ground grows nothing, and nobody settles it
	"res://sim/systems/light.gd",   # 0.77: a torch spent setting a building alight (burning.gd)
	"res://sim/systems/repute.gd",   # 0.59: reputation, word of deeds
	"res://sim/systems/sight.gd", "res://sim/systems/asks.gd", "res://sim/systems/groups.gd",   # 0.50
	"res://sim/systems/services.gd",   # 0.59
	"res://sim/systems/worship.gd",   # 0.60
	"res://sim/systems/theft.gd",
	"res://sim/systems/threat.gd",
	"res://sim/systems/trade.gd",
	"res://sim/systems/traits.gd",
	"res://sim/systems/training.gd",   # 0.52: the training yard and the butts
	"res://sim/systems/undead.gd",
	"res://sim/systems/unmake.gd",
	"res://sim/systems/upgrades.gd",
	"res://sim/systems/weather.gd", "res://sim/systems/climate.gd",   # 1.0: climate by world row
	"res://sim/systems/work.gd",
	"res://sim/systems/years.gd", "res://sim/systems/groups.gd",   # 0.50
	"res://sim/systems/mint.gd",   # 0.97: silver, the die, the mint, and coin struck
	"res://sim/systems/village_lights.gd",   # 1.5: lights a comfortable home puts up
	"res://sim/systems/outlaws.gd",   # 1.5: greed, outcasts, and jealousy
	"res://sim/systems/finery.gd",   # 1.5: how finely someone is dressed
	"res://sim/systems/smelter_heat.gd",   # 1.5: a fed smelter grows hot
	"res://sim/systems/gone_wild.gd",   # 1.6: ...and what they gather, cut, cast, and plough
	"res://sim/systems/imprint.gd",   # 1.6: what people do marks the land
	"res://sim/systems/charring.gd",   # 1.3: a loaded smelter chars firewood
	"res://sim/systems/hands.gd",   # 1.6: who gathers food
	"res://sim/systems/longing.gd",   # 1.6: what people want for themselves
	"res://sim/systems/wishes.gd",   # 1.6: ...and what sends them to it
	"res://sim/systems/company.gd",   # 1.6: ...and what the lonely do about it
	"res://sim/systems/setting_out.gd",   # 1.6: whether a trip to trade is worth it
	"res://sim/systems/riches.gd",   # 1.6: what whoever longs to be rich does
	"res://sim/systems/wary.gd",   # 1.6: what people who feel unsafe do
]


## Loads what of WARM isn't loaded yet; how many it loaded.
static func warm() -> int:
	var n := 0
	for path in WARM:
		if not _cache.has(path):
			l(path)
			n += 1
	return n
