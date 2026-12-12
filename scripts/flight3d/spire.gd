class_name FlightSpire
extends StaticBody3D
const RADIUS := 6.0
var candidates: Array[Node3D] = []
var candidates_dirty := true

func _enter_tree() -> void:
	get_parent().child_order_changed.connect(_invalidate_candidates)
	_invalidate_candidates()

func _exit_tree() -> void:
	get_parent().child_order_changed.disconnect(_invalidate_candidates)

func _invalidate_candidates() -> void:
	candidates_dirty = true

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = RADIUS
	cylinder.height = 150
	shape.shape = cylinder
	add_child(shape)
	var model := ModelAssets.model("foundry_spire")
	model.scale = Vector3(4, 12.5, 4)
	add_child(model)
	model.position = -(model.basis * ModelAssets.bounds(model).get_center())
func _physics_process(_delta: float) -> void:
	# Cache sibling membership only. Network authority can change in place.
	if candidates_dirty:
		candidates.clear()
		for actor in get_parent().get_children():
			if actor is FlightRock or actor is FlightPilot:
				candidates.append(actor)
		candidates_dirty = false
	for actor in candidates:
		if (actor is FlightRock and actor.authority) or (actor is FlightPilot and not actor.remote):
			var offset: Vector3 = actor.position - position
			if absf(offset.y) > 75:
				continue
			offset.y = 0
			var reach: float = RADIUS + (actor.radius if actor is FlightRock else actor.hit_radius)
			if offset.length() < reach:
				var normal := offset.normalized() if offset.length() > 0.01 else Vector3.RIGHT
				actor.position += normal * (reach - offset.length() + 0.02)
				if actor.velocity.dot(normal) < 0:
					actor.velocity = actor.velocity.bounce(normal) if actor is FlightRock else actor.velocity.slide(normal)
