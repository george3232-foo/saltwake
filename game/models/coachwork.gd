extends RefCounted
## Static body accessories and per-hinge assemblies. Keep each group on its
## moving parent. No extra hit shapes, suspension nodes or animation tracks.
const BLACK=Color(.010,.010,.008)
const DARK=Color(.029,.024,.013)
const STEEL=Color(.087,.087,.074)
const SIGNAL=Color(.517,.099,.016)
const SILVER=Color(.25,.24,.218)
var box_data:=BoxMesh.new().get_mesh_arrays()
var cylinder:=CylinderMesh.new()
var tube_data:Array
var arrays:Array
var faceplate:ArrayMesh
var static_body:ArrayMesh
var moving_wheel:ArrayMesh
var hinged:=[]
var glass_mesh:=ArrayMesh.new()
var glass:=ShaderMaterial.new()

func _init():
    cylinder.radial_segments=16;cylinder.rings=0;tube_data=cylinder.get_mesh_arrays()
    glass.shader=preload('res://models/window.gdshader');glass.set_shader_parameter('grit',preload('res://world/noise.png'))
    static_body=chassis();moving_wheel=rim();faceplate=radio_frame()
    for sign_z in [-1.,1.]:hinged.append(door(sign_z))
    var pane:=[];pane.resize(Mesh.ARRAY_MAX)
    pane[Mesh.ARRAY_VERTEX]=PackedVector3Array([Vector3(-1.199,.278,0),Vector3(-.009,.278,0),Vector3(-.215,.760,0),Vector3(-1.199,.760,0)])
    pane[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3.BACK,Vector3.BACK,Vector3.BACK,Vector3.BACK])
    pane[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)])
    pane[Mesh.ARRAY_INDEX]=PackedInt32Array([0,2,1,2,0,3]);glass_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,pane)

func begin():
    arrays=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array()
    arrays[Mesh.ARRAY_NORMAL]=PackedVector3Array();arrays[Mesh.ARRAY_COLOR]=PackedColorArray();arrays[Mesh.ARRAY_INDEX]=PackedInt32Array()

func piece(p:Vector3,scale:Vector3,color:Color,rot:=Vector3.ZERO,round_part:=false):
    var src:=tube_data if round_part else box_data
    var count:int=arrays[Mesh.ARRAY_VERTEX].size()
    var basis:=Basis.from_euler(rot)
    var points:PackedVector3Array=src[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=src[Mesh.ARRAY_NORMAL]
    var ids:PackedInt32Array=src[Mesh.ARRAY_INDEX]
    for j in points.size():
        arrays[Mesh.ARRAY_VERTEX].append(p+basis*(scale*points[j]))
        arrays[Mesh.ARRAY_NORMAL].append(basis*normals[j]);arrays[Mesh.ARRAY_COLOR].append(color)
    for j in ids:arrays[Mesh.ARRAY_INDEX].append(j+count)

func finish()->ArrayMesh:
    var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);return mesh

# Roof crossbars rise to 1.956 m. A low folded flysheet, two webbing straps
# and a small vented case ride on the rack, clear of the moving relay housing.
const RACK_Y:=1.956
const FLY=Color(.106,.134,.079)
const STRAP=Color(.041,.030,.018)
func cargo():
    for s in [-1.,1.]:
        piece(Vector3(.327,2.074,s*.751),Vector3(1.382,.029,.029),DARK)
        for x in [-.326,.347,.982]:
            piece(Vector3(x,1.985,s*.751),Vector3(.028,.201,.029),STEEL)
    # The outside of the canvas bundle has actual seams and pulled-in edges.
    var first:int=arrays[Mesh.ARRAY_VERTEX].size()
    for j in 39:
        var v:=float(j)/38.
        var x:=.335+(v-.5)*1.172
        var end:=1.-.29*pow(absf(2.*v-1.),14.)
        var strap:=j in [8,9,29,30]
        var pinch:=.92 if strap else 1.
        for k in 32:
            var a:=TAU*float(k)/32.
            var lateral:=cos(a);var lift:=sin(a)
            var creases:=.031*sin(6.*a+j*1.6)+.053*sin(7.*v+3.*a)+.049*sin(12.*a+j*.51)
            var amount:=end*pinch*(1.+(.0 if strap else creases))
            var ht:=signf(lift)*pow(absf(lift),.63)
            var edge:=signf(lateral)*pow(absf(lateral),.66)
            var rise:=.148*amount*maxf(0.,ht+.973)
            var pos:=Vector3(x,RACK_Y+rise,-.134+.461*edge*amount)
            arrays[Mesh.ARRAY_VERTEX].append(pos)
            arrays[Mesh.ARRAY_NORMAL].append(Vector3(.17*sin(j*1.4+a),lift*1.47,lateral).normalized())
            arrays[Mesh.ARRAY_COLOR].append(STRAP if strap else FLY)
    for j in 38:
        for k in 32:
            var a:=first+j*32+k;var b:=first+j*32+(k+1)%32
            for idx in [a,b,a+32,b,b+32,a+32]:arrays[Mesh.ARRAY_INDEX].append(idx)
    for j in [0,38]:
        var base:int=first+j*32
        for i in range(1,31):
            var trio:=[base,base+i,base+i+1]
            if j==0:trio.reverse()
            for idx in trio:arrays[Mesh.ARRAY_INDEX].append(idx)
    for x in [.012,.655]:
        piece(Vector3(x,2.085,.306),Vector3(.063,.072,.043),STRAP)
        piece(Vector3(x,2.093,.342),Vector3(.048,.039,.035),STEEL)
    piece(Vector3(.344,RACK_Y+.103,.565),Vector3(.701,.206,.304),Color(.12,.092,.044))
    piece(Vector3(.344,RACK_Y+.213,.565),Vector3(.717,.032,.316),DARK)
    for x in [.082,.583]:piece(Vector3(x,2.117,.724),Vector3(.078,.103,.031),STEEL)
    for i in 11:piece(Vector3(.17+.033*i,2.054,.719),Vector3(.016,.129,.017),STRAP)
