class_name Expedition
extends RefCounted
## Rules and progression for one expedition, independent of rendering and input.

const SECTORS := [
	{"name": "THE QUIET BELT", "subtitle": "Every great expedition starts with a small haul.", "quota": 8, "seconds": 65.0, "rocks": 6, "speed": 0.85, "drones": 0, "storm": false, "color": Color("78f5dd")},
	{"name": "BROKEN RELAY", "subtitle": "Old sentries still guard these forgotten signals.", "quota": 10, "seconds": 65.0, "rocks": 8, "speed": 1.0, "drones": 2, "storm": false, "color": Color("8caeff")},
	{"name": "THE STORMFRONT", "subtitle": "One last haul. Watch the incoming meteor lanes.", "quota": 12, "seconds": 70.0, "rocks": 9, "speed": 1.1, "drones": 2, "storm": true, "color": Color("f3b77b")},
]
const DEEP_SECTORS := [
	{"feature": "", "name": "THE SHELF", "subtitle": "At the lip of a deeper orbit.", "quota": 9, "seconds": 65.0, "rocks": 7, "speed": 0.85, "drones": 1, "storm": false, "color": Color("78f5dd")},
	{"feature": "spires", "name": "FOUNDRY SPIRES", "subtitle": "Slide around the silent refineries.", "quota": 10, "seconds": 70.0, "rocks": 6, "speed": 1.0, "drones": 2, "storm": false, "color": Color("ffb878")},
	{"feature": "well", "name": "THE WELL", "subtitle": "Pulse to reverse the pull.", "quota": 11, "seconds": 70.0, "rocks": 7, "speed": 1.0, "drones": 1, "storm": true, "color": Color("b1a0ff")},
	{"feature": "leviathan", "loose_cores": 6, "name": "THE LEVIATHAN", "subtitle": "Crack the vents. Bring the light home.", "quota": 12, "seconds": 80.0, "rocks": 4, "speed": 0.85, "drones": 0, "storm": false, "color": Color("ffaaa0")},
]
const UPGRADES := {
	"magnet": {"name": "TRACTOR ARRAY", "tag": "SALVAGE", "description": "Pull cores in from much farther away.\nKeep your pickup chain alive.", "stat": "+65 pickup range per level", "color": Color("f3c77b")},
	"dash": {"name": "TWIN CAPACITORS", "tag": "MOBILITY", "description": "Dash more often and fly faster.\nTurn tight escapes into a habit.", "stat": "−0.3s dash recharge · +8% speed", "color": Color("78f5dd")},
	"hull": {"name": "REINFORCED HULL", "tag": "SURVIVAL", "description": "An extra hull point and a repair.\nA little room for a rough landing.", "stat": "+1 maximum hull · +1 repair", "color": Color("ffaaa0")},
	"pulse": {"name": "ION RESONATOR", "tag": "CONTROL", "description": "Clear more space with your pulse.\nStun sentries and scatter debris.", "stat": "+65 pulse range · −1s recharge", "color": Color("a7a0ff")},
	"chain": {"name": "CHAIN BATTERY", "tag": "COMBO", "description": "Keep your pickup chain alive.\nLevel 2 unlocks the x5 multiplier.", "stat": "+1.5s chain window per level", "color": Color("f3c77b")},
	"ballast": {"name": "BALLAST DAMPERS", "tag": "HAULING", "description": "Carry a full hold at full speed.\nUnload faster at every dock.", "stat": "No cargo drag · −0.2s banking / level", "color": Color("78d8c6")},
	"chrono": {"name": "CHRONOMETER", "tag": "TIME", "description": "More time for every later sector.\nMake room for one more haul.", "stat": "+8s sector clock per level", "color": Color("8caeff")},
	"ram": {"name": "RAM PLATING", "tag": "ASSAULT", "description": "Stay protected through longer dashes.\nDash-shatters extend the clock.", "stat": "+0.1s dash · +1.5s / shatter / level", "color": Color("ffaaa0")},
	"wing": {"name": "SALVAGE WING", "tag": "ESCORT", "description": "A companion collects nearby cores.\nLevel 2 brings a second wing.", "stat": "+1 orbiting salvage drone per level", "color": Color("78f5dd")},
	"overdrive": {"name": "OVERDRIVE CORE", "tag": "CONTROL", "description": "Linked pickups fire a free ion pulse.\nEvery sixth core; fourth at level 2.", "stat": "Free pulses at chain 6 / 4", "color": Color("a7a0ff")},
}
const CHAIN_WINDOW := 4.5
## Deep Orbit counted cores in one delivery for x2, x3 and x4 haul pay.
const HAUL_TIERS := [3, 5, 7]
## Deep Orbit contracts: licensed rules that raise a victory's Scrap.
const CONTRACTS := {
	"storm": {"name": "STORM CHASER", "tag": "STORM", "rule": "Meteors everywhere", "bonus": 0.3},
	"silent": {"name": "SILENT RUNNING", "tag": "SILENT", "rule": "No pulse", "bonus": 0.4},
	"heavy": {"name": "HEAVY HAUL", "tag": "HEAVY", "rule": "+50% quota, +15s", "bonus": 0.5},
}
## Cards Silent Running keeps out of the draft and the Launch Rig.
const SILENT_CARDS := ["pulse", "overdrive"]
const HEAVY_SCALE := 1.5
const HEAVY_SECONDS := 15.0
## What a co-op host shares with its crew; frame, plating and cards stay per player.
const SHARED := ["route", "sector_index", "sectors_cleared", "cargo", "banked", "score", "chain", "chain_left", "peak_multiplier", "total_banked", "last_bonus"]

