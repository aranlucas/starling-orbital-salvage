@tool
extends EditorScenePostImport
## Merges each part of a model into one mesh with one surface per material, so a
## model built from hundreds of pieces does not cost hundreds of draw calls.

## Nodes the game moves, hides or finds by name; see assets/ART_NOTES.md.
const PARTS := ["Vent_*", "Module_*", "Fabricator indicator*", "Pad", "Ring", "Fragment_*"]


func _post_import(scene: Node) -> Object:
	var groups := {} # Part → the meshes merged into it
	_collect(scene, scene, groups)
	for part: Node3D in groups:
		_merge(scene, part, groups[part])
	return scene


func _collect(node: Node, part: Node, groups: Dictionary) -> void:
	if PARTS.any(func(pattern: String) -> bool: return String(node.name).match(pattern)):
		part = node
	if node is MeshInstance3D:
		groups.get_or_add(part, []).append(node)
	for child in node.get_children():
		_collect(child, part, groups)


func _merge(scene: Node, part: Node3D, nodes: Array) -> void:
	var surfaces := {} # Material → SurfaceTool
	var to_part := _to_scene(part).affine_inverse()
	for node: MeshInstance3D in nodes:
		var xform := to_part * _to_scene(node)
		assert(xform.basis.determinant() > 0, "A mirrored mesh would merge inside out")
		for i in node.mesh.get_surface_count():
			var material := node.mesh.surface_get_material(i)
			if not surfaces.has(material):
				surfaces[material] = SurfaceTool.new()
			surfaces[material].append_from(_with_normals_for(node.mesh, i, xform.basis), 0, xform)
	var merged := ImporterMesh.new()
	for material: Material in surfaces:
		merged.add_surface(Mesh.PRIMITIVE_TRIANGLES, surfaces[material].commit_to_arrays(), [], {}, material)
	# Merging drops the importer's levels of detail, so build them again.
	merged.generate_lods(60, 25, [])
	var target := part as MeshInstance3D
	if target == null:
		target = MeshInstance3D.new()
		target.name = "Merged"
		part.add_child(target)
		target.owner = scene
	target.mesh = merged.get_mesh()
	for node: MeshInstance3D in nodes:
		if node != part:
			assert(node.get_child_count() == 0, "A merged mesh cannot have children")
			node.get_parent().remove_child(node)
			node.free()


## append_from() multiplies normals by the basis, which tilts them on a stretched
## piece. Start from normals that this multiplication turns into the right ones.
func _with_normals_for(mesh: Mesh, surface: int, basis: Basis) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(surface)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var inverse := basis.inverse()
	for i in normals.size():
		normals[i] = inverse * (inverse.transposed() * normals[i])
	arrays[Mesh.ARRAY_NORMAL] = normals
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


## The scene is outside the tree during import, so global transforms do not work.
func _to_scene(node: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	while node.get_parent() is Node3D:
		result = node.transform * result
		node = node.get_parent()
	return result
