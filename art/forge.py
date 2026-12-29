"""Blender modelling master. Run: blender -b --factory-startup -P art/forge.py
Coordinates are written in Godot metres; conversion happens in finish().
The hard points remain separate so the runtime can solve gait, doors and suspension.
"""
from pathlib import Path
import bpy, math, sys, random, json, bmesh, os
from mathutils import Vector, Euler, Matrix
from math import sin,cos,pi,tau,sqrt
base=Path(__file__).resolve().parent.parent
assert bpy.app.background and not bpy.data.filepath, 'factory batch only'
art=base/'art';game=base/'game/models';qa=base/'qa'
for d in ['blender-asset-qa','blender-game-optimization','blender-export-pipelines']:
    sys.path.insert(0,str(Path.home()/'.config/opencode/skills'/d/'scripts'))
import qa_check,mesh_stats,review_shots,export_asset
rng=random.Random(617);r=rng.uniform
for o in list(bpy.context.scene.objects):bpy.data.objects.remove(o,do_unlink=True)
mat=bpy.data.materials.new('Dust_coated')
bs=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED');bs.inputs['Roughness'].default_value=.75
col=mat.node_tree.nodes.new('ShaderNodeVertexColor');col.layer_name='Finish';mat.node_tree.links.new(col.outputs[0],bs.inputs[0])
kit={};meta={}
V=Vector
black='201f1d';grey='3e3f39';canvas='726850';khaki='918162';tan='ab9870';fabric='5a5947';boot='514132';leather='624c34';amber='bd5927';brass='ac8750';steel='54544e';olive='454837';shade='332f24';dull='262d2e';paint='987354';ivory='d6c19a';rim='484644'

def color(c):return tuple((int(c[i:i+2],16)/255)**2.2 for i in (0,2,4))

def start(n,p=(0,0,0)):
    global name,origin,verts,faces,cols,sm
    name=n;origin=V(p);verts=[];faces=[];cols=[];sm=[]

def section(rings,c,smooth=True,dirt=0):
    n=len(rings[0]);k=len(rings);a=len(verts);rgb=color(c)
    for row in rings:
        for vec in row:
            verts.append(tuple(vec));f=1+r(-dirt,dirt) if dirt else 1
            cols.extend([min(1,x*f) for x in rgb]+[1])
    for j in range(k-1):
        for i in range(n):
            h=a+n*j+i;l=a+n*j+(i+1)%n
            faces.append((h,l,l+n,h+n));sm.append(smooth)
    for end,b in enumerate((a,a+(k-1)*n)):
        for i in range(1,n-1):
            tri=(b,b+i,b+i+1);faces.append(tri if end else tri[::-1]);sm.append(False)

def box(p,size,c,be=.0,rot=None):
    # Micro-bevel around the vertical edges. Optional rotation around local centre.
    x,y,z=[v*.5 for v in size];be=min(x*.92,z*.92,y*.86,be);a=V(p);m=Euler(rot).to_matrix() if rot else Matrix.Identity(3);rows=[]
    for yp,trim in ([(-y,be*.53),(-y+be,0),(y-be,0),(y,be*.53)] if be else [(-y,0),(y,0)]):
        X=x-trim;Z=z-trim;t=be-trim
        ring=[(-X,-Z),(X,-Z),(X,Z),(-X,Z)] if not be else [(-X+t,-Z),(X-t,-Z),(X,-Z+t),(X,Z-t),(X-t,Z),(-X+t,Z),(-X,Z-t),(-X,-Z+t)]
        rows.append([a+m@V((xx,yp,zz)) for xx,zz in ring])
    section(rows,c,False)

def tube(a,b,rad,c,n=9,tip=None):
    a=V(a);b=V(b);ax=(b-a).normalized();q=ax.orthogonal().normalized();s=ax.cross(q)
    section([[o+rr*(cos(i*tau/n)*q+sin(i*tau/n)*s) for i in range(n)] for o,rr in [(a,rad),(b,rad if tip is None else tip)]],c)

def line(pts,w,c,n=7):
    for a,b in zip(pts,pts[1:]):tube(a,b,w,c,n)

def loft(rows,c,n=16,wr=0,power=1.):
    rings=[]
    def sp(t):return math.copysign(abs(t)**power,t)
    for j,(x,y,z,w,d) in enumerate(rows):
        row=[]
        for i in range(n):
            a=i*tau/n;f=1+wr*(.58*sin(a*4+2*j)+.38*cos(a*7-j*.45)+r(-.32,.32))
            row.append((x+f*w*sp(cos(a)),y+wr*.067*sin(a*3+j),z+f*d*sp(sin(a))))
        rings.append(row)
    section(rings,c,True,min(.28,wr*2))

