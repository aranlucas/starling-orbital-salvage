class_name FlightProfile
extends RefCounted
## Backward-compatible records, Workshop ownership, and preferences.

const ITEMS := {
	"charts": {"name": "Deep Orbit Charts", "cost": 250, "effect": "Unlock the four-sector descent", "module": "Charts"},
	"kestrel": {"name": "Kestrel Frame", "cost": 300, "effect": "Fast interceptor · 2 hull", "module": "Kestrel"},
	"albatross": {"name": "Albatross Frame", "cost": 300, "effect": "Heavy hauler · 4 hull", "module": "Albatross"},
	"chain": {"name": "Chain Battery", "cost": 120, "effect": "+1.5s chain window / level", "module": "Fabricator"},
	"ballast": {"name": "Ballast Dampers", "cost": 120, "effect": "No cargo drag · faster banking", "module": "Fabricator"},
	"chrono": {"name": "Chronometer", "cost": 150, "effect": "+8s to later sector clocks / level", "module": "Fabricator"},
	"ram": {"name": "Ram Plating", "cost": 150, "effect": "Longer dash · shatters add time", "module": "Fabricator"},
	"wing": {"name": "Salvage Wing", "cost": 220, "effect": "An orbiting core collector / level", "module": "Fabricator"},
	"overdrive": {"name": "Overdrive Core", "cost": 220, "effect": "Chained pickups fire free pulses", "module": "Fabricator"},
	"plating": {"name": "Hull Plating", "cost": 250, "effect": "+1 permanent starting / max hull", "module": "Plating"},
	"broker1": {"name": "Scrap Broker I", "cost": 180, "effect": "+15% Scrap payout", "module": "Broker"},
	"broker2": {"name": "Scrap Broker II", "cost": 300, "effect": "+30% total Scrap payout", "module": "Broker", "requires": "broker1"},
	"rig": {"name": "Launch Rig", "cost": 350, "effect": "Start with a random unlocked card", "module": "Rig"},
	"storm": {"name": "Storm Chaser License", "cost": 300, "effect": "Contract: meteor lanes everywhere · +30% Scrap", "module": "Charts", "requires": "charts"},
	"silent": {"name": "Silent Running License", "cost": 350, "effect": "Contract: no ion pulse · +40% Scrap", "module": "Charts", "requires": "charts"},
	"heavy": {"name": "Heavy Haul License", "cost": 400, "effect": "Contract: +50% quota, +15s clocks · +50% Scrap", "module": "Charts", "requires": "charts"},
}
## Scrap a run's rank adds before the route and Broker multipliers.
const RANK_SCRAP := {"S": 150, "A": 100, "B": 50}
const FRAMES := {
	"starling": {"name": "STARLING", "hull": 3, "speed": 1.0, "recharge": 1.3, "magnet": 45.0, "radius": 13.0, "drag": 1.0},
	"kestrel": {"name": "KESTREL", "hull": 2, "speed": 1.15, "recharge": 1.0, "magnet": 45.0, "radius": 11.0, "drag": 1.0},
	"albatross": {"name": "ALBATROSS", "hull": 4, "speed": 0.88, "recharge": 1.5, "magnet": 80.0, "radius": 13.0, "drag": 0.5},
}
var path := "user://starling.cfg"
var best := 0
var victories := 0
var runs := 0
var muted := false
var reduced_motion := false
var view_3d := false
var invert_y := false
var scrap := 0
var owned: Array[String] = []
var route_records: Dictionary = {}
var selected_route := "survey"
var selected_frame := "starling"
## Licensed contracts picked for the next Deep Orbit launch, in CONTRACTS order.
var selected_contracts: Array[String] = []
## Deep Orbit victories flown under each contract.
var contract_wins := {"storm": 0, "silent": 0, "heavy": 0}
var last_scrap := 0
## The rank's share of last_scrap, after multipliers.
var last_rank_scrap := 0
var preview := false
var _needs_backup := false

func enable_preview() -> void:
	preview = true
	path = "user://starling-preview-%d.cfg" % OS.get_process_id()
	owned.assign(ITEMS.keys())
	scrap = 5000

