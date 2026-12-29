extends Node3D
const DRIVER=preload('res://models/person.gd')
const RAGDOLL=preload('res://sim/ragdoll.gd')
const WRECK=preload('res://sim/wreck.gd')
const PICKUP=preload('res://models/convoy.glb')
const TRIM=preload('res://models/coachwork.gd')
const TINT=[Vector3(.08,.128,.098),Vector3(.243,.144,.074),Vector3(.062,.127,.159),Vector3(.207,.072,.031)]
var sim
var world
var effects
var sound
var trucks:=[]
var humans:=[]
var next_attack:=1400
var danger:=0
var source_id:=-1
var fired:=false
var alerted:=-1
var message:=''
var impacts:=0
var core_lit:StandardMaterial3D
var core_dark:ShaderMaterial
var amber:ShaderMaterial
var glass:StandardMaterial3D
var threat:Vector3
var prior_tick:=-9999
var frame_targets:=[]

func make(basin,mission,fx,audio):
    world=basin;sim=mission;effects=fx;sound=audio
    core_lit=world.mat('ffe18b',true);core_lit.emission_enabled=true;core_lit.emission=Color('ffc74f');core_lit.emission_energy_multiplier=1.5
    core_dark=world.finish_mat('333a39',5);amber=world.finish_mat('e16923',4);glass=world.mat('233741')
    var order:Array=sim.spec.convoy.variants[sim.variant]
    var extras:=TRIM.new()
    for j in order.size():
        var role:String=order[j];var slot:int=['R1','R2'].find(role)
        var car:=Node3D.new();car.name=role;add_child(car)
        var model:Node3D=PICKUP.instantiate();car.add_child(model)
        var material:=DRIVER.material(TINT[j],true)
        for n in model.find_children('*','MeshInstance3D',true,false):n.material_override=material
        material.set_shader_parameter('fleet_id',float(j))
        extras.fit(model,material)
        var head:Node3D=model.find_child('Emitter')
        var unit:Node3D=model.find_child('Housing')
        var lamps:=[]
        var cover:MeshInstance3D=world.part(head,Vector3(0,0,.179),Vector3(.604,.598,.038),core_dark)
        var panel:MeshInstance3D=world.part(unit,Vector3(0,.423,.791),Vector3(1.20,.57,.052),amber)
        var black=world.mat('211d19');var tan=world.mat('a98f66')
        if slot>=0:
            for s in [-1.,1.]:
                lamps.append(world.part(head,Vector3(.107*s,.014,.212),Vector3(.058,.33,.029),core_lit,Vector3(0.,0.,s*.61)))
        elif role=='decoy':
            lamps.append(world.part(head,Vector3(0,0,.212),Vector3(.394,.078,.026),world.mat('cec6a1')))
            panel.material_override=tan
        else:
            head.hide();unit.hide()
            for i in 3:
                world.part(model,Vector3(-.76-i*.51,1.34,.1),Vector3(.48,.50,1.14),tan)
                world.part(model,Vector3(-.76-i*.51,1.34,.1),Vector3(.048,.52,1.17),black)
        # The slats open away from the visible module and never cover the large orange panel.
        var wheel:MeshInstance3D=model.find_child('Wheel');var wheels:=[wheel]
        for off in [Vector3(-1.52,.422,.844),Vector3(1.50,.422,-.844),Vector3(-1.52,.422,-.844)]:
            var w:=wheel.duplicate();model.add_child(w);w.position=off;wheels.append(w)
            w.set_instance_shader_parameter('part_id',2.)
            for cap in w.get_children():
                if cap is MeshInstance3D:cap.set_instance_shader_parameter('part_id',2.)
        var shadow=effects.ground_shadow(car,Vector3(0,.046,0),Vector2(6.12,2.94),.79)
        var truck:Dictionary={'id':j,'role':role,'relay':slot,'node':car,'model':model,'head':head,'unit':unit,'core':cover,'panel':panel,'lamps':lamps,'wheels':wheels,'door':model.find_child('DoorNear'),'other':model.find_child('DoorFar'),'shadow':shadow,'burn':false,'wreck':null,'distance':0.,'speed':0.,'braking':0.,'actors':[],'dust':0}
        truck.hull=null
        trucks.append(truck)
        for i in int(sim.spec.convoy.occupants[role]):
            var person:=DRIVER.new();add_child(person)
            person.setup([Vector3(.67,.74,.78),Vector3(.95,1.01,.85),Vector3(.51,.53,.5)][(i+j)%3],false,humans.size()+1)
            var man:Dictionary={'id':humans.size(),'truck':j,'node':person,'seat':i,'out':0.,'down':false,'aim':0.,'alarm':0.,'wait':0.,'side':0.,'prev':Vector3.ZERO,'motion':Vector3.ZERO}
            man.shadow=effects.ground_shadow(self,Vector3.ZERO,Vector2(1.81,.95),.87)
            man.shadow.hide()
            humans.append(man);truck.actors.append(man.id)
    motion(0.)