# Curved sections for flared steel guards, swaged sheet, bonnet and sealed
# headlamp rings. Normals follow the section; seams remain hard by design.
const PAINT=Color(.320,.173,.087)
func strip(a:Vector3,b:Vector3,c:Vector3,d:Vector3,n0:Vector3,n1:Vector3,dye:Color):
    var first:int=arrays[Mesh.ARRAY_VERTEX].size()
    for p in [a,b,c,d]:
        arrays[Mesh.ARRAY_VERTEX].append(p);arrays[Mesh.ARRAY_COLOR].append(dye)
    for n in [n0,n0,n1,n1]:arrays[Mesh.ARRAY_NORMAL].append(n)
    var order:=[0,1,2,2,1,3] if (b-a).cross(c-a).dot(n0)<0. else [0,2,1,2,3,1]
    for j in order:arrays[Mesh.ARRAY_INDEX].append(first+j)

func flare(x:float,s:float):
    # The inner return lies above the 422 mm tyre envelope. Roll the outer
    # edge once toward the wheel well and a second time back into the guard.
    var profile:=[Vector2(.49,.876),Vector2(.527,.917),Vector2(.537,.987),Vector2(.528,1.062),Vector2(.521,1.074),Vector2(.486,1.074),Vector2(.479,1.063),Vector2(.479,.919)]
    for j in 22:
        var a:=PI*j/22.;var b:=PI*(j+1)/22.
        var start:=Vector3(cos(a),sin(a),0.);var end:=Vector3(cos(b),sin(b),0.)
        var p:=Vector3(x,.424,0.)
        for k in range(1,profile.size()):
            var r:Vector2=profile[k-1];var t:Vector2=profile[k]
            var tangent:Vector2=(t-r).normalized()
            var n0:=start*tangent.y-Vector3.BACK*s*tangent.x
            var n1:=end*tangent.y-Vector3.BACK*s*tangent.x
            var inner:=p+Vector3.BACK*s*r.y;var outer:=p+Vector3.BACK*s*t.y
            var dye:=PAINT if k<5 else (STEEL if k==5 else BLACK)
            strip(inner+start*r.x,outer+start*t.x,inner+end*r.x,outer+end*t.x,n0,n1,dye)
    for i in 9:
        var a:float=(i+.5)*PI/9.
        piece(Vector3(x+.505*cos(a),.424+.505*sin(a),s*1.076),Vector3(.023,.012,.023),STEEL,Vector3(PI*.5,0.,0.),true)

