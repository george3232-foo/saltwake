extends Node3D
## All joints solve in model space. Foot locks alone stay in world space.
const FieldRig=preload('res://models/kit/field_rig.gd')
var skin:=FieldRig.new()
const WEATHER=preload('res://models/weather.gdshader')
const NOISE=preload('res://world/noise.png')
const EYE=Vector3(-.234,.102,0.)
const BARREL=Vector3(.900,.0267,0.)
const SHOULDER=Vector3(.200,.462,.034)
const UPPER=Vector3(.066,-.237,-.081)
const LOWER=Vector3(-.184,.053,-.173)
const HIP_HEIGHT=.909
const BOOT=.11
var jacket:Node3D
var hood:Node3D
var rifle:MeshInstance3D
var eye:=Marker3D.new()
var muzzle:=Marker3D.new()
var thighs:Array[Node3D]=[]
var shins:Array[Node3D]=[]
var feet:Array[Node3D]=[]
var sleeves:Array[Node3D]=[]
var forearms:Array[Node3D]=[]
var gloves:Array[Node3D]=[]
const Capture=preload('res://models/locomotion.gd')
var capture:=Capture.new()
var release:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var bob:=0.
var pose_time:=0.
var speed_factor:=0.
var scout:Node3D
var kneel:=0.
var lowering:=0.
var support_height:=.466
var hero:=false
var scrim:RefCounted
var planted:=[false,false]
var anchors:=[Vector3.ZERO,Vector3.ZERO]
var foot_dir:=[0.,0.]
var foot_pitch:=[0.,0.]
var footfall:=Vector3.ZERO
var prev_speed:=Vector3.ZERO
var lean:=Vector3.ZERO
var turn:=0.
var prev_yaw:=0.
var ground_shift:=0.
var breath_phase:=0.
var rhythm:=1.
var brace:=0.
var glance:=0.
var focus:=0.
var forward_bend:=0.
var carry:=Transform3D.IDENTITY
var reload_pose:=0.
var seat_blend:=0.
var drift:=0.
var stance_yaw:=0.
var resting:=false
var pivot:=-1
var first:=0
var pivot_progress:=0.
var origin_step:=Vector3.ZERO

# Body and load follow separate critically damped responses. Solve the
# constant-target spring analytically so a paused frame cannot add energy.
var shoulder_lag:=Vector3.ZERO
var shoulder_rate:=Vector3.ZERO
var weapon_lag:=Vector3.ZERO
var weapon_rate:=Vector3.ZERO
var pace:=0.
var watch:=0.
var cant:=0.
var weight_shift:=0.

func carry_weight(dt:float,drive:Vector3):
    var delta:=shoulder_lag-drive
    var tangent:=shoulder_rate+delta*24.
    var k:=exp(-24.*dt)
    shoulder_lag=drive+(delta+tangent*dt)*k
    shoulder_rate=(shoulder_rate-tangent*(24.*dt))*k
    delta=weapon_lag-shoulder_lag
    tangent=weapon_rate+delta*20.
    k=exp(-20.*dt)
    weapon_lag=shoulder_lag+(delta+tangent*dt)*k
    weapon_rate=(weapon_rate-tangent*(20.*dt))*k

static func material(tint:Vector3,metal:=false) -> ShaderMaterial:
    var m:=ShaderMaterial.new();m.shader=WEATHER
    m.set_shader_parameter('pattern',NOISE)
    m.set_shader_parameter('skyline',preload('res://world/day/radiance.png'))
    m.set_shader_parameter('texture_map',preload('res://world/rusty_metal_02.jpg') if metal else preload('res://world/denim_fabric.jpg'))
    m.set_shader_parameter('plates',preload('res://world/day/plates.png'))
    m.set_shader_parameter('tint',tint)
    return m

func marker(n:String)->Node3D:
    var node:=Node3D.new();scout.add_child(node);node.name=n
    return node

