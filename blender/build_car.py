"""Construye el monoplaza ficticio del proyecto en una escena propia de Blender.

Medidas en metros, tomadas de un Fórmula 1 moderno: 5,5 m de largo, 2 m de ancho
y 3,6 m entre ejes. El morro apunta a -Y, que en glTF pasa a ser +Z, la cara que
el visor del móvil muestra por defecto.

Decisiones para móvil: sin texturas (solo colores PBR), pocos materiales, las
cuatro ruedas comparten malla y todo lo que no se mueve va en un solo objeto.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

SCENE = "F1_Monoplaza"
FRONT_AXLE, REAR_AXLE, WHEEL_R = -1.80, 1.80, 0.36

#           nombre       color lineal          metal rugosidad emisión
PALETTE = [
    ("Pintura",     (0.125, 0.030, 0.400), 0.45, 0.28, 0.0),
    ("Marfil",      (0.80, 0.74, 0.62),   0.10, 0.35, 0.0),
    ("Carbono",     (0.014, 0.015, 0.018), 0.00, 0.62, 0.0),
    ("Goma",        (0.012, 0.012, 0.013), 0.00, 0.85, 0.0),
    ("Metal",       (0.36, 0.37, 0.40),   0.95, 0.30, 0.0),
    ("Lima",        (0.52, 0.80, 0.02),   0.05, 0.36, 0.0),
    ("Interior",    (0.006, 0.006, 0.007), 0.00, 0.95, 0.0),
    ("Luz",         (0.90, 0.02, 0.01),   0.00, 0.40, 4.0),
]
PAINT, IVORY, CARBON, RUBBER, METAL, LIME, DARK, LIGHT = range(8)


# --- Utilidades -------------------------------------------------------------

def new_part():
    """Acumulador de geometría de varias piezas que acabarán en el mismo objeto.
    Es un diccionario y no una clase porque el modo seguro del servidor MCP de
    Blender rechaza las definiciones de clases."""
    return {"verts": [], "faces": [], "mats": []}


def add(part, verts, faces, mat):
    base = len(part["verts"])
    part["verts"] += [tuple(v) for v in verts]
    part["faces"] += [tuple(base + i for i in f) for f in faces]
    part["mats"] += list(mat) if isinstance(mat, list) else [mat] * len(faces)


def to_object(part, name, collection, materials, angle=32):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(part["verts"], [], part["faces"])
    for material in materials:
        mesh.materials.append(material)
    mesh.polygons.foreach_set("material_index", part["mats"])
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    smooth(mesh, angle)
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    return obj


def smooth(mesh, angle):
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.set_sharp_from_angle(angle=math.radians(angle))


def spline(keys, steps):
    """Catmull-Rom entre filas de números: curvas suaves con pocas claves."""
    out = []
    for i in range(len(keys) - 1):
        p0, p1 = keys[max(i - 1, 0)], keys[i]
        p2, p3 = keys[i + 1], keys[min(i + 2, len(keys) - 1)]
        for s in range(steps):
            t = s / steps
            out.append(tuple(
                0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                       + (3 * b - a - 3 * c + d) * t ** 3)
                for a, b, c, d in zip(p0, p1, p2, p3)))
    out.append(tuple(keys[-1]))
    return out


def ring(cx, y, zb, zt, hw, power, n):
    zc, hz = (zb + zt) / 2, (zt - zb) / 2
    pts = []
    for i in range(n):
        a = 2 * math.pi * (i + 0.5) / n
        c, s = math.cos(a), math.sin(a)
        pts.append((cx + hw * math.copysign(abs(c) ** (2 / power), c), y,
                    zc + hz * math.copysign(abs(s) ** (2 / power), s)))
    return pts


def paint_rule(rule, a, b):
    """Color de cada cara. En la carrocería `a` es la posición a lo largo del coche
    y `b` el ángulo de la sección (0,25 arriba, 0,75 abajo); en los elipsoides son
    latitud y longitud."""
    if rule == "monocasco":
        if b > 0.5:
            return CARBON
        return IVORY if a < -0.75 and abs(b - 0.25) < 0.075 else PAINT
    if rule == "capo":
        return IVORY if a < 0.62 and b < 0.5 else PAINT
    if rule == "ponton":
        if 0.52 < b < 0.98:
            return CARBON
        return IVORY if -0.02 < a < 0.10 else PAINT
    if rule == "espejo":
        return METAL if 0.08 < b < 0.42 and 0.2 < a < 0.8 else PAINT
    if rule == "casco":
        if 0.40 < a < 0.62 and 0.56 < b < 0.94:
            return DARK
        return IVORY if a < 0.24 or 0.62 <= a < 0.70 else LIME
    return PAINT


def loft(part, keys, n=28, steps=4, power=2.8, side=1, mat=PAINT, intake=None, paint=None):
    """Carrocería a partir de secciones (y, cx, medio ancho, z inferior, z superior)."""
    rows = spline(keys, steps)
    verts, faces, mats = [], [], []
    for y, cx, hw, zb, zt in rows:
        verts += ring(cx * side, y, zb, zt, hw, power, n)
    for r in range(len(rows) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
            mats.append(paint_rule(paint, rows[r][0], (i + 0.5) / n) if paint else mat)
    if intake:
        # Toma de aire: la boca se cierra hacia dentro para que se vea hueca.
        y, cx, hw, zb, zt = rows[0]
        lip, depth = intake
        zc, k = (zb + zt) / 2, 1 - lip
        base = len(verts)
        for yy, f in ((y, k), (y + depth, k * 0.9)):
            verts += ring(cx * side, yy, zc - (zc - zb) * f, zc + (zt - zc) * f, hw * f, power, n)
        for i in range(n):
            j = (i + 1) % n
            faces += [(i, j, base + j, base + i), (base + i, base + j, base + n + j, base + n + i)]
            mats += [CARBON, DARK]
        faces.append(tuple(range(base + n, base + 2 * n)))
        mats.append(DARK)
    else:
        faces.append(tuple(range(n)))
        mats.append(mats[0])
    last = (len(rows) - 1) * n
    faces.append(tuple(range(last, last + n)))
    mats.append(CARBON)
    add(part, verts, faces, mats)


def wing(part, stations, mat, thickness=0.09, camber=0.10, n=7, tip_mat=None):
    """Perfil alar entre estaciones (x, y, z, cuerda, ángulo). Curvado hacia abajo,
    porque en un coche las alas empujan contra el suelo."""
    section = []
    for i in range(n + 1):
        u = (1 - math.cos(math.pi * i / n)) / 2
        section.append((u, thickness * 1.6 * math.sqrt(max(u, 0)) * (1 - u) - camber * 4 * u * (1 - u)))
    for i in range(n - 1, 0, -1):
        u = (1 - math.cos(math.pi * i / n)) / 2
        section.append((u, -thickness * 0.5 * math.sqrt(u) * (1 - u) - camber * 4 * u * (1 - u)))
    m = len(section)
    verts, faces, mats = [], [], []
    for x, y, z, chord, angle in stations:
        c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        verts += [(x, y + chord * (u * c - w * s), z + chord * (u * s + w * c)) for u, w in section]
    for r in range(len(stations) - 1):
        tip = tip_mat is not None and abs(stations[r][0] + stations[r + 1][0]) / 2 > 0.62
        for i in range(m):
            j = (i + 1) % m
            faces.append((r * m + i, r * m + j, (r + 1) * m + j, (r + 1) * m + i))
            mats.append(tip_mat if tip else mat)
    last = (len(stations) - 1) * m
    faces += [tuple(range(m)), tuple(range(last, last + m))]
    mats += [mat, mat]
    add(part, verts, faces, mats)


def plate(part, outline, axis, at, thickness, mat):
    """Lámina plana: `outline` son pares de coordenadas en el plano perpendicular a `axis`."""
    n, verts = len(outline), []
    for offset in (-thickness / 2, thickness / 2):
        for a, b in outline:
            verts.append((at + offset, a, b) if axis == "x" else (a, b, at + offset))
    faces = [tuple(range(n)), tuple(range(n, 2 * n))]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    add(part, verts, faces, mat)


def rod(part, a, b, w, h, mat, n=8):
    """Brazo de sección ovalada entre dos puntos."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    side = d.cross(Vector((0, 0, 1)))
    side = side.normalized() if side.length > 1e-4 else Vector((1, 0, 0))
    up = side.cross(d)
    verts = []
    for p in (a, b):
        for i in range(n):
            t = 2 * math.pi * i / n
            verts.append(p + side * (w * math.cos(t)) + up * (h * math.sin(t)))
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    faces += [tuple(range(n)), tuple(range(n, 2 * n))]
    add(part, verts, faces, mat)


