"""Blender: retain bind geometry and separate the original packed textures for atlas preparation."""
import bpy, sys, os
from pathlib import Path
args=sys.argv[sys.argv.index('--')+1:]; directory=Path(args[0]); kind=args[1]
folder=directory/'maps';folder.mkdir(exist_ok=True,parents=True)
assert bpy.app.background
for im in list(bpy.data.images):
    if im.packed_file:
        (folder/Path(im.name).name).write_bytes(im.packed_file.data)
        bpy.data.images.remove(im, do_unlink=True)
for ob in bpy.context.scene.objects:
    if ob.type=='ARMATURE':ob.data.pose_position='REST'
bpy.context.view_layer.update()
bpy.data.libraries.write(str(directory/(kind+'-geometry.blend')),{bpy.context.scene},compress=True)
