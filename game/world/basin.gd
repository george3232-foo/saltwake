extends Node3D
## The world and gameplay use the same one-metre collision samples.
const WIDTH := 961
const HEIGHT := 721
const ORIGIN := Vector3(-480,0,-360)
const STONES = [preload('res://models/stone0.glb'),preload('res://models/stone1.glb'),preload('res://models/stone2.glb')]
var height: PackedFloat32Array
var idx := {}
var waypoint := {}
var road := PackedVector3Array()
var arc := PackedFloat32Array([0.])
var rng := RandomNumberGenerator.new()
var groups := {}
var meshes := {}
var living:=[]
var windblown:ShaderMaterial
var contacts:=PackedByteArray()
var lee:=PackedByteArray()
var air:Environment
var sun: DirectionalLight3D
var terrain: ShaderMaterial
var shrubs: Array[ShaderMaterial]=[]
var boulder_hull:PackedVector3Array
var caches:={}
var support := []
var profile := 0
var occluders := []
var dust_mat: StandardMaterial3D
var pole_light: MeshInstance3D
var map_spec: Dictionary
var entry_markers := []

func point(x: float,z: float) -> Vector3:
    return Vector3(x-480.,level(x-480.,z-360.),z-360.)

func level(x: float,z: float) -> float:
    var a := clampf(x+480.,0.,959.999)
    var b := clampf(z+360.,0.,719.999)
    var k := floori(b)*WIDTH+floori(a)
    return lerpf(lerpf(height[k],height[k+1],fmod(a,1.)),lerpf(height[k+WIDTH],height[k+WIDTH+1],fmod(a,1.)),fmod(b,1.))

func on_ground(p: Vector3) -> Vector3:
    return Vector3(p.x,level(p.x,p.z),p.z)

func start(spec: Dictionary):
    map_spec=spec.map
    height=FileAccess.get_file_as_bytes('res://world/surface.dat').to_float32_array()
    assert(height.size()==WIDTH*HEIGHT)
    rng.seed=236818
    for k in map_spec.posts:
        var v: Array=map_spec.posts[k]
        waypoint[k]=point(v[0],v[1])
    for q in map_spec.roadES:
        var p := point(q[0],q[1]); p.y=0
        if road.size()>0: arc.append(arc[-1]+road[-1].distance_to(p))
        road.append(p)
    daylight()
    build_surface()
    contacts.resize(2560*1280);lee.resize(3840*1728)
    rocks_and_brush()
    outcrops()
    living=preload('res://world/day/foliage.gd').new().build(self)
    airborne()
    finish_contacts()
    markers()
    flush_batches()

func daylight():
    var env:=Environment.new()
    var env_node:=WorldEnvironment.new()
    var sky:=Sky.new()
    var sh:=ShaderMaterial.new()
    sh.shader=preload('res://world/sky.gdshader')
    sh.set_shader_parameter('daylight',preload('res://world/day/radiance.png'))
    sky.process_mode=Sky.PROCESS_MODE_QUALITY
    sky.radiance_size=Sky.RADIANCE_SIZE_256
    sky.sky_material=sh
    env.sky=sky
    env.background_mode=Environment.BG_SKY
    env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_color=Color('c5d3ec')
    env.ambient_light_sky_contribution=.77
    env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
    env.ambient_light_energy=.74
    env.tonemap_mode=Environment.TONE_MAPPER_ACES
    env.tonemap_exposure=.86
    env.tonemap_white=5.0
    env.fog_enabled=true
    env.fog_density=.000229
    env.fog_light_color=Color('bacada')
    env.fog_light_energy=.72
    env.fog_aerial_perspective=.251
    env.fog_sun_scatter=.21
    env.fog_sky_affect=0.
    env.ssao_enabled=true
    env.ssao_radius=1.06
    env.ssao_intensity=2.32
    env.ssao_light_affect=.4
    env.ssao_detail=.71
    air=env
    env_node.environment=env;add_child(env_node)
    sun=DirectionalLight3D.new();add_child(sun)
    sun.look_at(Vector3(.887,-.292,-.358),Vector3.UP)
    sun.light_energy=3.49
    sun.light_color=Color('ffe2c6')
    sun.shadow_enabled=true
    sun.shadow_bias=.032
    sun.shadow_normal_bias=.87
    sun.directional_shadow_max_distance=112.
    sun.directional_shadow_blend_splits=true
    sun.light_angular_distance=.5
    sun.directional_shadow_split_1=.115
    sun.directional_shadow_split_2=.27
    sun.directional_shadow_split_3=.6