def tube(part, points, radius, mat, steps=5, n=10, flat=1.0):
    path = [Vector(p) for p in spline(points, steps)]
    verts, faces = [], []
    for i, p in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = d.cross(Vector((0, 0, 1)))
        side = side.normalized() if side.length > 1e-3 else Vector((1, 0, 0))
        up = side.cross(d)
        verts += [p + side * radius * math.cos(2 * math.pi * k / n)
                  + up * radius * flat * math.sin(2 * math.pi * k / n) for k in range(n)]
    for r in range(len(path) - 1):
        faces += [(r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i)
                  for i in range(n)]
    last = (len(path) - 1) * n
    faces += [tuple(range(n)), tuple(range(last, last + n))]
    add(part, verts, faces, mat)


def lathe(part, profile, mats, center=(0, 0, 0), n=44):
    """Revolución alrededor del eje X. `profile` son pares (x, radio) en bucle cerrado."""
    m, verts, faces, out = len(profile), [], [], []
    for i in range(n):
        a = 2 * math.pi * i / n
        verts += [(center[0] + x, center[1] + r * math.cos(a), center[2] + r * math.sin(a))
                  for x, r in profile]
    for i in range(n):
        for k in range(m):
            l, j = (k + 1) % m, (i + 1) % n
            faces.append((i * m + k, i * m + l, j * m + l, j * m + k))
            out.append(mats[k])
    add(part, verts, faces, out)