func setup(tint:Vector3,player:bool,id:=0):
    hero=player;scout=Node3D.new();add_child(scout);scout.name='FieldKit'
    skin.install(scout,hero,tint);rifle=skin.rifle
    jacket=marker('Torso');hood=marker('Neck')
    if hero:
        rifle.lod_bias=3.
        scrim=preload('res://models/kit/scrim.gd').new();scrim.install(hood,jacket)
    rifle.add_child(eye);eye.name='EyeRelief'
    eye.transform=Transform3D(Basis(Vector3.UP,-PI*.5),EYE)
    rifle.add_child(muzzle);muzzle.name='Muzzle';muzzle.position=BARREL
    for s in ['L','R']:
        thighs.append(marker('Hip'+s));shins.append(marker('Knee'+s));feet.append(marker('Ankle'+s))
        sleeves.append(marker('Shoulder'+s));forearms.append(marker('Elbow'+s));gloves.append(marker('Wrist'+s))
    rhythm=1. if hero else .943+.016*posmod(id*5,8)
    breath_phase=id*2.37
    reset_pose()

func reset_pose():
    lowering=0.;support_height=.466;pace=0.;watch=0.;cant=0.;weight_shift=0.
    shoulder_lag=Vector3.ZERO;shoulder_rate=Vector3.ZERO;weapon_lag=Vector3.ZERO;weapon_rate=Vector3.ZERO
    pose_time=0.;capture.reset(breath_phase*.57);release.fill(Vector3.ZERO);kneel=0.;speed_factor=0.;turn=0.;ground_shift=0.
    resting=false;pivot=-1;stance_yaw=rotation.y
    prev_yaw=rotation.y;prev_speed=Vector3.ZERO;lean=Vector3.ZERO;bob=0.;drift=0.
    planted=[false,false];brace=0.;glance=0.;focus=0.;forward_bend=0.;seat_blend=0.;reload_pose=0.

# A turn starts from a stationary pair of boots. Take short alternating steps
# instead of yawing both soles with the capsule. Clear it on a seat/warp.
func pivot_feet(dt:float,land):
    if not resting:
        for j in 2:
            anchors[j]=feet[j].global_position
            foot_dir[j]=rotation.y+feet[j].rotation.y
        resting=true;stance_yaw=rotation.y
    var gap:=wrapf(rotation.y-stance_yaw,-PI,PI)
    if pivot<0 and absf(gap)>.23:
        pivot=0 if gap>0. else 1
        first=pivot;pivot_progress=0.;stance_yaw=rotation.y
        origin_step=anchors[pivot]
    if pivot<0:return
    pivot_progress=minf(1.,pivot_progress+dt*7.)
    var k:=smoothstep(.0,1.,pivot_progress)
    var hoop:=sin(PI*k)
    for j in 2:
        var s:=float(j*2-1)
        if j==pivot:
            var dest:=to_global(Vector3(s*(.124+.046*kneel),0.,.012+s*kneel*.115))
            dest.y=land.level(dest.x,dest.z)+BOOT
            anchors[j]=origin_step.lerp(dest,k)+Vector3.UP*hoop*.056
            foot_dir[j]=lerp_angle(foot_dir[j],rotation.y-s*.085,k)
        feet[j].global_position=anchors[j]
        feet[j].rotation.y=wrapf(foot_dir[j]-rotation.y,-PI,PI)
    if pivot_progress>=1.:
        if first==pivot:
            pivot=1-pivot;pivot_progress=0.;origin_step=anchors[pivot]
        else:
            pivot=-1;stance_yaw=rotation.y