var route := "survey"
var frame := "starling"
var plating := false
var rng := RandomNumberGenerator.new()
var unlocked: Array[String] = ["magnet", "dash", "hull", "pulse"]
var cached_offers: Array[String] = []
## Paid redraws at this dock; each doubles the next one's price.
var rerolls := 0
## The host's picks; they bind only Deep Orbit.
var contracts: Array[String] = []
var sectors_cleared := 0
var sector_index := 0
var cargo := 0
var banked := 0
var score := 0
var chain := 0
var chain_left := 0.0
var peak_multiplier := 1
var total_banked := 0
var upgrades: Dictionary = {"magnet": 0, "dash": 0, "hull": 0, "pulse": 0, "chain": 0, "ballast": 0, "chrono": 0, "ram": 0, "wing": 0, "overdrive": 0}
var last_bonus := 0


func sector() -> Dictionary:
	return sectors()[sector_index]


func sectors() -> Array:
	return DEEP_SECTORS if route == "deep" else SECTORS


## A crew always flies Deep Orbit, so its contracts apply from the first draw.
func configure(profile: FlightProfile, seed_value: int, crew: bool = false) -> void:
	route = "deep" if crew else profile.selected_route
	frame = profile.selected_frame
	plating = profile.owns("plating")
	contracts = profile.active_contracts()
	unlocked = profile.unlocked_cards()
	if contract("silent"):
		unlocked.assign(unlocked.filter(func(id: String) -> bool: return not id in SILENT_CARDS))
	rng.seed = seed_value
	if profile.owns("rig"):
		upgrades[unlocked[rng.randi_range(0, unlocked.size() - 1)]] = 1


func contract(id: String) -> bool:
	return route == "deep" and id in contracts


func active_contracts() -> Array[String]:
	return contracts.duplicate() if route == "deep" else [] as Array[String]


static func bonus_for(ids: Array) -> float:
	var bonus := 0.0
	for id in ids:
		if CONTRACTS.has(id):
			bonus += float(CONTRACTS[id].bonus)
	return bonus


func contract_bonus() -> float:
	return bonus_for(active_contracts())


func quota() -> int:
	return _heavy(int(sector().quota))


func loose_cores() -> int:
	return _heavy(int(sector().get("loose_cores", sector().quota)))


func _heavy(count: int) -> int:
	return ceili(count * HEAVY_SCALE) if contract("heavy") else count


func pulse_allowed() -> bool:
	return not contract("silent")


## Meteor lanes: the sector's own storm, or Storm Chaser in every sector.
func storm() -> bool:
	return bool(sector().storm) or contract("storm")


func chain_window() -> float:
	return CHAIN_WINDOW + 1.5 * int(upgrades.chain)


func free_pulse_due() -> bool:
	return int(upgrades.overdrive) > 0 and chain % (4 if int(upgrades.overdrive) == 2 else 6) == 0


func bank_seconds() -> float:
	return 0.7 - 0.2 * int(upgrades.ballast)


func sector_seconds() -> float:
	return float(sector().seconds) + 8 * int(upgrades.chrono) + (HEAVY_SECONDS if contract("heavy") else 0.0)


func collect() -> int:
	cargo += 1
	chain += 1
	chain_left = chain_window()
	var points := 100 * multiplier()
	peak_multiplier = maxi(peak_multiplier, multiplier())
	score += points
	return points


func multiplier() -> int:
	return mini(5 if int(upgrades.chain) == 2 else 4, 1 + chain / 3)


func tick(delta: float) -> void:
	chain_left = maxf(0, chain_left - delta)
	if chain_left <= 0:
		chain = 0


func break_chain() -> void:
	chain = 0
	chain_left = 0


func bank_cargo() -> int:
	return bank_hold(cargo)