def ellipsoid(part, center, radii, mat, seg=20, rings=12, paint=None):
    verts, faces, mats = [], [], []
    for r in range(1, rings):
        phi = math.pi * r / rings
        for s in range(seg):
            t = 2 * math.pi * s / seg
            verts.append((center[0] + radii[0] * math.sin(phi) * math.cos(t),
                          center[1] + radii[1] * math.sin(phi) * math.sin(t),
                          center[2] + radii[2] * math.cos(phi)))
    top, bottom = len(verts), len(verts) + 1
    verts += [(center[0], center[1], center[2] + radii[2]), (center[0], center[1], center[2] - radii[2])]
    for r in range(rings - 2):
        for s in range(seg):
            t = (s + 1) % seg
            faces.append((r * seg + s, r * seg + t, (r + 1) * seg + t, (r + 1) * seg + s))
            mats.append(paint_rule(paint, (r + 1.5) / rings, (s + 0.5) / seg) if paint else mat)
    for s in range(seg):
        t = (s + 1) % seg
        faces += [(top, s, t), (bottom, (rings - 2) * seg + t, (rings - 2) * seg + s)]
        mats += [paint_rule(paint, v, (s + 0.5) / seg) if paint else mat
                 for v in (0.5 / rings, 1 - 0.5 / rings)]
    add(part, verts, faces, mats)


# --- Escena limpia y propia: no toca lo que haya en las demás ---------------

