class_name DeepFlight
extends Node3D
## Owns only Deep Orbit's world. Expedition and all menus remain shared.
## `pilot` is this machine's ship: camera, scanner and HUD follow it.
## In co-op the host simulates the world; a crewmate's world is puppets it
## streams, and their pickups and shatters are claims the host resolves.
const DOCK_RADIUS := 10.0
## Seconds a fresh spill stays out of reach.
const SPILL_LOCK := 1.0
const SEATS := [Vector3(0, 3, 12), Vector3(8, 3, 12), Vector3(-8, 3, 12), Vector3(0, 9, 12)]
var game: Node
var actors: Node3D
var pilot: FlightPilot
var pilots: Array[FlightPilot] = []
var chase: FlightCamera
var scanner: FlightScanner
var dressing: FlightDressing
var dock: Area3D
var dock_field: ShaderMaterial
var pulse_rings: Array[MeshInstance3D] = []
var pulse_origin := Vector3.ZERO
var pulse_left := 0.0
var pulse_reach := 0.0
var boss: FlightLeviathan
var smooth := {} # Node3D → streamed position it glides toward
var down := {} # Host: crew ships reported lost; stale packets cannot revive them.
var crew_motion := {} # Last accepted physics frame and unused movement allowance.
var next_id := 0
func _ready() -> void:
	FlightVisuals.environment(self)
	actors = Node3D.new()
	add_child(actors)
## The other ships keep their own hull between sectors; build() caps each at its maximum.
func repair_crew(points: int) -> void:
	for ship in pilots:
		ship.health += points
func build() -> void:
	var hulls: Array = pilots.map(func(ship: FlightPilot) -> int: return ship.health)
	for actor in actors.get_children():
		actors.remove_child(actor)
		actor.queue_free()
	for child in [chase, scanner, dressing, dock]:
		if is_instance_valid(child):
			remove_child(child)
			child.queue_free()
	boss = null
	smooth.clear()
	crew_motion.clear()
	down.clear()
	next_id = 0
	pilots.clear()
	var session: CrewSession = game.session
	var crew: int = session.roster.size() if session.active() else clampi(game.crew_size, 1, SEATS.size())
	for seat in crew:
		var ship := FlightPilot.new()
		var entry: Dictionary = session.roster[seat] if session.active() else {"frame": game.run.frame, "plating": game.run.plating}
		var hull: int = game.carried_hull
		if seat != session.seat:
			hull = hulls[seat] if game.run.sector_index > 0 and seat < hulls.size() else ShipBuild.maximum_hull(game.run.upgrades, entry.frame, entry.plating)
		ship.configure(game.run.upgrades, hull, entry.frame, entry.plating)
		ship.pulse_enabled = game.run.pulse_allowed()
		ship.name = "ship_%d" % seat
		ship.local_control = seat == session.seat
		ship.remote = session.active() and seat != session.seat
		ship.reduced_motion = game.profile.reduced_motion
		ship.invert_y = game.profile.invert_y
		ship.position = SEATS[seat]
		crew_motion[ship] = {"frame": Engine.get_physics_frames(), "credit": 12.0}
		if entry.get("gone", false):
			ship.health = 0
			ship.visible = false
		ship.damaged.connect(_on_damage.bind(ship))
		ship.destroyed.connect(_on_destroyed.bind(ship))
		ship.dashed.connect(_on_dashed.bind(ship))
		ship.pulse_fired.connect(pulse.bind(ship))
		actors.add_child(ship)
		pilots.append(ship)
	pilot = pilots[session.seat]
	chase = FlightCamera.new()
	chase.pilot = pilot
	add_child(chase)
	scanner = FlightScanner.new()
	scanner.flight = self
	add_child(scanner)
	dressing = FlightDressing.new()
	dressing.pilot = pilot
	add_child(dressing)
	dock = Area3D.new()
	dock.collision_layer = 0
	dock.collision_mask = 1
	FlightVisuals.sphere_shape(dock, DOCK_RADIUS)
	add_child(dock)
	dock_field = FlightVisuals.dock_cradle(dock, DOCK_RADIUS)
	pulse_rings.clear()
	for i in 3:
		var ring := FlightVisuals.ring(actors, 1, Color("b1a0ff"))
		ring.rotation = Vector3(PI / 2 if i == 1 else 0.0, 0, PI / 2 if i == 2 else 0.0)
		ring.visible = false
		ring.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pulse_rings.append(ring)
	for ship in pilots:
		for i in int(game.run.upgrades.wing):
			var wing := FlightWing.new()
			wing.pilot = ship
			wing.phase = i * PI
			actors.add_child(wing)
			wing._physics_process(0)
	if session.is_client():
		_build_spires()
		return
	_build_features()
	var sector: Dictionary = game.run.sector()
	for i in game.run.loose_cores():
		spawn_core(safe_point())
	for i in int(sector.rocks):
		var rock := FlightRock.new()
		rock.position = safe_point()
		rock.radius = game.rng.randf_range(2.8, 5)
		rock.velocity = Vector3(game.rng.randf_range(-1, 1), game.rng.randf_range(-0.5, 0.5), game.rng.randf_range(-1, 1)).normalized() * game.rng.randf_range(6, 11)
		rock.shattered.connect(shatter)
		_add_streamed(rock)
	for i in int(sector.drones):
		var sentry := FlightSentry.new()
		sentry.pilots = pilots
		sentry.position = Vector3(-65 if i == 0 else 65, 15 if i == 0 else -25, -85)
		sentry.cycle += i * 1.7
		sentry.shattered.connect(shatter)
		_add_streamed(sentry)