func load_profile() -> void:
	if preview:
		return
	var file := ConfigFile.new()
	var error := file.load(path)
	_needs_backup = error != OK and error != ERR_FILE_NOT_FOUND
	if error != OK:
		return
	best = maxi(0, _saved_count(file.get_value("mission", "best", 0)))
	victories = maxi(0, _saved_count(file.get_value("mission", "victories", 0)))
	runs = maxi(victories, _saved_count(file.get_value("mission", "runs", 0)))
	muted = bool(file.get_value("settings", "muted", false))
	reduced_motion = bool(file.get_value("settings", "reduced_motion", false))
	view_3d = bool(file.get_value("settings", "view_3d", false))
	invert_y = bool(file.get_value("settings", "invert_y", false))
	scrap = maxi(0, _saved_count(file.get_value("workshop", "scrap", 0)))
	owned.clear()
	var saved_owned: Variant = file.get_value("workshop", "owned", [])
	if not saved_owned is Array and not saved_owned is PackedStringArray:
		saved_owned = []
	for id in saved_owned:
		if id is String and ITEMS.has(id) and not id in owned:
			owned.append(id)
	var saved_routes: Variant = file.get_value("mission", "routes", {})
	route_records = {}
	# A new pilot's first run can be a crew's Deep Orbit: that save has no Survey record to infer.
	var only_deep: bool = saved_routes is Dictionary and saved_routes.has("deep") and not saved_routes.has("survey")
	for route in ["survey", "deep"]:
		var fallback := {"best": best, "rank": "—", "runs": runs, "victories": victories} if route == "survey" and not only_deep else {"best": 0, "rank": "—", "runs": 0, "victories": 0}
		var record: Variant = saved_routes.get(route, {}) if saved_routes is Dictionary else {}
		if not record is Dictionary:
			record = {}
		var wins := _saved_count(record.get("victories", fallback.victories), fallback.victories)
		var rank: Variant = record.get("rank", "—")
		route_records[route] = {
			"best": _saved_count(record.get("best", fallback.best), fallback.best),
			"rank": rank if rank is String and rank in ["—", "S", "A", "B", "C"] else "—",
			"runs": maxi(wins, _saved_count(record.get("runs", fallback.runs), fallback.runs)),
			"victories": wins,
		}
	# Every legacy victory was on Survey; honor the free Charts unlock too.
	if route_records.survey.victories > 0 and not owns("charts"):
		owned.append("charts")
	selected_route = str(file.get_value("settings", "route", "survey"))
	selected_frame = str(file.get_value("settings", "frame", "starling"))
	if selected_route != "deep" or not owns("charts"):
		selected_route = "survey"
	if not FRAMES.has(selected_frame) or (selected_frame != "starling" and not owns(selected_frame)):
		selected_frame = "starling"
	var saved_contracts: Variant = file.get_value("settings", "contracts", [])
	selected_contracts.clear()
	if saved_contracts is Array or saved_contracts is PackedStringArray:
		for id in Expedition.CONTRACTS:
			if id in saved_contracts and owns(id):
				selected_contracts.append(id)
	var saved_wins: Variant = file.get_value("mission", "contract_wins", {})
	contract_wins = {}
	for id in Expedition.CONTRACTS:
		contract_wins[id] = _saved_count(saved_wins.get(id, 0)) if saved_wins is Dictionary else 0

# ConfigFile values are Variants even when the file parses successfully.
func _saved_count(value: Variant, fallback: int = 0) -> int:
	return maxi(0, value) if value is int else fallback

func owns(id: String) -> bool:
	return id in owned

func can_buy(id: String) -> bool:
	return ITEMS.has(id) and not owns(id) and scrap >= int(ITEMS[id].cost) and _prerequisite_met(id)

func _prerequisite_met(id: String) -> bool:
	return not ITEMS[id].has("requires") or owns(ITEMS[id].requires)

## Pays Scrap outside the Workshop, such as a dock reroll.
func spend(amount: int) -> bool:
	if amount <= 0 or scrap < amount:
		return false
	scrap -= amount
	save()
	return true

