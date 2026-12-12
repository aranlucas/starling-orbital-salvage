"""Build the open Deep Orbit transfer cradle in metres.

blender --background --factory-startup --python tools/build_orbital_dock.py
"""
import math
from pathlib import Path

import bpy

OUTPUT = Path(__file__).resolve().parents[1] / "assets/models/orbital_dock.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
mesh = bpy.data.meshes.new("Transfer cradle")
dock = bpy.data.objects.new("Orbital dock", mesh)
bpy.context.collection.objects.link(dock)


def finish(name, color, metal=0.55, emission=0.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = 0.36
    if emission:
        shader.inputs["Emission Color"].default_value = (*color, 1)
        shader.inputs["Emission Strength"].default_value = emission
    mesh.materials.append(material)
    return len(mesh.materials) - 1


graphite = finish("Gunmetal frame", (0.035, 0.065, 0.09))
slate = finish("Blue steel", (0.10, 0.18, 0.21))
ivory = finish("Ceramic armour", (0.58, 0.65, 0.61))
orange = finish("Rescue orange", (0.88, 0.20, 0.025), 0.35)
mint = finish("Dock lights", (0.025, 0.88, 0.64), 0.1, 1.6)
amber = finish("Service lights", (1.0, 0.35, 0.032), 0.1, 1.4)
vertices, faces, materials = [], [], []


def arc(angle, span, inner, outer, bottom, top, material, segments=1):
    """Sweep a radial section around the dock axis, in Blender's XY plane."""
    start = len(vertices)
    for i in range(segments + 1):
        theta = math.radians(angle + span * (i / segments - 0.5))
        for radius, z in ((inner, bottom), (outer, bottom), (outer, top), (inner, top)):
            vertices.append((radius * math.cos(theta), radius * math.sin(theta), z))
        if i:
            base = start + (i - 1) * 4
            for j in range(4):
                a, b = base + j, base + (j + 1) % 4
                faces.append((a, a + 4, b + 4, b))
    end = start + 4 * segments
    faces.extend([(start, start+1, start+2, start+3), (end+3, end+2, end+1, end)])
    materials.extend([material] * (4 * segments + 2))


# Recess the structure below the flight plane. Alternating armour plates
# leave service gaps across the dark keel and a continuous inner light rail.
for i in range(16):
    a = i * 22.5
    arc(a, 22.5, 7.45, 9.10, -4.95, -4.08, graphite, 5)
    arc(a, 21.9, 7.27, 7.53, -4.76, -4.22, slate, 5)
    arc(a, 20.6, 7.23, 7.43, -4.43, -4.10, mint, 5)
    arc(a, 20.4, 7.68, 8.90, -4.09, -3.91, slate if i % 2 else ivory, 5)
    arc(a, 20.8, 9.08, 9.26, -4.86, -4.56, slate, 5)
    arc(a, 17.4, 9.09, 9.16, -4.40, -4.21, mint, 4)
    arc(a, 16, 7.86, 8.68, -5.07, -4.94, slate, 4)
    arc(a, 11, 8.04, 8.40, -5.11, -5.06, mint, 3)
    if i % 2:
        for j in (-2, -1, 0, 1, 2):
            arc(a + j * 2.6, 1.35, 8.0, 8.61, -3.93, -3.83, graphite)
    else:
        for side in (-1, 1):
            arc(a + side * 8, 1.65, 7.64, 8.95, -3.93, -3.86, orange)

# Four diagonal gantries keep the cardinal approaches clear. Each carries a
# luminous inner face, a split ceramic shell and an amber obstruction lamp.
for a in range(45, 360, 90):
    arc(a, 14, 7.56, 9.75, -5.32, -3.55, graphite, 3)
    arc(a, 11, 9.70, 9.89, -5.06, -3.71, orange, 2)
    arc(a, 9, 8.19, 9.49, -3.56, 1.05, slate, 2)
    arc(a, 5.7, 8.01, 8.22, -3.36, 0.82, graphite)
    arc(a, 2.6, 7.95, 8.05, -3.14, 0.58, mint)
    for side in (-1, 1):
        angle = a + side * 4
        arc(angle, 2.3, 8.08, 9.66, -3.40, -1.36, ivory)
        arc(angle, 2.3, 8.08, 9.66, -1.25, 0.63, ivory)
        arc(angle, 2.4, 8.02, 9.69, -0.32, 0.03, orange)
    arc(a, 4.8, 9.48, 9.58, -2.88, 0.48, graphite)
    for j in range(4):
        arc(a, 3.5, 9.56, 9.64, -2.50 + 0.42*j, -2.34 + 0.42*j, mint)
    arc(a, 10, 7.94, 9.67, 0.65, 1.02, orange, 2)
    arc(a, 8, 8.10, 9.50, 1.02, 1.33, graphite, 2)
    arc(a, 5, 8.45, 9.15, 1.33, 1.56, amber)

# A single mesh keeps the draw count proportional to the six finishes.
mesh.from_pydata(vertices, [], faces)
mesh.polygons.foreach_set("material_index", materials)
mesh.update()
bevel = dock.modifiers.new("Machined edges", "BEVEL")
bevel.width = 0.035
bevel.segments = 1
bevel.harden_normals = True
dock.modifiers.new("Face normals", "WEIGHTED_NORMAL")
bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_apply=True)
