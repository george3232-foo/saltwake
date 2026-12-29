"""Make the Saltwake bind skeleton and the level rifle. Run on an extracted geometry library only."""
from pathlib import Path
from collections import defaultdict
import bpy, sys, json, math, bmesh
import numpy as np
from mathutils import Matrix,Vector
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
KIT=ROOT/'game/models/kit'
QA=ROOT/'qa/kit';QA.mkdir(exist_ok=True,parents=True)
source=Path(bpy.data.filepath);kind=source.name.split('-')[0]
assert bpy.app.background and source.name==kind+'-geometry.blend'
layout=json.loads((source.parent/'layout.json').read_text())
human=kind=='soldier'
name='Operator' if human else 'Ballista'
sc=bpy.context.scene
fingers=('Thumb','Index','Mid','Ring','Pinky')
# Rest data in the imported glTF local system, facing +Z; the game looks down -Z.
if human:
    convert=Matrix(((-1.,0.,0.),(0.,0.,1.),(0.,1.,0.))).to_4x4()
    src=next(o for o in sc.objects if o.type=='ARMATURE');src.data.pose_position='REST'
else:
    # Level the scope along +X, remap its rear lens centre to (-.160, 0, .102).
    a=.16230
    convert=Matrix(((-math.cos(a),0.,math.sin(a)),(0.,-1.,0.),(math.sin(a),0.,math.cos(a)))).to_4x4()
    convert.translation=Vector((-.16,0,.102))-convert.to_3x3()@Vector((.34157827,.00382457,.22312180))
bpy.context.view_layer.update()
short=lambda s:s.removeprefix('CC_Base_').rsplit('_',1)[0]

def bones():
    at={short(b.name):convert@src.matrix_world@b.head_local for b in src.data.bones}
    specs={}
    def bone(n,h,t,par):specs[n]=tuple((Vector(h),Vector(t),par))
    bone('Root',(0,0,0),(0,0,.17),None)
    bone('Pelvis',at['Hip'],at['Waist'],'Root')
    bone('Chest',at['Waist'],at['NeckTwist01'],'Pelvis')
    bone('Head',at['NeckTwist01'],(0,.02,1.78),'Chest')
    for s in 'LR':
        p=lambda k:at[s+'_'+k]
        bone('Thigh'+s,p('ThighTwist01'),p('CalfTwist01'),'Pelvis')
        bone('Shin'+s,p('CalfTwist01'),p('Foot'),'Thigh'+s)
        bone('Boot'+s,p('Foot'),p('ToeBase'),'Shin'+s)
        bone('Arm'+s,p('UpperarmTwist01'),p('ForearmTwist01'),'Chest')
        bone('Fore'+s,p('ForearmTwist01'),p('ForearmTwist02'),'Arm'+s)
        bone('Twist'+s,p('ForearmTwist02'),p('Hand'),'Fore'+s)
        bone('Hand'+s,p('Hand'),p('Mid1'),'Twist'+s)
        for f in fingers:
            for j in range(1,4):
                h=p(f+str(j));t=p(f+str(j+1)) if j<3 else h+(h-p(f+'2'))*.8
                bone(f+str(j)+s,h,t,('Hand' if j==1 else f+str(j-1))+s)
    return specs

def joint(n):
    k=short(n)
    if k.startswith(('L_','R_')):
        s,k=k[0],k[2:]
        if k[:-1] in fingers:return k+s
        for prefix,role in [('Thigh','Thigh'),('Calf','Shin'),('Knee','Shin'),('Upperarm','Arm'),('Elbow','Fore'),('ForearmTwist02','Twist'),('Forearm','Fore'),('Hand','Hand'),('Foot','Boot')]:
            if k.startswith(prefix):return role+s
        if 'Toe' in k:return 'Boot'+s
    if k.startswith(('Head','NeckTwist02')) or k=='Eye':return 'Head'
    if k.startswith(('Hip','Pelvis','Pouch','Waist')):return 'Pelvis'
    return 'Chest'

