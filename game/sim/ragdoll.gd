extends Node3D
## Jolt only takes ownership on a knockdown. Preserve every rigid mesh's pose
## relative to its collision body, including non-uniform sleeve deformation.
const OUTSIDE=4
const TRUCK=8
const CAB=16
const GEAR=32
var bodies:Array[RigidBody3D]=[]
var attachments:=[]
var links:=[]
var actor
var pelvis:PhysicsBody3D
var torso:RigidBody3D
var skull:RigidBody3D
var loose:RigidBody3D
var inside:=false
var mount:Transform3D
var elapsed:=0.
var dust:=false
var peak_error:=0.
var peak_belt_error:=0.
var start:Vector3
var at_rest:=false
var quiet:=0.
var sample_time:=0.
var sampled_position:Vector3
var sampled_up:Vector3
var surface:=PhysicsMaterial.new()

static func collide(parent:PhysicsBody3D,shape:Shape3D,at:=Vector3.ZERO):
    var c:=CollisionShape3D.new();c.shape=shape;c.position=at;parent.add_child(c)

static func box(dimensions:Vector3)->BoxShape3D:
    var s:=BoxShape3D.new();s.size=dimensions;return s

static func hull(model:Node3D)->AnimatableBody3D:
    # A moving seat anchor and coarse bodywork. Only fallen actors and their
    # dropped gear see this layer. The rifle and visibility rays use layer 1.
    var shell:=AnimatableBody3D.new();shell.name='Chassis'
    shell.sync_to_physics=false;shell.collision_layer=TRUCK;shell.collision_mask=0
    collide(shell,box(Vector3(4.68,.91,1.78)),Vector3(0,.734,0))
    collide(shell,box(Vector3(1.39,.63,1.72)),Vector3(.41,1.49,0))
    collide(shell,box(Vector3(1.49,.76,1.5)),Vector3(-1.27,1.51,0))
    model.add_child(shell)
    return shell

func dynamic(label:String,pose:Transform3D,shape:Shape3D,kg:float)->RigidBody3D:
    var body:=RigidBody3D.new();body.name=label;body.mass=kg
    body.collision_layer=CAB if inside else OUTSIDE
    body.collision_mask=0 if inside else 1|TRUCK|OUTSIDE
    body.physics_material_override=surface
    body.linear_damp=.48 if inside else .24;body.angular_damp=4.3 if inside else 2.2
    body.transform=pose.orthonormalized();collide(body,shape)
    # The body shapes overlap at the garment seams in the starting pose.
    # Ward off initial separation impulses. Other guards remain collidable.
    for other in bodies:body.add_collision_exception_with(other)
    add_child(body);bodies.append(body)
    return body

func segment(label:String,a:Vector3,b:Vector3,r:float,kg:float)->RigidBody3D:
    var shape:=CapsuleShape3D.new();shape.radius=r
    shape.height=maxf(2.*r+.002,a.distance_to(b)+r*.65)
    var align:=Basis(Quaternion(Vector3.UP,(b-a).normalized()))
    return dynamic(label,Transform3D(align,(a+b)*.5),shape,kg)

func attach(body:PhysicsBody3D,mesh:Node3D):
    attachments.append([body,mesh,body.global_transform.affine_inverse()*mesh.global_transform])

func joint(a:PhysicsBody3D,b:PhysicsBody3D,pos:Vector3,axis:Vector3,limits:Vector2,hinge:=false):
    var j:Joint3D
    var basis_at:Basis
    if hinge:
        var h:=HingeJoint3D.new()
        h.set_flag(HingeJoint3D.FLAG_USE_LIMIT,true)
        h.set_param(HingeJoint3D.PARAM_LIMIT_LOWER,limits.x)
        h.set_param(HingeJoint3D.PARAM_LIMIT_UPPER,limits.y)
        j=h;basis_at=Basis(Quaternion(Vector3.BACK,axis.normalized()))
    else:
        var c:=ConeTwistJoint3D.new()
        c.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN,limits.x)
        c.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN,limits.y)
        j=c;basis_at=Basis(Quaternion(Vector3.RIGHT,axis.normalized()))
    j.transform=Transform3D(basis_at,pos)
    add_child(j);j.node_a=j.get_path_to(a);j.node_b=j.get_path_to(b)
    links.append([a,b,a.to_local(pos),b.to_local(pos)])

