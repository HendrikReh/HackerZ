"""Exports every .blend in this folder for the game. Only reads the .blend files.

    Blender -b --factory-startup -P blender/export_models.py [-- name ...]
"""
import sys
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "Sources/HackerZ/Resources/Models"


def main():
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    OUT.mkdir(parents=True, exist_ok=True)
    for source in sorted(HERE.glob("*.blend")):
        if wanted and source.stem not in wanted:
            continue
        bpy.ops.wm.open_mainfile(filepath=str(source))
        target = OUT / f"{source.stem}.usdz"
        result = bpy.ops.wm.usd_export(
            filepath=str(target), convert_orientation=True, export_global_forward_selection="NEGATIVE_Z",
            export_global_up_selection="Y", export_materials=False, export_animation=False,
            triangulate_meshes=True, root_prim_path="/root")
        if result != {"FINISHED"} or not target.exists():
            sys.exit(f"FAILED {source.name}")
        print(f"EXPORTED {target.name} {target.stat().st_size // 1024} KB")


main()
