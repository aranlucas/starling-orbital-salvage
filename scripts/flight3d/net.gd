class_name FlightNet
extends RefCounted
## The compact actor state a co-op host streams to its crew, and the puppets
## each crewmate builds from it. Every state is [kind, position, ...extra].
enum {CORE, ROCK, SENTRY, WELL, LANE, BOSS}

static func capture(actor: Node) -> Array:
	if actor is FlightCore:
		return [CORE, actor.position, actor.pickup_delay, actor.spilled]
	if actor is FlightRock:
		return [ROCK, actor.position, actor.radius]
	if actor is FlightSentry:
		return [SENTRY, actor.position, actor.windup, actor.charging, actor.stunned, actor.lock_point]
	if actor is FlightWell:
		return [WELL, actor.position, actor.inversion]
	if actor is FlightLeviathan:
		return [BOSS, actor.position, actor.phase, actor.cracked.duplicate()] + _lane(actor.beam_lane)
	if actor is FlightLane:
		return [LANE, Vector3.ZERO] + _lane(actor)
	return []

## A puppet: the host simulates it, this machine only checks its own ship against it.
static func create(state: Array, pilots: Array[FlightPilot]) -> Node3D:
	var actor: Node3D
	match int(state[0]):
		CORE:
			actor = FlightCore.new()
			actor.spilled = state[3]
			actor.pickup_delay = state[2]
		ROCK:
			actor = FlightRock.new()
			actor.radius = state[2]
		SENTRY:
			actor = FlightSentry.new()
		WELL:
			actor = FlightWell.new()
		LANE:
			actor = FlightLane.new()
		BOSS:
			actor = FlightLeviathan.new()
	actor.authority = false
	if "pilots" in actor:
		actor.pilots = pilots
	actor.position = state[1]
	return actor

## Positions go to `smooth` so the coordinator can glide them between packets.
static func apply(actor: Node3D, state: Array, smooth: Dictionary) -> void:
	if actor is FlightCore or actor is FlightRock or actor is FlightSentry:
		smooth[actor] = state[1]
	if actor is FlightCore:
		actor.pickup_delay = state[2]
	elif actor is FlightSentry:
		actor.windup = state[2]
		actor.charging = state[3]
		actor.stunned = state[4]
		actor.lock_point = state[5]
	elif actor is FlightWell:
		actor.inversion = state[2]
	elif actor is FlightLane:
		_apply_lane(actor, state.slice(2))
	elif actor is FlightLeviathan:
		actor.phase = state[2]
		for i in 3:
			if state[3][i]:
				actor.crack(i)
		_apply_lane(actor.beam_lane, state.slice(4))

static func _lane(lane: FlightLane) -> Array:
	return [lane.warning, lane.firing, lane.lane_start, lane.lane_end]

static func _apply_lane(lane: FlightLane, state: Array) -> void:
	lane.warning = state[0]
	lane.firing = state[1]
	if lane.is_inside_tree() and not (lane.lane_start.is_equal_approx(state[2]) and lane.lane_end.is_equal_approx(state[3])):
		lane.aim(state[2], state[3])