# Actual marker paths are evaluated relative to the hips. During mid-stance
# pin a boot to the ground. Blend through heel strike and toe-off on either
# side of the lock so the rolling sole doesn't snap to a flat pose.
func place_feet(dt:float,vel:Vector3,speed:float,run:float,land,seat:float)->bool:
    var local:=global_basis.orthonormalized().transposed()*vel.normalized()
    var fall:=false
    var pivot_allowed:bool=lowering<=.0 and seat<=.001 and land!=null and speed<.095 and speed_factor<.13
    if not pivot_allowed or global_position.distance_to(anchors[0])>1.:
        pivot=-1;resting=false
    var m:=capture.values
    var weight:=capture.weight
    var lowest:=0.
    for j in 2:
        var side:=float(j*2-1)
        var ch:=16+j*8
        var t:=fposmod(capture.phase+.5*j,1.)
        var was:bool=planted[j]
        var lock:=speed>.2 and seat<.01 and t>=.028 and t<capture.contact*.79
        var toe:=smoothstep(capture.contact*.78,capture.contact+.104,t)
        var landing:=1.-smoothstep(.835,.999,t)
        var swing:=toe*landing
        var lateral:=side*(.119+.043*kneel)
        lateral=lerpf(lateral,m[ch]*.66+side*(.052+.043*kneel),weight)
        var reach:=m[ch+2]*weight*(1.-.21*kneel)*clampf(speed/.96,.33,1.)
        var stance_z:=.011+side*kneel*.086
        var pitch:=clampf(m[ch+3],-1.34,.48)*weight*(1.-.24*kneel)*maxf(0.,-local.z)
        var lift:=maxf(0.,m[ch+1])*(1.+run*.39)*weight*(1.-.36*kneel)
        # Match the boot's toe, heel and tread bounds while it rotates.
        var sole:=maxf(.0,.105*cos(pitch)+maxf(.096*sin(pitch),-.195*sin(pitch))-BOOT)
        lift=maxf(lift,sole+.58*maxf(0.,m[ch+7])*weight*swing)
        var aim_foot:=Vector3(lateral,BOOT+lift,stance_z)+local*reach
        var here:=to_global(aim_foot)
        var yaw:=rotation.y+lerpf(-side*.085,clampf(m[ch+4],-.27,.27),weight)
        if land!=null:
            var front:=here-global_basis.z*.105
            var back:=here+global_basis.z*.095
            var slope:=clampf(atan2(land.level(front.x,front.z)-land.level(back.x,back.z),.2),-.48,.48)
            pitch+=slope*(1.-swing)
            here.y=land.level(here.x,here.z)+BOOT+lift
        if lock:
            if not was or here.distance_to(anchors[j])>.38:
                anchors[j]=here;foot_dir[j]=yaw;foot_pitch[j]=pitch
                if not was and speed>.55:
                    fall=true;footfall=here-Vector3.UP*.09
            here=anchors[j];yaw=foot_dir[j];pitch=foot_pitch[j]
        elif was and speed>.2:
            release[j]=anchors[j]-here
            release[j]=release[j].limit_length(.075);release[j].y=0.
        if not lock:
            here+=release[j]
            release[j]=release[j].lerp(Vector3.ZERO,1.-exp(-dt*32.))
        else:release[j]=Vector3.ZERO
        planted[j]=lock
        var foot:=to_local(here)
        if lowering==0. and speed<.2 and seat<.01 and feet[j].position.distance_to(foot)<.95:
            foot=feet[j].position.lerp(foot,1.-exp(-dt*27.))
            pitch=lerpf(feet[j].rotation.x,pitch,1.-exp(-dt*21.))
        foot=foot.lerp(Vector3(side*.123,-.018,-.355),seat)
        feet[j].position=foot
        feet[j].rotation=Vector3(pitch*(1.-seat),wrapf(yaw-rotation.y,-PI,PI),0.)
        if lock or speed<.2:lowest=minf(lowest,foot.y-BOOT)
    if pivot_allowed:
        if resting and pivot<0 and absf(wrapf(rotation.y-stance_yaw,-PI,PI))<.07:
            for j in 2:anchors[j]=feet[j].global_position
        pivot_feet(dt,land)
    ground_shift=lerpf(ground_shift,clampf(lowest,-.112,.0),1.-exp(-dt*17.))
    return fall

