extends SceneTree
## Two real games in one process, joined over loopback ENet. Each lives in its own
## SubViewport (separate physics world) under its own multiplayer API, so this
## exercises the same RPC paths two machines would use.
const GameScene := preload("res://scenes/main.tscn")
var host: Node2D
var guest: Node2D
var checks := 0
var failures := 0
var port := 25000 + OS.get_process_id() % 5000


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	host = _machine("Host")
	guest = _machine("Guest")
	await process_frame
	_check(host.session.host(port) == OK and guest.session.join("127.0.0.1", port) == OK, "Host opens a crew and the guest calls it")
	await _until(func() -> bool: return host.session.roster.size() == 2 and guest.session.seat == 1)
	_check(guest.session.is_client() and host.session.is_host() and guest.session.roster.size() == 2, "The guest joins as ship 2 and both machines agree on the roster")
	guest.start_mission()
	_check(guest.state == "menu", "A crewmate cannot launch an expedition by itself")

	# The host's contracts bind the whole crew.
	host.profile.selected_contracts.assign(["heavy", "silent"])
	host.start_mission()
	await _until(func() -> bool: return guest.state == "running" and guest.run.quota() == 14)
	guest.flight.pilot.pulse_cooldown = 0
	guest.flight.pilot.try_pulse()
	guest.session.send_pulse(Vector3.ZERO, 60)
	await _steps(5)
	_check(host.run.quota() == 14 and guest.run.quota() == 14 and guest.flight.pulse_left == 0 and host.flight.pulse_left == 0, "The host's Heavy Haul and Silent Running bind the guest: quota 14 and no pulse, even one sent by hand")
	host.profile.selected_contracts.clear()

	host.start_mission()
	for id in host.run.upgrades:
		host.run.upgrades[id] = 0
	host._launch_sector()
	await _until(func() -> bool: return guest.state == "running" and guest.session.epoch == host.session.epoch and guest.flight.cores().size() == host.flight.cores().size())
	var mate: FlightPilot = guest.flight.pilot
	var mate_on_host: FlightPilot = host.flight.pilots[1]
	_check(host.run.route == "deep" and guest.run.upgrades == host.run.upgrades and _same_cores(), "The guest launches into the host's Deep Orbit sector with the same cores")
	_check(mate.local_control and not mate.remote and mate_on_host.remote and guest.flight.pilots[0].remote, "Each machine flies only its own ship")
	_freeze_host()
	host.flight.pilot.invulnerability = 999
	mate.invulnerability = 999

	var initial := mate_on_host.health
	var forged: Array = host.flight.capture_ship(mate_on_host)
	forged[4] = 999
	forged[5] = false
	host.flight.apply_crew_ship(1, forged)
	_check(mate_on_host.health == initial and mate_on_host.active, "A pose cannot set hull or disable the ship")
	host.flight.apply_crew_ship(1, [])
	forged[0] = "invalid"
	host.flight.apply_crew_ship(1, forged)
	forged[0] = Vector3(180, 0, 0)
	host.flight.apply_crew_ship(1, forged)
	_check(host.flight.smooth[mate_on_host] == mate_on_host.position, "Malformed poses and instant jumps leave the ship in place")
	mate.position = Vector3(30, 20, 40)
	await _until(func() -> bool: return mate_on_host.position.distance_to(mate.position) < 0.5)
	_check(mate_on_host.position.distance_to(mate.position) < 0.5, "The guest's flight reaches the host")
	host.flight.pilot.position = Vector3(-30, 10, 40)
	await _until(func() -> bool: return guest.flight.pilots[0].position.distance_to(host.flight.pilot.position) < 0.5)
	_check(guest.flight.pilots[0].position.distance_to(host.flight.pilot.position) < 0.5, "The host's flight reaches the guest")

	var core: FlightCore = host.flight.cores()[0]
	var core_name := String(core.name)
	core.position = mate_on_host.position + Vector3(40, 0, 0)
	host.flight.resolve_claim(1, "core", core_name, 0)
	_check(not core.taken and host.run.cargo == 0, "Distant claims leave the core in play")
	core.position = mate_on_host.position
	await _until(func() -> bool: return host.run.cargo == 1 and mate.cargo_load == 1)
	_check(not is_instance_valid(core) and host.run.cargo == 1 and mate_on_host.cargo_load == 1 and host.flight.pilot.cargo_load == 0, "A core the guest touches is collected on the host, into the guest's hold")
	await _until(func() -> bool: return guest.flight.actors.get_node_or_null(core_name) == null and guest.run.cargo == 1)
	_check(mate.cargo_load == 1 and guest.run.cargo == 1 and guest.flight.actors.get_node_or_null(core_name) == null, "The guest sees its own hold and the core stays gone")

	# Both ships hold on the approach, inside guidance range but outside the dock,
	# so the host cannot bank the guest's hold before the guest draws its hint.
	host.flight.pilot.position = Vector3(0, 0, 25)
	mate.position = Vector3(0, 0, -25)
	await _steps(2)
	_check(guest.flight.scanner.dock_hint.visible and not host.flight.scanner.dock_hint.visible, "Only the loaded guest gets docking guidance when both ships are near the dock")
	mate.position = Vector3.ZERO
	await _until(func() -> bool: return host.run.banked == 1 and guest.run.banked == 1)
	_check(host.run.banked == 1 and mate_on_host.cargo_load == 0 and guest.run.banked == 1 and mate.cargo_load == 0, "The guest docks and the host banks its hold for the whole crew")

	var rock: FlightRock = _host_actors(FlightRock)[0]
	var rock_name := String(rock.name)
	mate.position = Vector3(40, 30, 60)
	await _until(func() -> bool: return mate_on_host.position.distance_to(mate.position) < 0.5)
	rock.position = mate.position + Vector3(0, 0, 0.5)
	host.run.chain = 2
	await _steps(3)
	var health := mate.health
	mate.invulnerability = 0
	await _until(func() -> bool: return mate.health < health)
	mate.invulnerability = 999
	await _until(func() -> bool: return host.run.chain == 0 and mate_on_host.health == mate.health)
	_check(mate.health == health - 1 and mate_on_host.health == health - 1 and host.flight.pilot.health == host.flight.pilot.max_health and host.run.chain == 0, "A host rock damages the guest once, on the guest's machine, and resets the crew's chain")

	var score: int = host.run.score
	mate.cooldown = 0
	mate.try_dash()
	await _until(func() -> bool: return host.flight.actors.get_node_or_null(rock_name) == null and guest.flight.actors.get_node_or_null(rock_name) == null)
	_check(not is_instance_valid(rock) and host.run.score >= score + 75 and guest.flight.actors.get_node_or_null(rock_name) == null, "The guest's dash shatters the host's rock and scores for the crew")

	mate.dash_remaining = 0
	mate.velocity = Vector3.ZERO
	var far_rock: FlightRock = _host_actors(FlightRock)[0]
	far_rock.position = mate.position + Vector3(15, 0, 0)
	far_rock.velocity = Vector3.ZERO
	await _steps(6)
	mate.pulse_cooldown = 0
	mate.try_pulse()
	await _until(func() -> bool: return far_rock.velocity.length() > 30)
	_check(far_rock.velocity.length() > 30, "The guest's ion pulse scatters the host's rocks")

	host.flight.crew_pulse(1, 9999.0)
	_check(host.flight.pulse_reach == mate_on_host.pulse_radius, "Pulse radius comes from the host build")

	# A guest's hit spills its hold on the host, and both machines agree on it.
	for i in 3:
		# Bring each core to the guest so the pickup follows an accepted pose.
		host.flight.cores()[0].position = mate.position
		var aboard := i + 1
		await _until(func() -> bool: return mate.cargo_load == aboard)
	mate.position = Vector3(-40, 30, 60)
	await _until(func() -> bool: return mate_on_host.position.distance_to(mate.position) < 0.5)
	var hit_rock: FlightRock = _host_actors(FlightRock)[0]
	hit_rock.position = mate.position
	health = mate.health
	mate.invulnerability = 0
	await _until(func() -> bool: return mate.health < health)
	mate.invulnerability = 999
	hit_rock.position = Vector3(0, -150, -150)
	await _until(func() -> bool: return _spill(host).size() == 2)
	# Loopback delivery runs on wall-clock time, not frames. Hold the host's lock
	# timers until the guest has the spill so the hold below starts with the full lock.
	var host_spills := _spill(host)
	for host_spill: FlightCore in host_spills:
		host_spill.set_physics_process(false)
	await _until(func() -> bool: return mate.cargo_load == 1 and _spill(guest).size() == 2)
	for host_spill: FlightCore in host_spills:
		host_spill.set_physics_process(true)
	_check(mate_on_host.cargo_load == 1 and mate.cargo_load == 1 and host.run.cargo == 1 and guest.run.cargo == 1 and _spill(host).size() == 2 and _spill(guest).size() == 2, "A guest's hit spills two of its three cores on the host and both machines agree")
	var spills := _spill(guest)
	var spill: FlightCore = spills[0] if not spills.is_empty() else null
	for i in 20:
		if is_instance_valid(spill):
			mate.position = spill.position
		await physics_frame
	_check(is_instance_valid(spill) and mate.cargo_load == 1, "The guest cannot grab its own spill during the one-second lock")
	var crew_score: int = host.run.score
	# Follow the puppet by name: it frees itself on contact.
	var spill_name := String(spill.name) if spill else "missing"
	await _until(func() -> bool:
		var target := guest.flight.actors.get_node_or_null(spill_name) as Node3D
		if target:
			mate.position = target.position
		return mate.cargo_load == 2)
	_check(mate.cargo_load == 2 and mate.haul == 1 and mate_on_host.haul == 1 and host.run.score == crew_score, "After the lock the guest recovers its spill as plain cargo and both machines agree on its haul")

	# The host clears the quota; the crew follows into the draft and the next sector.
	for next in host.flight.cores():
		if is_instance_valid(next):
			host.flight.pilot.position = next.position
			await _steps(4)
	host.flight.pilot.position = Vector3.ZERO
	mate.position = Vector3.ZERO
	await _until(func() -> bool: return host.state == "upgrade" and guest.state == "upgrade")
	_check(guest.state == "upgrade" and guest.run.upgrade_offers() == host.run.upgrade_offers() and guest.run.score == host.run.score, "Clearing the quota moves the crew to the host's upgrade draft")
	var drafted: Array = host.run.upgrade_offers()
	host.profile.scrap = 50
	guest.profile.scrap = 50
	guest.reroll_upgrades()
	host.reroll_upgrades()
	await _until(func() -> bool: return guest.run.upgrade_offers() != drafted)
	var dealt: Array = host.run.upgrade_offers()
	var guest_cards: Array = guest.hud.screens.upgrades_root.find_children("*", "Label", true, false).map(func(n: Node) -> String: return n.text)
	_check(dealt != drafted and guest.run.upgrade_offers() == dealt and Expedition.UPGRADES[dealt[0]].name in guest_cards and host.profile.scrap == 0 and guest.profile.scrap == 50, "Only the host pays to reroll, and the new cards reach the crew's screen")
	var pick: String = host.run.upgrade_offers()[0]
	guest.choose_upgrade(pick)
	_check(guest.state == "upgrade" and host.state == "upgrade", "Only the host installs the crew's upgrade")
	var hull: int = guest.flight.pilot.health
	host.choose_upgrade(pick)
	await _until(func() -> bool: return guest.state == "running" and guest.run.sector_index == 1)
	_check(guest.run.sector_index == 1 and int(guest.run.upgrades[pick]) == 1 and guest.flight.pilot.health == mini(hull + 1 + (1 if pick == "hull" else 0), guest.flight.pilot.max_health), "The host's pick launches the crew into sector 2 and repairs the guest's own hull")

	guest.session.leave()
	await _until(func() -> bool: return host.flight.pilots[1].visible == false)
	_check(host.state == "running" and not host.flight.pilots[1].active and host.session.roster[1].gone, "A crewmate leaving mid-run leaves the host flying")
	await _steps(2)
	_check(guest.state == "menu" and not guest.session.active(), "Leaving mid-run takes the guest back to the Roost")
	host.flight.pilot.invulnerability = 0
	host.flight.pilot.health = 1
	host.flight.pilot.hit()
	_check(host.state == "lost", "With the crewmate gone, losing the host's ship ends the expedition")
	host.return_to_roost()
	host.start_mission()
	_check(host.session.roster.size() == 1 and host.flight.pilots.size() == 1, "The next expedition drops the departed crewmate's seat")
	host.session.leave()
	await _mixed_crew()
	await _solo_during_call()

	for game in [host, guest]:
		var path: String = game.profile.path
		game.get_parent().queue_free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame
	print("STARLING CO-OP TEST: %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures else 0)


## Each pilot picks a frame after the crew forms, and every ship keeps its own hull.
func _mixed_crew() -> void:
	for game in [host, guest]:
		game.profile.selected_frame = "starling"
		game.profile.owned.erase("rig")
	host.session.host(port + 1)
	guest.session.join("127.0.0.1", port + 1)
	await _until(func() -> bool: return guest.session.active())
	host.hud.screens.hub_key(KEY_F, host.profile)
	guest.hud.screens.hub_key(KEY_LEFT, guest.profile)
	await _steps(30)
	host.start_mission()
	await _until(func() -> bool: return guest.state == "running")
	var frames := func(game: Node2D) -> Array: return game.flight.pilots.map(func(ship: FlightPilot) -> String: return ship.frame)
	_check(frames.call(host) == ["kestrel", "albatross"] and frames.call(guest) == ["kestrel", "albatross"], "Frames picked in the hub after joining are the ones the crew flies")
	_freeze_host()
	var mate: FlightPilot = guest.flight.pilot
	_check(mate.health == 5 and host.flight.pilots[1].health == 5 and host.flight.pilot.health == 3, "The host starts each ship with its own frame's hull")
	for i in 3:
		mate.invulnerability = 0
		mate.hit()
	mate.invulnerability = 999
	host.flight.pilot.invulnerability = 999
	await _until(func() -> bool: return host.flight.pilots[1].health < 3)
	_check(mate.active and host.flight.pilots[1].active and host.flight.pilots[1].health == 2, "A heavy guest survives three hits beside a lighter host")
	host.run.banked = host.run.quota()
	host._complete_sector()
	await _until(func() -> bool: return guest.state == "upgrade")
	host.choose_upgrade(host.run.upgrade_offers().filter(func(id: String) -> bool: return id != "hull")[0])
	await _until(func() -> bool: return guest.state == "running")
	_check(guest.flight.pilot.health == 3 and host.flight.pilots[1].health == 3 and host.flight.pilot.health == 3, "Each ship carries its own damage and repair into the next sector")
	guest.session.leave()
	await _until(func() -> bool: return host.session.roster[1].gone)
	# Two more crewmates who also dropped out fill the four seats.
	for peer in [901, 902]:
		var entry: Dictionary = host.session.roster[1].duplicate()
		entry.peer = peer
		host.session.roster.append(entry)
	host._finish(false, "test")
	guest.session.join("127.0.0.1", port + 1)
	await _until(func() -> bool: return guest.session.active() or not guest.session.status.begins_with("Calling"))
	_check(guest.session.is_client() and host.session.roster.size() == 2, "A dropped crewmate can rejoin after the run; empty seats do not fill the crew")
	_check(host.hud.screens.description.text.begins_with("test"), "A crew change keeps the reason on the results screen")
	guest.session.leave()
	host.session.leave()


## Launching alone hangs up an unanswered call, so it cannot take over the solo run.
func _solo_during_call() -> void:
	host.session.host(port + 2)
	guest.session.join("127.0.0.1", port + 2)
	guest.start_mission()
	await _until(func() -> bool: return guest.session.active())
	guest.time_left = 0
	await _steps(3)
	_check(not guest.session.active() and guest.state == "lost", "A solo launch during a call stays solo and its clock can still end the run")
	guest.return_to_roost()
	host.session.leave()
	# Enter in the address field places the call; it must not also launch alone.
	guest.hud.screens.hub_key(KEY_C, guest.profile)
	var address: LineEdit = guest.hud.screens.hub_root.find_children("*", "LineEdit", true, false)[0]
	address.text = "127.0.0.1"
	address.grab_focus()
	address.edit()
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	guest.get_viewport().push_input(enter)
	await _steps(2)
	_check(guest.state == "menu" and guest.session.status.begins_with("Calling"), "Enter in the address field calls the host without launching alone")
	guest.session.leave()


func _machine(label: String) -> Node2D:
	var viewport := SubViewport.new()
	viewport.name = label
	viewport.own_world_3d = true
	viewport.size = Vector2i(640, 400)
	root.add_child(viewport)
	set_multiplayer(SceneMultiplayer.new(), viewport.get_path())
	var game: Node2D = GameScene.instantiate()
	game.profile.path = "user://starling-coop-%s-%d.cfg" % [label.to_lower(), OS.get_process_id()]
	game.auto_pause = false
	viewport.add_child(game)
	game.profile.muted = true
	game.sound.muted = true
	game.profile.owned.assign(FlightProfile.ITEMS.keys())
	return game


func _freeze_host() -> void:
	for actor in host.flight.actors.get_children():
		if actor is FlightRock or actor is FlightSentry or actor is FlightLane or actor is FlightLeviathan:
			actor.set_physics_process(false)


func _host_actors(script: Script) -> Array:
	return host.flight.actors.get_children().filter(func(n: Node) -> bool: return n.get_script() == script and not n.is_queued_for_deletion())


func _spill(game: Node2D) -> Array:
	return game.flight.cores().filter(func(core: FlightCore) -> bool: return core.spilled)


func _same_cores() -> bool:
	for core in host.flight.cores():
		var copy: Node3D = guest.flight.actors.get_node_or_null(String(core.name))
		if copy == null or copy.position.distance_to(core.position) > 0.5:
			return false
	return true


func _until(condition: Callable, frames: int = 240) -> void:
	for i in frames:
		if condition.call():
			return
		await physics_frame


func _steps(count: int) -> void:
	for i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		push_error("FAIL: " + message)
