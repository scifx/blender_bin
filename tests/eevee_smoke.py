#!/usr/bin/env python3
"""Small software-GL EEVEE render check (requires Mesa EGL/llvmpipe)."""

import os
import tempfile

import bpy

scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.eevee.taa_render_samples = 1
scene.render.resolution_x = 64
scene.render.resolution_y = 64
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"

# A camera, one light, and a cube ensure this exercises the real renderer.
bpy.ops.mesh.primitive_cube_add()
cube = bpy.context.object
cube.name = "eevee-smoke-cube"
cam_data = bpy.data.cameras.new("eevee-smoke-camera")
camera = bpy.data.objects.new("eevee-smoke-camera", cam_data)
scene.collection.objects.link(camera)
camera.location = (4, -4, 3)
camera.rotation_euler = (0.9, 0, 0.8)
scene.camera = camera
light_data = bpy.data.lights.new("eevee-smoke-light", type="AREA")
light = bpy.data.objects.new("eevee-smoke-light", light_data)
scene.collection.objects.link(light)
light.location = (3, -3, 4)

with tempfile.TemporaryDirectory(prefix="blender-eevee-smoke-") as temp_dir:
    output = os.path.join(temp_dir, "eevee.png")
    scene.render.filepath = output
    bpy.ops.render.render(write_still=True)
    if not os.path.isfile(output) or os.path.getsize(output) <= 0:
        raise RuntimeError("EEVEE smoke test did not create a nonempty PNG")
    print("BLENDER_EEVEE_SMOKE_OK", os.path.getsize(output), flush=True)