def oval(p,sz,c,n=14,k=8,power=1.,wr=0):
    x,y,z=p;w,h,d=sz
    def sp(t):return math.copysign(abs(t)**power,t)
    loft([(x,y+h*sp(sin(a)),z,w*sp(cos(a)),d*sp(cos(a))) for a in [-1.49+i*2.98/(k-1) for i in range(k)]],c,n,wr,power)

def finish():
    me=bpy.data.meshes.new('SM_'+name);me.from_pydata([(x,-z,y) for x,y,z in verts],[],faces);me.update()
    assert not me.validate(verbose=False),name
    bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free()
    me.polygons.foreach_set('use_smooth',sm);me.materials.append(mat)
    colorattr=me.color_attributes.new('Finish',type='FLOAT_COLOR',domain='POINT');colorattr.data.foreach_set('color',cols)
    ob=bpy.data.objects.new(name,me);bpy.context.scene.collection.objects.link(ob);x,y,z=origin;ob.location=(x,-z,y);kit[name]=ob
    # The material is mapped in local position space by the engine. No sampled UV layer.
    return ob

def belt(y,rx,rz,h,c):loft([(0,y-h/2,0,rx,rz),(0,y+h/2,0,rx,rz)],c,24,0,.76)
def pouch(x,y,z,w,h,d,c):
    oval((x,y,z),(w*.50,h*.5,d*.50),c,12,7,.38,.032)
    box((x,y+h*.18,z+d*.43),(w*.96,h*.42,d*.23),canvas,.009)
    box((x,y,z+d*.53),(.016,h*.57,.012),shade,.002);box((x,y-.01,z+d*.60),(.024,.021,.008),steel,.002)