old = bpy.data.scenes.get(SCENE)
if old:
    for obj in list(old.collection.all_objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for child in list(old.collection.children):
        bpy.data.collections.remove(child)
    scene = old
else:
    scene = bpy.data.scenes.new(SCENE)
car = bpy.data.collections.new("Monoplaza")
scene.collection.children.link(car)
if bpy.context.window:
    bpy.context.window.scene = scene

materials = []
for name, color, metal, rough, glow in PALETTE:
    mat = bpy.data.materials.get("F1_" + name) or bpy.data.materials.new("F1_" + name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    # El visor no calcula oclusión: sin esto, el suelo de carbono refleja el cielo
    # en ángulo rasante y parece blanco.
    bsdf.inputs["Specular IOR Level"].default_value = 0.12 if rough > 0.6 else 0.5
    if glow:
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = glow
    mat.diffuse_color = (*color, 1)
    materials.append(mat)


# --- Monocasco y morro, con el habitáculo recortado -------------------------

tub_part = new_part()
loft(tub_part, [
    (-2.70, 0, 0.075, 0.105, 0.175),
    (-2.55, 0, 0.105, 0.115, 0.250),
    (-2.25, 0, 0.135, 0.155, 0.350),
    (-1.80, 0, 0.170, 0.190, 0.465),
    (-1.30, 0, 0.215, 0.165, 0.560),
    (-0.80, 0, 0.275, 0.090, 0.630),
    (-0.30, 0, 0.335, 0.070, 0.660),
    (0.25, 0, 0.340, 0.070, 0.660),
    (0.70, 0, 0.300, 0.070, 0.590),
    (1.30, 0, 0.220, 0.075, 0.470),
    (1.90, 0, 0.130, 0.120, 0.370),
    (2.30, 0, 0.085, 0.190, 0.330),
], n=32, paint="monocasco")
tub = to_object(tub_part, "tmp_tub", car, materials)

cut_part = new_part()
loft(cut_part, [
    (-0.52, 0, 0.10, 0.42, 0.95),
    (-0.40, 0, 0.19, 0.32, 0.95),
    (-0.10, 0, 0.235, 0.28, 0.95),
    (0.20, 0, 0.225, 0.28, 0.95),
    (0.33, 0, 0.17, 0.36, 0.95),
], n=24, steps=3, power=4.0, mat=DARK)
cut_part["mats"] = [DARK] * len(cut_part["mats"])
cutter = to_object(cut_part, "tmp_cutter", car, materials)
boolean = tub.modifiers.new("cockpit", "BOOLEAN")
boolean.object, boolean.operation, boolean.solver = cutter, "DIFFERENCE", "EXACT"
bpy.context.view_layer.update()
cut_mesh = bpy.data.meshes.new_from_object(tub.evaluated_get(bpy.context.evaluated_depsgraph_get()))

body = new_part()
add(body, [v.co for v in cut_mesh.vertices], [tuple(p.vertices) for p in cut_mesh.polygons],
         [p.material_index for p in cut_mesh.polygons])
for obj in (tub, cutter):
    bpy.data.objects.remove(obj, do_unlink=True)

# Reborde acolchado: sigue la boca del recorte apoyado en la superficie


def tub_top(x):
    return 0.365 + 0.295 * (1 - (abs(x) / 0.335) ** 2.8) ** (1 / 2.8)


rim = [(0, -0.525), (0.085, -0.515), (0.185, -0.40), (0.225, -0.24), (0.236, -0.08), (0.228, 0.18), (0.175, 0.32), (0, 0.335)]
rim += [(-x, y) for x, y in rim[-2:0:-1]] + [rim[0]]
tube(body, [(x, y, tub_top(x) + 0.004) for x, y in rim], 0.026, CARBON, steps=4, n=8)

# --- Capó motor, toma de aire y aleta ---------------------------------------

loft(body, [
    (0.31, 0, 0.115, 0.700, 0.955),
    (0.45, 0, 0.150, 0.560, 0.965),
    (0.80, 0, 0.190, 0.400, 0.915),
    (1.30, 0, 0.170, 0.300, 0.745),
    (1.80, 0, 0.115, 0.270, 0.540),
    (2.28, 0, 0.060, 0.270, 0.390),
], n=24, power=2.3, intake=(0.16, 0.16),
    paint="capo")
fin = [(0.78, 0.86), (0.95, 0.925), (1.35, 0.90), (1.85, 0.80), (2.12, 0.74), (2.10, 0.45), (1.70, 0.52), (1.25, 0.70)]
plate(body, fin, "x", 0, 0.014, IVORY)
rod(body, (0, 0.50, 0.95), (0, 0.50, 1.01), 0.05, 0.012, CARBON)       # cámara superior
rod(body, (-0.10, 0.50, 1.01), (0.10, 0.50, 1.01), 0.035, 0.016, LIME)

# --- Pontones, suelo y difusor ----------------------------------------------

for side in (1, -1):
    loft(body, [
        (-0.42, 0.555, 0.185, 0.330, 0.590),
        (-0.15, 0.565, 0.230, 0.235, 0.615),
        (0.30, 0.545, 0.250, 0.130, 0.590),
        (0.80, 0.470, 0.225, 0.075, 0.500),
        (1.25, 0.340, 0.160, 0.070, 0.385),
        (1.70, 0.220, 0.085, 0.075, 0.280),
    ], n=26, power=3.2, side=side, intake=(0.13, 0.20),
        paint="ponton")
    # Aletas verticales de entrada al túnel del suelo
    for k, (x, y0) in enumerate([(0.42, -1.02), (0.52, -0.96), (0.62, -0.88)]):
        plate(body, [(y0, 0.05), (y0 + 0.02, 0.24 - 0.02 * k), (y0 + 0.30, 0.22 - 0.03 * k), (y0 + 0.42, 0.05)],
              "x", x * side, 0.010, CARBON)
    # Borde exterior del suelo
    plate(body, [(-0.45, 0.05), (-0.42, 0.115), (0.95, 0.105), (1.18, 0.05)], "x", 0.775 * side, 0.010, CARBON)
    # Retrovisores
    rod(body, (0.31 * side, -0.52, 0.60), (0.50 * side, -0.56, 0.70), 0.016, 0.006, CARBON)
    ellipsoid(body, (0.535 * side, -0.56, 0.715), (0.085, 0.035, 0.036), PAINT, seg=12, rings=8,
              paint="espejo")

floor = [(0.30, -1.02), (0.66, -0.86), (0.78, -0.45), (0.78, 1.18), (0.56, 1.42), (0.54, 1.95)]
plate(body, floor + [(-x, y) for x, y in reversed(floor)], "z", 0.055, 0.022, CARBON)
rod(body, (0, -0.95, 0.040), (0, 1.9, 0.040), 0.14, 0.010, DARK)       # plancha central

ramp = spline([(1.90, 0.055), (2.10, 0.085), (2.32, 0.185), (2.48, 0.300)], 3)
verts = [(x, y, z + t) for t in (0, 0.014) for y, z in ramp for x in (-0.52, 0.52)]
m, faces = len(ramp) * 2, []
for r in range(len(ramp) - 1):
    a = r * 2
    faces += [(a, a + 1, a + 3, a + 2), (m + a, m + a + 1, m + a + 3, m + a + 2),
              (a, a + 2, m + a + 2, m + a), (a + 1, a + 3, m + a + 3, m + a + 1)]
faces += [(0, 1, m + 1, m), (m - 2, m - 1, 2 * m - 1, 2 * m - 2)]
add(body, verts, faces, CARBON)
for x in (-0.52, -0.31, -0.13, 0.13, 0.31, 0.52):
    plate(body, [(1.93, 0.045)] + [(y, z) for y, z in ramp[2:]] + [(2.47, 0.07), (2.2, 0.045)], "x", x, 0.010, CARBON)

# --- Alerón delantero -------------------------------------------------------

xs = (-0.95, -0.80, -0.62, -0.40, -0.20, -0.07, 0.07, 0.20, 0.40, 0.62, 0.80, 0.95)


def rise(x):
    return 0.045 * max(0, (abs(x) - 0.45) / 0.5) ** 2


def sweep(x):
    return 0.10 * abs(x)


wing(body, [(x, -2.76 + sweep(x), 0.095 + rise(x), 0.25, 3) for x in xs], CARBON)
for k, (dy, dz, chord, angle, mat) in enumerate([
        (0.205, 0.035, 0.135, 15, PAINT), (0.310, 0.078, 0.120, 24, PAINT), (0.395, 0.130, 0.105, 33, IVORY)]):
    for side in (1, -1):
        span = [0.11 + 0.012 * k, 0.24, 0.42, 0.62, 0.80, 0.95]
        wing(body, [(x * side, -2.76 + sweep(x) + dy, 0.095 + rise(x) + dz * (0.55 + 0.45 * min(1, x / 0.6)),
                     chord, angle) for x in span], mat, n=6, tip_mat=LIME if k == 2 else None)
for side in (1, -1):
    plate(body, [(-2.69, 0.055), (-2.68, 0.150), (-2.50, 0.265), (-2.27, 0.320), (-2.21, 0.290), (-2.20, 0.055)],
          "x", 0.955 * side, 0.012, PAINT)
    rod(body, (0.955 * side, -2.62, 0.056), (0.955 * side, -2.20, 0.056), 0.035, 0.006, CARBON)

# --- Alerón trasero ---------------------------------------------------------

rx = (-0.49, -0.30, 0.0, 0.30, 0.49)
wing(body, [(x, 2.26, 0.765 - 0.02 * (1 - (x / 0.49) ** 2), 0.27, 10) for x in rx], CARBON, camber=0.13)
wing(body, [(x, 2.50, 0.850, 0.150, 34) for x in rx], PAINT, camber=0.10)
for z, y, chord in ((0.375, 2.30, 0.17), (0.425, 2.42, 0.13)):
    wing(body, [(x, y, z + 0.03 * (abs(x) / 0.45) ** 2, chord, 18) for x in (-0.47, -0.24, 0, 0.24, 0.47)], CARBON, n=6)
for side in (1, -1):
    plate(body, [(2.24, 0.36), (2.20, 0.55), (2.18, 0.80), (2.22, 0.925), (2.34, 0.955), (2.68, 0.955),
                 (2.70, 0.90), (2.66, 0.62), (2.56, 0.36)], "x", 0.497 * side, 0.014, PAINT)
    plate(body, [(2.20, 0.80), (2.22, 0.925), (2.34, 0.956), (2.68, 0.956), (2.70, 0.90), (2.69, 0.80)],
          "x", 0.497 * side, 0.018, IVORY)
for x in (-0.045, 0.045):
    tube(body, [(x, 2.16, 0.33), (x, 2.13, 0.60), (x, 2.17, 0.82), (x, 2.29, 0.845), (x, 2.36, 0.775)],
         0.011, CARBON, steps=4, n=8, flat=2.0)
rod(body, (0, 2.36, 0.80), (0, 2.56, 0.885), 0.020, 0.022, CARBON)     # actuador DRS
rod(body, (0, 2.20, 0.30), (0, 2.56, 0.29), 0.055, 0.060, CARBON)      # estructura de impacto
rod(body, (0, 2.555, 0.29), (0, 2.580, 0.29), 0.034, 0.045, LIGHT)     # luz de lluvia
rod(body, (0, 2.10, 0.42), (0, 2.42, 0.45), 0.045, 0.045, METAL, n=12) # escape
rod(body, (0, 2.421, 0.45), (0, 2.424, 0.45), 0.037, 0.037, DARK, n=12)

# --- Suspensión -------------------------------------------------------------


def mirrored(point, side):
    return (point[0] * side, point[1], point[2])


for side in (1, -1):
    hub_f, hub_r = 0.72, 0.64
    for a, b in [((0.17, -2.06, 0.40), (hub_f, -1.84, 0.50)), ((0.21, -1.50, 0.45), (hub_f, -1.76, 0.50)),
                 ((0.15, -2.02, 0.23), (hub_f, -1.84, 0.23)), ((0.20, -1.42, 0.21), (hub_f, -1.76, 0.23)),
                 ((0.20, -1.72, 0.42), (hub_f, -1.80, 0.27)), ((0.15, -2.10, 0.33), (hub_f, -1.94, 0.37))]:
        rod(body, mirrored(a, side), mirrored(b, side), 0.024, 0.009, CARBON)
    for a, b in [((0.15, 1.45, 0.40), (hub_r, 1.74, 0.49)), ((0.10, 2.05, 0.38), (hub_r, 1.86, 0.49)),
                 ((0.18, 1.42, 0.20), (hub_r, 1.74, 0.22)), ((0.10, 2.08, 0.21), (hub_r, 1.86, 0.22)),
                 ((0.16, 1.62, 0.36), (hub_r, 1.80, 0.26))]:
        rod(body, mirrored(a, side), mirrored(b, side), 0.024, 0.009, CARBON)
    rod(body, mirrored((0.10, 1.80, 0.36), side), mirrored((hub_r, 1.80, 0.36), side), 0.026, 0.026, METAL)
    # Tambores de freno: no giran con la rueda
    for x0, x1, y in ((0.70, 0.86, FRONT_AXLE), (0.61, 0.82, REAR_AXLE)):
        rod(body, mirrored((x0, y, WHEEL_R), side), mirrored((x1, y, WHEEL_R), side), 0.205, 0.205, CARBON, n=24)
    # Deflector sobre la rueda delantera
    arc = [(FRONT_AXLE + 0.405 * math.cos(t), WHEEL_R + 0.405 * math.sin(t))
           for t in [math.radians(28 + 9 * i) for i in range(10)]]
    inner = [(FRONT_AXLE + 0.385 * math.cos(t), WHEEL_R + 0.385 * math.sin(t))
             for t in [math.radians(28 + 9 * i) for i in range(10)]]
    plate(body, arc + inner[::-1], "x", 0.735 * side, 0.09, CARBON)
    rod(body, mirrored((0.715, FRONT_AXLE, 0.42), side), mirrored((0.715, FRONT_AXLE + 0.10, 0.75), side), 0.02, 0.008, CARBON)

# --- Halo -------------------------------------------------------------------

tube(body, [(0.262, 0.42, 0.565), (0.272, 0.34, 0.690), (0.268, 0.20, 0.800), (0.245, 0.00, 0.858), (0.170, -0.24, 0.874),
            (0.0, -0.345, 0.876), (-0.170, -0.24, 0.874), (-0.245, 0.00, 0.858), (-0.268, 0.20, 0.800),
            (-0.272, 0.34, 0.690), (-0.262, 0.42, 0.565)], 0.026, CARBON, steps=4, n=10)
tube(body, [(0, -0.335, 0.872), (0, -0.45, 0.800), (0, -0.62, 0.625)], 0.019, CARBON, steps=4, n=10, flat=1.6)

# --- Piloto y volante -------------------------------------------------------

driver = new_part()
ellipsoid(driver, (0, 0.10, 0.745), (0.118, 0.142, 0.128), LIME, seg=24, rings=14,
          paint="casco")
ellipsoid(driver, (0, 0.12, 0.50), (0.205, 0.14, 0.17), IVORY, seg=16, rings=10)
for side in (1, -1):
    tube(driver, [(0.17 * side, 0.08, 0.55), (0.20 * side, -0.10, 0.50), (0.115 * side, -0.265, 0.56)],
         0.040, IVORY, steps=3, n=8)
    ellipsoid(driver, (0.110 * side, -0.285, 0.568), (0.032, 0.036, 0.040), LIME, seg=10, rings=6)
rod(driver, (-0.115, -0.31, 0.570), (0.115, -0.31, 0.570), 0.014, 0.046, CARBON)
rod(driver, (-0.05, -0.292, 0.585), (0.05, -0.292, 0.585), 0.006, 0.020, LIME)
rod(driver, (0, 0.27, 0.62), (0, 0.27, 0.80), 0.10, 0.045, DARK)        # reposacabezas

# --- Ruedas: una malla compartida por eje -----------------------------------


def wheel_mesh(name, width):
    part, h = new_part(), width / 2
    # Neumático, con la banda de color del compuesto en el flanco exterior
    lathe(part, [(-h + 0.012, 0.236), (-h, 0.262), (-h + 0.004, 0.318), (-h + 0.030, 0.350), (-h + 0.065, 0.360),
                 (h - 0.065, 0.360), (h - 0.030, 0.350), (h - 0.006, 0.322), (h, 0.300), (h, 0.280),
                 (h - 0.004, 0.262), (h - 0.012, 0.236)],
          [RUBBER] * 7 + [RUBBER, LIME, RUBBER, RUBBER, RUBBER], n=48)
    # Llanta y tapa
    lathe(part, [(-h + 0.02, 0.222), (-h + 0.02, 0.238), (h - 0.010, 0.238), (h - 0.004, 0.228), (h - 0.022, 0.214),
                 (h - 0.050, 0.205), (h - 0.064, 0.060), (h - 0.080, 0.060), (h - 0.080, 0.205)],
          [METAL, METAL, METAL, METAL, CARBON, DARK, CARBON, DARK, DARK], n=48)
    for i in range(10):
        a = 2 * math.pi * i / 10
        b = a + 0.20                    # radios curvados en el sentido de giro
        p = [(r * math.cos(t), r * math.sin(t))
             for t, r in ((a - 0.20, 0.052), (a + 0.20, 0.052), (b + 0.075, 0.216), (b - 0.075, 0.216))]
        front = [h - 0.030, h - 0.030, h - 0.020, h - 0.020]
        verts = [(x, *q) for x, q in zip(front, p)] + [(h - 0.066, *q) for q in p]
        add(part, verts, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], METAL)
    rod(part, (h - 0.075, 0, 0), (h - 0.018, 0, 0), 0.062, 0.062, METAL, n=20)
    rod(part, (h - 0.020, 0, 0), (h - 0.002, 0, 0), 0.030, 0.030, LIME, n=6)
    temp = to_object(part, name, car, materials, angle=35)
    mesh = temp.data
    bpy.data.objects.remove(temp, do_unlink=True)
    return mesh


front, rear = wheel_mesh("Rueda_Delantera", 0.29), wheel_mesh("Rueda_Trasera", 0.385)
wheels = []
for label, mesh, x, y in (("DI", front, 0.85, FRONT_AXLE), ("DD", front, -0.85, FRONT_AXLE),
                          ("TI", rear, 0.80, REAR_AXLE), ("TD", rear, -0.80, REAR_AXLE)):
    wheel = bpy.data.objects.new("Rueda_" + label, mesh)
    wheel.matrix_world = Matrix.Translation((x, y, WHEEL_R)) @ Matrix.Rotation(math.pi if x < 0 else 0, 4, "Z")
    car.objects.link(wheel)
    wheels.append(wheel)

body_obj = to_object(body, "Carroceria", car, materials)
driver_obj = to_object(driver, "Piloto", car, materials, angle=60)

# --- Dorsal -----------------------------------------------------------------

for side in (1, -1):
    curve = bpy.data.curves.new("Dorsal", "FONT")
    curve.body, curve.size, curve.align_x, curve.align_y = "07", 0.20, "CENTER", "CENTER"
    curve.resolution_u, curve.offset = 3, 0.007
    text = bpy.data.objects.new("tmp_text", curve)
    car.objects.link(text)
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(text.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(text, do_unlink=True)
    mesh.materials.clear()
    mesh.materials.append(materials[CARBON])
    number = bpy.data.objects.new("Dorsal_" + ("I" if side > 0 else "D"), mesh)
    number.matrix_world = (Matrix.Translation((0.0085 * side, 1.62, 0.735))
                           @ Matrix.Rotation(math.pi / 2 * side, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X"))
    car.objects.link(number)

# Un nodo raíz para girar o mover el coche completo desde la app
root = bpy.data.objects.new("Monoplaza", None)
car.objects.link(root)
for obj in list(car.objects):
    if obj is not root:
        obj.parent = root

tris = 0
for obj in car.objects:
    if obj.type == "MESH":
        obj.data.calc_loop_triangles()
        tris += len(obj.data.loop_triangles)
        print(obj.name, len(obj.data.loop_triangles))
print("TRIANGULOS", tris)