func solve_legs(hip:float):
    for j in 2:
        var side:=float(j*2-1)
        var m:=capture.values
        var w:=capture.weight*(1.-.45*kneel)
        var root:=Vector3(.118*side+jacket.position.x,hip+.118*side*m[4]*w,(m[2]-.118*side*m[3])*w)
        var ankle:Vector3=feet[j].position
        var flat:=smoothstep(.26,.88,lowering)
        if flat>0.:root=root.lerp(jacket.transform*Vector3(side*.115,0.,0.),flat)
        var leg:=ankle-root
        var axis:=leg.normalized()
        var ch:=16+j*8
        var lateral:=clampf(m[ch+5]/maxf(.07,-m[ch+6]),-.45,.45)
        var bend:=Vector3(lerpf(side*.14,lateral,w)+side*kneel*.35,0.,-1.).slide(axis).normalized()
        if flat>0.:
            var out:=Vector3(side,-.63,.07).slide(axis).normalized()
            bend=bend.lerp(out,flat).normalized()
        var reach:=clampf(leg.length(),.15,.829)
        var knee:=root+leg*.5+bend*sqrt(maxf(.0001,.415*.415-.25*reach*reach))
        thighs[j].position=root;shins[j].position=knee
        for pair in [[thighs[j],knee-root,.415],[shins[j],ankle-knee,.407]]:
            var limb:Vector3=pair[1]
            pair[0].basis=Basis(Quaternion(Vector3.DOWN,limb.normalized())).scaled_local(Vector3(1.,clampf(limb.length()/pair[2],.91,1.17),1.))

func point_bone(bone:Node3D,origin:Vector3,rest:Vector3,along:Vector3):
    # Match the joint ends without widening the cloth when extending an arm.
    var axis:=Basis.looking_at(rest.normalized(),Vector3.UP)
    var align:=Basis(Quaternion(rest.normalized(),along.normalized()))
    bone.transform=Transform3D(align*axis.scaled_local(Vector3(1.,1.,along.length()/rest.length()))*axis.transposed(),origin)

func grips():
    for j in 2:
        var side:=float(j*2-1)
        var shoulder:=jacket.transform*(SHOULDER*Vector3(side,1,1))
        var handle:=FieldRig.RIGHT_WRIST if j==1 else FieldRig.LEFT_WRIST
        if j==0:handle.x-=.116*reload_pose;handle.y-=.117*reload_pose
        var wrist:=rifle.transform*handle
        wrist=wrist.lerp(Vector3(side*.173,.686,-.36),seat_blend)
        var reach:=wrist-shoulder
        var pole:=Vector3(side*(.61+.23*focus),-1.,.43+capture.values[11+j*2]*capture.weight*1.42).slide(reach.normalized()).normalized()
        var hinge:=shoulder+reach*.523+pole*sqrt(maxf(.001,.272*.272-reach.length_squared()*.25))
        point_bone(sleeves[j],shoulder,UPPER*Vector3(side,1.,1.),hinge-shoulder)
        point_bone(forearms[j],hinge,LOWER*Vector3(side,1.,1.),wrist-hinge)
        var wrist_rotation:Basis=rifle.basis*skin.glove_basis[j]
        if seat_blend>0.:wrist_rotation=wrist_rotation.slerp(Basis(Vector3.RIGHT,1.5),seat_blend)
        gloves[j].transform=Transform3D(wrist_rotation,wrist)
    skin.apply(self)

# The camera and the grip solver share a single physical transform. Interpolate
# from this frame's carry pose so reversing the transition cannot accumulate drift.
func shoulder_rifle(view:Transform3D,weight:float):
    var aligned:=global_transform.affine_inverse()*view*eye.transform.affine_inverse()
    rifle.transform=carry.interpolate_with(aligned,weight)
    grips()