func purchase(id: String) -> bool:
	if not can_buy(id):
		return false
	scrap -= int(ITEMS[id].cost)
	owned.append(id)
	save()
	return true

func unlocked_cards() -> Array[String]:
	var cards: Array[String] = ["magnet", "dash", "hull", "pulse"]
	for id in ["chain", "ballast", "chrono", "ram", "wing", "overdrive"]:
		if owns(id):
			cards.append(id)
	return cards

func broker_level() -> int:
	return 2 if owns("broker2") else (1 if owns("broker1") else 0)

## `bonus` is the contracts' share, paid only on a victory.
func payout(banked: int, cleared: int, won: bool, route: String, rank: String = "C", bonus: float = 0.0) -> int:
	return int(round((banked * 8 + cleared * 40 + (150 if won else 0) + int(RANK_SCRAP.get(rank, 0))) * (1.25 if route == "deep" else 1.0) * (1.0 + 0.15 * broker_level()) * (1.0 + (bonus if won else 0.0))))

func next_item() -> String:
	var cheapest := ""
	for id in ITEMS:
		if not owns(id) and _prerequisite_met(id) and (cheapest == "" or ITEMS[id].cost < ITEMS[cheapest].cost):
			cheapest = id
	return cheapest

func active_contracts() -> Array[String]:
	var active: Array[String] = []
	for id in selected_contracts:
		if owns(id):
			active.append(id)
	return active

## Only a licensed contract can be picked.
func toggle_contract(id: String) -> void:
	if not Expedition.CONTRACTS.has(id) or not owns(id):
		return
	var picked := selected_contracts.duplicate()
	if id in picked:
		picked.erase(id)
	else:
		picked.append(id)
	selected_contracts.clear()
	for contract in Expedition.CONTRACTS:
		if contract in picked:
			selected_contracts.append(contract)
	save()

func record_run(score: int, won: bool, route: String = "survey", banked: int = 0, cleared: int = 0, rank: String = "C", contracts: Array = []) -> void:
	best = maxi(best, score)
	runs += 1
	if won:
		victories += 1
		if route == "survey" and not owns("charts"):
			owned.append("charts")
	var record: Dictionary = route_records.get(route, {"best": 0, "rank": "—", "runs": 0, "victories": 0})
	if score >= int(record.best):
		record.best = score
		record.rank = rank
	record.runs += 1
	record.victories += 1 if won else 0
	route_records[route] = record
	var flown: Array = contracts.filter(func(id: Variant) -> bool: return id is String and Expedition.CONTRACTS.has(id)) if route == "deep" else []
	if won:
		for id in flown:
			contract_wins[id] += 1
	var bonus := Expedition.bonus_for(flown)
	last_scrap = payout(banked, cleared, won, route, rank, bonus)
	last_rank_scrap = last_scrap - payout(banked, cleared, won, route, "C", bonus)
	scrap += last_scrap
	save()

func save() -> void:
	var file := ConfigFile.new()
	for key in ["best", "victories", "runs"]:
		file.set_value("mission", key, get(key))
	file.set_value("mission", "routes", route_records)
	for key in ["muted", "reduced_motion", "view_3d", "invert_y"]:
		file.set_value("settings", key, get(key))
	file.set_value("settings", "route", selected_route)
	file.set_value("settings", "frame", selected_frame)
	file.set_value("settings", "contracts", selected_contracts)
	file.set_value("mission", "contract_wins", contract_wins)
	file.set_value("workshop", "scrap", scrap)
	file.set_value("workshop", "owned", owned)
	var target := ProjectSettings.globalize_path(path)
	if _needs_backup:
		var backup := target + ".bak"
		var index := 1
		while FileAccess.file_exists(backup):
			backup = target + ".bak.%d" % index
			index += 1
		if DirAccess.copy_absolute(target, backup) != OK:
			push_warning("Could not back up the unreadable profile. Original left untouched.")
			return
		_needs_backup = false
	var temporary := target + ".tmp"
	var error := file.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, target)
	if error != OK:
		push_warning("Could not save the flight profile: %s" % error_string(error))
