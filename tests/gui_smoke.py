#!/usr/bin/env python3
"""Verify Blender starts with a real window/event loop (X11 or Xvfb)."""

import bpy

if bpy.app.background:
    raise RuntimeError("GUI smoke test must not use Blender background mode")
if bpy.context.window is None:
    raise RuntimeError("Blender GUI has no active window")

mesh = bpy.data.meshes.new("gui-smoke-mesh")
mesh.from_pydata(
    [(-1, -1, -1), (-1, -1, 1), (-1, 1, -1), (-1, 1, 1),
     (1, -1, -1), (1, -1, 1), (1, 1, -1), (1, 1, 1)],
    [],
    [(0, 2, 6, 4), (1, 5, 7, 3), (0, 1, 3, 2),
     (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6)],
)
obj = bpy.data.objects.new("gui-smoke-cube", mesh)
bpy.context.scene.collection.objects.link(obj)


def finish():
    if bpy.context.window is None or bpy.app.background:
        raise RuntimeError("GUI window/event loop disappeared during smoke test")
    print("BLENDER_GUI_SMOKE_OK", bpy.app.version_string, flush=True)
    bpy.ops.wm.quit_blender()
    return None


# A timer only runs after the GUI event loop is active; this catches accidental
# use of -b as well as failures to initialize a window under Xvfb.
bpy.app.timers.register(finish, first_interval=1.0)