def scout():
    start('Jacket',(0,.94,0))
    loft([(0,y,z,w,d) for y,z,w,d in [(-.115,.014,.14,.114),(-.06,0,.198,.155),(.02,.002,.21,.144),(.06,0,.184,.137),(.113,.01,.196,.138),(.147,0,.177,.129),(.205,-.014,.194,.137),(.298,-.019,.203,.145),(.377,-.02,.218,.15),(.455,-.028,.236,.123),(.498,-.034,.206,.124),(.55,-.04,.115,.099)]],fabric,24,.048,.84)
    belt(.057,.207,.158,.075,shade);belt(.06,.212,.162,.040,leather)
    # Back panel, flap, roll, shoulder padding and utility loops.
    oval((0,.315,.144),(.18,.207,.102),olive,20,10,.5,.045)
    oval((0,.321,.208),(.147,.17,.068),canvas,20,9,.43,.054)
    pouch(.0,.259,.255,.247,.181,.074,'786b4c')
    for s in (-1,1):
        line([(s*.154,.106,.06),(s*.186,.355,.084),(s*.159,.486,.039),(s*.14,.507,-.072),(s*.136,.42,-.154),(s*.138,.18,-.138)],.032,olive)
        tube((s*.158,.422,-.137),(s*.152,.316,-.152),.019,khaki)
        pouch(s*.176,.31,.181,.081,.214,.115,'605741');pouch(s*.161,.03,.116,.104,.16,.09,leather)
        for j in range(3):box((s*.065,.23+j*.037,.302),(.101,.018,.006),fabric,.002)
        for j in range(3):pouch(s*(.036+j*.057),.16,-.139+j*.009,.052,.158,.06,olive)
        box((s*.092,.349,.269),(.026,.24,.014),shade,.003)
        for yy in (.29,.394):box((s*.092,yy,.284),(.035,.02,.014),black,.003)
    tube((-.166,.474,.209),(.166,.474,.209),.060,khaki,18)
    for i in (-.107,.107):tube((i-.017,.474,.209),(i+.017,.474,.209),.063,shade,16)
    tube((.166,.474,.209),(.171,.474,.209),.038,canvas,16)
    pouch(.0,.052,.163,.207,.133,.11,canvas)
    # Frayed mark and two brass snap fasteners.
    box((0,.38,.283),(.105,.044,.009),shade,.003)
    for i in (-1,0,1):box((i*.021,.38,.29),(.010,.031,.006),amber,.001,(0,0,-.24))
    line([(-.172,.34,.175),(-.19,.645,.211),(-.248,.946,.244)],.0032,black,7)
    tube((-.184,.452,.192),(-.175,.323,.178),.011,black)
    # Travel around the neck, keeping the cowl attached to the shoulders.
    torso=(name,origin,verts,faces,cols,sm)
    start('Hood',(0,1.465,-.039))
    # High folded neck gaiter, hood, brow visor, seam bands and wind-lifted folds.
    oval((0,.618,-.055),(.105,.138,.108),shade,18,9,.78)
    loft([(0,y,z,w,d) for y,z,w,d in [(.555,-.026,.156,.144),(.64,-.05,.136,.135),(.725,-.051,.143,.16),(.797,-.05,.118,.12),(.834,-.047,.055,.079),(.838,-.047,.019,.031)]],canvas,28,.063,.84)
    oval((0,.694,-.15),(.108,.064,.067),black,16,7,.75)
    for s in (-1,1):oval((s*.049,.693,-.204),(.049,.025,.017),'323e3b',12,6,.6)
    oval((0,.736,-.154),(.141,.019,.117),olive,20,6,.81)
    for i,vtx in enumerate(verts):verts[i]=V(vtx)-V((0,.525,-.039))
    finish()
    globals().update(zip(('name','origin','verts','faces','cols','sm'),torso))
    for j in range(5):
        oval((0,.509+j*.027,-.058),(.192-.015*j,.051,.155),[fabric,khaki,canvas,'a2916c',canvas][j],24,7,.85,.048)
    # Layered canvas sun cowl. The radial folds break up the rear silhouette and
    # overlap the upper pack; the torso attachment travels with the jacket.
    loft([(0,.366,.036,.286,.228),(.006,.405,.048,.303,.215),(.00,.446,.033,.318,.213),(-.01,.476,.018,.305,.227),(.006,.53,.017,.25,.182),(-.005,.572,-.016,.213,.18),(.015,.608,-.025,.162,.15)],'55503d',48,.12,.85)
    loft([(0,.496,.019,.248,.194),(.005,.529,.008,.226,.18),(-.007,.599,-.016,.186,.166),(.007,.645,-.037,.161,.149),(-.005,.705,-.037,.158,.158),(.005,.76,-.045,.146,.144),(0,.803,-.052,.116,.109),(.0,.835,-.054,.049,.05)],'6a654f',34,.077,.87)
    # Short knotted strips, stitched to the cowl from inside each overlapping fold.
    for j in range(129):
        a=r(-.31,3.39);t=r(0.,1.);m=cos(a);n=sin(a)
        y=.53+.225*t
        h=r(.11,.27);w=r(.003,.010)
        xx=(.198-.070*t)*m;zz=(.176-.039*t)*n-.015*t
        end=(xx*1.49+r(-.037,.037),y-h,zz*1.47+.06+r(-.036,.047))
        c=rng.choice(['615339','81775b','8e826a','453d2c','5f553b','4f4b3d','776950'])
        # Cull near-parallel threads embedded in a neighbour.
        if (.145<end[0]<.155 and -.05<end[2]<-.03) or (.14<end[0]<.15 and .265<end[2]<.28):continue
        tube((xx*.64,y,zz*.64),end,w,c,5,w*.30)
    for j in range(72):
        a=r(-.19,3.28);co=cos(a);si=sin(a)
        y=r(.38,.515);sc=r(.006,.016)
        tube((.238*co,y,.176*si+.041),(.36*co+r(-.046,.04),y-r(.054,.206),.249*si+.04+r(.001,.031)),sc,rng.choice(['3e3c2e','484132','8e826a','665032','746845']),5,sc*.34)
    # Contrasting ribbon, pocket stitching and an oblique radio cord.
    line([(.13,.384,.218),(.172,.284,.264),(.204,.113,.19),(.146,.06,.166)],.009,leather,7)
    line([(-.127,.156,.199),(-.175,.263,.251),(-.205,.313,.186),(-.185,.443,.136)],.006,black)
    box((-.145,.278,.241),(.039,.11,.009),amber,.002,(0.,0.,.09))
    # The separate rigid parts overlap at each joint, so a bent elbow stays closed.
    finish()
    for s,suffix in [(-1,'L'),(1,'R')]:
        sh=V((s*.226,.407,-.032));el=V((s*.292,.17,-.113));hand=V((s*.108,.223,-.286))
        start('Sleeve'+suffix,sh+V((0,.94,0)))
        tube(V(),el-sh,.095,fabric,16,.081);oval(V(),(.091,.105,.103),fabric,16,8,1,.048)
        box(V((s*.309,.331,-.068))-sh,(.035,.092,.091),olive,.012,(.21,0,0))
        box(V((s*.33,.337,-.066))-sh,(.011,.043,.060),khaki,.004)
        for i in range(5):
            pt=el.lerp(sh,.16+i*.105)-sh;tube(pt,pt+V((0,.015,.004)),r(.083,.092),rng.choice([fabric,olive]),12)
        finish()
        start('Forearm'+suffix,el+V((0,.94,0)))
        oval(V(),(.089,.087,.081),olive,16,7,1,.046);tube(V(),hand-el,.076,canvas,16,.055)
        tube((hand-el)*.71,(hand-el)*.87,.065,leather,16,.062)
        finish()
        start('Glove'+suffix,hand+V((0,.94,0)))
        oval(V(),(.061,.06,.055),leather,12,7,.85)
        for i in range(4):oval((.038,i*.021-.033,-s*.02),(.029,.014,.036),shade,9,5,.7)
        oval((.005,.031,s*.035),(.045,.021,.025),leather,9,5,.76)
        finish()
    start('Rifle',(0,1.157,-.311))
    box((-.16,0,0),(.51,.083,.071),dull,.014);box((.148,.015,0),(.26,.084,.077),black,.006)
    box((.325,.013,.0),(.32,.063,.075),grey,.008);box((-.385,0,0),(.092,.111,.08),black,.014)
    box((-.16,-.053,.0),(.069,.124,.057),shade,.005,(0,0,-.25));box((.055,-.058,0),(.086,.102,.06),steel,.004,(0,0,.09))
    tube((.41,.027,0),(.795,.027,0),.016,steel,12);tube((.759,.027,0),(.873,.027,0),.027,black,12)
    tube((-.21,.111,0),(.158,.111,0),.03,black,16);tube((.121,.111,0),(.191,.111,0),.034,grey,16,.046)
    tube((-.238,.111,0),(-.148,.111,0),.039,black,16);tube((-.024,.108,0),(-.024,.167,0),.025,grey,12)
    # The rear seal and glass centre are the registration surface for the optic.
    tube((-.251,.111,0),(-.186,.111,0),.043,black,44)
    tube((-.253,.111,0),(-.249,.111,0),.041,grey,44)
    tube((-.254,.111,0),(-.252,.111,0),.034,'203e45',48)
    for i in range(36):
        a=i*tau/36
        tube((-.247,.111+.042*cos(a),.042*sin(a)),(-.215,.111+.042*cos(a),.042*sin(a)),.00175,grey,6)
    tube((-.024,.105,.019),(-.024,.105,.059),.024,black,20)
    tube((-.024,.105,.049),(-.024,.105,.062),.027,grey,24)
    for x in (-.115,.081):box((x,.074,0),(.03,.071,.047),grey,.004)
    for i in range(9):box((.23+i*.024,.022,.037),(.013,.041,.006),black)
    line([(-.35,0,0),(-.252,-.205,0),(.10,-.235,0),(.45,0,0)],.012,leather);finish()
    for s,n in [(-1,'L'),(1,'R')]:
        start('Thigh'+n,(s*.118,.93,0))
        loft([(0,y,z,w,d) for y,z,w,d in [(-.487,-.006,.073,.072),(-.415,0,.088,.096),(-.384,.004,.095,.102),(-.349,.012,.088,.098),(-.295,.009,.102,.125),(-.14,0,.108,.129),(-.04,0,.112,.126),(.042,0,.088,.085)]],canvas,20,.056,.77)
        pouch(s*.095,-.21,.026,.070,.171,.143,khaki)
        belt(-.102,.114,.133,.034,shade)
        finish()
        start('Shin'+n,(s*.118,.515,0))
        loft([(0,y,z,w,d) for y,z,w,d in [(-.406,0,.067,.066),(-.325,0,.077,.082),(-.299,0,.084,.086),(-.257,.01,.076,.082),(-.21,.014,.087,.095),(-.168,.02,.079,.098),(-.116,.01,.089,.09),(-.047,0,.081,.085),(.019,0,.084,.09)]],fabric,18,.073)
        oval((0,-.016,-.074),(.078,.099,.044),olive,14,8,.65,.036)
        belt(-.102,.089,.1,.025,leather);belt(-.291,.084,.094,.026,shade);finish()
        start('Boot'+n,(s*.118,.108,0))
        oval((0,.004,0),(.078,.114,.1),leather,16,8,.57,.026)
        oval((0,-.038,-.057),(.077,.051,.146),boot,18,8,.49,.026)
        box((0,-.086,-.057),(.157,.03,.292),shade,.014)
        for j in range(9):box((0,-.102,.06-j*.029),(.153,.012,.018),black,.002,(0,.04*(-1)**j,0))
        for j in range(4):line([(-.058,j*.014+.021,-.064),(.0,j*.014+.025,-.102),(.058,j*.014+.026,-.064)],.004,khaki)
        finish()
