class_name CrewSession
extends Node
## Deep Orbit co-op over ENet. The host owns the world: spawns, pickups,
## banking, score, the clock and every transition. Each player flies their own
## ship and streams it to the host, which streams the world back to the crew.
## Messages carry the sector's epoch so nothing from a previous sector applies.
signal changed
signal ended(reason: String)

const PORT := 24680
const MAX_CREW := 4
const SEND_EVERY := 2 # physics frames: 30 packets a second at 60 Hz
const ACTORS_PER_PACKET := 12 # Keeps each world packet under ENet's MTU.
const CLAIM_MEMORY_MS := 1000

var game: Node
var roster: Array = [] # Seat order: {"peer", "frame", "plating", "gone"}.
var seat := 0
var epoch := 0
var status := ""
var _claimed := {} # Crewmate: streamed actor name → msec this machine removed it.
var _tick := 0


func active() -> bool:
	return not roster.is_empty()


func is_host() -> bool:
	return active() and multiplayer.is_server()


func is_client() -> bool:
	return active() and not multiplayer.is_server()


func host(port: int = PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, MAX_CREW - 1)
	if error != OK:
		return _fail("Could not open port %d" % port, error)
	_attach(peer)
	roster = [_entry(multiplayer.get_unique_id(), game.profile.selected_frame, game.profile.owns("plating"))]
	seat = 0
	status = ""
	changed.emit()
	return OK


func join(address: String, port: int = PORT) -> Error:
	address = address.strip_edges()
	if address.is_empty():
		return _fail("Enter the host's address", ERR_INVALID_PARAMETER)
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address, port)
	if error != OK:
		return _fail("Could not call %s" % address, error)
	_attach(peer)
	status = "Calling %s…" % address
	changed.emit()
	return OK


func leave() -> void:
	_close("")
	if game.state != "menu":
		game.return_to_roost()


## Drops a call nobody has answered yet, so it cannot interrupt a solo run.
func hang_up() -> void:
	if not active() and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		_close("")


## The hub changed: fly the frame and plating this player has now.
func refit() -> void:
	if not active():
		return
	var entry := _entry(multiplayer.get_unique_id(), game.profile.selected_frame, game.profile.owns("plating"))
	if roster[seat].frame == entry.frame and roster[seat].plating == entry.plating:
		return
	if is_host():
		roster[seat] = entry
		_publish()
	else:
		_hello.rpc_id(1, entry.frame, entry.plating)


func prune() -> void:
	if not is_host():
		return
	roster = roster.filter(func(entry: Dictionary) -> bool: return not entry.gone)
	_publish()


func _fail(reason: String, error: Error) -> Error:
	status = reason
	changed.emit()
	return error


