extends Node3D
## World-space smoke volumes, physical debris and a bounded particle pool.
const SOOT=[preload('res://world/soot0.png'),preload('res://world/soot1.png'),preload('res://world/soot2.png')]
const FIRE=[preload('res://world/flame0.png'),preload('res://world/flame1.png'),preload('res://world/flame2.png')]
var smoke=preload('res://world/day/smoke.gd').new()
const DUST=preload('res://world/dust.png')
const SHADE=preload('res://world/shadow.png')
var sprites:Array[Sprite3D]=[]
var cursor:=0
var active:Array=[]
var explosions:Array=[]
var clock:=0.
var land
var low:=false
var seed_rng:=RandomNumberGenerator.new()
var rows:=[]
var trail_t:=0.

func setup(basin):
    land=basin;seed_rng.seed=33623
    smoke.load_fields()
    for i in 128:
        var s:=Sprite3D.new();s.texture=DUST;s.visible=false;s.billboard=BaseMaterial3D.BILLBOARD_ENABLED
        s.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        s.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
        add_child(s);sprites.append(s)

func suspend(paused:bool):
    # Keep the velocity through pause. The mission clock already gates the sprites.
    for body in rows:
        if paused and not body.freeze:
            body.set_meta('flight',[body.linear_velocity,body.angular_velocity,body.sleeping])
            body.freeze=true
        elif not paused and body.freeze and body.has_meta('flight'):
            var saved:Array=body.get_meta('flight')
            body.freeze=false;body.linear_velocity=saved[0];body.angular_velocity=saved[1];body.sleeping=saved[2]
            body.remove_meta('flight')
func reset():
    clock=0.;trail_t=0.;cursor=0;seed_rng.seed=33623
    for slot in ['smoke0','smoke1','flash0','flash1']:land.terrain.set_shader_parameter(slot,Vector4.ZERO)
    for item in explosions:item.root.queue_free()
    for s in sprites:s.visible=false
    for obj in rows:obj.queue_free()
    rows.clear();active.clear();explosions.clear()

func r(a:float,b:float) -> float:return seed_rng.randf_range(a,b)

func puff(pos:Vector3,vel:Vector3,width:float,life:float,initial:Color,kind:=0):
    # Prefer free slots so a train of rolling dust cannot cut off a long plume.
    for trial in sprites.size():
        if not sprites[cursor].visible:break
        cursor=(cursor+1)%sprites.size()
    var s:Sprite3D=sprites[cursor];cursor=(cursor+1)%sprites.size()
    # Recycled slots must have only one owner, including for overlapping blasts.
    if s.visible:
        for i in active.size():
            if active[i][0]==s:active.remove_at(i);break
    s.texture=DUST if kind==0 else (SOOT[cursor%3] if kind==1 else FIRE[cursor%3])

    s.visible=true;s.position=pos;s.pixel_size=width/512.*.25;s.modulate=initial
    s.flip_h=cursor%2==0;s.render_priority=1 if kind==2 else 0
    active.append([s,clock,life,pos,vel,width,initial,kind])

func ground_shadow(parent:Node3D,pos:Vector3,size:Vector2,alpha:=.62) -> MeshInstance3D:
    var node:=MeshInstance3D.new();var q:=PlaneMesh.new();q.size=size
    var material:=StandardMaterial3D.new();material.albedo_color=Color(.044,.026,.015,alpha)
    material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.albedo_texture=SHADE
    material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;material.no_depth_test=false
    q.material=material;node.mesh=q;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(node);node.position=pos;return node

func trail(pos:Vector3,vel:Vector3,large:=false):
    var color:=Color(.92,.802,.638,.51 if large else .38)
    puff(pos+Vector3.UP*.13,Vector3(.35,.389,.06)+vel*.083,4.68 if large else 1.12,2.97 if large else .82,color)

func impact(p:Vector3,hot:bool,cloth:=false):
    # Small dust and fibre puffs separate a hit on fabric from a hot flash
    # on a vehicle. Only overload can create a sustained fire.
    var tan:=Color(.77,.636,.468,.39) if cloth else Color(.86,.714,.52,.53)
    for i in 4:
        var velocity:=Vector3(r(-.42,.42),r(.32,1.33),r(-.36,.36))
        if cloth:velocity*=.58
        puff(p,velocity,r(.34,.64) if cloth else r(.46,.98),.46 if cloth else .79,tan)
    if hot and not cloth and not low:
        puff(p,Vector3(0,.16,0.),.22,.078,Color(2.18,1.47,.67,.69),2)

