#!/usr/bin/env python3
"""Optional check for Blender 5.x video output settings and bundled FFmpeg."""

import glob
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
scene.frame_start = 1
scene.frame_end = 2
scene.render.fps = 12

with tempfile.TemporaryDirectory(prefix="blender-video-smoke-") as temp_dir:
    scene.render.filepath = os.path.join(temp_dir, "animation")
    image_settings = scene.render.image_settings
    image_settings.media_type = "VIDEO"
    image_settings.file_format = "FFMPEG"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"

    bpy.ops.render.render(animation=True)
    movies = glob.glob(os.path.join(temp_dir, "*.mp4"))
    if not movies or os.path.getsize(movies[0]) <= 0:
        raise RuntimeError("FFmpeg smoke test did not create a nonempty MP4")
    print("BLENDER_FFMPEG_SMOKE_OK", os.path.getsize(movies[0]))