func for_relay(slot:int) -> Dictionary:
    for car in trucks:
        if car.relay==slot:return car
    return {}

func center(car:Dictionary,core:=true) -> Vector3:
    return car.core.global_position if core else car.panel.global_position

func visible_between(p:Vector3,q:Vector3) -> bool:
    var ray:=PhysicsRayQueryParameters3D.create(p,q,1)
    return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func bypass(at:float)->float:
    var offset:=0.
    for other in trucks:
        if other.burn:
            var gap:=absf(other.distance+other.wreck.distance-at)
            offset=maxf(offset,3.72*(1.-smoothstep(6.,23.,gap)))
    return offset

func lane(at:float)->Vector3:
    var p:Vector3=world.road_point(at)
    var offset:=bypass(at)
    if offset==0.:return p
    var d:Vector3=world.road_point(at+1.4)-world.road_point(at-1.4)
    return world.on_ground(p+d.cross(Vector3.UP).normalized()*offset)

func drive(tr:Dictionary,at:float,tick:int,dt:float):
    var car:Node3D=tr.node
    var model:Node3D=tr.model
    var speed:=0. if dt==0 else clampf((at-tr.distance)/dt,0.,12.)
    var acceleration:=clampf((speed-tr.speed)/maxf(.001,dt),-5.,5.)
    tr.braking=lerpf(tr.braking,acceleration,1.-exp(-dt*6.))
    tr.distance=at;tr.speed=speed
    var dir:Vector3=(lane(at+1.63)-lane(at-1.63)).normalized()
    car.rotation.y=atan2(-dir.z,dir.x);car.position=lane(at)
    var heights:=PackedFloat32Array()
    for hub in WRECK.HUBS:
        var point:=car.to_global(hub)
        heights.append(world.level(point.x,point.z)-car.position.y)
    var grade:float=(heights[0]+heights[2]-heights[1]-heights[3])/6.04
    var bank:float=(heights[2]+heights[3]-heights[0]-heights[1])/3.376
    var bump:=sin(at*3.18)*.019*minf(1.,speed/5.)
    model.position.y=bump+(heights[0]+heights[1]+heights[2]+heights[3])*.25
    model.rotation=Vector3(clampf(bank,-.088,.088)-bump*.24,0.,clampf(grade,-.082,.082)+bump*.31+tr.braking*.005)
    for j in 4:
        var wheel:Node3D=tr.wheels[j]
        wheel.position=WRECK.HUBS[j]
        wheel.rotation.z=-at/.422
        var wh:=wheel.global_position;wh.y=world.level(wh.x,wh.z)+.422;wheel.global_position=wh
    if speed>1. and tick>tr.dust:
        tr.dust=tick+11
        effects.trail(car.position-car.basis.x*1.56+car.basis.z*(.84 if (tick/12+tr.id)%2 else -.84),dir*speed,true)