def get_weights(v,groups):
    vals=defaultdict(float)
    for g in v.groups:
        if g.weight>.0001:vals[groups[g.group]]+=g.weight
    best=sorted(vals.items(),key=lambda kv:-kv[1])[:4];tot=sum(w for k,w in best)
    assert tot>0
    return [(k,w/tot) for k,w in best]

spec=bones() if human else {}
vertices=[];faces=[];uvs=[];normals=[];weights=[];areas=[]
for o in list(sc.objects):
    if o.type!='MESH' or not o.material_slots:continue
    mat=o.material_slots[0].name;u,v,k=layout[mat]
    me=o.data;m=convert@o.matrix_world;nm=m.to_3x3().inverted().transposed();assert m.to_3x3().determinant()>0
    # Weld exporter splits within each part, retaining author normals and per-corner UVs.
    keyed={};index=[];groups=[joint(g.name) for g in o.vertex_groups]
    for raw in me.vertices:
        pos=m@raw.co; key=tuple(round(p,7) for p in pos)
        if key not in keyed:
            keyed[key]=len(vertices);vertices.append(pos)
            if human:weights.append(get_weights(raw,groups))
        index.append(keyed[key])
    uv=me.uv_layers[0].data; cn=me.corner_normals
    seen=set()
    for poly in me.polygons:
        inds=tuple(index[i] for i in poly.vertices);key=tuple(sorted(inds))
        if len(set(inds))<3 or key in seen:continue
        a,b,c=[vertices[j] for j in inds]
        if (b-a).cross(c-a).length<2.1e-10 or min((a-b).length,(a-c).length,(b-c).length)<1.1e-7:continue
        seen.add(key);faces.append(inds);areas.append(mat)
        tex=[np.asarray(uv[j].uv[:])*k+(u,v) for j in poly.loop_indices]
        ab,ac=tex[1]-tex[0],tex[2]-tex[0]
        if abs(ab[0]*ac[1]-ab[1]*ac[0])<1.e-11:
            tex[1]=tex[0]+[.00004,0];tex[2]=tex[0]+[0,.00004]
        uvs.extend(tex)
        normals.extend([(nm@cn[j].vector).normalized() for j in poly.loop_indices])
# A library copy only, opened with --background and --disable-autoexec.
for o in list(sc.objects):bpy.data.objects.remove(o,do_unlink=True)
mesh=bpy.data.meshes.new(name+'Surface');mesh.from_pydata(vertices,[],faces);mesh.update()
mesh.polygons.foreach_set('use_smooth',np.ones(len(faces),dtype=bool));tex=mesh.uv_layers.new(name='Atlas')
tex.data.foreach_set('uv',np.array(uvs,dtype='f').ravel());mesh.normals_split_custom_set(normals)
obj=bpy.data.objects.new(name,mesh);sc.collection.objects.link(obj)
if human:
    data=bpy.data.armatures.new('FieldRig');rig=bpy.data.objects.new('FieldRig',data);sc.collection.objects.link(rig)
    bpy.context.view_layer.objects.active=rig;rig.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    for n,(h,t,parent) in spec.items():
        b=data.edit_bones.new(n);b.head=h;b.tail=t;b.use_deform=n!='Root'
        if parent:b.parent=data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT');rig.select_set(False)
    obj.parent=rig;modifier=obj.modifiers.new('FieldSkin','ARMATURE');modifier.object=rig
    vg={n:obj.vertex_groups.new(name=n) for n in spec if n!='Root'}
    for i,pairs in enumerate(weights):
        for j,w in pairs:vg[j].add([i],w,'REPLACE')
