extends RefCounted
## Indexed Poly Haven meshes. The files preserve the local spacing of blade
## clusters and branches; one material is shared by each species.
const LEAF=preload('res://world/day/leaf.gdshader')
const SIZE:=[.419,.306,.149,.093,.151]
var dice:=RandomNumberGenerator.new()
var ground
var density:=[0,0]

func build(world):
    ground=world;dice.seed=2305436
    var material:=[]
    for i in 2:
        var sh:=ShaderMaterial.new();sh.shader=LEAF
        sh.set_shader_parameter('atlas',preload('res://world/day/grass.png') if i else preload('res://world/day/bush.png'))
        sh.set_shader_parameter('blade',bool(i));world.shrubs.append(sh);material.append(sh)
    var f:=FileAccess.open('res://world/day/plants.dat',FileAccess.READ)
    # Release builds strip assert expressions. Always consume the file header.
    var magic:=f.get_buffer(4).get_string_from_ascii();var count:=f.get_32()
    if magic!='SWP1' or count!=5:
        push_error('Invalid vegetation file');return density
    for j in 5:
        var k:=f.get_32();var nv:=f.get_32();var ni:=f.get_32()
        var data:=f.get_buffer(nv*36).to_float32_array()
        var pts:=PackedVector3Array();var normals:=PackedVector3Array();var tex:=PackedVector2Array();var tint:=PackedColorArray()
        for i in nv:
            var a:=i*9
            var v:=Vector3(data[a],data[a+1],data[a+2]);pts.append(v)
            normals.append(Vector3(data[a+3],data[a+4],data[a+5]))
            tex.append(Vector2(data[a+6],data[a+7]))
            tint.append(Color(clampf(v.y/SIZE[j],0.,1.),data[a+8],0.,1.))
        var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX]=pts;arrays[Mesh.ARRAY_NORMAL]=normals
        arrays[Mesh.ARRAY_TEX_UV]=tex;arrays[Mesh.ARRAY_COLOR]=tint
        arrays[Mesh.ARRAY_INDEX]=f.get_buffer(ni*4).to_int32_array()
        var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);mesh.surface_set_material(0,material[k])
        world.meshes['Flora'+str(j)]=mesh
    f.close()
    # Position stands relative to the path so bare sections alternate with
    # clusters. Preserve the shoulder clearances, trail and camera corridors.
    for pair in ['SA','AB','BC']:
        var start:Vector3=world.waypoint[pair[0]];var finish:Vector3=world.waypoint[pair[1]]
        var right:Vector3=(finish-start).cross(Vector3.UP).normalized()
        for i in int(start.distance_to(finish)*1.85):
            var dist:float=1.18+pow(dice.randf(),1.7)*17.
            var p:=start.lerp(finish,dice.randf())+right*dist*(1. if i%2==0 else -1.)
            if i%3==0 and dist>2.5 and not world.safe_line(p):
                plant(p,i%2,uniform(1.25,2.76))
                if i%4==0:plant(offset(p,1.3),1,uniform(.81,1.72))
            for k in dice.randi_range(2,6):plant(offset(p,.97),dice.randi_range(2,4),uniform(.86,2.49))
    # Additional low, wind-combed patches on grit at the trail margin.
    for pair in ['SA','AB','BC']:
        var a:Vector3=world.waypoint[pair[0]];var b:Vector3=world.waypoint[pair[1]]
        var right:Vector3=(b-a).cross(Vector3.UP).normalized()
        for k in int(a.distance_to(b)*1.28):
            var q:Vector3=a.lerp(b,dice.randf())+right*uniform(1.9,12.)*(1. if k%2 else -1.)
            var s:=uniform(.44,1.13)
            for j in 4:
                var foot:=offset(q,.54*s)
                if foot.distance_to(world.path_near(foot))<1.57:continue
                var key:='Brush'+str(j%3)
                world.batch(key,foot,Vector3(.83*s,s*uniform(.19,.51),.85*s),uniform(0.,TAU),71.)
            for j in 6:
                var stone:=offset(q,1.16*s);var w:=uniform(.037,.219)*s
                world.batch('Pebble'+str(j%3),stone,Vector3(w,.44*w,1.13*w),uniform(-PI,PI),32.)
    # Low scrub and the coarser windbreaks across the basin, away from the road.
    dice.seed=49277
    for i in 712:
        var centre:Vector3=world.point(uniform(37.,916.),uniform(45.,528.))
        if world.road_distance(centre)<12. or (centre.x> -85 and centre.z>4 and centre.z<70):continue
        var span:float=uniform(.69,1.60)
        for j in 6:
            var q:=offset(centre,uniform(1.5,7.));var s:=uniform(.44,1.42)*span
            world.batch('Brush'+str(j%3),q,Vector3(s*1.55,.66*s,s),uniform(0.,TAU),140.)
    for pos in range(0,900,3):
        var p:Vector3=world.road_point(pos)+Vector3(uniform(-.95,.95),0.,uniform(4.36,8.60)*(-1. if pos%2 else 1.))
        p=world.on_ground(p)
        if world.road_distance(p)<4.3:continue
        for k in 3:
            var s:=uniform(.28,.86);world.batch('Brush'+str(k),offset(p,.51),Vector3(s,.44*s,s),uniform(-PI,PI),95.)
    # Sparse windward crests, dense lee patches and shorter companions.
    # Seed these after the original cover; avoid drawing a regular spacing.
    dice.seed=820131
    for pair in ['SA','AB','BC']:
        var a:Vector3=world.waypoint[pair[0]];var b:Vector3=world.waypoint[pair[1]]
        var normal:Vector3=(b-a).cross(Vector3.UP).normalized()
        for k in int(a.distance_to(b)*.137):
            var p:=a.lerp(b,dice.randf())+normal*uniform(2.1,14.3)*(1. if k%3 else -1.)
            var tuft:=uniform(.75,1.93)
            for j in dice.randi_range(3,6):
                var q:=offset(p,1.28)
                plant(q,dice.randi_range(0,1),tuft*uniform(.64,1.34))
                for i in dice.randi_range(2,5):
                    var foot:=q+Vector3(uniform(.12,2.),0.,uniform(-.71,.17))
                    plant(foot,dice.randi_range(2,4),tuft*uniform(.42,1.37))
    margins(world)
    print('DAY cover: ',density[0],' shrubs / ',density[1],' grass clumps')
    return density

