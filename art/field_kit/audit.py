"""Quality and export pass on an adapted Blender master; run from a background process."""
import bpy,json,sys,os
from pathlib import Path
HERE=Path(__file__).resolve().parent;ROOT=HERE.parents[1];KIT=ROOT/'game/models/kit';QA=ROOT/'qa/kit'
name=Path(bpy.data.filepath).stem
assert bpy.app.background and name in ['Operator','Ballista']
for tool in ['blender-asset-qa','blender-game-optimization','blender-character-rigging']:
    sys.path.insert(0,str(Path.home()/'.config/opencode/skills'/tool/'scripts'))
import qa_check,rig_check,mesh_stats,review_shots
obs=[name];human=name=='Operator';args=sys.argv[sys.argv.index('--')+1:]
if 'shots' in args:
    # Acute imported triangles need a constant width overlay; even offset makes
    # unbounded mitres. The solid check uses the untouched master geometry.
    review_shots.run(objects=obs,mode='random',res=380,out=str(QA/(name+'-random.png')),views=['front','right','back','three_quarter'])
    ob=bpy.data.objects[name]; overlay=ob.copy();overlay.data=ob.data.copy();bpy.context.scene.collection.objects.link(overlay)
    try:
        wf=overlay.modifiers.new('Edge preview','WIREFRAME');wf.use_even_offset=False
        wf.thickness=.00075 if human else .0004
        black=bpy.data.materials.new('EdgeInk');black.diffuse_color=(.001,.001,.001,1.)
        overlay.data.materials.clear();overlay.data.materials.append(black)
        review_shots.run(objects=obs+[overlay.name],mode='material',res=380,out=str(QA/(name+'-wire.png')),views=['front','right','back','three_quarter'])
    finally:
        bpy.data.objects.remove(overlay,do_unlink=True)
if 'qa' in args:
    report={'stats':mesh_stats.run(objects=obs,budget='pc')}
    if human:report['rig']=rig_check.run(armature='FieldRig',meshes=obs);print('RIG',str(report['rig'])[:500])
    report['review']=qa_check.run(objects=obs,profile='game',eps=.00002,tol=.004)
    print('REVIEW',name,str(report['review']['errors'])[:1600],str(report['review']['warnings'])[:400])
    (QA/(name+'.json')).write_text(json.dumps(report,indent=2)+'\n')
if 'export' in args:
    report=json.loads((QA/(name+'.json')).read_text());assert report['review']['pass']
    if human:assert not report['rig']['errors']
    # Godot supplies atlas inputs to the material, so avoid duplicating every image in the GLB.
    obj=bpy.data.objects[name];obj.select_set(True)
    if human:bpy.data.objects['FieldRig'].select_set(True)
    target=KIT/(name+'.glb')
    result=bpy.ops.export_scene.gltf(filepath=str(target),export_format='GLB',use_selection=True,
        export_materials='PLACEHOLDER',export_yup=True,export_animations=False,export_skins=True,
        export_texcoords=True,export_normals=True,export_tangents=True,export_influence_nb=4,export_all_influences=False)
    assert 'FINISHED' in result and target.stat().st_size>100000
    print('SAVED',target,target.stat().st_size)