func airborne():
    windblown=ShaderMaterial.new();windblown.shader=preload('res://world/day/windblown.gdshader')
    windblown.set_shader_parameter('motes',preload('res://world/noise.png'))
    var quad:=QuadMesh.new();quad.size=Vector2.ONE;quad.material=windblown;meshes['Silt']=quad
    var random:=RandomNumberGenerator.new();random.seed=1498
    for i in 93:
        var p:=point(random.randf_range(27.,919.),random.randf_range(101.,478.))
        if road_distance(p)<24.:continue
        var h:=random.randf_range(2.9,7.2)
        batch('Silt',p+Vector3.UP*h*.39,Vector3(h*12.6,h,1.),0.,248.)

    # Short, ground-hugging veils cross the saddle in the prevailing wind.
    # They use the same clock as the shrubs (including pause and restart).
    for path in ['SA','AB','BC']:
        var a:Vector3=waypoint[path[0]];var b:Vector3=waypoint[path[1]]
        for j in 32:
            var p:=on_ground(a.lerp(b,random.randf())+Vector3(random.randf_range(-10.,10.),0.,random.randf_range(-10.,10.)))
            var h:=random.randf_range(.28,.71)
            batch('Silt',p+Vector3.UP*h*.36,Vector3(random.randf_range(8.7,19.9),h,1.),0.,248.)
func wind(t:float):
    windblown.set_shader_parameter('breeze',t)
    terrain.set_shader_parameter('breeze',t)
    for shader in shrubs:shader.set_shader_parameter('breeze',t)

func set_optic(f: float):
    var aiming:=f>.7
    if aiming==(profile==1):return
    profile=int(aiming)
    sun.directional_shadow_max_distance=865. if aiming else 112.
    sun.directional_shadow_split_1=.284 if aiming else .115
    sun.directional_shadow_split_2=.46 if aiming else .27
    sun.directional_shadow_split_3=.62 if aiming else .60
    sun.shadow_normal_bias=.42 if aiming else .87

func build_surface():
    terrain=ShaderMaterial.new();terrain.shader=preload('res://world/terrain.gdshader')
    var maps={'gravel':'sandy_gravel_02.jpg','gravel_n':'sandy_gravel_02_n.jpg','grit':'dry_ground_rocks.jpg','grit_n':'dry_ground_rocks_n.jpg','sand':'sand_03.jpg','sand_n':'sand_03_n.jpg','drainage':'day/drainage.png','masks':'basin.png','noise_map':'noise.png'}
    for param in maps: terrain.set_shader_parameter(param,load('res://world/'+maps[param]))
    terrain.set_shader_parameter('talus',preload('res://world/day/talus.jpg'))
    terrain.set_shader_parameter('beds',preload('res://world/day/beds.jpg'))
    var f:=FileAccess.open('res://world/tiles.dat',FileAccess.READ)
    var tile_no:=0
    while f.get_position()<f.get_length():
        var w:=f.get_32();var h:=f.get_32();var rev:=f.get_32()==1
        var key:=Vector2i(w,h)
        if not idx.has(key):
            var indices:=PackedInt32Array();indices.resize((w-1)*(h-1)*6)
            var i:=0
            for z in range(h-1):
                for x in range(w-1):
                    var p:=x+z*w
                    indices[i]=p;indices[i+1]=p+1;indices[i+2]=p+w
                    indices[i+3]=p+1;indices[i+4]=p+w+1;indices[i+5]=p+w
                    i+=6
            if rev:indices.reverse()
            idx[key]=indices
        var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX]=f.get_buffer(w*h*12).to_vector3_array()
        arrays[Mesh.ARRAY_NORMAL]=f.get_buffer(w*h*12).to_vector3_array()
        arrays[Mesh.ARRAY_INDEX]=idx[key]
        var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        var mesh:=MeshInstance3D.new();mesh.mesh=m;mesh.material_override=terrain
        mesh.name='Terrain_%03d'%tile_no;tile_no+=1
        mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(mesh)
    var shape:=HeightMapShape3D.new();shape.map_width=WIDTH;shape.map_depth=HEIGHT;shape.map_data=height
    barrier(Vector3.ZERO,shape)