def truck():
    start('Pickup')
    box((0,.494,0),(4.64,.205,1.51),black,.057)
    box((0,.826,0),(4.65,.50,1.75),paint,.049)
    box((1.528,1.117,0),(1.543,.21,1.78),paint,.064,(0,0,-.054))
    box((-.205,1.196,0),(.088,.974,1.769),paint,.027)
    box((.374,1.828,0),(1.41,.111,1.755),paint,.045)
    box((.40,1.757,0),(1.291,.049,1.678),grey,.013)
    box((1.114,1.472,0),(.037,.608,1.624),'354348',.01,(0,0,.415))
    for s in (-1,1):
        z=.862*s
        box((1.133,1.486,z),(.069,.72,.067),paint,.014,(0,0,.424))
        box((-.19,1.517,z),(.085,.647,.067),paint,.008)
        box((.032,1.179,s*.462),(.228,.55,.628),shade,.075,(0,0,.11))
        box((.036,1.481,s*.462),(.153,.19,.33),shade,.047)
        if s==1:box((.935,1.122,0),(.301,.21,1.618),dull,.025)
        box((-1.296,1.112,z),(2.06,.287,.081),paint,.021)
        box((-1.29,1.268,z),(2.086,.039,.089),grey,.011)
        for xx in (-1.52,1.50):
            # Arched mudguard, dark wheel well, rolled lip and small rivets.
            tube((xx,.493,s*.844),(xx,.493,s*.886),.439,black,24)
            line([(xx+.514*math.cos(i*pi/10),.424+.514*sin(i*pi/10),s*.894) for i in range(11)],.037,paint,7)
        box((2.058,.912,s*.88),(.20,.109,.028),amber,.006)
        box((-2.251,1.032,s*.905),(.114,.19,.041),'923c27',.009)
        tube((-.894,.473,s*.928),(.872,.473,s*.928),.033,grey,8)
        for x in (-.747,.747):tube((x,.474,s*.928),(x,.474,s*.701),.024,grey)
        box((.071,.674,s*.884),(1.854,.064,.037),shade,.007)
        for xx in (-2.265,-.332):
            tube((xx,1.15,z),(xx,1.43,z),.026,dull,8)
        tube((-2.265,1.43,z),(-.332,1.43,z),.023,steel,8)
    box((-2.282,1.112,0),(.08,.264,1.65),paint,.015)
    box((2.317,.92,0),(.064,.367,1.694),grey,.011)
    for i in range(7):box((2.36,.804+i*.044,0),(.025,.016,.947),black,.005)
    for s in (-1,1):
        for z in (.575,.748):tube((2.33,.942,s*z),(2.388,.942,s*z),.082,ivory,12)
        box((s*2.33,.592,0),(.128,.16,1.878),steel,.02)
    for i in range(5):box((.30,1.935,-.69+.34*i),(1.47,.042,.041),steel,.006)
    for x in (-.19,.91):box((x,1.887,0),(.05,.082,1.73),dull,.008)
    tube((-.244,1.24,-.824),(-.345,2.459,-.88),.012,black,7,.006)
    for i in range(5):box((-1.29,1.088,.68-.34*i),(1.879,.035,.094),shade,.007)
    finish()
    for s,n in [(1,'Near'),(-1,'Far')]:
        start('Door'+n,(1.099,.984,s*.884))
        box((-.615,-.084,0),(1.243,.686,.072),paint,.023)
        box((-.617,.265,0),(1.251,.04,.066),black,.006);box((-1.211,.514,0),(.054,.57,.067),paint,.008)
        box((-.636,.771,0),(1.161,.04,.051),paint,.005);box((-.971,.138,s*.046),(.18,.042,.036),black,.006)
        tube((-.052,.179,0),(-.098,.361,s*.15),.018,black,8);box((-.098,.368,s*.162),(.055,.12,.19),dull,.014)
        box((-.74,-.064,s*.041),(.354,.201,.008),khaki)
        for j in range(3):box((-.827+.076*j,-.055,s*.049),(.03,.12,.011),shade,0,(0,0,-.27))
        finish()
    start('Wheel',(1.5,.422,.844));tube((0,0,-.168),(0,0,.168),.408,black,32)
    for i in range(34):
        a=tau*i/34
        box((.401*sin(a),.401*cos(a),0),(.056,.042,.295),dull,0,(0,0,-a))
    for s in (-1,1):
        for j,(rad,c) in enumerate([(.321,shade),(.252,steel),(.228,khaki),(.194,grey),(.112,canvas),(.069,black)]):
            tube((0,0,s*(.16+.011*j)),(0,0,s*(.177+.011*j)),rad,c,20)
        for j in range(6):
            x=.143*sin(j*tau/6);y=.143*cos(j*tau/6);tube((x,y,s*.207),(x,y,s*.227),.026,black,8)
    finish()
    start('Housing',(-1.268,1.119,0))
    box((0,.37,0),(1.257,.747,1.36),shade,.07)
    for s in (1,-1):
        box((0,.37,s*.721),(1.2,.67,.074),amber,.015)
        for x in (-.47,.47):box((x,.4,s*.771),(.031,.53,.022),grey,.005)
        for i in range(5):box((.0,.225+i*.07,s*.765),(.48,.033,.017),shade,.004)
        line([(s*.702,.026,.591),(s*.702,.857,.59),(s*.702,.857,-.59),(s*.702,.026,-.59)],.028,steel)
        tube((s*.528,.70,-.18),(s*.528,1.259,-.18),.032,grey)
        tube((s*.528,1.2,-.18),(s*.563,1.94,-.20),.013,black)
    box((0,.801,0),(.153,.254,.22),dull,.017);finish()
    start('Emitter',(-1.268,2.29,.28))
    box((0,0,0),(.749,.725,.283),grey,.047)
    for s in (-1,1):
        box((0,0,s*.15),(.6,.6,.042),black,.011)
        for x in (-.334,.334):box((x,0,s*.143),(.054,.566,.027),ivory,.008)
    finish()