## Static landmarks every machine builds itself; everything that moves is streamed.
func _build_spires() -> void:
	if game.run.sector().feature == "spires":
		for point in [Vector3(-65, 0, -65), Vector3(65, 0, -65), Vector3(-85, 0, 65), Vector3(85, 0, 65), Vector3(0, 0, -130)]:
			var spire := FlightSpire.new()
			spire.position = point
			actors.add_child(spire)
func _build_features() -> void:
	_build_spires()
	if game.run.sector().feature == "well":
		var well := FlightWell.new()
		well.pilots = pilots
		well.position = Vector3(80, 0, -25)
		well.consumed.connect(func(core: FlightCore) -> void: spawn_core.call_deferred(safe_point(), core.spilled))
		well.inverted.connect(func() -> void:
			_cue("inversion")
			_say("WELL INVERTED / 1.5s outward flow", Color("78f5dd"), 1.5))
		_add_streamed(well)
	elif game.run.sector().feature == "leviathan":
		boss = FlightLeviathan.new()
		boss.pilots = pilots
		boss.core_shed.connect(func(point: Vector3) -> void: spawn_core.call_deferred(point))
		boss.vent_cracked.connect(func(point: Vector3, _index: int) -> void:
			game.run.score += 400
			_cue("vent")
			_say("VENT CRACKED / +400 · 3 CORES RELEASED", Color("78f5dd"), 2)
			for i in 3:
				spawn_core.call_deferred(point + Vector3((i - 1) * 7, 8, 0)))
		boss.silenced.connect(func() -> void:
			game.run.score += 1500
			_cue("win")
			_say("LEVIATHAN SILENCED / +1500 · Bring the light home", Color("78f5dd"), 5))
		_add_streamed(boss)
		boss.beam_lane.warned.connect(func() -> void:
			_cue("beam")
			_say("BEAM INBOUND / Leave the amber cylinder", Color("ffc780"), 1.4))
	if game.run.storm():
		var lane := FlightLane.new()
		lane.pilots = pilots
		lane.warned.connect(func() -> void:
			_cue("warning")
			_say("METEOR INBOUND / Leave the amber cylinder", Color("ffc780"), 1.4))
		lane.deflected.connect(shatter)
		_add_streamed(lane)
## Streamed actors share a name with their puppets on every crewmate's machine.
func _add_streamed(actor: Node3D) -> void:
	actor.name = "net_%d" % next_id
	next_id += 1
	actors.add_child(actor)
func set_active(enabled: bool) -> void:
	for ship in pilots:
		ship.active = enabled and ship.health > 0 and not down.has(ship)
	pilot.mouse_captured = enabled
	process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE
func _process(delta: float) -> void:
	if not is_instance_valid(pilot):
		return
	for node in smooth.keys():
		if not is_instance_valid(node):
			smooth.erase(node)
		elif node.position.distance_to(smooth[node]) > 30:
			node.position = smooth[node]
		else:
			node.position = node.position.lerp(smooth[node], 1 - exp(-delta * 20))
	pulse_left = maxf(0, pulse_left - delta)
	for ring in pulse_rings:
		ring.visible = pulse_left > 0
		if pulse_left > 0:
			var size := pulse_reach if pilot.reduced_motion else lerpf(1, pulse_reach, 1 - pulse_left / 0.6)
			ring.mesh.inner_radius = size - 0.08
			ring.mesh.outer_radius = size + 0.08
			ring.position = pulse_origin
			ring.material_override.albedo_color = Color(0.69, 0.66, 1, pulse_left / 0.6)
	dock_field.set_shader_parameter("progress", 0.0 if pilot.reduced_motion else game.dock_progress)
## Each ship banks its own hold; the HUD shows the local ship's progress.
func update_dock(delta: float) -> void:
	if game.state != "running":
		return
	var delivered := false
	for ship in pilots:
		if ship.active and ship.cargo_load > 0 and ship.position.length() < DOCK_RADIUS:
			ship.bank_progress = minf(1, ship.bank_progress + delta / game.run.bank_seconds())
			if ship.bank_progress >= 1:
				_bank(ship)
				delivered = true
		else:
			ship.bank_progress = 0
	game.dock_progress = pilot.bank_progress
	# Settle every hold ready this frame before the landing freezes the crew.
	if delivered and game.run.quota_met():
		game._complete_sector()
func _bank(ship: FlightPilot) -> void:
	var count: int = game.run.bank_hold(ship.cargo_load, ship.haul)
	var counted := mini(ship.haul, count)
	var points: int = game.run.delivery_points(count, counted)
	var pay := "HAUL x%d" % game.run.haul_multiplier(counted)
	if count > counted:
		pay = "%d AT x%d + %d PLAIN" % [counted, game.run.haul_multiplier(counted), count - counted]
	ship.cargo_load = 0
	ship.haul = 0
	ship.bank_progress = 0
	_cue("dock")
	_say("%s BANKED · %s / +%d" % [_cores_text(count), pay, points], Color("78f5dd"), 2)
static func _cores_text(count: int) -> String:
	return "1 CORE" if count == 1 else "%d CORES" % count
func cores() -> Array[FlightCore]:
	var result: Array[FlightCore] = []
	for actor in actors.get_children():
		if actor is FlightCore and not actor.taken:
			result.append(actor)
	return result
func safe_point() -> Vector3:
	for attempt in 100:
		var angle: float = game.rng.randf() * TAU
		var height: float = game.rng.randf_range(-70, 70)
		var distance: float = game.rng.randf_range(65, 165)
		var point := Vector3(cos(angle) * distance, height, sin(angle) * distance)
		if point.length() > 180:
			point = point.normalized() * 180
		var valid := true
		for actor in actors.get_children():
			if actor is FlightSpire and Vector2(point.x - actor.position.x, point.z - actor.position.z).length() < 13:
				valid = false
			elif actor is FlightWell and point.distance_to(actor.position) < 26:
				valid = false
			elif actor is FlightLeviathan and point.distance_to(actor.position) < 60:
				valid = false
		if valid:
			return point
	return Vector3(0, 60, 100)
func spawn_core(point: Vector3, spilled: bool = false) -> FlightCore:
	var core := FlightCore.new()
	core.position = point
	core.spilled = spilled
	core.pilots = pilots
	core.collected.connect(_on_core)
	_add_streamed(core)
	return core
func _on_core(core: FlightCore, by: FlightPilot) -> void:
	if game.state != "running":
		return
	by.cargo_load += 1
	if core.spilled:
		# Plain cargo: no pickup points, no chain and so no Overdrive pulse.
		game.run.recover()
		_cue("core", 0.8)
		return
	by.haul += 1
	game.run.collect()
	_cue("core", 1 + game.run.multiplier() * 0.08)
	if game.run.free_pulse_due():
		pulse(by)
	if game.first_pickup:
		game.first_pickup = false
		game.hud.notice("CARGO ABOARD / Bigger hauls bank for more. A hit spills half your hold", Color("f3c77b"), 4)