func barrier(at:Vector3, shape:Shape3D) -> StaticBody3D:
    var body:=StaticBody3D.new();body.position=at
    var collider:=CollisionShape3D.new();collider.shape=shape;body.add_child(collider);add_child(body)
    return body

func closest(p:Vector3,x:Vector3,y:Vector3) -> Vector3:
    var s:=y-x
    return x+s*clampf((p-x).dot(s)/s.length_squared(),0.,1.)

func path_near(v:Vector3) -> Vector3:
    var near: Vector3=waypoint.S
    for t in ['SA','AB','BC']:
        var alt:=closest(v,waypoint[t[0]],waypoint[t[1]])
        if v.distance_squared_to(alt)<v.distance_squared_to(near):near=alt
    return near

func road_distance(v:Vector3) -> float:
    var d:=1e9;v.y=0
    for i in range(1,road.size()):
        d=minf(d,v.distance_squared_to(closest(v,road[i-1],road[i])))
    return sqrt(d)

func road_point(d:float) -> Vector3:
    d=clampf(d,0.,arc[-1]);var i:=1
    while i<arc.size()-1 and d>arc[i]:i+=1
    var t:=inverse_lerp(arc[i-1],arc[i],d)
    var p:=road[i-1].lerp(road[i],t)
    # Blend both tangents at every corner. Keep the convoy arc clock unchanged.
    if i>1 and d-arc[i-1]<7.:
        var spread:=7.-d+arc[i-1]
        p+=((road[i-2]-road[i-1]).normalized()+(road[i]-road[i-1]).normalized())*spread*spread/28.
    if i<road.size()-1 and arc[i]-d<7.:
        var spread:=7.-arc[i]+d
        p+=((road[i-1]-road[i]).normalized()+(road[i+1]-road[i]).normalized())*spread*spread/28.
    return on_ground(p)

func mat(hex:String,unlit:=false) -> StandardMaterial3D:
    var m:=StandardMaterial3D.new();m.albedo_color=Color(hex);m.roughness=.82
    if unlit:m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    return m

func part(parent:Node3D,p:Vector3,sz:Vector3,material:Material,angles:=Vector3.ZERO) -> MeshInstance3D:
    var box:=BoxMesh.new();box.size=sz
    var node:=MeshInstance3D.new();node.mesh=box;node.position=p;node.rotation=angles;node.material_override=material;parent.add_child(node)
    return node

func randf2(a:float,b:float) -> float:return rng.randf_range(a,b)

# A local, static contact mask on the playable ridge. Its pixels cover 12.5 cm.
# The render-only texture follows the sampled ground even at the edge of a rock.
func stamp_root(p:Vector3,radius:float,strength:float):
    var x:float=(p.x+356.)*8.-.5;var y:float=(p.z-160.)*8.-.5
    var r:=maxf(radius*8.,1.1)
    if x<r or x>=2560.-r or y<r or y>=1280.-r:return
    for j in range(floori(y-r)+1,ceili(y+r)):
        for i in range(floori(x-r)+1,ceili(x+r)):
            var w:=1.-((i-x)*(i-x)+(j-y)*(j-y))/(r*r)
            if w<=0.:continue
            var k:=j*2560+i
            contacts[k]=maxi(contacts[k],roundi(255.*strength*w*w))

