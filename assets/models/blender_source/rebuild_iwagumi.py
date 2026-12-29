"""Rebuild the Proto A Iwagumi rocks and planted carpet in its source scene.

Run with Blender 5.3:
  blender --background --factory-startup aquarium_iwagumi_proto_a.blend \
    --python-exit-code 1 --python rebuild_iwagumi.py

The live Blender scene is never opened or replaced; this script edits only the
dedicated aquarium_iwagumi_proto_a.blend and writes the generated PBR maps.
"""
from pathlib import Path
import math
import random

import bpy
import bmesh
import numpy as np
from mathutils import Vector

HERE = Path(__file__).resolve().parent
BLEND_PATH = HERE / "aquarium_iwagumi_proto_a.blend"
TEXTURE_DIR = HERE.parent.parent / "textures"
SCENE_NAME = "Iwagumi Proto A"
FLOOR_Z = 0.048

scene = bpy.data.scenes.get(SCENE_NAME)
if scene is None:
    raise RuntimeError(f"Missing source scene: {SCENE_NAME}")
geometry = bpy.data.collections.get("COL_Aquascape") or scene.collection


def build_stone_maps():
    """Make seamless 2K slate strata maps with no pebble-derived imagery."""
    size = 2048
    u = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)[None, :]
    v = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)[:, None]
    def value_noise(frequency, seed):
        rng = np.random.default_rng(seed)
        grid = rng.random((frequency, frequency), dtype=np.float32)
        px = u * frequency
        py = v * frequency
        ix = np.floor(px).astype(np.int32)
        iy = np.floor(py).astype(np.int32)
        fx = px - ix
        fy = py - iy
        fx = fx * fx * (3.0 - 2.0 * fx)
        fy = fy * fy * (3.0 - 2.0 * fy)
        a = grid[iy % frequency, ix % frequency]
        b = grid[iy % frequency, (ix + 1) % frequency]
        c = grid[(iy + 1) % frequency, ix % frequency]
        d = grid[(iy + 1) % frequency, (ix + 1) % frequency]
        return (a * (1.0 - fx) + b * fx) * (1.0 - fy) + (c * (1.0 - fx) + d * fx) * fy

    bend = 0.11 * np.sin(2.0 * math.pi * (1.5 * u + 0.18 * np.sin(2.0 * math.pi * 1.25 * v)))
    layer_phase = 2.0 * math.pi * (7.0 * v + bend + 0.025 * np.sin(2.0 * math.pi * 3.0 * u))
    strata = np.sin(layer_phase)
    low = value_noise(4, 117) - 0.5
    medium = value_noise(17, 218) - 0.5
    grain = value_noise(73, 319) - 0.5
    micro = value_noise(241, 420) - 0.5
    clouds = 0.56 * low + 0.27 * medium + 0.12 * grain + 0.05 * micro
    fine = np.sin(2.0 * math.pi * (121.0 * u + 79.0 * v + 0.12 * medium))
    pits = np.sin(2.0 * math.pi * (47.0 * u - 83.0 * v)) * np.sin(2.0 * math.pi * (31.0 * u + 61.0 * v))
    # Keep the normal height map fully mottled; directional strata stay in
    # the albedo only so they cannot become bright, repeated specular bands.
    height = (0.50 + 0.19 * low + 0.085 * medium + 0.040 * grain + 0.015 * fine).astype(np.float32)

    # Cool charcoal slate with restrained bedding and mottled fractured faces.
    value = np.clip(0.195 + 0.085 * low + 0.045 * medium + 0.022 * grain + 0.008 * fine + 0.006 * pits, 0.11, 0.36)
    pale = np.clip((medium * 0.50 + grain * 0.22 + low * 0.22 - 0.08) * 0.12, 0.0, 0.035)
    rgb = np.stack((value * 0.94 + pale * 0.90,
                    value * 0.98 + pale * 0.98,
                    value * 1.05 + pale * 1.06), axis=-1)
    base = np.concatenate((np.clip(rgb, 0.0, 1.0), np.ones((size, size, 1), dtype=np.float32)), axis=-1)

    dv, du = np.gradient(height)
    nx = np.clip(-du * 1.8, -0.75, 0.75)
    ny = np.clip(-dv * 1.8, -0.75, 0.75)
    nz = np.ones_like(height)
    norm = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal_rgb = np.stack((0.5 + 0.5 * nx / norm, 0.5 + 0.5 * ny / norm, 0.5 + 0.5 * nz / norm), axis=-1)
    normal = np.concatenate((normal_rgb.astype(np.float32), np.ones((size, size, 1), dtype=np.float32)), axis=-1)
    rough = np.clip(0.82 + 0.08 * clouds + 0.025 * fine, 0.68, 0.96)
    rough_rgba = np.stack((rough, rough, rough, np.ones_like(rough)), axis=-1).astype(np.float32)

    TEXTURE_DIR.mkdir(parents=True, exist_ok=True)
    outputs = (
        ("iwagumi_strata_basecolor_2k.png", base, "sRGB"),
        ("iwagumi_strata_normal_2k.png", normal, "Non-Color"),
        ("iwagumi_strata_roughness_2k.png", rough_rgba, "Non-Color"),
    )
    images = {}
    for filename, pixels, color_space in outputs:
        path = TEXTURE_DIR / filename
        # Replace the datablock instead of reusing it: Blender can keep an old
        # packed image payload after the visible pixels and PNG on disk change.
        image = bpy.data.images.get(path.name)
        if image is not None:
            for material in bpy.data.materials:
                if material.node_tree is None:
                    continue
                for node in material.node_tree.nodes:
                    if node.type == "TEX_IMAGE" and node.image == image:
                        node.image = None
            bpy.data.images.remove(image, do_unlink=True)
        image = bpy.data.images.new(path.name, width=size, height=size, alpha=True, float_buffer=False)
        image.colorspace_settings.name = color_space
        image.pixels.foreach_set(np.ascontiguousarray(pixels, dtype=np.float32).ravel())
        image.filepath_raw = str(path)
        image.file_format = "PNG"
        image.save()
        image.pack()
        images[filename] = image
    print("Wrote custom 2K slate maps: base color, tangent normal, roughness")
    return images


