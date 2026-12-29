"""Run in a fresh Blender factory session. Create the 60 cm scope calibration panel."""
from pathlib import Path
import bpy, sys, json
assert bpy.app.background and not bpy.data.filepath
out=Path(sys.argv[-1]).resolve()
obj=next(o for o in bpy.context.scene.objects if o.type=='MESH')
assert len(obj.data.vertices)==8
obj.name='SW_Calibration'
obj.data.name='SM_Calibration'
for v in obj.data.vertices:
    v.co.x*=0.30
    v.co.y*=0.09
    v.co.z=(v.co.z+1)*0.30
obj.data.update()
mat=bpy.data.materials.new('M_Calibration_Saffron')
bsdf=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
bsdf.inputs['Base Color'].default_value=(0.92,0.32,0.04,1)
bsdf.inputs['Roughness'].default_value=.65
mat.diffuse_color=(0.92,0.32,0.04,1)
obj.data.materials.clear();obj.data.materials.append(mat)
bpy.context.view_layer.update()
print('CALIBRATION',obj.name,tuple(obj.dimensions),len(obj.data.polygons))
paths=Path.home()/'.config/opencode/skills'
for d in ['blender-game-optimization','blender-asset-qa','blender-export-pipelines']:
    sys.path.insert(0,str(paths/d/'scripts'))
import mesh_stats,qa_check,review_shots,export_asset
names=[obj.name]
stats=mesh_stats.run(objects=names,budget='pc');qa=qa_check.run(objects=names,profile='game')
print('STATS',stats);print('QUALITY',qa)
assert qa['pass'] and not qa['warnings']
for mode in ['random','wire']:
    review_shots.run(objects=names,out=str(out/(mode+'.png')),mode=mode,res=180)
result=export_asset.run(preset='godot',objects=names,out=str(out/'probe'/'calibration.glb'),no_anim=True)
print('GLBRESULT',result)
assert result['ok']