# A coarse, static penumbra beneath the far brush, separate from the higher
# resolution shelf mask. It survives smaller shadow-map coverage at 300 m.
func basin_contact(p:Vector3,radius:float):
    var x:float=(p.x+480.)*4.-.5;var y:float=(p.z+360.)*4.-.5
    var r:=maxf(radius*3.6,1.45)
    if x<r or x>=3840.-r*2.7 or y<r*1.8 or y>=1728.-r:return
    for j in range(floori(y-r*1.53)+1,ceili(y+r)):
        for i in range(floori(x-r)+1,ceili(x+r*2.41)):
            var a:float=(i-x)/r;var b:float=(j-y)/r
            var t:=clampf(.54*a-.25*b,.0,1.)
            var w:=1.-pow(a-t*1.45,2.)-pow(b+t*.54,2.)
            if w<=0.:continue
            var index:=j*3840+i
            lee[index]=maxi(lee[index],roundi(249.*w*w*(1.-t*.62)))
func finish_contacts():
    var low:=Image.create_from_data(3840,1728,false,Image.FORMAT_R8,lee)
    low.generate_mipmaps();lee.clear()
    terrain.set_shader_parameter('footing',ImageTexture.create_from_image(low))
    var img:=Image.create_from_data(2560,1280,false,Image.FORMAT_R8,contacts)
    img.generate_mipmaps();contacts.clear()
    terrain.set_shader_parameter('roots',ImageTexture.create_from_image(img))

func batch(key:String,pos:Vector3,sz:Vector3,yaw:float,bucket:=100.):
    var group:=key+'/'+str(floori(pos.x/bucket))+'/'+str(floori(pos.z/bucket))
    if key=='Boulder':stamp_root(pos,1.79*maxf(sz.x,sz.z),.92)
    elif key=='Cliff':stamp_root(pos,1.42*sz.x,.81)
    elif key=='Chip':stamp_root(pos,.316*sz.x,.62)
    elif key.begins_with('Brush'):stamp_root(pos,.58*sz.x,.67)
    if key.begins_with('Brush') or key=='Shingle':basin_contact(pos,sz.x*.61)
    if not groups.has(group):groups[group]=[]
    groups[group].append(Transform3D(Basis(Vector3.UP,yaw).scaled_local(sz),pos))

func flush_batches():
    for k in groups:
        var key:String=k.get_slice('/',0)
        var transforms:Array=groups[k]
        var multi:=MultiMesh.new();multi.transform_format=MultiMesh.TRANSFORM_3D
        multi.mesh=meshes[key];multi.instance_count=transforms.size()
        for i in transforms.size():multi.set_instance_transform(i,transforms[i])
        var geo:=MultiMeshInstance3D.new();geo.multimesh=multi
        if key.begins_with('Pebble') or key=='Distant':geo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if key.begins_with('Pebble'):geo.visibility_range_end=48.;geo.visibility_range_end_margin=5.
        if key=='Silt':
            geo.extra_cull_margin=58.;geo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if key=='Chip':geo.visibility_range_end=49.
        if key=='Shingle':geo.extra_cull_margin=.32
        if key.begins_with('Flora'):
            var grass:=key.right(1).to_int()>=2
            geo.visibility_range_end=35. if grass else 63.
            geo.visibility_range_end_margin=6.
            geo.extra_cull_margin=.22
            if grass:geo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(geo)
    groups.clear()

func brush_mesh(i:int) -> Mesh:
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for a in [.12,1.18,2.16]:
        for pair in [Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(0,1),Vector2(1,0),Vector2(1,1)]:
            st.set_uv(pair);st.set_normal(Vector3(sin(a)*.27,.89,-cos(a)*.27).normalized())
            st.add_vertex(Vector3((pair.x-.5)*cos(a),(.913-pair.y)*(.92+.14*sin(a*3.)),(pair.x-.5)*sin(a)))
    var m:=ShaderMaterial.new();m.shader=preload('res://world/brush.gdshader')
    m.set_shader_parameter('plant',load('res://world/brush%d.png'%i))
    shrubs.append(m)
    st.set_material(m);return st.commit()

func safe_line(p:Vector3) -> bool:
    # Leave shelter on either side of the firing shelves, outside the main view cones.
    for a in [waypoint.A,waypoint.B]:
        var v:Vector3=p-a
        if v.z<=1. and v.z> -38. and v.x>v.z*1.12-2.6 and v.x< -v.z*2.4+2.6:return true
    return false