func motion(dt:float):
    # Sample joint separation at a common physics time, before moving the cab.
    for m in humans:
        if m.down and m.age<2.:m.rig.peak_error=maxf(m.rig.peak_error,m.rig.gap())
    var tick:int=maxi(0,sim.t)
    var leader:float=sim.distance_at(world.arc,tick)
    for tr in trucks:
        var slot:int=tr.relay
        if tr.burn:
            var landed:bool=tr.wreck.landed
            tr.wreck.advance(tr,world,effects,dt)
            if tr.wreck.landed and not landed:sound.cue('impact',-14.,.62)
        else:drive(tr,leader-sim.spec.convoy.slotOffsetsM[tr.id],tick,dt)
        if slot>=0:
            var deployed:bool=sim.up(slot)
            var okay:bool=sim.state[slot]=='live'
            var opened:bool=deployed and okay and sim.open_at(slot)
            if not tr.burn:
                var lift:=1. if slot==0 else smoothstep(sim.spec.convoy.relay.deployTick.R2-43.,sim.spec.convoy.relay.deployTick.R2,tick)
                tr.head.position.y=lerpf(1.79,2.29,lift)
                tr.head.rotation.x=lerpf(-1.54,0.,lift)
            var shutter:Material=core_lit if opened else core_dark
            var paint:Material=amber if deployed and okay else core_dark
            if tr.core.material_override!=shutter:tr.core.material_override=shutter
            if tr.panel.material_override!=paint:tr.panel.material_override=paint
            for l in tr.lamps:
                l.visible=deployed and okay and (opened or (tick%84)<12 or (tick%84>20 and tick%84<32))
                var lamp:Material=core_dark if opened else core_lit
                if l.material_override!=lamp:l.material_override=lamp
        var doors:=Vector2.ZERO
        for id in tr.actors:
            var man:Dictionary=humans[id]
            if man.down:
                man.age+=dt;man.rig.advance(dt,world,effects)
                if not tr.burn and man.out<.8:
                    var swing:=1.-smoothstep(.0,.67,man.age)
                    if man.seat==1:doors.x=swing
                    if man.seat==2:doors.y=swing
                continue
            # Both planned holds have an arrival and a boarding window. The
            # driver stays at the wheel. Opposite exits use independent hinges.
            var schedule:Array=sim.spec.timing.scheduleSecNode
            var stop:=4 if tick>=int(schedule[3][0])*60 else 2
            var start:int=int(schedule[stop-1][0])*60+11+tr.id*6+man.seat*21
            var leave:int=int(schedule[stop][0])*60-26-tr.id*4-man.seat*14
            var travel:=mini(tick-start,leave-tick) if man.seat>0 else -1
            var door:=smoothstep(0.,29.,travel)*(1.-smoothstep(118.,173.,travel))
            # The driver stays inside. A passenger can leave the empty door
            # ajar until the boarding swing takes over, with no snap on exit.
            var parked:=smoothstep(93.,151.,travel)
            var rest:float=[.24,.62,.17,.47][(man.id+tr.id)%4]
            door=lerpf(door,rest,parked)
            if man.seat==1:doors.x=door
            if man.seat==2:doors.y=door
            man.out=clampf((travel-23.)/159.,0.,1.)
            update_human(man,tr,dt)
        if not tr.burn:
            tr.door.rotation.y=1.36*doors.x;tr.other.rotation.y=-1.34*doors.y
    var lead:Dictionary=trucks[1] if not trucks[1].burn else trucks[0]
    sound.engine.position=sound.engine.position.lerp(lead.node.position,1.-exp(-dt*3.)) if dt>0. else lead.node.position
    sound.engine.pitch_scale=lerpf(sound.engine.pitch_scale,.72+lead.speed*.046,1.-exp(-dt*4.5))
    prior_tick=tick

func seat_point(man:Dictionary)->Vector3:
    return [Vector3(.554,.433,.0),Vector3(.286,.428,.542),Vector3(.298,.422,-.542)][man.seat]

func update_human(man:Dictionary,tr:Dictionary,dt:float):
    var node:Node3D=man.node
    var car:Node3D=tr.node
    var a:float=man.out
    var side:=1. if man.seat==1 else -1.
    var seat:Vector3=tr.model.to_global(seat_point(man))
    var step:Vector3=world.on_ground(car.to_global(Vector3(.278,0.,side*1.72)))
    var clear:Vector3=world.on_ground(car.to_global(Vector3(.29,0.,side*2.59)))
    var cover:Vector3=world.on_ground(car.to_global(Vector3(3.73 if side>0 else -3.56,0.,side*1.42)))
    var leave:=smoothstep(.01,.285,a)
    var p:=seat.lerp(step,leave).lerp(clear,smoothstep(.24,.46,a))
    p=p.lerp(cover,smoothstep(.4,1.,a))
    if a>.4:p=world.on_ground(p)
    var v:Vector3=(p-man.prev)/maxf(dt,.016)
    if a<=.01 or v.length()>9.:v=Vector3.ZERO
    man.prev=p;man.motion=v
    node.position=p
    var direction:float=car.rotation.y-PI*.5
    if a>.01:
        if v.length()>.28:direction=atan2(-v.x,-v.z)
        elif a>.87:
            var target:Vector3=world.waypoint.B-p
            direction=atan2(-target.x,-target.z)
        else:direction=node.rotation.y
    node.rotation.y=lerp_angle(node.rotation.y,direction,1.-exp(-dt*(6.8+float(man.id%4)))) if a>.0 else direction
    var sitting:=1.-smoothstep(.058,.296,a)
    node.scale=Vector3.ONE*lerpf(1.,.848,sitting)
    node.rifle.visible=a>.069
    man.shadow.visible=a>.41
    if man.shadow.visible:
        man.shadow.global_position=world.on_ground(p)+Vector3(.18,.022,-.055)
        man.shadow.rotation.y=.39
    var alarm:float=man.alarm
    if man.wait>0.:man.wait-=dt
    else:man.alarm=move_toward(alarm,0.,dt*.62)
    var shock:float=0. if man.wait>0. else man.alarm
    # A lookout scans a wider arc while the opposite guard covers the sill.
    # Vary the order at the second hold. Only an actual warning may replace
    # the mission's aim and threat decision. Freeze these beats with sim.t.
    var post:=smoothstep(.87,.99,a)
    var beat:float=sim.t/60.*(.68+.071*(man.id%5))+man.id*2.71
    var watchman:bool=man.seat==1+((tr.id+int(sim.t>=6360))%2)
    var glance:=smoothstep(.26,.92,sin(beat*.81))
    var sweep_bias:=side*(.13+.29*glance)+.24*sin(beat*1.52)
    var flinch:float=shock*(.76+.084*(man.id%4))
    var warning:bool=source_id==man.id and danger>0
    var unoccupied:float=post*(1.-smoothstep(.06,.68,shock))*(0. if warning else 1.)
    var scan:float=(.35+.55*glance if watchman else -.38+.68*glance)*unoccupied
    node.watch=lerpf(node.watch,scan,1.-exp(-dt*4.4))
    node.cant=lerpf(node.cant,side*unoccupied*(.069+.042*sin(beat))-.14*flinch*man.side,1.-exp(-dt*6.8))
    node.brace=lerpf(node.brace,flinch,1.-exp(-dt*(12.+2.*(man.id%5))))
    node.glance=lerpf(node.glance,man.side*shock+.123*sin(node.pose_time*.83+man.id)+unoccupied*sweep_bias,1.-exp(-dt*6.))
    man.aim=move_toward(man.aim,1. if warning else 0.,dt*2.95)
    node.forward_bend=.29*sin(sitting*PI)+unoccupied*(.066+.081*glance)
    var shelter:bool=a>.97 and not warning and (not watchman or sin(beat*.49)<-.77)
    node.pose(dt,v,shelter or (a>.13 and a<.32) or shock>.21,man.aim,0.,world if a>.05 else null,sitting)