# Drive a supported pose from the same kit joints. The feet tuck at different
# times on the way down; the hips settle after the forward shoulder. Keep the
# original contact solver unmodified outside the stance transition.
func lie_on_ground(basin,breath:float):
    var w:=smoothstep(.195,.95,lowering)
    var hips:=smoothstep(.26,.89,lowering)
    var catch:=sin(PI*smoothstep(.08,.85,lowering))
    var settle:=sin(PI*smoothstep(.77,.994,lowering))
    var tilt:=0.
    if basin!=null:
        var head:=global_position-global_basis.z*.73
        var back:=global_position+global_basis.z*.73
        tilt=clampf(atan2(basin.level(head.x,head.z)-basin.level(back.x,back.z),1.46),-.255,.255)
    var fall:=-1.309+tilt+.009*breath-.185*catch-.032*settle
    jacket.position=jacket.position.lerp(Vector3(-.014,.153+.004*breath,.012),hips)
    jacket.position+=Vector3(-.078*catch,.038*catch-.013*settle,-.117*catch)
    jacket.rotation=jacket.rotation.lerp(Vector3(fall,.054,-.031-.014*breath),w)
    jacket.rotation.z-=.139*catch
    jacket.rotation.y-=.117*catch
    hood.position=jacket.transform*Vector3(.069+.021*focus,.566,.043-.032*focus)
    hood.rotation=hood.rotation.lerp(Vector3(-.244+tilt,.029,-.088),w)
    for j in 2:
        var side:=float(j*2-1)
        var t:=smoothstep(.122+.214*j,.771+.196*j,lowering)
        var boot:=Vector3(side*(.279+.071*j),.20,.786-.039*j)
        if basin!=null:
            var foot:=to_global(boot)
            boot.y+=basin.level(foot.x,foot.z)-global_position.y
        var roll:=-1.28*t
        feet[j].position=feet[j].position.lerp(boot,t)
        # Roll over the toes without lifting both foot contacts.
        var sole:=.105*cos(roll)-.195*sin(roll)
        var toe:=to_global(feet[j].position+Vector3(0.,0.,-.174*cos(roll)+.087*sin(roll)))
        var ground_y:float=basin.level(toe.x,toe.z)-global_position.y if basin!=null else 0.
        feet[j].position.y=lerpf(feet[j].position.y,ground_y+sole-.004,smoothstep(.0,.173,t))
        feet[j].rotation=Vector3(lerpf(feet[j].rotation.x,-1.28,t),-.26*side*t,.35*side*t)
    support_height=.436+.73*sin(tilt)+.0047*breath
    var resting_gun:=Transform3D(Basis(Vector3.UP,1.72)*Basis(Vector3.BACK,tilt+.048+.21*reload_pose),Vector3(.137-.088*catch,support_height-.118+.06*reload_pose+.076*catch,-.956-.065*catch))
    rifle.transform=rifle.transform.interpolate_with(resting_gun,smoothstep(.137,.823,lowering))