func bonnet():
    # Pressed crown, narrow raised shoulder and turned-down side returns.
    var profile:=[Vector2(.0,1.269),Vector2(.44,1.26),Vector2(.545,1.243),Vector2(.608,1.236),Vector2(.659,1.245),Vector2(.784,1.243),Vector2(.848,1.231),Vector2(.884,1.211),Vector2(.893,1.179),Vector2(.883,1.138)]
    for s in [-1.,1.]:
        for j in range(1,profile.size()):
            var r:Vector2=profile[j-1];var t:Vector2=profile[j]
            var n:=Vector3(.0,t.x-r.x,-s*(t.y-r.y)).normalized()
            n=Vector3(.054,n.y,n.z).normalized()
            var a:=Vector3(1.29,r.y+.013,s*r.x);var c:=Vector3(1.29,t.y+.013,s*t.x)
            var span:=Vector3(.963,-.052,0.)
            strip(a,a+span,c,c+span,n,n,PAINT)
            strip(a+span,a+span+Vector3(-.008,-.081,0.),c+span,c+span+Vector3(-.008,-.081,0.),Vector3.RIGHT,Vector3.RIGHT,PAINT)
            strip(a,a-Vector3.UP*.076,c,c-Vector3.UP*.076,Vector3.LEFT,Vector3.LEFT,DARK)
        for z in [.575,.748]:
            var lamp:=Vector3(2.389,.942,s*z)
            for j in 24:
                var a:=j*TAU/24.;var b:=(j+1)*TAU/24.
                var u:=Vector3(0.,sin(a),cos(a));var v:=Vector3(0.,sin(b),cos(b))
                var base:=lamp-Vector3.RIGHT*.03
                strip(base+u*.086,lamp+u*.086,base+v*.086,lamp+v*.086,u,v,STEEL)
                strip(lamp+u*.086,lamp+u*.075+Vector3.RIGHT*.004,lamp+v*.086,lamp+v*.075+Vector3.RIGHT*.004,Vector3.RIGHT,Vector3.RIGHT,SILVER)
        for x in [-2.109,-1.82,-1.26,-.592]:
            piece(Vector3(x,1.267,.914*s),Vector3(.055,.085,.031),DARK)
            piece(Vector3(x,1.304,.928*s),Vector3(.087,.015,.023),STEEL)
        # Jack points and vertical bumper overriders with inset rubber caps.
        piece(Vector3(2.409,.663,.469*s),Vector3(.094,.363,.09),STEEL,Vector3(0.,0.,.123))
        piece(Vector3(2.455,.683,.469*s),Vector3(.027,.294,.099),BLACK,Vector3(0.,0.,.123))
        piece(Vector3(2.338,1.105,.846*s),Vector3(.051,.044,.111),SIGNAL)
        piece(Vector3(-2.349,1.059,.822*s),Vector3(.096,.216,.119),DARK)
        for j in 2:piece(Vector3(-2.398,1.022+.081*j,.822*s),Vector3(.015,.072,.093),SIGNAL if j else Color(.35,.018,.009))
        piece(Vector3(-1.03,.981,.919*s),Vector3(.173,.018,.173),DARK,Vector3(PI*.5,0.,0.),true)
        piece(Vector3(-1.03,.981,.936*s),Vector3(.144,.021,.144),PAINT,Vector3(PI*.5,0.,0.),true)
        piece(Vector3(-1.03,.981,.948*s),Vector3(.10,.018,.017),STEEL)
    for j in 6:piece(Vector3(1.425+.053*j,1.286-.003*j,0.),Vector3(.025,.02,.588),DARK,Vector3(0.,0.,-.058))

func radio_frame()->ArrayMesh:
    begin()
    for s in [-1.,1.]:
        piece(Vector3(s*.529,.424,.83),Vector3(.039,.527,.023),BLACK)
        for h in 3:
            piece(Vector3(s*.39,.25+h*.14,.831),Vector3(.12,.055,.018),Color(.41,.257,.135),Vector3(0.,0.,s*.25))
        for y in [.209,.635]:piece(Vector3(.53*s,y,.849),Vector3(.021,.012,.021),SILVER,Vector3(PI*.5,0.,0.),true)
    return finish()

func chassis()->ArrayMesh:
    begin()
    cargo();bonnet()
    for s in [-1.,1.]:
        # Weather seals, two wiper arms and blades on the raked screen.
        var tilt:=Vector3(0.,0.,.415)
        var anchor:=Vector3(1.114,1.472,0.)
        var angle:=Basis.from_euler(tilt)
        for edge in [-1.,1.]:
            if s>0:piece(anchor+angle*Vector3(.016,.291*edge,0.),Vector3(.038,.034,1.65),BLACK,tilt)
        piece(anchor+angle*Vector3(.034,0.,s*.789),Vector3(.033,.618,.038),BLACK,tilt)
        piece(anchor+angle*Vector3(.041,-.227,s*.4),Vector3(.026,.021,.664),BLACK,Vector3(-.095,0.,.415))
        piece(anchor+angle*Vector3(.056,-.254,s*.4-.123),Vector3(.025,.017,.335),STEEL,Vector3(.16,0.,.415))
        for pos in [-1.52,1.5]:
            piece(Vector3(pos-.455,.36,.865*s),Vector3(.046,.42,.294),BLACK,Vector3(.0,0.,-.108))
            flare(pos,s)
        for i in 5:
            piece(Vector3(1.242+.051*i,1.129,.889*s),Vector3(.023,.10,.013),DARK,Vector3(0.,0.,-.30))
        # Marker housings, grille surrounds, towing eyes and a bumper tag.
        piece(Vector3(2.352,.941,s*.656),Vector3(.038,.231,.409),BLACK)
        piece(Vector3(2.354,.782,s*.648),Vector3(.047,.054,.237),SIGNAL)
        piece(Vector3(2.401,.566,s*.611),Vector3(.11,.157,.078),BLACK)
        piece(Vector3(2.44,.504,s*.612),Vector3(.09,.045,.09),STEEL,Vector3(PI*.5,0.,0.),true)
        piece(Vector3(2.406,.58,s*.613),Vector3(.044,.021,.044),SILVER,Vector3(.0,0.,PI*.5),true)
        if s>0:piece(Vector3(2.346,1.096,0.),Vector3(.024,.026,1.71),STEEL)
        piece(Vector3(s*2.407,.608,0.),Vector3(.032,.136,.48),DARK)
        piece(Vector3(-2.318,1.179,.72*s),Vector3(.056,.158,.138),Color(.293,.041,.016))
        for x in [-1.98,-1.62,-1.26,-.90,-.54]:
            piece(Vector3(x,1.075,s*.906),Vector3(.048,.015,.048),STEEL,Vector3(PI*.5,0.,0.),true)
        piece(Vector3(.03,.448,.933*s),Vector3(1.597,.049,.16),DARK)
        piece(Vector3(.51,1.89,s*.845),Vector3(1.64,.046,.054),BLACK)
    for j in range(-5,6):piece(Vector3(2.355,.936,j*.087),Vector3(.015,.29,.016),DARK)
    return finish()