func knock(man:Dictionary,away:Vector3,power:float,seated:bool):
    if man.down:return
    if source_id==man.id:
        source_id=-1;danger=0;next_attack=sim.t+398
    man.shadow.hide()
    man.down=true;man.seated=seated;man.age=0.
    var rig:=RAGDOLL.new();add_child(rig);man.rig=rig
    var tr:Dictionary=trucks[man.truck]
    if tr.hull==null:tr.hull=RAGDOLL.hull(tr.model)
    var inherited:Vector3=man.motion.limit_length(4.8)
    var anchor:AnimatableBody3D=null
    away.y=0.;away=away.normalized() if away.length_squared()>.001 else Vector3.RIGHT
    if seated:
        anchor=tr.hull
        inherited=tr.wreck.velocity+Vector3.UP*tr.wreck.vertical
        power=2.23
    var push:=away*power+Vector3.UP*(power*.54)
    rig.start_physics(man.node,anchor,inherited,push,1. if man.id%2==0 else -1.)

func overload(tr:Dictionary,p:Vector3):
    # Start a fresh kinematic reference at the exact impact pose. Do not
    # carry a previous tick's road transform into the seat constraints.
    if tr.hull!=null:tr.hull.queue_free()
    tr.hull=RAGDOLL.hull(tr.model)
    tr.burn=true;tr.wreck=WRECK.new(tr,p)
    for n in tr.model.find_children('*','MeshInstance3D',true,false):
        if n.material_override is ShaderMaterial:n.set_instance_shader_parameter('burned',1.)
    var origin:Vector3=tr.model.to_global(Vector3(-1.26,.13,0.))
    tr.wreck.plume=effects.blast(origin);sound.cue('blast',-4.);tr.wreck.fuel=sound.fire(origin)
    tr.wreck.plume.fuel=tr.wreck.fuel
    for man in humans:
        if man.down:continue
        var away:Vector3=man.node.position-origin
        var dist:=away.length()
        if man.truck==tr.id and man.out<.208:
            knock(man,away,0.,true)
        elif dist<7.6:
            knock(man,away,lerpf(8.2,2.5,dist/7.6),false)
        elif dist<96.:
            man.wait=dist/340.+.047*float(man.id%3)
            man.alarm=1.-.62*smoothstep(12.,96.,dist)
            man.side=.81*signf(away.dot(man.node.basis.x))
            if man.id==source_id:
                danger=0;source_id=-1;next_attack=sim.t+177