func _attach(peer: ENetMultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	for pair in [[multiplayer.connected_to_server, _on_connected], [multiplayer.connection_failed, _on_failed], [multiplayer.server_disconnected, _on_server_gone], [multiplayer.peer_disconnected, _on_peer_gone]]:
		if not pair[0].is_connected(pair[1]):
			pair[0].connect(pair[1])


func _close(reason: String) -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	roster = []
	seat = 0
	status = reason
	changed.emit()


func _entry(peer: int, frame: String, plating: bool) -> Dictionary:
	return {"peer": peer, "frame": frame if FlightProfile.FRAMES.has(frame) else "starling", "plating": plating, "gone": false}


func _seat_of(peer: int) -> int:
	for i in roster.size():
		if int(roster[i].peer) == peer:
			return i
	return -1


## Host: the seat that sent this message, or -1 if it is stale or unknown.
func _sender_seat(at: int) -> int:
	if not is_host() or at != epoch or game.state != "running":
		return -1
	var index := _seat_of(multiplayer.get_remote_sender_id())
	return index if index > 0 else -1


func _publish() -> void:
	_roster.rpc(roster)
	changed.emit()


func _on_connected() -> void:
	_hello.rpc_id(1, game.profile.selected_frame, game.profile.owns("plating"))


func _on_failed() -> void:
	_close("Could not reach that host")
	ended.emit(status)


func _on_server_gone() -> void:
	_close("The host closed the crew")
	ended.emit(status)


func _on_peer_gone(peer: int) -> void:
	var index := _seat_of(peer)
	if not is_host() or index <= 0:
		return
	if game.state in ["running", "upgrade"]:
		roster[index].gone = true
		if game.state == "running" and is_instance_valid(game.flight):
			game.flight.crew_lost(index)
	else:
		roster.remove_at(index)
		_publish()


@rpc("any_peer", "call_remote", "reliable")
func _hello(frame: String, plating: bool) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if not is_host():
		return
	var grounded: bool = game.state in ["menu", "won", "lost"]
	var index := _seat_of(peer)
	if index >= 0:
		# Already aboard: a new frame or plating, which only changes between runs.
		if grounded and index > 0:
			roster[index] = _entry(peer, frame, plating)
			_publish()
		return
	if grounded:
		# Seats lost during the last run are free again.
		roster = roster.filter(func(entry: Dictionary) -> bool: return not entry.gone)
	if not grounded or roster.size() >= MAX_CREW:
		_refused.rpc_id(peer, "That crew is already flying" if roster.size() < MAX_CREW else "That crew is full")
		return
	roster.append(_entry(peer, frame, plating))
	_publish()


@rpc("authority", "call_remote", "reliable")
func _refused(reason: String) -> void:
	_close(reason)


@rpc("authority", "call_remote", "reliable")
func _roster(list: Array) -> void:
	roster = list
	seat = maxi(0, _seat_of(multiplayer.get_unique_id()))
	status = ""
	changed.emit()


# Transitions: the host decides, the crew follows.
func send_launch(jump: String) -> void:
	if not is_host():
		return
	epoch += 1
	_launch.rpc({"epoch": epoch, "run": game.run.shared_state(), "time": game.time_left, "roster": roster, "jump": jump})


@rpc("authority", "call_remote", "reliable")
func _launch(payload: Dictionary) -> void:
	epoch = payload.epoch
	roster = payload.roster
	seat = maxi(0, _seat_of(multiplayer.get_unique_id()))
	_claimed.clear()
	game.join_sector(payload.run, payload.time, payload.jump)


func send_cleared() -> void:
	if is_host():
		game.run.upgrade_offers()
		_cleared.rpc(epoch, game.run.shared_state())


@rpc("authority", "call_remote", "reliable")
func _cleared(at: int, run_state: Dictionary) -> void:
	if at == epoch:
		game.crew_cleared(run_state)


## A reroll: the crew is already on the upgrade screen, so _cleared won't redraw it.
func send_offers() -> void:
	if is_host():
		_offers.rpc(epoch, game.run.upgrade_offers())


@rpc("authority", "call_remote", "reliable")
func _offers(at: int, offers: Array) -> void:
	if at == epoch:
		game.crew_offers(offers)


func send_finished(won: bool, reason: String) -> void:
	if is_host():
		_finished.rpc(epoch, won, reason, game.run.shared_state())


@rpc("authority", "call_remote", "reliable")
func _finished(at: int, won: bool, reason: String, run_state: Dictionary) -> void:
	if at == epoch:
		game.crew_finished(won, reason, run_state)


# Streams: the world from the host, each ship from the machine flying it.
func _physics_process(_delta: float) -> void:
	if not active() or game.state != "running" or not is_instance_valid(game.flight):
		return
	_tick += 1
	if _tick % SEND_EVERY:
		return
	if is_host():
		if roster.size() > 1:
			var entries: Array = game.flight.capture_actors()
			_world.rpc(epoch, game.flight.capture_header(entries))
			for i in range(0, entries.size(), ACTORS_PER_PACKET):
				_actors.rpc(epoch, entries.slice(i, i + ACTORS_PER_PACKET))
	else:
		_ship.rpc_id(1, epoch, game.flight.capture_ship(game.flight.pilot))


@rpc("authority", "call_remote", "unreliable_ordered")
func _world(at: int, data: Array) -> void:
	if at == epoch and game.state == "running" and is_instance_valid(game.flight):
		game.flight.apply_header(data)


@rpc("authority", "call_remote", "unreliable_ordered")
func _actors(at: int, entries: Array) -> void:
	if at == epoch and game.state == "running" and is_instance_valid(game.flight):
		game.flight.apply_actors(entries)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _ship(at: int, state: Array) -> void:
	var index := _sender_seat(at)
	if index > 0:
		game.flight.apply_crew_ship(index, state)


# Crewmate → host: what this machine's ship did to the host's world.
func claim(kind: String, actor_name: String, extra: int = 0) -> void:
	if kind in ["core", "shatter"]:
		_claimed[actor_name] = Time.get_ticks_msec()
	_claim.rpc_id(1, epoch, kind, actor_name, extra)


## A puppet this machine already removed stays removed while its claim travels.
func recently_gone(actor_name: String) -> bool:
	return Time.get_ticks_msec() - int(_claimed.get(actor_name, -CLAIM_MEMORY_MS)) < CLAIM_MEMORY_MS


@rpc("any_peer", "call_remote", "reliable")
func _claim(at: int, kind: String, actor_name: String, extra: int) -> void:
	var index := _sender_seat(at)
	if index > 0:
		game.flight.resolve_claim(index, kind, actor_name, extra)


func send_pulse(origin: Vector3, reach: float) -> void:
	_pulse.rpc_id(1, epoch, origin, reach)


@rpc("any_peer", "call_remote", "reliable")
func _pulse(at: int, _origin: Vector3, reach: float) -> void:
	var index := _sender_seat(at)
	if index > 0 and game.run.pulse_allowed():
		game.flight.crew_pulse(index, reach)


func send_hit() -> void:
	_hit.rpc_id(1, epoch)


@rpc("any_peer", "call_remote", "reliable")
func _hit(at: int) -> void:
	var index := _sender_seat(at)
	if index > 0:
		game.flight.report_crew_hit(index)


func send_lost() -> void:
	_lost.rpc_id(1, epoch)


@rpc("any_peer", "call_remote", "reliable")
func _lost(at: int) -> void:
	var index := _sender_seat(at)
	if index > 0:
		game.flight.crew_lost(index)


# Host → crew: world notices and sounds.
func say(text: String, color: Color, seconds: float) -> void:
	if is_host() and roster.size() > 1:
		_say.rpc(text, color, seconds)


@rpc("authority", "call_remote", "reliable")
func _say(text: String, color: Color, seconds: float) -> void:
	game.hud.notice(text, color, seconds)


func cue(sound: String, pitch: float) -> void:
	if is_host() and roster.size() > 1:
		_cue.rpc(sound, pitch)


@rpc("authority", "call_remote", "reliable")
func _cue(sound: String, pitch: float) -> void:
	game.sound.play(sound, pitch)