# Remove orphan vertices, correct any inverted closed islands and preserve authored hard edges.
bm=bmesh.new();bm.from_mesh(mesh)
bmesh.ops.delete(bm,geom=[a for a in bm.verts if not a.link_faces],context='VERTS')
# Unweld coincident boundaries between independent sheets. Keep authored hard
# normals and UVs on each loop. Resolve near-parallel overlaps at fasteners.
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
from mathutils.geometry import intersect_point_tri_2d
bm.normal_update()
for edge in list(bm.edges):
    if not edge.is_valid:continue
    if len(edge.link_faces)>2 or len(edge.link_faces)==2 and not edge.is_contiguous:
        # Distinct winding at a seam: keep both original sides of the shell.
        bmesh.ops.split_edges(bm,edges=[edge]+[j for p in edge.verts for j in p.link_edges if j.is_boundary])
bad={e.link_faces[-1] for e in bm.edges if len(e.link_faces)==2 and not e.is_contiguous}
if bad:bmesh.ops.split_edges(bm,edges=list({ed for f in bad for ed in f.edges}))
for face in list(bm.faces):
    if face.calc_area()<1.2e-10:bmesh.ops.delete(bm,geom=[face],context='FACES')
for iteration in range(4):
    bm.normal_update();bm.faces.index_update();bm.faces.ensure_lookup_table()
    tree=BVHTree.FromBMesh(bm);changed=set()
    for face in bm.faces:
        center=face.calc_center_median();n=face.normal
        if face in changed:continue
        for sample in [center]+[center.lerp(v.co,.6) for v in face.verts]:
            for loc,normal,ix,dist in tree.find_nearest_range(sample,.000021):
                other=bm.faces[ix]
                if other==face or set(other.verts).intersection(face.verts) or n.dot(normal)<.999:continue
                # Only separate pairs whose projections overlap in both dimensions.
                a,b,c=[v.co for v in other.verts];proj=sample-normal*(sample-a).dot(normal)
                if any((v-u).cross(proj-u).dot(normal)<-1e-10 for u,v in [(a,b),(b,c),(c,a)]):continue
                if other not in changed:changed.add(min([face,other],key=lambda f:f.calc_area()))
    print('separate',len(changed))
    if not changed:break
    for v in {v for f in changed for v in f.verts}:
        v.co-=v.normal*(.000066*(1+iteration))
bm.to_mesh(mesh);bm.free();mesh.update()
material=bpy.data.materials.new('M_'+name)
if not material.node_tree:material.use_nodes=True
nt=material.node_tree;bsdf=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED')
for i,role in enumerate(('base','normal','orm')):
    img=bpy.data.images.load(str(KIT/(kind+'_'+role+('.jpg' if i==0 else '.png'))))
    if i:img.colorspace_settings.name='Non-Color'
    t=nt.nodes.new('ShaderNodeTexImage');t.image=img;t.location=(-800,430-400*i)
    if i==0:nt.links.new(t.outputs[0],bsdf.inputs['Base Color'])
    if i==1:
        n=nt.nodes.new('ShaderNodeNormalMap');n.location=(-420,-40)
        nt.links.new(t.outputs[0],n.inputs['Color']);nt.links.new(n.outputs[0],bsdf.inputs['Normal'])
    if i==2:
        n=nt.nodes.new('ShaderNodeSeparateColor');n.location=(-420,-390)
        nt.links.new(t.outputs[0],n.inputs[0]);nt.links.new(n.outputs[1],bsdf.inputs['Roughness']);nt.links.new(n.outputs[2],bsdf.inputs['Metallic'])
mesh.materials.append(material)
obj.select_set(True);bpy.context.view_layer.objects.active=obj;bpy.context.view_layer.update()
print('FIT',name,len(mesh.vertices),len(mesh.polygons),obj.dimensions[:],len(spec))
# Do not carry the glTF source animation or importer helpers into the master.
for act in list(bpy.data.actions):bpy.data.actions.remove(act,do_unlink=True)
for coll in [bpy.data.materials,bpy.data.meshes,bpy.data.armatures]:
    for el in list(coll):
        if not el.users:coll.remove(el)
bpy.context.preferences.filepaths.save_version=0
for image in bpy.data.images:
    if image.filepath:image.filepath='//../../game/models/kit/'+Path(image.filepath).name
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/(name+'.blend')),relative_remap=False,compress=True)