def save_set(group,names):
    bpy.context.view_layer.update();stats=mesh_stats.run(objects=names,budget='pc')
    review=qa_check.run(objects=names,profile='game',uv=False,eps=.00015,tol=.004)
    print('CHECK',group,stats['total_tris'],review['errors'][:5],review['warnings'][:4],flush=True)
    for mode in ('random','wire'):
        review_shots.run(objects=names,mode=mode,res=230,out=str(qa/(group+'-'+mode+'.png')))
    # Combine pieces only after preserving their hard points.
    assert review['pass'],review['errors']
    result=export_asset.run(preset='godot',objects=names,out=str(game/(group+'.glb')),no_anim=True,set=['export_vertex_color=ACTIVE','export_all_vertex_colors=true'])
    assert result['ok'];meta[group]={'total_tris':stats['total_tris'],'review':review,'glb':result['files'][0]['summary']}
    (qa/'topology.json').write_text(json.dumps(meta,indent=2))

def geology():
    # Retain the scans' UVs. Only change density and exposure, then batch instances in engine.
    for i,(code,ratio) in enumerate([('namaqualand_boulder_04',.16),('rock_face_02',.28),('namaqualand_boulders_01',.042)]):
        objects=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(art/'source'/code/'rock.gltf'))
        obs=[o for o in bpy.data.objects if o not in objects and o.type=='MESH'];obs.sort(key=lambda item:item.name)
        for j,ob in enumerate(obs):
            ob.name=f'Stone{i}_{j}';ob.location=(j*1.1,0,0)
            bpy.context.view_layer.objects.active=ob;mod=ob.modifiers.new('Profile','DECIMATE');mod.ratio=ratio;mod.use_collapse_triangulate=True
            bpy.ops.object.modifier_apply(modifier=mod.name)
        save_set('stone'+str(i),[o.name for o in obs]);
        for o in obs:bpy.data.objects.remove(o,do_unlink=True)

if __name__=='__main__':
    if '--kit' not in sys.argv:geology()
    elif (qa/'topology.json').is_file():
        meta.update({k:v for k,v in json.loads((qa/'topology.json').read_text()).items() if k.startswith('stone')})
    scout();avatar=list(kit);save_set('scout',avatar)
    truck();veh=[n for n in kit if n not in avatar];save_set('convoy',veh)
    for name in veh:kit[name].location.x+=3.25
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(art/'Vesper.blend'),compress=True)