func boulder(p:Vector3,s:float,solid:bool):
    var sc:=Vector3(s*randf2(.90,1.46),s*randf2(.39,1.06),s*randf2(.68,1.43))
    var theta:=randf2(-PI,PI)
    var place:=p-Vector3.UP*sc.y*.44
    batch('Boulder',place,sc,theta,95.)
    if solid:
        var c:=ConvexPolygonShape3D.new()
        c.points=Transform3D(Basis(Vector3.UP,theta).scaled_local(sc),Vector3.ZERO)*boulder_hull
        barrier(place,c)
        occluders.append([place,sc])

func flake(index:int) -> ArrayMesh:
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var upper:=[];var edge:=[];var lower:=[]
    for i in 7:
        var angle:=TAU*float(i)/7.
        var p:=Vector3(cos(angle),0.,sin(angle))*(.47+.128*sin(angle*3.+index*4.3))
        edge.append(p+Vector3.UP*(.1*cos(angle*2.)))
        upper.append(p*.63+Vector3(.024,.46+.17*cos(angle+index),.09))
        lower.append(p*.77-Vector3.UP*.5)
    for i in 7:
        var j:=(i+1)%7
        for face in [[upper[i],upper[j],Vector3(.01,.58,.04)],[edge[i],edge[j],upper[i]],[edge[j],upper[j],upper[i]],[lower[i],lower[j],edge[i]],[lower[j],edge[j],edge[i]]]:
            for point in face:st.add_vertex(point)
    st.generate_normals();st.index();st.set_material(mat(['785b46','ac8867','594432'][index]));return st.commit()

func rocks_and_brush():
    for i in 3:
        var temp:Node3D=STONES[i].instantiate()
        var geo:MeshInstance3D=temp.find_children('*','MeshInstance3D',true,false)[0]
        var mesh:Mesh=geo.mesh
        if i==0:boulder_hull=mesh.create_convex_shape(true,true).points
        var material:StandardMaterial3D=mesh.surface_get_material(0).duplicate()
        material.albedo_color=Color('9eb4ca');material.roughness=.94;material.metallic=0.
        mesh.surface_set_material(0,material)
        meshes[['Boulder','Cliff','Chip'][i]]=mesh
        temp.free();meshes['Brush'+str(i)]=brush_mesh(i)
    for i in 3:
        meshes['Pebble'+str(i)]=flake(i)
    meshes['Shingle']=meshes.Pebble2
    meshes['Distant']=meshes.Chip
    for i in 135:
        var p:=point(randf2(127.,425.),randf2(538.,678.))
        var d:=path_near(p).distance_to(p)
        if d<4.1 or safe_line(p):continue
        var s:=randf2(.28,1.53)
        boulder(p,s,d<24.)
    for a in [waypoint.A,waypoint.B,waypoint.C]:
        for sign_x in [-1.,1.]:
            var p:=on_ground(a+Vector3(sign_x*4.3,0,-2.3))
            boulder(p,1.13,true)
            boulder(on_ground(p+Vector3(sign_x*1.5,0,.35)),.77,true)
    for i in 36:
        var centre:=point(randf2(12.,936.),randf2(28.,518.))
        if road_distance(centre)<54. or (centre.x< -80. and centre.z> -195.):continue
        for j in 7:
            var p:=on_ground(centre+Vector3(randf2(-19.,18.),0,randf2(-7.,7.)))
            boulder(p,randf2(.85,3.65),false)
    # Group eroded shelves with talus beneath; leave the eastern sightline open.
    for j in 46:
        var p:=point(randf2(319.,384.),randf2(460.,486.))
        var t:=randf2(.75,2.49)
        batch('Cliff',p-Vector3.UP*t*.32,Vector3(t,t*1.13,t),randf2(-.44,.47),95.)
    for j in 68:
        var p:=point(randf2(139.,395.),randf2(551.,658.))
        if path_near(p).distance_to(p)<5.5 or safe_line(p):continue
        var sc:=randf2(.39,.98)
        for k in 4:
            var pt:=on_ground(p+Vector3(randf2(-2.9,2.3),0,randf2(-1.65,1.77)))
            var w:=sc*randf2(.19,.96)
            if k==0:batch('Cliff',pt-Vector3.UP*.28,Vector3(w,.62*w,w),randf2(-PI,PI),90.)
            else:batch('Chip',pt-Vector3.UP*.13,Vector3.ONE*(w*3.9),randf2(-PI,PI),40.)
    for j in 318:
        var p:=point(randf2(148.,390.),randf2(545.,664.))
        if path_near(p).distance_to(p)<1.38:continue
        var sc:=randf2(.32,1.25)
        for k in 5:
            var pt:=on_ground(p+Vector3(randf2(-.94,.94),0,randf2(-.92,.82)))
            batch('Brush'+str(k%3),pt,Vector3(sc*.96,sc*randf2(.29,.78),sc),randf2(-PI,PI),85.)
    # Outcrops on the distant windward ridges.
    for j in 54:
        var p:=point(randf2(53.,936.),randf2(15.,113.))
        batch('Cliff',p-Vector3.UP*2.,Vector3(randf2(3.,8.),randf2(1.7,4.2),3.),randf2(-.55,.55),245.)
    for i in 6200:
        var is_near:=i>4600
        var p:=point(randf2(129.,406.) if is_near else randf2(50.,941.),randf2(531.,666.) if is_near else randf2(20.,540.))
        var s:=randf2(.20,1.12)
        if is_near and (path_near(p).distance_to(p)<1.8 or safe_line(p)):s*=.32
        if (not is_near and road_distance(p)<7.2) or (p.x> -85 and p.z>4 and p.z<70):continue
        var t:=rng.randi_range(0,2)
        batch('Brush'+str(t),p,Vector3(s,s*(.51 if t!=1 else .83),s),randf2(0.,6.28),152.)
    for i in 6100:
        var p:=point(randf2(161.,389.),randf2(557.,654.))
        var s:=randf2(.021,.162)*randf2(.23,1.)
        if i<495:batch('Chip',p-Vector3.UP*.025,Vector3.ONE*randf2(.13,.85),randf2(0.,6.28),28.)
        else:batch('Pebble'+str(i%3),p,Vector3(s,.39*s,.83*s),randf2(0.,6.28),32.)