func pulse(by: FlightPilot) -> void:
	by.invulnerability = maxf(by.invulnerability, 0.35)
	if game.session.is_client():
		_show_pulse(by.position, by.pulse_radius)
		game.sound.play("pulse")
		game.session.send_pulse(by.position, by.pulse_radius)
		return
	apply_pulse(by.position, by.pulse_radius)
func apply_pulse(origin: Vector3, reach: float) -> void:
	_show_pulse(origin, reach)
	for actor in actors.get_children():
		if actor.has_method("receive_pulse"):
			actor.receive_pulse(origin, reach)
	game.sound.play("pulse")
func _show_pulse(origin: Vector3, reach: float) -> void:
	pulse_left = 0.6
	pulse_origin = origin
	pulse_reach = reach
## Only dashes pass a ship here, so `by` alone earns Ram Plating's bonus time.
func shatter(_point: Vector3, points: int, by: FlightPilot) -> void:
	if game.state != "running":
		return
	game.run.score += points
	if by:
		game.time_left += 1.5 * int(game.run.upgrades.ram)
	_cue("shatter")
	_say("+%d SHATTER" % points, Color("ffc780"), 1)
func _on_dashed(ship: FlightPilot) -> void:
	if ship == pilot:
		game.sound.play("dash")
func _on_damage(ship: FlightPilot) -> void:
	# The host settles the spill; this is what it will knock loose.
	var spilled := Expedition.spill_count(ship.cargo_load) if ship.health > 0 else 0
	if game.session.is_client():
		game.session.send_hit()
	else:
		crew_hit(ship)
	if ship != pilot:
		return
	chase.shake = 1
	scanner.damage_left = 1
	scanner.damage_origin = pilot.damage_origin
	game.sound.play("hit")
	if spilled > 0:
		game.sound.play("spill")
		game.hud.notice("HULL HIT / %s SPILLED. Recover them as plain cargo" % _cores_text(spilled), Color("ffaaa0"), 2.5)
	else:
		game.hud.notice("HULL HIT / Chain reset. Dash or pulse to make space", Color("ffaaa0"), 2)
func crew_hit(ship: FlightPilot) -> void:
	game.run.break_chain()
	_spill(ship)
	if ship != pilot:
		game.hud.notice("CREW HIT / Team chain reset", Color("ffaaa0"), 1.5)
## Half the hold bursts out as plain cargo, knocking plain cargo loose first.
func _spill(ship: FlightPilot) -> void:
	var count := Expedition.spill_count(ship.cargo_load)
	# A destroyed ship's whole hold returns through _lose instead.
	if count == 0 or ship.health <= 0 or down.has(ship):
		return
	ship.cargo_load -= count
	ship.haul = mini(ship.haul, ship.cargo_load)
	game.run.drop_hold(count)
	_spill_cores.call_deferred(ship, count)
## Hits can land during physics callbacks. Never spawn into a new flight.
## Deferred, the burst starts where the hit left the ship, outside a well's pull.
func _spill_cores(ship: FlightPilot, count: int) -> void:
	if not ship in pilots:
		return
	var origin := ship.position
	for i in count:
		var core := spawn_core(origin, true)
		core.drift = _spill_drift(origin)
		core.pickup_delay = SPILL_LOCK
## A 15–25 m burst that comes to rest in open space.
func _spill_drift(origin: Vector3) -> Vector3:
	for attempt in 12:
		var direction := Vector3(game.rng.randf_range(-1, 1), game.rng.randf_range(-1, 1), game.rng.randf_range(-1, 1))
		if direction.length() < 0.2:
			continue
		var drift: Vector3 = direction.normalized() * game.rng.randf_range(45, 75)
		if _open(origin + drift / 3):
			return drift
	return Vector3.ZERO
## Inside the zone and clear of every solid or swallowing hazard.
func _open(point: Vector3) -> bool:
	if point.length() > 185:
		return false
	for actor in actors.get_children():
		if actor is FlightSpire and Vector2(point.x - actor.position.x, point.z - actor.position.z).length() < FlightSpire.RADIUS + 3:
			return false
		if actor is FlightWell and point.distance_to(actor.position) < actor.horizon + 6:
			return false
		if actor is FlightLeviathan:
			var local: Vector3 = actor.to_local(point).abs()
			if local.x < 14 and local.y < 9 and local.z < 46:
				return false
	return true
