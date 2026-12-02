class_name DeepFlight
extends Node3D
## Owns only Deep Orbit's world. Expedition and all menus remain shared.
## Seat 0 is this machine's ship: camera, scanner and HUD follow it.
const SEATS := [Vector3(0, 3, 12), Vector3(8, 3, 12), Vector3(-8, 3, 12), Vector3(0, 9, 12)]
var game: Node
var actors: Node3D
var pilot: FlightPilot
var pilots: Array[FlightPilot] = []
var chase: FlightCamera
var scanner: FlightScanner
var dressing: FlightDressing
var dock: Area3D
var dock_ring: MeshInstance3D
var pulse_ring: MeshInstance3D
var pulse_rings: Array[MeshInstance3D] = []
var pulse_origin := Vector3.ZERO
var pulse_left := 0.0
var pulse_reach := 0.0
var boss: FlightLeviathan
func _ready() -> void:
	FlightVisuals.environment(self)
	actors = Node3D.new()
	add_child(actors)
func build() -> void:
	for actor in actors.get_children():
		actors.remove_child(actor)
		actor.queue_free()
	for child in [chase, scanner, dressing, dock]:
		if is_instance_valid(child):
			remove_child(child)
			child.queue_free()
	boss = null
	pilots.clear()
	for seat in clampi(game.crew_size, 1, SEATS.size()):
		var ship := FlightPilot.new()
		ship.configure(game.run.upgrades, game.carried_hull, game.run.frame, game.run.plating)
		ship.local_control = seat == 0
		ship.reduced_motion = game.profile.reduced_motion
		ship.invert_y = game.profile.invert_y
		ship.position = SEATS[seat]
		ship.damaged.connect(_on_damage.bind(ship))
		ship.destroyed.connect(_on_destroyed.bind(ship))
		ship.dashed.connect(_on_dashed.bind(ship))
		ship.pulse_fired.connect(pulse.bind(ship))
		actors.add_child(ship)
		pilots.append(ship)
	pilot = pilots[0]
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
	FlightVisuals.sphere_shape(dock, 10)
	add_child(dock)
	var beacon := ModelAssets.model("dock_beacon", "energy_core")
	beacon.scale = Vector3.ONE * 4
	dock.add_child(beacon)
	dock_ring = FlightVisuals.ring(dock, 10, Color("78f5dd"))
	var vertical := FlightVisuals.ring(dock, 10, Color("497e78"))
	vertical.rotation.z = PI / 2
	pulse_rings.clear()
	for i in 3:
		var ring := FlightVisuals.ring(actors, 1, Color("b1a0ff"))
		ring.rotation = Vector3(PI / 2 if i == 1 else 0.0, 0, PI / 2 if i == 2 else 0.0)
		ring.visible = false
		ring.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pulse_rings.append(ring)
	pulse_ring = pulse_rings[0]
	_build_features()
	var sector: Dictionary = game.run.sector()
	for i in int(sector.get("loose_cores", sector.quota)):
		spawn_core(safe_point())
	for i in int(sector.rocks):
		var rock := FlightRock.new()
		rock.position = safe_point()
		rock.radius = game.rng.randf_range(2.8, 5)
		rock.velocity = Vector3(game.rng.randf_range(-1, 1), game.rng.randf_range(-0.5, 0.5), game.rng.randf_range(-1, 1)).normalized() * game.rng.randf_range(6, 11)
		rock.shattered.connect(shatter)
		actors.add_child(rock)
	for i in int(sector.drones):
		var sentry := FlightSentry.new()
		sentry.pilots = pilots
		sentry.position = Vector3(-65 if i == 0 else 65, 15 if i == 0 else -25, -85)
		sentry.cycle += i * 1.7
		sentry.shattered.connect(shatter)
		actors.add_child(sentry)
	for ship in pilots:
		for i in int(game.run.upgrades.wing):
			var wing := FlightWing.new()
			wing.pilot = ship
			wing.phase = i * PI
			actors.add_child(wing)
			wing._physics_process(0)
func _build_features() -> void:
	if game.run.sector().feature == "spires":
		for point in [Vector3(-65, 0, -65), Vector3(65, 0, -65), Vector3(-85, 0, 65), Vector3(85, 0, 65), Vector3(0, 0, -130)]:
			var spire := FlightSpire.new()
			spire.position = point
			actors.add_child(spire)
	elif game.run.sector().feature == "well":
		var well := FlightWell.new()
		well.pilots = pilots
		well.position = Vector3(80, 0, -25)
		well.consumed.connect(func(_core: FlightCore) -> void: spawn_core.call_deferred(safe_point()))
		well.inverted.connect(func() -> void:
			game.sound.play("inversion")
			game.hud.notice("WELL INVERTED / 1.5s outward flow", Color("78f5dd"), 1.5))
		actors.add_child(well)
		var lane := FlightLane.new()
		lane.pilots = pilots
		lane.warned.connect(func() -> void:
			game.sound.play("warning")
			game.hud.notice("METEOR INBOUND / Leave the amber cylinder", Color("ffc780"), 1.4))
		lane.deflected.connect(shatter)
		actors.add_child(lane)
	elif game.run.sector().feature == "leviathan":
		boss = FlightLeviathan.new()
		boss.pilots = pilots
		boss.core_shed.connect(func(point: Vector3) -> void: spawn_core.call_deferred(point))
		boss.vent_cracked.connect(func(point: Vector3) -> void:
			game.run.score += 400
			game.sound.play("vent")
			game.hud.notice("VENT CRACKED / +400 · 3 CORES RELEASED", Color("78f5dd"), 2)
			for i in 3:
				spawn_core.call_deferred(point + Vector3((i - 1) * 7, 8, 0)))
		boss.silenced.connect(func() -> void:
			game.run.score += 1500
			game.sound.play("win")
			game.hud.notice("LEVIATHAN SILENCED / +1500 · Bring the light home", Color("78f5dd"), 5))
		actors.add_child(boss)
		boss.beam_lane.warned.connect(func() -> void:
			game.sound.play("beam")
			game.hud.notice("BEAM INBOUND / Leave the amber cylinder", Color("ffc780"), 1.4))