# Jointed shelves grow along the strike of the ridge. The rock scan is
# instanced at three scales, with eroded toes on the downslope side. Use a
# separate seed to leave the original cover, route and spawns unchanged.
var beds:=0
var fragments:=0
func outcrops():
    var geology:=RandomNumberGenerator.new();geology.seed=783012
    for path in ['SA','AB','BC']:
        var a:Vector3=waypoint[path[0]];var b:Vector3=waypoint[path[1]]
        var bank:Vector3=(b-a).cross(Vector3.UP).normalized()
        for j in int(a.distance_to(b)*.155):
            var origin:=a.lerp(b,geology.randf())+bank*geology.randf_range(6.3,26.)*(1. if j%3 else -1.)
            var yaw:=geology.randf_range(-.51,.12)
            var axis:=Vector3.RIGHT.rotated(Vector3.UP,yaw)
            var flank:=axis.cross(Vector3.UP)
            var width:=geology.randf_range(.42,1.39)
            var shift:=geology.randf_range(-.25,.25)
            for i in range(-4,5):
                var p:=on_ground(origin+axis*(i*width*1.03)+flank*geology.randf_range(-.88,.86))
                var scale_m:=width*geology.randf_range(.73,1.11)*(1.-.12*absf(i))
                if path_near(p).distance_to(p)<4.9+scale_m or safe_line(p) or p.z<161.:continue
                if i%3==0 and p.distance_to(path_near(p))>8.:
                    # Same convex hull as the parent boulder. A low, broken
                    # overhang backs the smaller stones, off the main route.
                    var sz:=Vector3(1.41,.43+.049*i,1.03)*scale_m
                    var place:=p-Vector3.UP*(sz.y*.25)
                    batch('Boulder',place,sz,yaw,95.)
                    var c:=ConvexPolygonShape3D.new()
                    c.points=Transform3D(Basis(Vector3.UP,yaw).scaled_local(sz),Vector3.ZERO)*boulder_hull
                    barrier(place,c);occluders.append([place,sz]);beds+=1
                for k in 5:
                    var q:=on_ground(p+axis*geology.randf_range(-.78,.78)+flank*(.71-.43*k))
                    if safe_line(q) or q.distance_to(path_near(q))<4.6:continue
                    var w:=scale_m*geology.randf_range(.65,1.59)*(3.64 if k<2 else 1.73)
                    batch('Chip',q-Vector3.UP*w*.047,Vector3(w*1.36,w*.74,w),yaw+shift+geology.randf_range(-.34,.26),24.)
                    fragments+=1
    # Receding bands of fractured rock behind the road. The same low-cost
    # shingle mesh is also used for small groups at the base of the cliff.
    for i in 64:
        var origin:=point(geology.randf_range(13.,923.),geology.randf_range(13.,381.))
        if road_distance(origin)<43. or (origin.x< -66. and origin.z> -124.):continue
        var yaw:=geology.randf_range(-.35,.21)
        var along:=Vector3.RIGHT.rotated(Vector3.UP,yaw)
        var size_m:=geology.randf_range(1.28,4.8)
        for j in range(-6,7):
            var q:=on_ground(origin+along*(j*size_m*.88)+Vector3.BACK*geology.randf_range(-1.7,1.7))
            if road_distance(q)<36.:continue
            var r:=size_m*geology.randf_range(.66,1.51)*(1.03-.078*absf(j))
            if j%5==0:
                batch('Cliff',q-Vector3.UP*r*.33,Vector3(r*1.43,r*.57,r*.97),yaw,245.)
            else:
                # Real rough scan for the larger slabs seen through the sight.
                batch('Distant',q-Vector3.UP*.129*r,Vector3(4.4*r,2.61*r,2.84*r),yaw+.12*j,245.)
            basin_contact(q,r*1.32)
    print('WIND ledges: ',beds,' rooted beds / ',fragments,' fragments')

