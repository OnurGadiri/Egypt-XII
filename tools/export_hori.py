"""Run in Blender with Hori.blend open to export the playable character."""
import json
from pathlib import Path
import struct
import sys

import bpy


def write_material_tints(file):
    # MixRGB factors sometimes get dropped by Blender's glTF exporter.
    # Repack only the JSON chunk, preserving the embedded images and buffers.
    data = file.read_bytes()
    old_length = struct.unpack_from("<I", data, 12)[0]
    model = json.loads(data[20:20 + old_length])
    for mat in model["materials"]:
        name = mat["name"]
        original = bpy.data.materials.get(name)
        if original is None:
            continue
        pbr = mat["pbrMetallicRoughness"]
        if "baseColorTexture" in pbr:
            pbr["baseColorFactor"] = [min(1., max(0., x)) for x in original.diffuse_color]
        if name in {"Brows", "Lash line", "Sable", "Sun tips", "Deep umber"}:
            mat["doubleSided"] = True

    names = {clip["name"] for clip in model["animations"]}
    missing = {"Idle", "Walk", "Run", "Handle"} - names
    if missing:
        raise ValueError(f"Missing gameplay clips: {missing}")
    content = json.dumps(model, separators=(",", ":")).encode()
    content += b" " * (-len(content) % 4)
    size = len(data) - old_length + len(content)
    header = data[:8] + struct.pack("<II", size, len(content)) + data[16:20]
    file.write_bytes(header + content + data[20 + old_length:])


def export(destination):
    target = destination.with_suffix(".pending.glb")
    bpy.context.scene.frame_set(1)
    result = bpy.ops.export_scene.gltf(
        filepath=str(target), export_format="GLB", export_animations=True,
        export_animation_mode="ACTIONS", export_force_sampling=True,
        export_apply=True, export_def_bones=True, export_materials="EXPORT",
        export_vertex_color="ACTIVE", export_texcoords=True, export_normals=True,
        export_tangents=False, export_yup=True, export_frame_range=False,
        export_skins=True, export_influence_nb=4,
    )
    if "FINISHED" not in result:
        raise RuntimeError("Blender did not complete the export")
    write_material_tints(target)
    target.replace(destination)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    root = Path(__file__).resolve().parents[1]
    export(Path(args[0]) if args else root / "game" / "hero" / "Hori.glb")