## Banks one ship's hold out of the crew's combined cargo. `counted` cores earn
## the haul multiplier; the rest are recovered spill and bank plain. -1: all counted.
func bank_hold(count: int, counted: int = -1) -> int:
	count = clampi(count, 0, cargo)
	banked += count
	total_banked += count
	cargo -= count
	score += delivery_points(count, count if counted < 0 else counted)
	return count


func delivery_points(count: int, counted: int) -> int:
	counted = clampi(counted, 0, count)
	return counted * 50 * haul_multiplier(counted) + (count - counted) * 50


## Survey keeps its flat delivery pay.
func haul_multiplier(counted: int) -> int:
	if route != "deep":
		return 1
	var multiplier := 1
	for tier in HAUL_TIERS:
		if counted >= tier:
			multiplier += 1
	return multiplier


## A hit knocks half a hold loose, rounded up.
static func spill_count(load: int) -> int:
	return ceili(load / 2.0)


## A spilled core back aboard: cargo again, but no pickup points or chain.
func recover() -> void:
	cargo += 1


func drop_hold(count: int) -> void:
	cargo = maxi(0, cargo - count)


func quota_met() -> bool:
	return banked >= quota()


func complete_sector(seconds: float, hull: int) -> int:
	sectors_cleared += 1
	last_bonus = int(seconds) * 10 + hull * 150
	score += last_bonus
	return last_bonus


func upgrade_offers() -> Array[String]:
	if cached_offers.is_empty():
		_deal([])
	return cached_offers.duplicate()


## Scrap for the next reroll at this dock: 50, then 100, 200...
func reroll_cost() -> int:
	return 50 << rerolls


## Only sold while some eligible card is off the table.
func can_reroll() -> bool:
	var table := upgrade_offers()
	return _eligible().any(func(id: String) -> bool: return not id in table)


## A paid redraw: cards not just shown first, topped up from the shown ones.
func reroll_offers() -> Array[String]:
	if not can_reroll():
		return upgrade_offers()
	var shown := upgrade_offers()
	cached_offers.clear()
	rerolls += 1
	_deal(shown)
	return cached_offers.duplicate()


func _eligible() -> Array[String]:
	var pool: Array[String] = []
	for id in unlocked:
		if int(upgrades[id]) < 2:
			pool.append(id)
	return pool


## Three cards, one already installed when possible. With nothing shown this
## is the original draft, draw for draw, so seeded runs deal the same cards.
func _deal(shown: Array[String]) -> void:
	var pool: Array[String] = []
	var installed: Array[String] = []
	for id in _eligible():
		if not id in shown:
			pool.append(id)
			if int(upgrades[id]) > 0:
				installed.append(id)
	if not installed.is_empty():
		var id := installed[rng.randi_range(0, installed.size() - 1)]
		cached_offers.append(id)
		pool.erase(id)
	while cached_offers.size() < 3 and not pool.is_empty():
		var index := rng.randi_range(0, pool.size() - 1)
		cached_offers.append(pool[index])
		pool.remove_at(index)
	var again := shown.duplicate()
	while cached_offers.size() < 3 and not again.is_empty():
		var index := rng.randi_range(0, again.size() - 1)
		cached_offers.append(again[index])
		again.remove_at(index)
	for i in range(cached_offers.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var value := cached_offers[i]
		cached_offers[i] = cached_offers[j]
		cached_offers[j] = value


func advance(upgrade: String) -> bool:
	if not quota_met() or sector_index >= sectors().size() - 1 or not upgrade in upgrade_offers():
		return false
	upgrades[upgrade] += 1
	cached_offers.clear()
	rerolls = 0
	sector_index += 1
	cargo = 0
	banked = 0
	break_chain()
	return true


func shared_state() -> Dictionary:
	var state := {"upgrades": upgrades.duplicate(), "offers": cached_offers.duplicate(), "contracts": contracts.duplicate()}
	for key in SHARED:
		state[key] = get(key)
	return state


func load_shared(state: Dictionary) -> void:
	for key in SHARED:
		set(key, state[key])
	upgrades = state.upgrades.duplicate()
	cached_offers.assign(state.offers)
	contracts.assign(state.get("contracts", []))


## The few fields that change mid-sector, streamed many times a second.
func live_state() -> Array:
	return [score, cargo, banked, chain, chain_left, peak_multiplier, total_banked]


func load_live(state: Array) -> void:
	score = state[0]
	cargo = state[1]
	banked = state[2]
	chain = state[3]
	chain_left = state[4]
	peak_multiplier = state[5]
	total_banked = state[6]


func rank() -> String:
	if score >= (22000 if route == "deep" else 12500):
		return "S"
	if score >= (17000 if route == "deep" else 9500):
		return "A"
	if score >= (12000 if route == "deep" else 7000):
		return "B"
	return "C"