func finish_mat(hex:String,kind:int)->ShaderMaterial:
    var m:=ShaderMaterial.new();m.shader=preload('res://world/day/fixtures.gdshader')
    m.set_shader_parameter('grit',preload('res://world/noise.png'))
    m.set_shader_parameter('oxide',preload('res://world/rusty_metal_02.jpg'))
    m.set_shader_parameter('base',Color(hex));m.set_shader_parameter('kind',kind)
    return m

# One mesh for the conductors. Both endpoints meet the insulator caps.
func power_line(posts:Array,material:Material):
    var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);st.set_material(material)
    for k in range(1,posts.size()):
        for side in [-.44,.44]:
            var start:Vector3=posts[k-1]+Vector3(side,6.61,0.)
            var finish:Vector3=posts[k]+Vector3(side,6.61,0.)
            var x:=start.direction_to(finish).cross(Vector3.UP).normalized()
            var last:=start
            for j in range(1,11):
                var f:=float(j)/10.
                var end:=start.lerp(finish,f)-Vector3.UP*(3.72*f*(1.-f))
                for a in 4:
                    var u:Vector3=(cos(a*PI*.5)*x+sin(a*PI*.5)*Vector3.UP)*.016
                    var v:Vector3=(cos((a+1)*PI*.5)*x+sin((a+1)*PI*.5)*Vector3.UP)*.016
                    for vertex in [last+u,last+v,end+u,end+u,last+v,end+v]:st.add_vertex(vertex)
                last=end
    st.generate_normals();st.index()
    var cables:=MeshInstance3D.new();cables.mesh=st.commit();cables.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(cables)

