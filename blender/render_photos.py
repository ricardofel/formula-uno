"""Fotos de estudio para la presentación. No modifica el modelo.

    blender --background blender/monoplaza.blend --python blender/render_photos.py
"""
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parent.parent / "docs" / "img"
OUT.mkdir(parents=True, exist_ok=True)

scene = bpy.data.scenes["F1_Monoplaza"]
bpy.context.window.scene = scene


def aim(obj, location, target):
    obj.location = location
    obj.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()


# Suelo oscuro y algo brillante, para que el coche no flote.
floor = bpy.data.meshes.new("Suelo")
floor.from_pydata([(-60, -60, 0), (60, -60, 0), (60, 60, 0), (-60, 60, 0)], [], [(0, 1, 2, 3)])
material = bpy.data.materials.new("Suelo")
material.use_nodes = True
bsdf = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
bsdf.inputs["Base Color"].default_value = (0.020, 0.016, 0.036, 1)
bsdf.inputs["Roughness"].default_value = 0.38
bsdf.inputs["Specular IOR Level"].default_value = 0.12
floor.materials.append(material)
scene.collection.objects.link(bpy.data.objects.new("Suelo", floor))

background = next(n for n in scene.world.node_tree.nodes if n.type == "BACKGROUND")
background.inputs["Color"].default_value = (0.006, 0.005, 0.010, 1)
background.inputs["Strength"].default_value = 1.0

# Softbox cenital: dibuja el reflejo largo sobre la carrocería.
top = bpy.data.lights.new("Cenital", "AREA")
top.shape, top.size, top.size_y, top.energy = "RECTANGLE", 2.0, 7.0, 520
top_object = bpy.data.objects.new("Cenital", top)
aim(top_object, (0, 0, 4.6), (0, 0.001, 0))
scene.collection.objects.link(top_object)

scene.render.film_transparent = False
scene.render.image_settings.file_format = "JPEG"
scene.render.image_settings.quality = 90
scene.eevee.taa_render_samples = 64
scene.eevee.use_raytracing = True
camera = scene.camera

for name, size, lens, location, target in (
    ("coche_portada", (1600, 800), 50, (5.0, -7.0, 1.75), (0.0, 0.05, 0.42)),
    ("coche_lateral", (1600, 620), 60, (10.6, 0.0, 1.05), (0.0, 0.0, 0.45)),
    ("coche_trasera", (1000, 700), 50, (-4.6, 6.8, 2.2), (0.0, 0.1, 0.40)),
    ("coche_frontal", (1000, 700), 60, (0.0, -8.6, 1.15), (0.0, 0.0, 0.42)),
    ("coche_cabina", (1000, 700), 60, (2.5, -3.1, 1.95), (0.0, 0.1, 0.62)),
    ("coche_superior", (1000, 700), 50, (4.6, -3.6, 8.0), (0.0, 0.0, 0.2)),
):
    scene.render.resolution_x, scene.render.resolution_y = size
    camera.data.lens = lens
    aim(camera, location, target)
    scene.render.filepath = str(OUT / (name + ".jpg"))
    bpy.ops.render.render(write_still=True)
