class_name FlightScanner
extends Node2D
## Camera-projected navigation, threat directions and height-aware scanner.
var flight: DeepFlight
var behind_warning := false
var damage_left := 0.0
var damage_origin := Vector3.ZERO
const GOLD := Color("f3c77b")
const MINT := Color("78f5dd")
const RED := Color("ff9887")
const CREW := Color("8caeff")
const BACKDROP := Color(0.025, 0.06, 0.085, 0.94)
const RADAR := Vector2(640, 655)
var occupied_markers: Array[Rect2] = []
var font: Font
var dock_hint: Label
var dock_bar: ProgressBar
func _ready() -> void:
	font = ThemeDB.fallback_font
	dock_hint = FlightUI.label(self, "", Vector2(484, 252), 13, MINT)
	dock_hint.size = Vector2(312, 36)
	dock_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dock_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dock_hint.add_theme_stylebox_override("normal", FlightUI.box(BACKDROP, 6, Color("34505a")))
	dock_bar = FlightUI.bar(dock_hint, Rect2(8, 31, 296, 3), MINT)
	dock_hint.hide()
func _process(delta: float) -> void:
	damage_left = maxf(0, damage_left - delta)
	_update_dock_hint()
	queue_redraw()

func _update_dock_hint() -> void:
	var pilot := flight.pilot
	# Give a loaded ship roughly a second of guidance on a cruise approach.
	dock_hint.visible = pilot.active and pilot.cargo_load > 0 and pilot.position.length() <= 40
	if not dock_hint.visible:
		return
	var inside := pilot.position.length() < DeepFlight.DOCK_RADIUS
	var duration: float = flight.game.run.bank_seconds()
	var progress := pilot.bank_progress if inside else 0.0
	dock_bar.visible = inside
	dock_bar.value = progress
	var remaining := ceilf(duration * (1 - progress) * 10) / 10
	var action := "BANKING" if inside else "ENTER %d m RING" % DeepFlight.DOCK_RADIUS
	var thrust := Input.get_vector("flight_left", "flight_right", "flight_thrust", "flight_brake")
	if pilot.dash_remaining <= 0 and (inside or _can_coast_in(pilot)):
		if not thrust.is_zero_approx():
			action = "RELEASE THRUST"
		elif not inside:
			action = "COASTING"
	dock_hint.text = "%s   /   STAY INSIDE   %.1f s" % [action, remaining]

func _can_coast_in(pilot: FlightPilot) -> bool:
	# Thrust decelerates uniformly on release. Allow for drift during braking
	# and leave a metre of clearance for the discrete physics steps.
	var brake_time := pilot.velocity.length() / FlightPilot.ACCELERATION
	var stop := pilot.position + (pilot.velocity * 0.5 + pilot.gravity_velocity) * brake_time
	return stop.length() < DeepFlight.DOCK_RADIUS - 1

func _recommends_dock(cores: Array[FlightCore]) -> bool:
	var pilot := flight.pilot
	var run: Expedition = flight.game.run
	return pilot.active and pilot.cargo_load > 0 and (
		dock_hint.visible or cores.is_empty() or pilot.cargo_load >= Expedition.HAUL_TIERS[-1]
		or run.cargo + run.banked >= int(run.sector().quota)
	)

func label_at(point: Vector2, text: String, color: Color, size_px: int = 11) -> void:
	draw_string(font, point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)