func markers():
    var wood:=finish_mat('756248',1);var cream:=finish_mat('d9cdaf',0);var orange:=finish_mat('c55828',0)
    var steel:=finish_mat('4b4941',2);var bag:=finish_mat('665a3d',0);var solar:=finish_mat('394854',3)
    var posts:=[]
    for i in 3:
        var p:=point(457.+i*22,169.+i*10)
        part(self,p+Vector3.UP*3,Vector3(.44,6.,.48),steel)
        part(self,p+Vector3.UP*6.4,Vector3(9.,6.,.26),solar,Vector3(-.48,-.15,0))
    # Batch all pole fittings by finish for the long lens.
    var cap:=CylinderMesh.new();cap.top_radius=.065;cap.bottom_radius=.069;cap.height=.19;cap.radial_segments=8;cap.rings=0;cap.material=steel
    meshes['Insulator']=cap
    for i in range(30,925,42):
        var p:=road_point(i);p=on_ground(p-Vector3(0,0,8));posts.append(p)
        part(self,p+Vector3.UP*3.3,Vector3(.115,6.95,.115),wood)
        part(self,p+Vector3.UP*6.39,Vector3(1.14,.09,.093),steel)
        for sign_x in [-.44,.44]:batch('Insulator',p+Vector3(sign_x,6.521,0.),Vector3.ONE,0.,310.)
    power_line(posts,mat('282524'))
    for letter in ['A','B','C']:
        var p:Vector3=waypoint[letter]+{'A':Vector3(1.51,0,1.82),'B':Vector3(-2.1,0,1.71),'C':Vector3(.99,0,.34)}[letter]
        p=on_ground(p)
        var tall:bool=letter=='C'
        for i in (9 if tall else 4):
            var l:=.78 if tall else .48
            part(self,p+Vector3.UP*(l*i+l*.5),Vector3(.094,l,.094),orange if i%2==0 else cream)
        if tall:
            part(self,p+Vector3.UP*.156,Vector3(.42,.30,.38),steel)
            for side in [-1.,1.]:
                part(self,p+Vector3(.0,3.95,side*.096),Vector3(.034,4.85,.042),wood)
                part(self,p+Vector3(.03,1.37,side*.087),Vector3(.33,.53,.12),steel)
                part(self,p+Vector3(.03,1.47,side*.156),Vector3(.23,.097,.028),mat('76c7a2',true))
                for j in 4:part(self,p+Vector3(-.053+j*.051,1.31,side*.157),Vector3(.022,.061,.015),cream)
            for j in 3:part(self,p+Vector3.UP*(5.7+.38*j),Vector3(1.79-j*.33,.048,.062),steel)
            pole_light=part(self,p+Vector3.UP*7.1,Vector3(.17,.18,.17),mat('ffc57a',true))
        else:
            part(self,p+Vector3(.217,1.65,0),Vector3(.41,.259,.03),orange)
            part(self,p+Vector3(.23,1.65,.016),Vector3(.335,.184,.009),steel)
            for side in [-1.,1.]:
                part(self,p+Vector3(.23+.042*side,1.65,.023),Vector3(.129,.033,.008),cream,Vector3(0.,0.,side*.52))
            for y in [.096,1.49,1.815,1.924]:part(self,p+Vector3.UP*y,Vector3(.118,.043,.118),steel)
        var c:=on_ground(p+Vector3(.52,0,.05))
        caches[letter]=c
        part(self,c+Vector3.UP*.248,Vector3(.86,.48,.57),bag)
        part(self,c+Vector3.UP*.474,Vector3(.907,.085,.61),wood)
        for sx in [-.271,.271]:part(self,c+Vector3(sx,.26,0),Vector3(.056,.528,.64),steel)
        for z in [-.292,.292]:
            part(self,c+Vector3(.0,.349,z),Vector3(.189,.034,.025),steel)
            for sign_x in [-1.,1.]:part(self,c+Vector3(.27*sign_x,.385,1.12*z),Vector3(.094,.122,.026),steel)
        var box:=BoxShape3D.new();box.size=Vector3(1.33,.52,.65);barrier(c+Vector3(-.18,.26,0),box)
    for label in ['SA','AB','BC']:
        var start_pos:Vector3=waypoint[label[0]];var end_pos:Vector3=waypoint[label[1]]
        var dir:Vector3=(end_pos-start_pos).normalized();var right:=dir.cross(Vector3.UP)
        for k in range(1,7):
            var p:=on_ground(start_pos.lerp(end_pos,k/7.)+right*3.1)
            part(self,p+Vector3.UP*.282,Vector3(.083,.62,.079),wood)
            part(self,p+Vector3.UP*.591,Vector3(.092,.12,.088),orange)