func arm(i:int):
    var shoulder:Vector3=actor.sleeves[i].global_position
    var elbow:Vector3=actor.forearms[i].global_position
    var hand:Vector3=actor.gloves[i].global_position
    var upper:=segment('UpperArm%d'%i,shoulder,elbow,.077,2.52)
    var fore:=segment('Forearm%d'%i,elbow,hand,.064,1.93)
    attach(upper,actor.sleeves[i]);attach(fore,actor.forearms[i]);attach(fore,actor.gloves[i])
    var axis:Vector3=(elbow-shoulder).cross(hand-elbow)
    if axis.length_squared()<.00001:axis=actor.global_basis.x
    joint(torso,upper,shoulder,elbow-shoulder,Vector2(.43,.33) if inside else Vector2(1.36,.97))
    var flex:float=(elbow-shoulder).angle_to(hand-elbow)
    joint(upper,fore,elbow,axis,Vector2(-minf(1.85,flex),maxf(.14,2.46-flex)),true)

func leg(i:int):
    var hip:Vector3=actor.thighs[i].global_position
    var knee:Vector3=actor.shins[i].global_position
    var foot:Vector3=actor.feet[i].global_position
    var thigh:=segment('Thigh%d'%i,hip,knee,.099,8.42)
    var shin:=segment('Shin%d'%i,knee,foot,.08,4.33)
    var boot:Transform3D=actor.feet[i].global_transform.orthonormalized()
    var sole:=dynamic('Boot%d'%i,boot.translated_local(Vector3(0.,-.027,-.052)),box(Vector3(.15,.16,.277)),1.84)
    attach(thigh,actor.thighs[i]);attach(shin,actor.shins[i]);attach(sole,actor.feet[i])
    joint(pelvis,thigh,hip,knee-hip,Vector2(1.02,.48))
    var axis:Vector3=(knee-hip).cross(foot-knee)
    if axis.length_squared()<.00001:axis=-actor.global_basis.x
    var flex:float=(knee-hip).angle_to(foot-knee)
    joint(thigh,shin,knee,axis,Vector2(-flex-.035,maxf(.12,2.39-flex)),true)
    joint(shin,sole,foot,foot-knee,Vector2(.53,.31))