func pose(dt:float,vel:Vector3,low:bool,aim:float,reloading:float,basin,seat:=0.) -> bool:
    pose_time+=dt*rhythm
    seat_blend=seat
    var travel:=Vector3(vel.x,0.,vel.z)*(1.-seat)
    var speed:=travel.length()
    var response:=1.-exp(-dt*10.)
    var accel:Vector3=(travel-prev_speed)/maxf(dt,.001)
    lean=lean.lerp((global_basis.orthonormalized().transposed()*accel*.009).limit_length(.22),response)
    prev_speed=travel
    var rate:=wrapf(rotation.y-prev_yaw,-PI,PI)/maxf(.001,dt)
    prev_yaw=rotation.y
    turn=lerpf(turn,clampf(rate,-4.,4.),response)
    kneel=move_toward(kneel,1. if low else 0.,dt*3.85)
    var crouch:=smoothstep(.0,1.,kneel)
    speed_factor=lerpf(speed_factor,smoothstep(.05,1.28,speed),1.-exp(-dt*16.))
    var sprint:=smoothstep(2.4,5.9,speed)
    pace=lerpf(pace,sprint,1.-exp(-dt*13.))
    capture.advance(speed,dt,crouch,seat,rhythm)
    var m:=capture.values
    var w:=capture.weight*(1.-.38*crouch)
    var planted_now:=place_feet(dt,travel,speed,sprint,basin,seat)
    var breath:=sin(pose_time*2.08+breath_phase)+.21*sin(pose_time*3.54+breath_phase)
    var pulse:=m[1]*w
    var hip:=HIP_HEIGHT-.321*crouch+pulse-(.046+.035*sprint)*w+ground_shift-.073*brace
    hip=lerpf(hip,.493,seat)
    focus=smoothstep(.03,.56,aim)
    var swing:=(m[13]-m[11])*3.5*w
    drift=lerpf(drift,m[0]*w*1.33-lean.x*.08,1.-exp(-dt*24.))
    var bow:=-.057-.214*pace-.285*crouch-.13*focus+lean.z-.40*brace
    var pitch:=bow+m[5]*w*.91+.01*breath-forward_bend
    var yaw:=m[6]*w+.27*focus+.043*turn+.013*breath
    var roll:=m[7]*w-.57*lean.x+.042*turn-.15*brace
    # Centre of mass crosses the supporting boot before the shoulders follow.
    # The gun has its own settling time. Keep the camera socket independent.
    var beat:=TAU*capture.phase
    var transfer:float=cos(beat-.73)*w*(1.-focus)*(1.-smoothstep(.0,.48,lowering))
    weight_shift=transfer*(.015+.013*pace)
    if hero:
        var thump:=sin(beat*2.-1.17)*w
        carry_weight(dt,Vector3(transfer*(.47+.53*pace)-.122*turn,thump*.61+lean.z*3.15,lean.x*3.7+.128*turn))
        scrim.move(pose_time,pace,Vector3(shoulder_lag.x,shoulder_lag.y,turn*.25+lean.z*3.))
        drift+=weight_shift*.15
        pitch+=.041*shoulder_lag.y-.048*pace
        yaw+=.134*shoulder_lag.x+.071*pace
        roll+=.067*shoulder_lag.x-.056*shoulder_lag.z
    else:
        yaw+=.174*watch+.032*transfer
        roll+=cant+.021*transfer
    jacket.position=Vector3(drift+weight_shift,hip+breath*.005,.053*crouch+m[2]*w)
    jacket.rotation=Vector3(pitch,yaw,roll)
    hood.position=jacket.transform*Vector3(.085*focus,.566+m[15]*w,.0306-.061*focus)
    hood.rotation=Vector3(bow*.39+m[8]*w-.25*brace,m[9]*w+.073*turn+glance+.045*sin(pose_time*.99+breath_phase),m[10]*w-.115*focus-.098*brace)
    reload_pose=lerpf(reload_pose,sin(clampf(reloading,.0,1.)*PI),1.-exp(-dt*21.))
    var carry_yaw:=2.50-.16*pace+.139*swing+.236*watch+.12*weapon_lag.x+.052*turn+.194*reload_pose
    var elevation:=-.21-.28*pace+.305*watch-.113*weapon_lag.y+.091*swing+.128*(m[12]-m[14])*w+.47*reload_pose-.29*brace
    var grip_y:=.274+.059*crouch+.23*(m[12]+m[14])*w+.081*reload_pose
    rifle.position=Vector3(.031+.038*swing,hip+grip_y,-.346-.057*sprint+m[2]*w)
    rifle.basis=Basis(Vector3.UP,carry_yaw)*Basis(Vector3.BACK,elevation)*Basis(Vector3.RIGHT,-.24+.73*m[7]*w-.49*reload_pose)
    if hero and focus<1.:
        var lag:=weapon_lag
        var sw:=clampf(.12*swing+.18*lag.x-.21*lag.z,-.32,.32)
        var lift:=.446+.13*lag.x-.161*lag.y+.077*swing-.23*lean.z
        var run_basis:=Basis(Vector3.UP,2.95+sw)*Basis(Vector3.BACK,lift)*Basis(Vector3.RIGHT,-.32+.123*lag.z+.66*m[7]*w)
        var grip:=Vector3(-.101+.035*swing+.056*lag.x,hip+.311-.034*lag.y+.19*(m[12]+m[14])*w,-.427+m[2]*w+.026*lag.x)
        rifle.transform=rifle.transform.interpolate_with(Transform3D(run_basis,grip),pace*(1.-focus)*(1.-reload_pose))
    if lowering>0.:lie_on_ground(basin,breath)
    solve_legs(jacket.position.y)
    if seat>.0:
        var stowed:=Transform3D(Basis(Vector3.UP,1.72)*Basis(Vector3.BACK,-1.13),Vector3(.08,.72,-.312))
        rifle.transform=rifle.transform.interpolate_with(stowed,seat)
    carry=rifle.transform
    if not hero and aim>0.:
        var target:=Transform3D(Basis(Vector3.UP,PI*.5)*Basis(Vector3.BACK,.091),Vector3(.155,hip+.482,-.565))
        rifle.transform=carry.interpolate_with(target,focus)
    if not hero or aim<.06:grips()
    bob=lerpf(bob,pulse,1.-exp(-dt*14.))
    return planted_now
