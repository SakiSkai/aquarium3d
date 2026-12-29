"""Export the dedicated Proto A Blender scene to its Godot GLB asset."""
from pathlib import Path
import bpy

HERE = Path(__file__).resolve().parent
GLB_PATH = HERE.parent / "aquarium_iwagumi_proto_a.glb"
scene = bpy.data.scenes.get("Iwagumi Proto A")
if scene is None:
    raise RuntimeError("Iwagumi Proto A scene is missing")
if bpy.context.window is not None:
    bpy.context.window.scene = scene

for obj in scene.objects:
    obj.select_set(False)
for obj in scene.objects:
    obj.select_set(True)
if scene.objects:
    bpy.context.view_layer.objects.active = next(iter(scene.objects))

allowed = {p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties}
kwargs = {"filepath": str(GLB_PATH), "export_format": "GLB", "use_selection": True}
kwargs = {key: value for key, value in kwargs.items() if key in allowed}
bpy.ops.export_scene.gltf(**kwargs)
rocks = [obj for obj in scene.objects if obj.name.startswith("SM_Rock_")]
carpet = bpy.data.objects.get("SM_Carpet_Dense")
print("Exported rocks:", [(obj.name, len(obj.data.vertices), sum(len(p.vertices) - 2 for p in obj.data.polygons)) for obj in rocks])
print("Exported carpet:", len(carpet.data.vertices) if carpet else 0, "vertices")
print("GLB bytes:", GLB_PATH.stat().st_size)
print("IWAGUMI GLB EXPORT COMPLETE")