func door(s:float)->ArrayMesh:
    begin()
    # Pressed lower seam, bright window sill, mirror and grab pocket.
    piece(Vector3(-.622,-.262,.042*s),Vector3(1.137,.026,.017),DARK)
    piece(Vector3(-.622,-.233,.043*s),Vector3(1.133,.024,.015),PAINT,Vector3(.22*s,0.,0.))
    piece(Vector3(-.615,.243,.043*s),Vector3(1.204,.018,.016),STEEL)
    piece(Vector3(-.129,.369,.161*s),Vector3(.008,.092,.158),Color(.032,.053,.062))
    piece(Vector3(-.95,.102,.037*s),Vector3(.21,.086,.014),BLACK)
    piece(Vector3(-.61,.286,s*.016),Vector3(1.203,.025,.062),BLACK)
    piece(Vector3(-.221,.52,s*.005),Vector3(.026,.492,.053),BLACK)
    piece(Vector3(-.717,.752,s*.018),Vector3(.972,.031,.049),BLACK)
    piece(Vector3(-.975,.13,s*.058),Vector3(.108,.026,.027),STEEL)
    piece(Vector3(-1.052,.076,s*.044),Vector3(.031,.011,.031),SILVER,Vector3(PI*.5,0.,0.),true)
    for y in [-.303,.119]:piece(Vector3(-.045,y,s*.04),Vector3(.074,.053,.032),STEEL)
    for x in [-1.209,-.06]:piece(Vector3(x,-.069,s*.038),Vector3(.012,.595,.011),DARK)
    return finish()

func rim()->ArrayMesh:
    begin()
    for s in [-1.,1.]:
        for j in 10:
            var a:=TAU*j/10.
            piece(Vector3(.174*cos(a),.174*sin(a),s*.217),Vector3(.048,.01,.048),BLACK,Vector3(PI*.5,0.,0.),true)
        for j in 6:
            var a:=TAU*j/6.
            piece(Vector3(.082*cos(a),.082*sin(a),s*.231),Vector3(.027,.018,.027),SILVER,Vector3(PI*.5,0.,0.),true)
    return finish()

func mount(parent:Node3D,mesh:Mesh,mat:Material,part:float)->MeshInstance3D:
    var geo:=MeshInstance3D.new();geo.mesh=mesh;geo.material_override=mat;parent.add_child(geo)
    geo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    if mat!=glass:geo.set_instance_shader_parameter('part_id',part)
    return geo

func fit(model:Node3D,mat:ShaderMaterial):
    var root=model.find_child('Pickup');var tyre=model.find_child('Wheel')
    mount(model.find_child('Housing'),faceplate,mat,3.).name='PanelTrim'
    mount(root,static_body,mat,0.).name='Coachwork';tyre.set_instance_shader_parameter('part_id',2.)
    mount(tyre,moving_wheel,mat,2.)
    for j in 2:
        var parent=model.find_child('DoorFar' if j==0 else 'DoorNear')
        parent.set_instance_shader_parameter('part_id',1.)
        mount(parent,hinged[j],mat,1.)
        var pane=mount(parent,glass_mesh,glass,0.);pane.position.z=-.007 if j==0 else .007
    for n in ['Housing','Emitter']:model.find_child(n).set_instance_shader_parameter('part_id',3.)