func _on_destroyed(ship: FlightPilot) -> void:
	if game.session.is_client():
		game.session.send_lost()
		game.hud.notice("HULL LOST / Your crew must finish the haul", Color("ffaaa0"), 4)
		return
	_lose(ship)
## Survivors still need the lost ship's cores to meet the sector quota.
func _lose(ship: FlightPilot) -> void:
	if FlightPilot.nearest(pilots, Vector3.ZERO) == null:
		game._finish(false, "The hull gave out before the cargo made it home.")
		return
	game.run.drop_hold(ship.cargo_load)
	if ship.cargo_load > 0:
		_restore_cores.call_deferred(ship, ship.cargo_load)
	ship.cargo_load = 0
	ship.haul = 0
	ship.bank_progress = 0
	if ship == pilot:
		game.hud.notice("HULL LOST / Your crew must finish the haul", Color("ffaaa0"), 4)
	else:
		_say("CREW SHIP LOST / Recover loose cores to finish the haul", Color("ffaaa0"), 3)

## Hull loss can happen during physics callbacks. Never spawn into a new flight.
## The cores were scored when collected, so they return as plain cargo.
func _restore_cores(ship: FlightPilot, count: int) -> void:
	if ship in pilots:
		for i in count:
			spawn_core(safe_point(), true)

# Host side of co-op: a crewmate's ship, its claims and what it reports.
func crew_lost(seat: int) -> void:
	var ship := pilots[seat]
	if down.has(ship):
		return
	down[ship] = true
	ship.active = false
	ship.health = 0
	ship.visible = false
	_lose(ship)
func report_crew_hit(seat: int) -> void:
	if seat <= 0 or seat >= pilots.size() or not pilots[seat].active:
		return
	var ship := pilots[seat]
	ship.health = maxi(0, ship.health - 1)
	crew_hit(ship)
	if ship.health == 0:
		crew_lost(seat)

func crew_pulse(seat: int, reach: float) -> void:
	if seat <= 0 or seat >= pilots.size() or not is_finite(reach) or reach <= 0:
		return
	var ship := pilots[seat]
	if ship.active:
		apply_pulse(ship.position, minf(reach, ship.pulse_radius))

func apply_crew_ship(seat: int, state: Array) -> void:
	if seat <= 0 or seat >= pilots.size() or not pilots[seat].active or state.size() != 6:
		return
	if not state[0] is Vector3 or not state[4] is int or not state[5] is bool:
		return
	for i in [1, 2, 3]:
		if not state[i] is float or not is_finite(state[i]):
			return
	var point: Vector3 = state[0]
	if not point.is_finite() or point.length() > 210.01:
		return
	var ship := pilots[seat]
	var frame := Engine.get_physics_frames()
	var last: Dictionary = crew_motion[ship]
	var elapsed := float(frame - int(last.frame)) / Engine.physics_ticks_per_second
	var budget := float(last.credit) + elapsed * FlightPilot.DASH_SPEED * 1.25
	var previous: Vector3 = smooth.get(ship, ship.position)
	var distance := previous.distance_to(point)
	if distance > budget:
		return
	crew_motion[ship] = {"frame": frame, "credit": minf(12.0, budget - distance)}
	# Only reliable hit/loss events change the host's hull and active flag.
	_apply_pose(ship, state)

func resolve_claim(seat: int, kind: String, actor_name: String, extra: int) -> void:
	if seat <= 0 or seat >= pilots.size() or not actor_name.begins_with("net_") or not actor_name.substr(4).is_valid_int():
		return
	var ship := pilots[seat]
	var actor := actors.get_node_or_null(NodePath(actor_name))
	if actor == null or actor.is_queued_for_deletion() or not ship.active:
		return
	match kind:
		"core":
			# Include a short allowance for the 30 Hz ship stream and moving cores.
			var point: Vector3 = smooth.get(ship, ship.position)
			if actor is FlightCore and actor.position.distance_to(point) <= 12.0:
				actor.collect(ship)
		"shatter":
			if (actor is FlightRock or actor is FlightSentry) and not actor.gone:
				actor.shatter(ship)
		"deflect":
			if actor is FlightLane and actor.firing > 0:
				actor.deflect(ship)
		"vent":
			if actor is FlightLeviathan and extra >= 0 and extra < 3:
				actor.crack(extra)
