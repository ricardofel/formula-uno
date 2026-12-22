"""Exporta lo que usa la app: el modelo `.glb` y la imagen fija de respaldo.

    blender --background --python blender/build_car.py --python blender/export_car.py

El `.glb` va sin compresión Draco ni Meshopt a propósito: el visor descargaría sus
decodificadores de Internet y el modelo no se vería en modo avión.
"""
import math
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parent.parent
MODELS = ROOT / "mobile" / "assets" / "models"
IMAGES = ROOT / "mobile" / "assets" / "images"
MODELS.mkdir(parents=True, exist_ok=True)
IMAGES.mkdir(parents=True, exist_ok=True)

scene = bpy.data.scenes["F1_Monoplaza"]
bpy.context.window.scene = scene
for other in [s for s in bpy.data.scenes if s is not scene]:
    bpy.data.scenes.remove(other)

bpy.ops.object.select_all(action="DESELECT")
for obj in bpy.data.collections["Monoplaza"].objects:
    obj.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=str(MODELS / "car.glb"), export_format="GLB", use_selection=True,
    export_yup=True, export_apply=True, export_animations=False,
    export_texcoords=False, export_draco_mesh_compression_enable=False)

# --- Imagen fija --------------------------------------------------------------


def aim(obj, location, target):
    obj.location = location
    obj.rotation_euler = (Vector(target) - Vector(location)).to_track_quat("-Z", "Y").to_euler()


studio = bpy.data.collections.new("Estudio")
scene.collection.children.link(studio)
for name, location, size, energy in (("Principal", (3.5, -4.5, 4.5), 3.0, 650),
                                     ("Relleno", (-5.0, -1.5, 2.5), 3.0, 260),
                                     ("Contra", (-1.5, 5.5, 3.5), 2.5, 480)):
    light = bpy.data.lights.new(name, "AREA")
    light.size, light.energy = size, energy
    obj = bpy.data.objects.new(name, light)
    aim(obj, location, (0, 0, 0.3))
    studio.objects.link(obj)

world = bpy.data.worlds.new("F1_Mundo")
world.use_nodes = True
background = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
background.inputs["Color"].default_value = (0.55, 0.62, 0.72, 1)
background.inputs["Strength"].default_value = 0.6
scene.world = world

camera = bpy.data.objects.new("Camara", bpy.data.cameras.new("Camara"))
camera.data.lens = 50
aim(camera, (4.9, -7.0, 2.4), (0.05, -0.05, 0.36))
studio.objects.link(camera)
scene.camera = camera

scene.render.engine = "BLENDER_EEVEE"
scene.render.film_transparent = True
scene.render.resolution_x, scene.render.resolution_y = 1000, 560
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = str(IMAGES / "car_fallback.png")
bpy.ops.render.render(write_still=True)

bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "blender" / "monoplaza.blend"), compress=True)