def make_stone_material(images):
    mat = bpy.data.materials.get("MAT_Iwagumi_Stone")
    if mat is None:
        mat = bpy.data.materials.new("MAT_Iwagumi_Stone")
    mat.use_nodes = True
    mat.diffuse_color = (0.27, 0.30, 0.33, 1.0)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.inputs["Metallic"].default_value = 0.0
    shader.inputs["Roughness"].default_value = 0.82
    specular = shader.inputs.get("Specular IOR Level")
    if specular is not None:
        specular.default_value = 0.26
    color_tex = nodes.new("ShaderNodeTexImage")
    color_tex.image = images["iwagumi_strata_basecolor_2k.png"]
    color_tex.label = "Procedural slate strata, 2K"
    rough_tex = nodes.new("ShaderNodeTexImage")
    rough_tex.image = images["iwagumi_strata_roughness_2k.png"]
    rough_tex.image.colorspace_settings.name = "Non-Color"
    normal_tex = nodes.new("ShaderNodeTexImage")
    normal_tex.image = images["iwagumi_strata_normal_2k.png"]
    normal_tex.image.colorspace_settings.name = "Non-Color"
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.inputs["Strength"].default_value = 0.30
    links.new(color_tex.outputs["Color"], shader.inputs["Base Color"])
    links.new(rough_tex.outputs["Color"], shader.inputs["Roughness"])
    links.new(normal_tex.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    links.new(shader.outputs["BSDF"], output.inputs["Surface"])
    mat.use_backface_culling = False
    return mat


def radius_profile(t, profile):
    for i in range(len(profile) - 1):
        t0, r0 = profile[i]
        t1, r1 = profile[i + 1]
        if t <= t1:
            f = (t - t0) / max(t1 - t0, 1e-6)
            p0 = profile[max(i - 1, 0)][1]
            p1 = r0
            p2 = r1
            p3 = profile[min(i + 2, len(profile) - 1)][1]
            value = 0.5 * ((2.0 * p1) + (-p0 + p2) * f
                           + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f * f
                           + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * f * f * f)
            return max(0.03, value)
    return profile[-1][1]


def build_rock(obj, center_x, center_y, width, depth, height, yaw, seed, profile, peak_shift):
    """Create a dense, angular outcrop with a broken, non-repeating silhouette."""
    rng = random.Random(seed)
    phase = rng.uniform(-math.pi, math.pi)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=6, radius=1.0)
    for vert in bm.verts:
        unit = vert.co.normalized()
        t = (unit.z + 1.0) * 0.5
        angle = math.atan2(unit.y, unit.x)
        lobes = (0.16 * math.sin(3.0 * angle + phase) + 0.105 * math.sin(5.0 * angle - phase * 0.7)
                 + 0.065 * math.sin(7.0 * angle + phase * 1.4 + t * 7.0)
                 + 0.035 * math.sin(13.0 * angle - t * 11.0 + phase))
        chipped_noise = rng.uniform(-0.018, 0.018)
        sphere_profile = math.sqrt(max(1.0 - unit.z * unit.z, 0.0))
        designed_profile = radius_profile(t, profile)
        radial = (0.34 * sphere_profile + 0.66 * designed_profile) * (1.0 + lobes + chipped_noise)
        cx = peak_shift[0] * t + 0.018 * width * math.sin(5.0 * t + phase)
        cy = peak_shift[1] * t + 0.018 * depth * math.sin(4.0 * t - phase)
        x = cx + unit.x * width * 0.5 * radial
        y = cy + unit.y * depth * 0.5 * (radial * (1.0 + 0.035 * math.sin(2.0 * angle + phase)))
        # A broad buried foot and a slightly leaning crown make a natural
        # outcrop silhouette without stacked horizontal contour rings.
        z = -0.004 + height * (t ** 1.18) + height * (0.035 * math.sin(3.0 * angle + phase)
              + 0.022 * math.sin(4.0 * angle - phase * 0.8) + chipped_noise * 0.2) * math.sin(math.pi * t)
        vert.co = (x, y, z)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(obj.name + "_HighPolyMesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    uv = mesh.uv_layers.new(name="UVMap")
    # Spherical UVs with seam correction keep the custom maps continuous.
    for poly in mesh.polygons:
        coords = []
        for loop_index in poly.loop_indices:
            co = mesh.vertices[mesh.loops[loop_index].vertex_index].co
            coords.append([((math.atan2(co.y, co.x) / math.tau) + 0.5) % 1.0,
                           (co.z + 0.004) / height])
        if max(coord[0] for coord in coords) - min(coord[0] for coord in coords) > 0.5:
            for coord in coords:
                if coord[0] < 0.5:
                    coord[0] += 1.0
        for loop_index, coord in zip(poly.loop_indices, coords):
            uv.data[loop_index].uv = coord
        poly.use_smooth = False
    old_mesh = obj.data
    obj.data = mesh
    if old_mesh and old_mesh.users == 0:
        bpy.data.meshes.remove(old_mesh)
    obj.location = (center_x, center_y, FLOOR_Z)
    obj.rotation_euler = (0.0, 0.0, yaw)
    obj.scale = (1.0, 1.0, 1.0)
    obj.data.materials.clear()
    obj.data.materials.append(stone_mat)
    obj["iwagumi_high_poly"] = True
    obj["buried_base_m"] = 0.004
    print(f"Built {obj.name}: {len(mesh.vertices):,} vertices, {sum(len(p.vertices)-2 for p in mesh.polygons):,} triangles")


def build_grass_materials():
    colors = (
        (0.018, 0.25, 0.022, 1.0),
        (0.024, 0.34, 0.025, 1.0),
        (0.043, 0.43, 0.029, 1.0),
        (0.010, 0.18, 0.016, 1.0),
        (0.055, 0.39, 0.035, 1.0),
    )
    materials = []
    for i, color in enumerate(colors):
        mat = bpy.data.materials.get(f"MAT_Carpet_Green_{i}") or bpy.data.materials.new(f"MAT_Carpet_Green_{i}")
        mat.use_nodes = True
        mat.diffuse_color = color
        bsdf = next(node for node in mat.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Roughness"].default_value = 0.88
        bsdf.inputs["Metallic"].default_value = 0.0
        bsdf.inputs["Subsurface Weight"].default_value = 0.035
        mat.use_backface_culling = False
        materials.append(mat)
    return materials


def build_carpet(rocks, materials):
    rng = random.Random(731946)
    # A jittered near-3 mm root grid makes the green read as a continuous mat.
    step = 0.0030
    verts = []
    faces = []
    material_ids = []
    footprints = []
    for rock, width, depth in rocks:
        # Exclude the full buried rock foot plus a few millimetres so foliage
        # meets the silhouette without growing through the stone mesh.
        footprints.append((rock.location.x, rock.location.y, width * 0.45 + 0.003, depth * 0.45 + 0.003, rock.rotation_euler.z))
    nx = int(1.184 / step)
    ny = int(0.434 / step)
    root_count = 0
    for ix in range(nx):
        for iy in range(ny):
            x = 0.008 + ix * step + rng.uniform(-step * 0.46, step * 0.46)
            y = 0.008 + iy * step + rng.uniform(-step * 0.46, step * 0.46)
            if x > 1.192 or y > 0.442:
                continue
            blocked = False
            for fx, fy, rx, ry, yaw in footprints:
                dx, dy = x - fx, y - fy
                co, si = math.cos(yaw), math.sin(yaw)
                lx, ly = co * dx + si * dy, -si * dx + co * dy
                if (lx / rx) ** 2 + (ly / ry) ** 2 < 1.0:
                    blocked = True
                    break
            if blocked:
                continue
            root_count += 1
            cluster_angle = rng.random() * math.tau
            # Three curved, fine leaves per root cluster. Their sub-centimeter
            # height keeps the planting low like the supplied aquascape photo.
            for blade in range(3):
                angle = cluster_angle + blade * math.tau / 3.0 + rng.uniform(-0.45, 0.45)
                length = rng.uniform(0.0045, 0.0090)
                width = rng.uniform(0.00055, 0.00115)
                lean = rng.uniform(0.12, 0.38) * length
                side_x, side_y = -math.sin(angle), math.cos(angle)
                start = len(verts)
                for t, taper in ((0.0, 0.68), (0.32, 0.54), (0.68, 0.31), (1.0, 0.06)):
                    cx = x + math.cos(angle) * lean * t
                    cy = y + math.sin(angle) * lean * t
                    z = 0.0495 + length * t
                    half = width * taper * 0.5
                    verts.append((min(max(cx + side_x * half, 0.0085), 1.1915),
                                  min(max(cy + side_y * half, 0.0085), 0.4415), z))
                    verts.append((min(max(cx - side_x * half, 0.0085), 1.1915),
                                  min(max(cy - side_y * half, 0.0085), 0.4415), z))
                for section in range(3):
                    a = start + section * 2
                    faces.append((a, a + 1, a + 3, a + 2))
                    material_ids.append(rng.randrange(len(materials)))
    mesh = bpy.data.meshes.new("SM_Carpet_Dense_Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.clear()
    for mat in materials:
        mesh.materials.append(mat)
    mesh.update()
    for poly, material_id in zip(mesh.polygons, material_ids):
        poly.material_index = material_id
    carpet = bpy.data.objects.get("SM_Carpet_Dense")
    if carpet is None:
        carpet = bpy.data.objects.new("SM_Carpet_Dense", mesh)
        geometry.objects.link(carpet)
    else:
        old_mesh = carpet.data
        carpet.data = mesh
        if old_mesh and old_mesh.users == 0:
            bpy.data.meshes.remove(old_mesh)
    carpet.location = (0.0, 0.0, 0.0)
    carpet.rotation_euler = (0.0, 0.0, 0.0)
    carpet.scale = (1.0, 1.0, 1.0)
    carpet["grass_root_clusters"] = root_count
    carpet["grass_height_m"] = "0.0045-0.0090"
    carpet["rock_clearance_m"] = 0.003
    print(f"Built carpet: {root_count:,} root clusters, {len(material_ids) // 3:,} leaves, {len(material_ids):,} quads, {len(mesh.vertices):,} vertices")


images = build_stone_maps()
stone_mat = make_stone_material(images)
rock_specs = (
    # One tall, broken focal outcrop on the left; two smaller supporting stones.
    ("SM_Rock_Oyaishi", 0.485, 0.235, 0.260, 0.184, 0.218, -0.22, 415,
     ((0.0, 0.66), (0.08, 0.92), (0.18, 1.00), (0.28, 0.90), (0.38, 0.98),
      (0.48, 0.82), (0.59, 0.88), (0.70, 0.76), (0.80, 0.69), (0.89, 0.53),
       (0.96, 0.32), (1.0, 0.08)), (-0.035, 0.015)),
    ("SM_Rock_Fukuishi", 0.290, 0.320, 0.142, 0.112, 0.087, 0.34, 927,
     ((0.0, 0.69), (0.12, 0.94), (0.28, 1.00), (0.48, 0.79), (0.68, 0.65), (0.85, 0.45), (1.0, 0.08)), (-0.005, 0.002)),
    ("SM_Rock_Soeishi", 0.835, 0.165, 0.150, 0.118, 0.099, -0.38, 163,
     ((0.0, 0.66), (0.10, 0.91), (0.25, 1.00), (0.42, 0.84), (0.60, 0.73), (0.78, 0.58), (0.91, 0.38), (1.0, 0.08)), (0.004, -0.003)),
)
rocks = []
for spec in rock_specs:
    name, cx, cy, width, depth, height, yaw, seed, profile, peak_shift = spec
    obj = bpy.data.objects.get(name)
    if obj is None:
        obj = bpy.data.objects.new(name, bpy.data.meshes.new(name + "_Mesh"))
        geometry.objects.link(obj)
    build_rock(obj, cx, cy, width, depth, height, yaw, seed, profile, peak_shift)
    rocks.append((obj, width, depth))

# Remove both former plant representations so they cannot z-fight the rebuilt carpet.
for name in ("SM_Carpet_MonteCarlo", "SM_Carpet_Dense"):
    obj = bpy.data.objects.get(name)
    if obj is not None and name == "SM_Carpet_Dense":
        # The dense object is replaced below; only the previous mesh data is discarded.
        pass
    elif obj is not None:
        old_mesh = obj.data if obj.type == "MESH" else None
        bpy.data.objects.remove(obj, do_unlink=True)
        if old_mesh and old_mesh.users == 0:
            bpy.data.meshes.remove(old_mesh)

grass_materials = build_grass_materials()
build_carpet(rocks, grass_materials)

# Keep the prior Proto A lamp anchors and tank geometry exactly where they are.
bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
print("IWAGUMI SOURCE REBUILD COMPLETE")