func uniform(a:float,b:float)->float:return dice.randf_range(a,b)
func offset(p:Vector3,r:float)->Vector3:
    return ground.on_ground(p+Vector3(uniform(-r,r),0.,uniform(-r,r)))

func plant(p:Vector3,k:int,sc:float):
    var grass:=k>=2
    var q:Vector3=ground.on_ground(p)
    var d:float=q.distance_to(ground.path_near(q))
    if d<(.74 if grass else 2.04):return
    if grass and d<1.8:sc*=.57
    if ground.safe_line(q):
        if not grass:return
        sc*=.57
    var lee:=.5+.31*sin(.71*q.x+.075*q.z)+.19*cos(q.z*.42-q.x*.27)
    sc*=lerpf(.67,1.15,lee)
    var radius:=sc*(.079 if grass else .242)
    ground.stamp_root(q,radius*1.6,.48 if grass else .86)
    q.y-=.009+sc*(.005 if grass else .022)
    ground.batch('Flora'+str(k),q,Vector3(sc*1.32,sc,sc*1.22),uniform(0.,TAU),32.)
    density[int(grass)]+=1

# Low talus and brush. A second random stream keeps the original cover and
# the gameplay collision exactly where they were before decoration.
func margins(world):
    dice.seed=843915
    for path in ['SA','AB','BC']:
        var a:Vector3=world.waypoint[path[0]];var b:Vector3=world.waypoint[path[1]]
        var side:Vector3=(b-a).cross(Vector3.UP).normalized()
        for j in int(a.distance_to(b)*2.4):
            var p:Vector3=world.on_ground(a.lerp(b,dice.randf())+side*uniform(-4.3,4.3))
            var s:=uniform(.046,.193)
            if p.distance_to(world.path_near(p))<1.3:s*=.52
            for i in 11:
                var q:=offset(p,uniform(.22,1.44));var w:=s*uniform(.15,1.1)
                world.batch('Pebble'+str(i%3),q,Vector3(w,.52*w,1.27*w),uniform(-PI,PI),32.)
        # The sampled scan is 55 cm long. Partially bury each stone, lining
        # clusters up with the ledges. Retain clear lanes at the shooting posts.
        for j in int(a.distance_to(b)*.31):
            var p:Vector3=world.on_ground(a.lerp(b,dice.randf())+side*uniform(4.,20.)*(1. if j%2 else -1.))
            for k in 8:
                var q:=offset(p,1.99)
                if world.safe_line(q) or q.distance_to(world.path_near(q))<3.6:continue
                var w:=uniform(.32,2.24)
                world.batch('Chip',q-Vector3.UP*.038*w,Vector3(w*1.48,w*.85,w),uniform(-.58,.49),40.)
    # Roadside brush is seen at long focal lengths. Vary crown width and
    # density, leave bare patches in the dry channels and clear the road.
    for i in 2940:
        var q:Vector3=world.road_point(uniform(21.,903.))
        q=world.on_ground(q+Vector3(0.,0.,uniform(6.,84.)*(-1. if i%4 else 1.)))
        if world.road_distance(q)<5.1:continue
        var s:=uniform(.28,1.25);var kind:=dice.randi_range(0,2)
        if i%3==0:
            world.batch('Brush'+str(kind),q,Vector3(1.13*s,.79*s,s),uniform(0.,TAU),140.)
        else:
            var r:=s*uniform(.061,.32)
            world.batch('Shingle',q,Vector3(r,.72*r,1.17*r),uniform(-PI,PI),110.)
