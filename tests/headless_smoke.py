#!/usr/bin/env python3
"""Small real Blender + CPU Cycles render check used by setup.sh."""

import os
import tempfile

import bpy

scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 1
scene.render.resolution_x = 32
scene.render.resolution_y = 32
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"

fd, output_path = tempfile.mkstemp(prefix="blender-headless-smoke-", suffix=".png")
os.close(fd)
try:
    scene.render.filepath = output_path
    bpy.ops.render.render(write_still=True)
    size = os.path.getsize(output_path)
    if size <= 0:
        raise RuntimeError("Cycles render output is empty")
    print("BLENDER_SMOKE_OK", bpy.app.version_string)
    print("BLENDER_CYCLES_RENDER_OK", size)
finally:
    try:
        os.unlink(output_path)
    except FileNotFoundError:
        pass