func marker(point: Vector3, text: String, color: Color, force_label: bool = false) -> void:
	var camera := flight.chase.camera
	var screen: Vector2
	var on_screen := not is_offscreen(point)
	if not on_screen:
		var relative := camera.to_local(point)
		var direction := Vector2(relative.x, -relative.y)
		if direction.length() < 0.01:
			direction = Vector2.DOWN
		direction = direction.normalized()
		var center := Vector2(640, 380)
		var extent := Vector2(568, 175)
		var factor := minf(extent.x / maxf(0.001, absf(direction.x)), extent.y / maxf(0.001, absf(direction.y)))
		screen = center + direction * factor
		var tangent := direction.orthogonal()
		draw_colored_polygon(PackedVector2Array([screen + direction * 9, screen - direction * 6 + tangent * 5, screen - direction * 6 - tangent * 5]), color)
	else:
		screen = camera.unproject_position(point)
		draw_polyline(PackedVector2Array([screen + Vector2(0, -8), screen + Vector2(7, 0), screen + Vector2(0, 8), screen + Vector2(-7, 0), screen + Vector2(0, -8)]), color, 1.5, true)
	if not on_screen or force_label:
		var offset := 25 if color == MINT else 13
		var label_point := Vector2(clampf(screen.x + offset, 60, 1090), screen.y + 4)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var rect := Rect2(label_point - Vector2(0, 12), Vector2(width + 8, 16))
		for attempt in 10:
			var overlaps := false
			for previous in occupied_markers:
				if rect.intersects(previous):
					overlaps = true
			if not overlaps:
				break
			rect.position.y -= 18
		occupied_markers.append(rect)
		if color == MINT:
			draw_rect(Rect2(rect.position - Vector2(4, 0), rect.size), BACKDROP)
		label_at(rect.position + Vector2(0, 12), text, color)
func _draw() -> void:
	if flight == null or not is_instance_valid(flight.pilot) or flight.game.state != "running":
		return
	var pilot := flight.pilot
	var camera := flight.chase.camera
	behind_warning = false
	occupied_markers.clear()
	draw_arc(Vector2(640, 350), 5, 0, TAU, 20, Color(MINT, 0.5), 1, true)
	draw_line(Vector2(629, 350), Vector2(633, 350), Color(MINT, 0.5))
	draw_line(Vector2(647, 350), Vector2(651, 350), Color(MINT, 0.5))
	var cores := flight.cores()
	var banking := _recommends_dock(cores)
	if dock_hint.visible:
		occupied_markers.append(dock_hint.get_rect())
	marker(Vector3.ZERO, ("DOCK  %d m / BANK" if banking else "DOCK  %d m") % ceili(pilot.position.length()), MINT, true)
	for ship in flight.pilots:
		if ship != pilot and ship.active:
			marker(ship.position, "CREW  %d m" % pilot.position.distance_to(ship.position), CREW)
	cores.sort_custom(func(a: FlightCore, b: FlightCore) -> bool: return a.position.distance_squared_to(pilot.position) < b.position.distance_squared_to(pilot.position))
	for i in mini(3, cores.size()):
		var tint := FlightCore.SPILL_COLOR if cores[i].spilled else GOLD
		marker(cores[i].position, ("RECOVER %d m" if i == 0 and not banking else "%d m") % pilot.position.distance_to(cores[i].position), tint, i == 0 and not banking)
	if banking or not cores.is_empty():
		var target := Vector3.ZERO if banking else cores[0].position
		var accent := MINT if banking else GOLD
		if not is_offscreen(target):
			var point := camera.unproject_position(target)
			for side in [-1, 1]:
				for vertical in [-1, 1]:
					var corner := point + Vector2(side, vertical) * 18
					draw_line(corner, corner - Vector2(side * 8, 0), accent, 2)
					draw_line(corner, corner - Vector2(0, vertical * 8), accent, 2)
	for actor in flight.actors.get_children():
		var danger := false
		var source := Vector3.ZERO
		var message := ""
		if actor is FlightSentry and actor.windup > 0:
			danger = true
			source = actor.position
			message = "SENTRY LOCK"
		elif actor is FlightLane and (actor.warning > 0 or actor.firing > 0):
			danger = true
			source = actor.lane_start
			message = "METEOR LANE" if actor.meteor else "BEAM INBOUND"
		if danger:
			marker(source, message, Color("ffc780"), true)
			if camera.is_position_behind(source):
				behind_warning = true
		if actor is FlightLeviathan:
			for i in 3:
				if not actor.cracked[i] and not camera.is_position_behind(actor.vent_position(i)):
					var point := camera.unproject_position(actor.vent_position(i))
					if Rect2(60, 145, 1160, 420).has_point(point):
						draw_arc(point, 12, 0, TAU, 24, RED, 2, true)
						label_at(point + Vector2(17, 4), "VENT %d" % (i + 1), RED)
	if behind_warning:
		draw_arc(Vector2(640, 350), 212, 0.25, PI - 0.25, 48, Color(1, 0.65, 0.3, 0.7), 3, true)
		label_at(Vector2(546, 584), "!  THREAT BEHIND — EVADE", Color("ffc780"), 13)
	if pilot.boundary_warning:
		label_at(Vector2(500, 190), "LEAVING SALVAGE ZONE", RED, 17)
	if damage_left > 0:
		var relative := camera.to_local(damage_origin)
		var direction := Vector2(relative.x, -relative.y).normalized()
		if direction.length() < 0.01:
			direction = Vector2.DOWN
		var angle := direction.angle()
		draw_arc(Vector2(640, 365), 245, angle - 0.35, angle + 0.35, 24, Color(1, 0.3, 0.25, damage_left), 12, true)
	_draw_radar()
	label_at(Vector2(72, 664), "%03d m/s" % pilot.velocity.length(), MINT, 22)
	label_at(Vector2(72, 687), "ALT %+04d m   /   ZONE %03d m" % [pilot.position.y, pilot.position.length()], Color("8da9b6"))
	label_at(Vector2(1010, 664), "CHASE / FREE FLIGHT", Color("8da9b6"))
	label_at(Vector2(1010, 685), "Y: INVERTED" if pilot.invert_y else "Y: NORMAL", MINT)