func capture_ship(ship: FlightPilot) -> Array:
	return [ship.position, ship.pitch, ship.yaw, ship.dash_remaining, ship.health, ship.active]
## Streamed actors as [id, kind, position, ...]; ids are the number in "net_<id>".
func capture_actors() -> Array:
	var entries := []
	for actor in actors.get_children():
		if String(actor.name).begins_with("net_") and not actor.is_queued_for_deletion():
			entries.append([String(actor.name).to_int()] + FlightNet.capture(actor))
	return entries
## The clock, live score, every ship and which streamed actors still exist.
func capture_header(entries: Array) -> Array:
	var ships := []
	for ship in pilots:
		ships.append(capture_ship(ship) + [ship.cargo_load, ship.bank_progress, ship.haul])
	var alive := PackedInt32Array()
	for entry in entries:
		alive.append(entry[0])
	return [game.time_left, game.run.live_state(), ships, alive]

# Crewmate side: mirror the host's world and turn local contacts into claims.
func apply_header(data: Array) -> void:
	game.time_left = data[0]
	game.run.load_live(data[1])
	var ships: Array = data[2]
	for seat in mini(pilots.size(), ships.size()):
		var state: Array = ships[seat]
		if pilots[seat] != pilot:
			_apply_ship(pilots[seat], state)
		pilots[seat].cargo_load = state[6]
		pilots[seat].bank_progress = state[7]
		pilots[seat].haul = state[8]
	game.dock_progress = pilot.bank_progress
	var alive: PackedInt32Array = data[3]
	for actor in actors.get_children():
		var actor_name := String(actor.name)
		if actor_name.begins_with("net_") and not actor_name.to_int() in alive:
			actor.queue_free()
func apply_actors(entries: Array) -> void:
	for entry in entries:
		var actor_name := "net_%d" % entry[0]
		var state: Array = entry.slice(1)
		var actor := actors.get_node_or_null(NodePath(actor_name)) as Node3D
		if actor and actor.is_queued_for_deletion():
			continue
		if actor == null:
			if game.session.recently_gone(actor_name):
				continue
			actor = _puppet(actor_name, state)
		FlightNet.apply(actor, state, smooth)
func _apply_pose(ship: FlightPilot, state: Array) -> void:
	smooth[ship] = state[0]
	ship.pitch = state[1]
	ship.yaw = state[2]
	ship.rotation = Vector3(state[1], state[2], 0)
	ship.dash_remaining = clampf(state[3], 0, ship.dash_duration)
func _apply_ship(ship: FlightPilot, state: Array) -> void:
	_apply_pose(ship, state)
	ship.health = state[4]
	ship.active = state[5] and not down.has(ship)
	ship.visible = ship.active
func _puppet(actor_name: String, state: Array) -> Node3D:
	var actor := FlightNet.create(state, pilots)
	actor.name = actor_name
	if actor is FlightCore:
		actor.collected.connect(func(_core: FlightCore, _by: FlightPilot) -> void: game.session.claim("core", actor_name))
	elif actor is FlightRock or actor is FlightSentry:
		actor.shattered.connect(func(_point: Vector3, _points: int, _by: FlightPilot) -> void: game.session.claim("shatter", actor_name))
	elif actor is FlightLane:
		actor.deflected.connect(_claim_deflect.bind(actor_name))
	elif actor is FlightLeviathan:
		boss = actor
		actor.vent_cracked.connect(func(_point: Vector3, index: int) -> void: game.session.claim("vent", actor_name, index))
	actors.add_child(actor)
	return actor
func _claim_deflect(_point: Vector3, _points: int, by: FlightPilot, actor_name: String) -> void:
	if by:
		game.session.claim("deflect", actor_name)
## World notices and sounds reach the whole crew; the host decides them.
func _say(text: String, color: Color, seconds: float) -> void:
	game.hud.notice(text, color, seconds)
	game.session.say(text, color, seconds)
func _cue(sound: String, pitch: float = 1.0) -> void:
	game.sound.play(sound, pitch)
	game.session.cue(sound, pitch)