func threat_tick(player:Vector3,hidden:bool,fx_enabled:=true):
    fired=false
    if not sim.active or sim.complete:danger=0;return
    if danger>0:
        var enemy:Dictionary=humans[source_id]
        if enemy.down or enemy.out<.94 or enemy.alarm>.16 or hidden or effects.obscure(threat,player) or not visible_between(threat,player):
            danger=0;next_attack=sim.t+398;source_id=-1;return
        danger-=1
        if danger==0:
            fired=sim.harm()
            if fx_enabled:
                effects.impact(world.on_ground(player+Vector3(.92,0,-1.3)),false);sound.cue('impact',-7.)
            next_attack=sim.t+735;source_id=-1
        return
    if sim.t<next_attack:return
    next_attack=sim.t+95
    for m in humans:
        if m.down or m.out<.98 or m.alarm>.16:continue
        var q:Vector3=m.node.global_position+Vector3.UP*1.23
        if hidden or effects.obscure(q,player) or not visible_between(q,player):continue
        source_id=m.id;threat=q;danger=sim.spec.actor.telegraphTicks
        if fx_enabled:sound.cue('radio',-13.,1.15)
        break

func closest_hit(origin:Vector3,dir:Vector3) -> Dictionary:
    var ray:=PhysicsRayQueryParameters3D.create(origin,origin+dir*1250.,1)
    var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
    var point:Vector3=hit.get('position',origin+dir*1250.)
    var best:={'d':origin.distance_to(point),'p':point,'type':'sand','index':-1,'tr':-1}
    for obj in frame_targets:
        var xf:Transform3D=obj[0];var local:=xf.affine_inverse()
        var box:AABB=obj[1]
        var ip=box.intersects_ray(local*origin,local.basis*dir)
        if ip!=null:
            var pw:Vector3=xf*ip;var d:=pw.distance_to(origin)
            if d<best.d:best={'d':d,'p':pw,'type':obj[2],'index':obj[3],'tr':obj[4]}
    return best

func capture_targets():
    frame_targets.clear()
    for tr in trucks:
        var xf:Transform3D=tr.model.global_transform
        if tr.relay>=0:
            if sim.up(tr.relay):frame_targets.append([tr.core.global_transform,AABB(Vector3(-.30,-.30,-.035),Vector3(.6,.6,.066)),'core',tr.relay,tr.id])
            frame_targets.append([tr.panel.global_transform,AABB(Vector3(-.6,-.285,-.03),Vector3(1.2,.57,.06)),'panel',tr.relay,tr.id])
        frame_targets.append([xf,AABB(Vector3(-2.32,.32,-.883),Vector3(4.65,.91,1.766)),'body',-1,tr.id])
        frame_targets.append([xf,AABB(Vector3(-.23,1.23,-.79),Vector3(1.39,.61,1.58)),'body',-1,tr.id])
        if tr.role!='escort':frame_targets.append([xf,AABB(Vector3(-1.91,1.21,-.72),Vector3(1.28,.66,1.44)),'body',-1,tr.id])
    for man in humans:
        if man.down or man.out<.25:continue
        frame_targets.append([man.node.global_transform,AABB(Vector3(-.29,.06,-.22),Vector3(.58,1.71-man.node.kneel*.3,.44)),'crew',man.id,man.truck])

func fire(origin:Vector3,dir:Vector3,eye:Vector3) -> String:
    if not sim.spend():return ''
    sound.cue('shot',-4.)
    var hit:=closest_hit(origin,dir)
    if not visible_between(origin,eye):return 'Blocked by cover'
    if hit.type!='sand' and not visible_between(eye,hit.p):return 'Blocked by cover'
    var p:Vector3=hit.p
    if hit.d<1225.:effects.impact(p,hit.type!='sand',hit.type=='crew')
    if hit.type=='sand':return 'Ground impact'
    if hit.tr>=0 and hit.type!='crew':
        # A glancing impact is enough to cause a short startle before an overload.
        for id in trucks[hit.tr].actors:
            var crew:Dictionary=humans[id]
            if crew.down:continue
            crew.wait=.047+.019*crew.seat;crew.alarm=maxf(.59,crew.alarm)
            crew.side=-.31 if crew.id%2 else .32
    if hit.type=='body':return 'Decoy  /  steady bar' if trucks[hit.tr].role=='decoy' else 'Hull impact'
    impacts+=1
    if hit.type=='crew':
        var man:Dictionary=humans[hit.index]
        knock(man,dir,1.31,false)
        return 'Crew down'
    var idx:int=hit.index
    var result:String=sim.hit(idx,hit.type)
    if result.contains('offline'):
        var tr:Dictionary=trucks[hit.tr]
        if sim.state[idx]=='overload':
            overload(tr,p)
        else:effects.vent(p);sound.cue('radio',-10.)
    return result