func _draw_radar() -> void:
	var outline := PackedVector2Array()
	for i in 65:
		outline.append(RADAR + Vector2(cos(i * TAU / 64) * 140, sin(i * TAU / 64) * 45))
	draw_colored_polygon(outline, Color(0.015, 0.04, 0.065, 0.87))
	draw_polyline(outline, Color("355968"), 1, true)
	draw_line(RADAR - Vector2(139, 0), RADAR + Vector2(139, 0), Color("294550"))
	draw_line(RADAR - Vector2(0, 44), RADAR + Vector2(0, 44), Color("294550"))
	label_at(RADAR + Vector2(-70, 63), "SCANNER  /  ±200 m", Color("89a6b3"), 10)
	for contact in _radar_entries():
		radar_blip(contact.point, contact.color, contact.radius)
	draw_colored_polygon(PackedVector2Array([RADAR + Vector2(0, -5), RADAR + Vector2(-4, 4), RADAR + Vector2(4, 4)]), MINT)
func radar_blip(point: Vector3, color: Color, radius: float) -> void:
	var offset := (point - flight.pilot.position).rotated(Vector3.UP, -flight.pilot.yaw)
	var plane := Vector2(offset.x, offset.z).limit_length(200)
	var base := RADAR + Vector2(plane.x * 0.65, plane.y * 0.2)
	var tip := base - Vector2(0, clampf(offset.y * 0.25, -27, 27))
	draw_line(base, tip, Color(color, 0.7), 1, true)
	draw_circle(base, 1, Color(color, 0.45))
	draw_circle(tip, radius, color)

func _radar_entries() -> Array[Dictionary]:
	var contacts: Array[Dictionary] = [{"point": Vector3.ZERO, "color": MINT, "radius": 4.0}]
	for ship in flight.pilots:
		if ship != flight.pilot and ship.active:
			contacts.append({"point": ship.position, "color": CREW, "radius": 3.0})
	for actor in flight.actors.get_children():
		if actor is FlightCore and not actor.taken:
			contacts.append({"point": actor.position, "color": FlightCore.SPILL_COLOR if actor.spilled else GOLD, "radius": 2.5})
		elif actor is FlightRock:
			contacts.append({"point": actor.position, "color": Color("758693"), "radius": 2.0})
		elif actor is FlightSentry:
			contacts.append({"point": actor.position, "color": RED, "radius": 3.0})
		elif actor is FlightWell:
			contacts.append({"point": actor.position, "color": Color("b1a0ff"), "radius": 5.0})
		elif actor is FlightLeviathan:
			contacts.append({"point": actor.position, "color": RED, "radius": 6.0})
	return contacts

func is_offscreen(point: Vector3) -> bool:
	return flight.chase.camera.is_position_behind(point) or not Rect2(55, 200, 1170, 355).has_point(flight.chase.camera.unproject_position(point))