func set_active(enabled: bool) -> void:
	for ship in pilots:
		ship.active = enabled and ship.health > 0
	pilot.mouse_captured = enabled
	process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE
func _process(delta: float) -> void:
	if not is_instance_valid(pilot):
		return
	pulse_left = maxf(0, pulse_left - delta)
	for ring in pulse_rings:
		ring.visible = pulse_left > 0
		if pulse_left > 0:
			var size := pulse_reach if pilot.reduced_motion else lerpf(1, pulse_reach, 1 - pulse_left / 0.6)
			ring.mesh.inner_radius = size - 0.08
			ring.mesh.outer_radius = size + 0.08
			ring.position = pulse_origin
			ring.material_override.albedo_color = Color(0.69, 0.66, 1, pulse_left / 0.6)
	dock_ring.scale = Vector3.ONE * (1 + game.dock_progress * 0.08)
## Each ship banks its own hold; the HUD shows the local ship's progress.
func update_dock(delta: float) -> void:
	for ship in pilots:
		if game.state != "running":
			break
		if ship.active and ship.cargo_load > 0 and ship.position.length() < 10:
			ship.bank_progress = minf(1, ship.bank_progress + delta / game.run.bank_seconds())
			if ship.bank_progress >= 1:
				_bank(ship)
		else:
			ship.bank_progress = 0
	game.dock_progress = pilot.bank_progress
func _bank(ship: FlightPilot) -> void:
	var count: int = game.run.bank_hold(ship.cargo_load)
	ship.cargo_load = 0
	ship.bank_progress = 0
	game.sound.play("dock")
	game.hud.notice("%d CORES BANKED / +%d" % [count, count * 50], Color("78f5dd"), 2)
	if game.run.quota_met():
		game._complete_sector()
func cores() -> Array[FlightCore]:
	var result: Array[FlightCore] = []
	for actor in actors.get_children():
		if actor is FlightCore and not actor.taken:
			result.append(actor)
	return result
func navigation_target() -> Vector3:
	if pilot.cargo_load >= 4 or game.run.cargo + game.run.banked >= int(game.run.sector().quota):
		return Vector3.ZERO
	var nearest := Vector3.ZERO
	var distance := INF
	for core in cores():
		var next := core.position.distance_squared_to(pilot.position)
		if next < distance:
			distance = next
			nearest = core.position
	return nearest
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
func spawn_core(point: Vector3) -> void:
	var core := FlightCore.new()
	core.position = point
	core.pilots = pilots
	core.collected.connect(_on_core)
	actors.add_child(core)
func _on_core(_core: FlightCore, by: FlightPilot) -> void:
	if game.state != "running":
		return
	game.run.collect()
	by.cargo_load += 1
	game.sound.play("core", 1 + game.run.multiplier() * 0.08)
	if game.run.free_pulse_due():
		pulse(by)
	if game.first_pickup:
		game.first_pickup = false
		game.hud.notice("CARGO ABOARD / Chain pickups, then fly home to the mint dock", Color("f3c77b"), 3)
func pulse(by: FlightPilot) -> void:
	by.invulnerability = maxf(by.invulnerability, 0.35)
	pulse_left = 0.6
	pulse_origin = by.position
	pulse_reach = by.pulse_radius
	for actor in actors.get_children():
		if actor.has_method("receive_pulse"):
			actor.receive_pulse(by.position, by.pulse_radius)
	game.sound.play("pulse")
func shatter(_point: Vector3, points: int, by: FlightPilot) -> void:
	if game.state != "running":
		return
	game.run.score += points
	if by and by.dash_remaining > 0:
		game.time_left += 1.5 * int(game.run.upgrades.ram)
	game.sound.play("shatter")
	game.hud.notice("+%d SHATTER" % points, Color("ffc780"), 1)
func _on_dashed(ship: FlightPilot) -> void:
	if ship == pilot:
		game.sound.play("dash")
func _on_damage(ship: FlightPilot) -> void:
	game.run.break_chain()
	if ship != pilot:
		game.hud.notice("CREW HIT / Team chain reset", Color("ffaaa0"), 1.5)
		return
	chase.shake = 1
	scanner.damage_left = 1
	scanner.damage_origin = pilot.damage_origin
	game.sound.play("hit")
	game.hud.notice("HULL HIT / Chain reset. Dash or pulse to make space", Color("ffaaa0"), 2)
## The expedition fails only when no ship is left flying; a lost ship's hold is lost.
func _on_destroyed(ship: FlightPilot) -> void:
	if FlightPilot.nearest(pilots, Vector3.ZERO) == null:
		game._finish(false, "The hull gave out before the cargo made it home.")
		return
	game.run.drop_hold(ship.cargo_load)
	ship.cargo_load = 0
	ship.bank_progress = 0
	if ship == pilot:
		game.hud.notice("HULL LOST / Your crew must finish the haul", Color("ffaaa0"), 4)
	else:
		game.hud.notice("CREW SHIP LOST / Its cargo went with it", Color("ffaaa0"), 3)