func vent(p:Vector3):
    for i in 4:puff(p,Vector3(r(.12,.37),r(.66,1.28),r(-.22,.1)),2.13,r(1.3,2.38),Color(.66,.69,.74,.45),1)

func blast(p:Vector3)->Dictionary:
    var root:=Node3D.new();add_child(root);root.position=p
    var light:=OmniLight3D.new();root.add_child(light);light.light_color=Color('ff9744');light.omni_range=23.;light.position.y=2.;light.light_energy=0.
    explosions.append({'time':clock,'root':root,'lamp':light,'last':-1.,'pos':p,'velocity':Vector3.ZERO,'fuel':null})
    ground_shadow(root,Vector3.UP*.029,Vector2(10.,7.),.89)
    # Bent panels, snapped supports, lens bezels and small steel fittings. The
    # collision proxy encloses each fragment. Only the terrain stops them.
    for i in 13:
        var body:=RigidBody3D.new();body.collision_layer=0;body.collision_mask=1
        var c:=CollisionShape3D.new();var shape:=BoxShape3D.new()
        var panel:=i%4==0;var ring:=i%4==2
        var dim:=Vector3(r(.31,.81),.049,r(.17,.46)) if panel else Vector3(r(.13,.62),r(.034,.097),r(.047,.104))
        if ring:dim=Vector3(.237,.061,.237)
        shape.size=dim;c.shape=shape;body.add_child(c)
        if ring:
            var mesh:=TorusMesh.new();mesh.inner_radius=.068;mesh.outer_radius=.118;mesh.rings=14;mesh.ring_segments=6
            var hoop:=MeshInstance3D.new();hoop.mesh=mesh;hoop.material_override=land.mat('504941');body.add_child(hoop)
        else:
            land.part(body,Vector3.ZERO,dim,land.mat(['774930','241f1c','706453','45403a'][i%4]))
        var a:=TAU*(i+r(-.28,.28))/13.
        var dir:=Vector3(cos(a),0.,sin(a))
        add_child(body);rows.append(body);body.position=p+Vector3.UP*r(1.02,1.77)+dir*.71
        body.rotation=Vector3(r(-2.,2.),a,r(-1.,1.))
        body.linear_velocity=dir*r(7.6,18.4)+Vector3.UP*r(4.3,13.7)
        body.angular_velocity=Vector3(r(-11.,11.),r(-12.,12.),r(-8.,9.))
        body.continuous_cd=true

    var e:Dictionary=explosions[-1]
    e.crown=smoke.make(root,0);e.column=smoke.make(root,1);e.dust=smoke.skirt(root);smoke.step(e,0.,low)
    return explosions[-1]

func obscure(a:Vector3,b:Vector3) -> bool:
    for e in explosions:
        var age:float=clock-e.time
        if age>.35 and age<30.:
            var p:Vector3=e.pos+Vector3(2.2,4.,-.85)
            if Geometry3D.get_closest_point_to_segment(p,a,b).distance_to(p)<5.:return true
    return false

func advance(dt:float):
    clock+=dt
    for slot in explosions.size():
        var e:Dictionary=explosions[slot]
        var age:float=clock-e.time
        if age>54.+dt:continue
        e.lamp.global_position=e.pos+Vector3.UP*1.87
        var burst:=0. if low else exp(-maxf(0.,age-.017)*35.)
        e.lamp.light_energy=0. if low else 94.*burst+42.*pow(clampf(1.-age/1.52,0.,1.),2.)
        var ignition:Vector3=e.root.position
        land.terrain.set_shader_parameter('flash0' if slot==0 else 'flash1',Vector4(ignition.x,ignition.z,age,burst if age<.32 else 0.))
        if e.fuel!=null:
            e.fuel.volume_db=-9.-55.*smoothstep(14.,23.,age)
            if age>23.:e.fuel.stop();e.fuel=null
        smoke.step(e,age,low)
        var strength:=smoothstep(.14,.57,age)*(1.-smoothstep(25.,54.,age))
        var src:Vector3=e.pos
        land.terrain.set_shader_parameter('smoke0' if slot==0 else 'smoke1',Vector4(src.x,src.z,age,strength))
    for i in range(active.size()-1,-1,-1):
        var item:Array=active[i];var s:Sprite3D=item[0]
        var age:float=clock-item[1];var t:float=age/item[2]
        if t>=1.:
            s.visible=false;active.remove_at(i);continue
        s.position=item[3]+item[4]*age
        s.pixel_size=item[5]/512.*(.26+.90*sqrt(t))
        var col:Color=item[6];col.a*=1.-smoothstep(.11,1.,t)
        s.modulate=col
