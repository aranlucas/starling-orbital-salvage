class_name FlightCore
extends Area3D
signal collected(core: FlightCore, by: FlightPilot)
const SPILL_COLOR := Color("ff9f5a")
var pilots: Array[FlightPilot] = []
## False on a crewmate's machine: the host moves it and decides who collects it.
var authority := true
var taken := false
## Knocked out of a hold by a hit: it returns as plain cargo.
var spilled := false
## Spill burst velocity, decaying while it settles.
var drift := Vector3.ZERO
## A fresh spill cannot be tractored or collected yet.
var pickup_delay := 0.0
var pull_boost := 0.0
var model: Node3D
func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	FlightVisuals.sphere_shape(self, 2.1)
	model = ModelAssets.model("energy_core")
	model.scale = Vector3.ONE * 1.7
	add_child(model)
	var halo := FlightVisuals.ring(self, 2.3, SPILL_COLOR if spilled else Color("f3c77b"))
	halo.rotation.x = PI / 2
	body_entered.connect(func(body: Node3D) -> void:
		var ship := FlightPilot.flown_here(body)
		if ship:
			collect(ship))
func _physics_process(delta: float) -> void:
	if taken:
		return
	pickup_delay = maxf(0, pickup_delay - delta)
	if authority:
		if drift != Vector3.ZERO:
			position = (position + drift * delta).limit_length(185)
			drift = Vector3.ZERO if drift.length() < 0.5 else drift * exp(-3 * delta)
		pull_boost = maxf(0, pull_boost - delta)
		var target := FlightPilot.nearest(pilots, position)
		if pickup_delay <= 0 and target and (position.distance_to(target.position) < target.magnet_radius or pull_boost > 0):
			position = position.move_toward(target.position, delta * 52)
	model.rotate_y(delta * 0.7)
	for body in get_overlapping_bodies():
		var ship := FlightPilot.flown_here(body)
		if ship:
			collect(ship)
func collect(by: FlightPilot) -> void:
	if taken or by == null or not by.active or pickup_delay > 0:
		return
	taken = true
	collected.emit(self, by)
	queue_free()
func receive_pulse(origin: Vector3, reach: float) -> void:
	if position.distance_to(origin) < reach:
		pull_boost = 0.8
