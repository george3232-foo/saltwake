extends RefCounted
## A short rigid chassis simulation in the road frame. Mass is divided out of
## the spring forces; four vertical tyre contacts apply torque about the COM.
## One tick owner makes pause, retries and uncapped rendering deterministic.
const HUBS=[Vector3(1.50,.422,.844),Vector3(-1.52,.422,.844),Vector3(1.50,.422,-.844),Vector3(-1.52,.422,-.844)]
const COM=Vector3(0.,1.01,0.)
const GRAVITY=10.5
const SPRING=258.
const DAMP=12.6
const TRAVEL=.145
var age:=0.
var velocity:=Vector3.ZERO
var start:=Vector3.ZERO
var forward:=Vector3.RIGHT
var turn_rate:=0.
var spin:=Vector3.ZERO
var tilt:=Vector3.ZERO
var spin_angle:=0.
var compression:=[0.,0.,0.,0.]
var contact_count:=0
var landed:=false
var settled:=false
var peak:=0.
var lift:=0.
var vertical:=0.
var distance:=0.
var old_doors:=Vector2.ZERO
var fuel:AudioStreamPlayer3D
var plume:Dictionary

func _init(tr:Dictionary,impact:Vector3):
    var car:Node3D=tr.node
    start=car.position;forward=car.basis.x
    var local:Vector3=car.to_local(impact)
    var sideways:float=signf(local.z) if absf(local.z)>.12 else 1.
    velocity=forward*(tr.speed*.92+2.48)-car.basis.z*sideways*1.94
    vertical=3.87
    lift=tr.model.position.y;tilt=tr.model.rotation
    turn_rate=-.78*sideways
    spin=Vector3(-1.12*sideways,0.,clampf(local.x*.83,-1.32,-.59))
    spin_angle=-tr.distance/.422
    old_doors=Vector2(tr.door.rotation.y,tr.other.rotation.y)
    tr.speed=0.

func suspension(tr:Dictionary,land,dt:float):
    var car:Node3D=tr.node
    var mat:=Basis.from_euler(tilt)
    var center:=car.global_position+COM+Vector3.UP*lift
    var up_force:=-GRAVITY
    var torque:=Vector3.ZERO
    contact_count=0
    for i in 4:
        var radius:Vector3=mat*(HUBS[i]-COM)
        var p:=center+car.basis*radius
        # The overloaded rear corner sags after impact.
        var sag:float=(.122 if i==1 else (.045 if i==3 else 0.))*smoothstep(.27,.86,age)
        var depth:float=land.level(p.x,p.z)+.422-p.y
        compression[i]=clampf(depth,-.067,TRAVEL+sag)
        if depth<-.004:continue
        contact_count+=1
        var rate:=vertical+spin.z*radius.x-spin.x*radius.z
        var force:=maxf(0.,SPRING*(depth-sag)+GRAVITY*.25-DAMP*rate)
        up_force+=force
        torque+=Vector3(-radius.z*force/.79,0.,radius.x*force/2.1)
    vertical+=up_force*dt;lift+=vertical*dt
    spin=(spin+torque*dt)*exp(-dt*(1.43 if contact_count==0 else 4.3))
    tilt+=spin*dt
    peak=maxf(peak,lift)

func advance(tr:Dictionary,land,fx,dt:float):
    if settled or dt<=0.:return
    var car:Node3D=tr.node
    var model:Node3D=tr.model
    age+=dt
    var grip:=contact_count*.25
    car.position=land.on_ground(car.position+velocity*dt)
    car.rotation.y+=turn_rate*dt
    turn_rate=move_toward(turn_rate,0.,dt*(.57+grip*2.9))
    spin_angle-=velocity.dot(car.basis.x)*dt/.422
    velocity=velocity.move_toward(Vector3.ZERO,(1.17+grip*8.05)*dt)
    distance=(car.position-start).dot(forward)
    for j in 4:suspension(tr,land,dt*.25)
    if not landed and age>.28 and contact_count>0:
        landed=true
        for w in tr.wheels:fx.trail(land.on_ground(w.global_position),velocity,true)
    model.basis=Basis.from_euler(tilt)
    model.position=COM-model.basis*COM+Vector3.UP*lift
    for j in 4:
        var wheel:Node3D=tr.wheels[j]
        wheel.position=HUBS[j]+Vector3.UP*compression[j]
        wheel.rotation.z=spin_angle
    var hinge:=1.-exp(-age*3.9)*cos(age*10.)
    tr.door.rotation.y=clampf(lerpf(old_doors.x,.79,hinge),0.,1.41)
    tr.other.rotation.y=clampf(lerpf(old_doors.y,-.47,hinge),-1.35,0.)
    tr.head.rotation.x=-1.07*smoothstep(.05,.75,age)
    tr.head.position.y=2.29-.23*smoothstep(.02,.69,age)
    tr.shadow.mesh.material.albedo_color.a=.79-.36*clampf(lift/.8,0.,1.)
    plume.pos=model.to_global(Vector3(-1.26,.14,0.))
    plume.velocity=velocity;fuel.position=plume.pos
    if age>1.92 and velocity.is_zero_approx() and absf(vertical)<.023 and spin.length()<.034:
        settled=true