func start_physics(person,anchor:AnimatableBody3D,velocity:Vector3,push:Vector3,variation:float):
    actor=person;inside=anchor!=null
    surface.friction=.92;surface.bounce=.055
    var hip:Vector3=actor.jacket.global_position
    var spine:Basis=actor.jacket.global_basis.orthonormalized()
    var neck:Vector3=actor.hood.global_position
    var head:Vector3=actor.hood.to_global(Vector3(0.,.15,-.026))
    if inside:
        anchor.force_update_transform()
        pelvis=anchor
        mount=anchor.global_transform.affine_inverse()*actor.global_transform
    else:
        pelvis=dynamic('Pelvis',Transform3D(actor.global_basis,hip),box(Vector3(.377,.21,.285)),12.63)
    torso=dynamic('Torso',Transform3D(spine,hip.lerp(neck,.49)),box(Vector3(.42,.479,.344)),22.8)
    attach(torso,actor.jacket)
    joint(pelvis,torso,hip,spine.y,Vector2(.78,.32) if inside else Vector2(.59,.46))
    var helmet:=SphereShape3D.new();helmet.radius=.139 if inside else .154
    skull=dynamic('Head',Transform3D(spine,head),helmet,5.06)
    attach(skull,actor.hood);joint(torso,skull,neck,head-neck,Vector2(.61,.46))
    for j in 2:
        arm(j)
        if not inside:leg(j)
    if not inside:
        # Separate loose equipment cannot keep a hand pinned after a fall.
        var grip:Transform3D=actor.rifle.global_transform.orthonormalized()
        loose=dynamic('DroppedRifle',grip.translated_local(Vector3(.209,.0,.0)),box(Vector3(1.366,.158,.085)),3.87)
        loose.collision_layer=GEAR;loose.collision_mask=1|TRUCK
        loose.continuous_cd=true;attach(loose,actor.rifle)
    start=torso.position;sampled_position=start;sampled_up=torso.basis.y
    var axis:=Vector3.UP.cross(push).normalized()
    for body in bodies:
        body.linear_velocity=velocity
        var height:=clampf((body.position.y-hip.y)+.61,.17,1.24)
        body.apply_central_impulse(body.mass*push*height)
        body.angular_velocity=axis*(1.46+variation*.37)+Vector3.UP*(variation*.6)
    if not inside:
        torso.apply_impulse(push*5.2,Vector3(.093*variation,.135,0.))
        loose.linear_velocity+=Vector3(variation*.74,.36,.53)
        loose.angular_velocity+=Vector3(3.4,2.1*variation,1.7)
    else:
        torso.angular_velocity+=spine.x*(-1.56+variation*.47)
    sync_pose()

func sync_pose():
    # On a moving cab the gameplay tick has already advanced the chassis one
    # frame beyond the last integrated Jolt state. Attach to this tick's lap
    # belt, preserving the actual angular solution and every relative offset.
    var adjust:=Vector3.ZERO
    if inside:
        actor.global_transform=pelvis.global_transform*mount
        var belt:Array=links[0]
        adjust=pelvis.to_global(belt[2])-torso.to_global(belt[3])
    else:actor.global_position=pelvis.global_position-Vector3.UP*.165
    for binding in attachments:
        var transform_at:Transform3D=binding[0].global_transform*binding[2]
        binding[1].global_transform=transform_at.translated(adjust)
    actor.skin.apply(actor)

func belt_error()->float:
    if not inside:return 0.
    return actor.jacket.global_position.distance_to(pelvis.to_global(links[0][2]))

func gap()->float:
    var separation:=0.
    for link in links:
        var p:Vector3=link[0].to_global(link[2])
        separation=maxf(separation,p.distance_to(link[1].to_global(link[3])))
    return separation

func advance(dt:float,land,fx):
    elapsed+=dt
    if not at_rest:sync_pose()
    if elapsed<2.:peak_belt_error=maxf(peak_belt_error,belt_error())
    if elapsed>1.35 and elapsed-dt<=1.35:
        for b in bodies:
            b.linear_damp=2.8;b.angular_damp=7.3
    var resting:=true
    for body in bodies:
        if not body.sleeping and (body.linear_velocity.length_squared()>.034 or body.angular_velocity.length_squared()>.59):
            resting=false;break
    sample_time+=dt
    if sample_time>.21:
        if torso.position.distance_to(sampled_position)>.024 or torso.basis.y.distance_to(sampled_up)>.063:resting=false
        sampled_up=torso.basis.y;sampled_position=torso.position;sample_time=0.
    quiet=quiet+dt if resting else 0.
    if elapsed>1.55 and quiet>.44 and not at_rest:
        for body in bodies:
            body.linear_velocity=Vector3.ZERO;body.angular_velocity=Vector3.ZERO;body.sleeping=true
        at_rest=true
    if not resting:
        if at_rest:sync_pose()
        at_rest=false
    if inside or dust:return
    var below:Vector3=land.on_ground(torso.global_position)
    if elapsed>.18 and torso.global_position.y-below.y<.38:
        dust=true;fx.trail(below,torso.linear_velocity)
