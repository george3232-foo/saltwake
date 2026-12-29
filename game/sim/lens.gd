extends Camera3D
## The sight is part of the rifle. During eye approach a small through-lens
## view covers the physical glass; after seating this camera is that view.
const RAISE_TIME=.60
const SEATED=.94
# Keep the original usable reticle diameter. Ease the last part of the
# approach to match the smaller physical aperture before changing cameras.
const FIELD=.87137913267
const GLASS=.01855
const EYE_GAP=.074
var yaw:=0.
var pitch:=-.115
var optic:=0.
var zoom_idx:=0
var target_fov:=12.
var shake:=0.
var flash:=0.
var hitpulse:=0.
var sway:=0.
var gain:=1.
var invert:=false
var still:=false
var wide:=true
var opening:=0.
var smear:=Vector2.ZERO
var reduced:=false
var arm:=4.1
var glasses:=[12.,4.,1.6]
var base:=52.
var look_delta:=Vector2.ZERO
var cfg:Dictionary
var anchor:=Vector3.ZERO
var freeze:=false
var sweep:=PhysicsShapeQueryParameters3D.new()
var actor
var glass:=ColorRect.new()
var lens_material:=ShaderMaterial.new()
var insert:=SubViewport.new()
var optical:=Camera3D.new()
var guide_time:=0.
var guide_target:=Vector3.ZERO
var pupil:=Vector2(.5,.5)
var radius:=0.
var scoped_fov:=12.

# Damped offsets belong to the camera arm, behind the collision sweep. They
# never change yaw, pitch, or the eye transform used to cast a shot.
var travel_lag:=Vector3.ZERO
var travel_rate:=Vector3.ZERO
var shutter:=Vector2.ZERO
var shutter_layer:=ColorRect.new()
var shutter_material:=ShaderMaterial.new()
var rush:=0.
var iris:=0.
var metered:=.86
var glare:=0.
var has_view:=false

func suspension(dt:float,prone:float):
    var lift:Vector3=actor.shoulder_lag
    var lean:Vector3=actor.lean
    var goal:=Vector3(-.13*lift.z-.102*lift.x-.35*lean.x,.072*lift.y+.41*lean.z,-.76*lean.z+.195*actor.pace)
    goal*=(1.-prone)*(1.-smoothstep(.0,.56,optic))
    if reduced:goal=Vector3.ZERO
    var q:=travel_lag-goal
    var v:=travel_rate+q*23.
    var k:=exp(-23.*dt)
    travel_lag=goal+(q+v*dt)*k
    travel_rate=(travel_rate-23.*v*dt)*k

func adapt(dt:float,land,events):
    # Predict exposure from the fraction of sky and the bright event subtended
    # by the current view. Avoid a full-screen luminance readback on the GPU.
    var horizon:=smoothstep(-.41,.33,pitch)
    var surround:=.91-.117*horizon+.026*optic
    var intensity:=0.
    if events!=null and not reduced:
        for e in events.explosions:
            var age:float=events.clock-e.time
            if age>.72:continue
            var relative:Vector3=e.root.global_position+Vector3.UP*2.7-global_position
            var inside:=smoothstep(cos(deg_to_rad(fov*1.13)),cos(deg_to_rad(fov*.46)),-global_basis.z.dot(relative.normalized()))
            var large:=clampf(12./maxf(.01,relative.length()*tan(deg_to_rad(fov*.5))),.0,1.)
            intensity=maxf(intensity,inside*large*(1.-smoothstep(.07,.68,age)))
    glare=lerpf(glare,intensity,1.-exp(-dt*(14. if intensity>glare else 3.1)))
    metered=lerpf(metered,surround,1.-exp(-dt*2.8))
    land.air.tonemap_exposure=.86 if reduced else clampf(metered-.13*glare,.69,.95)

func update_shutter(view:Basis,prone:float):
    var angle:Vector3=global_basis.transposed()*(-view.z)
    var aspect:=get_viewport().get_visible_rect().size.aspect()
    var v:=Vector2(angle.x/aspect,-angle.y)*.36
    v+=Vector2(-travel_rate.x/aspect,travel_rate.y)*.0029
    var approach:=smoothstep(.11,.69,optic)*(1.-smoothstep(.69,SEATED,optic))
    rush=(.0096*actor.pace+.039*approach+.012*sin(PI*prone))*(1.-smoothstep(.72,SEATED,optic))
    shutter=v.limit_length(.0135)
    if not current or not has_view or reduced or optic>=SEATED:
        rush=0.;shutter=Vector2.ZERO
    has_view=current
    shutter_layer.visible=shutter.length_squared()>.00000058 or rush>.001
    if shutter_layer.visible:
        shutter_material.set_shader_parameter('drift',shutter)
        shutter_material.set_shader_parameter('rush',rush)

func init(settings:Dictionary,body,layer:CanvasLayer):
    actor=body
    var sphere:=SphereShape3D.new();sphere.radius=settings.sweepM
    sweep.shape=sphere;sweep.collision_mask=1;sweep.margin=.01
    cfg=settings;current=true;near=.074;far=3200.;keep_aspect=Camera3D.KEEP_HEIGHT
    base=cfg.vfovDeg.run;fov=base
    glasses=[cfg.vfovDeg.scan,cfg.vfovDeg.track,cfg.vfovDeg.inspect]
    insert.size=Vector2i(672,672);insert.render_target_update_mode=SubViewport.UPDATE_DISABLED
    insert.gui_disable_input=true;insert.handle_input_locally=false;add_child(insert)
    optical.cull_mask=1;optical.near=.25;optical.far=far;optical.keep_aspect=KEEP_HEIGHT
    insert.add_child(optical);optical.current=true
    layer.add_child(shutter_layer);shutter_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    shutter_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE;shutter_layer.hide()
    shutter_material.shader=preload('res://ui/shutter.gdshader');shutter_layer.material=shutter_material
    layer.add_child(glass);glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    glass.mouse_filter=Control.MOUSE_FILTER_IGNORE;glass.visible=false
    lens_material.shader=preload('res://ui/ocular.gdshader');glass.material=lens_material
    lens_material.set_shader_parameter('through',insert.get_texture())

func reset_view():
    yaw=0.;pitch=-.105;optic=0.;fov=base;target_fov=glasses[0];zoom_idx=0;arm=4.1
    shake=0.;flash=0.;hitpulse=0.;sway=0.;near=.074;look_delta=Vector2.ZERO;freeze=false
    opening=0.;smear=Vector2.ZERO;iris=0.;rush=0.;has_view=false
    shutter=Vector2.ZERO;travel_lag=Vector3.ZERO;travel_rate=Vector3.ZERO;shutter_layer.hide()
    glare=0.;metered=.86
    scoped_fov=target_fov;radius=0.;guide_time=0.;cull_mask=15
    glass.visible=false;insert.render_target_update_mode=SubViewport.UPDATE_DISABLED

func look_delta_input(dp:Vector2):
    if dp.length_squared()>.01:guide_time=0.
    var factor:=tan(deg_to_rad(fov)*.5)/tan(deg_to_rad(base)*.5)
    var a:=.00189*gain*factor
    yaw=wrapf(yaw-dp.x*a,-PI,PI)
    pitch=clampf(pitch-dp.y*a*(-1 if invert else 1),-1.42,1.18)

func select(i:int):
    zoom_idx=clampi(i,0,2);target_fov=glasses[zoom_idx]

func sight(at:Vector3):
    guide_time=0.
    var dir:Vector3=(at-global_position).normalized()
    yaw=atan2(-dir.x,-dir.z);pitch=asin(dir.y);rotation=Vector3(pitch,yaw,0)

func guide(at:Vector3):
    guide_target=at;guide_time=.47

func follow_guide(dt:float):
    if guide_time<=0.:return
    var dir:Vector3=(guide_target-global_position).normalized()
    var weight:=minf(1.,dt*2.8/guide_time)
    yaw=lerp_angle(yaw,atan2(-dir.x,-dir.z),weight)
    pitch=lerpf(pitch,asin(dir.y),weight)
    guide_time=maxf(0.,guide_time-dt)

func shoulder(level:Vector3,spin:Basis,land,dt:float)->Vector3:
    var down:=smoothstep(.19,.965,float(actor.lowering))
    var offset:=Vector3(lerpf(cfg.cameraRightM,.314,down),.32-.176*down,0.)
    var length_m:=lerpf(cfg.armM,1.52,down)
    var back:=spin*(offset+travel_lag)+spin*Basis(Vector3.RIGHT,pitch+.081-.042*down)*Vector3.BACK*length_m
    sweep.transform=Transform3D(Basis.IDENTITY,level);sweep.motion=back
    var safe:=get_world_3d().direct_space_state.cast_motion(sweep)
    var length:=back.length() if safe.is_empty() else maxf(.22,safe[0]*back.length())
    arm=minf(length,move_toward(arm,length,dt*6.7))
    var rest:=level+back.normalized()*arm
    rest.y=maxf(rest.y,land.level(rest.x,rest.z)+.23)
    return rest

func update_view(dt:float,tgt:Vector3,crouch:float,aim:bool,bob:float,land):
    if freeze:return
    shake=move_toward(shake,0.,dt*4.35);flash=move_toward(flash,0.,dt*6.5);hitpulse=move_toward(hitpulse,0.,dt*1.65)
    sway+=dt;follow_guide(dt)
    var prev:=optic
    optic=move_toward(optic,1. if aim else 0.,dt/RAISE_TIME)
    var spin:=Basis(Vector3.UP,yaw)
    var h:float=cfg.lensHeightM-.32-.448*smoothstep(0.,1.,crouch)
    var prone:=smoothstep(.17,.97,float(actor.lowering))
    if prone>0.:h=lerpf(h,actor.support_height,prone)
    suspension(dt,prone)
    var settle:=.0 if reduced else sin(PI*smoothstep(.71,1.,actor.lowering))*.044
    var level:=tgt+Vector3.UP*(h+(.0 if reduced else bob*.49)+prone*.066-settle)
    var rest:=shoulder(level,spin,land,dt)
    var socket:=tgt+spin*Vector3(.16,h,-.214-.125*smoothstep(.10,.52,optic)-.444*prone)
    # Retain the point under the free-look dot. This ray only sees terrain and
    # cover; it never chooses a target or tracks a moving component.
    if prev==0. and optic>0.:
        var ray:Vector3=spin*Basis(Vector3.RIGHT,pitch)*Vector3.FORWARD
        var hi:=get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(rest,rest+ray*980.,1))
        var focus:Vector3=hi.get('position',rest+ray*390.)
        look_delta=Vector2.ZERO
        if rest.distance_to(focus)>5. and guide_time<=0.:
            var d:Vector3=(focus-socket).normalized()
            look_delta=Vector2(wrapf(atan2(-d.x,-d.z)-yaw,-PI,PI),asin(d.y)-pitch)
    var k:=smoothstep(.07,.78,optic)-smoothstep(.07,.78,prev)
    yaw+=look_delta.x*k;pitch+=look_delta.y*k
    var lens_scale:=tan(deg_to_rad(target_fov*.5))
    scoped_fov=rad_to_deg(2.*atan(lerpf(tan(deg_to_rad(scoped_fov*.5)),lens_scale,1.-exp(-dt*25.))))
    var moving:float=actor.speed_factor
    var micro:=0. if still or reduced else optic*deg_to_rad(scoped_fov)*(.0024+.008*moving)
    var kick:=0. if reduced else shake*shake*deg_to_rad(scoped_fov)*.055
    var view:=Basis(Vector3.UP,yaw+micro*sin(sway*1.12)+kick*.14)*Basis(Vector3.RIGHT,pitch+micro*sin(sway*1.85)+kick)
    var relief:=Transform3D(view,socket+view.z*(.019*shake))
    var ready:=smoothstep(.01,.54,optic)
    if optic>0.:actor.shoulder_rifle(relief,ready)
    var axis:Transform3D=actor.eye.global_transform
    anchor=axis.origin
    # Follow a curved track around the hood, then the last few centimetres
    # straight down the eyepiece axis. Keep the landscape outside it wide.
    var far_weight:=pow(1.-smoothstep(0.,SEATED,optic),2.12)
    var clearance:=smoothstep(.06,.49,optic)*(1.-smoothstep(.49,.795,optic))
    var eye_pos:=rest.lerp(anchor,1.-far_weight)+view*Vector3(.235+prone*.058,.078,0.)*clearance
    if optic>0. and optic<SEATED:
        sweep.transform=Transform3D(Basis.IDENTITY,level);sweep.motion=eye_pos-level
        var cast:=get_world_3d().direct_space_state.cast_motion(sweep)
        if not cast.is_empty():eye_pos=level.lerp(eye_pos,cast[0])
    var seated:=optic>=SEATED
    # Estimate angular travel during a short shutter interval. Do not
    # smooth the aim or move the measured centre of the reticle.
    var motion:Vector3=global_basis.transposed()*(-view.z)
    smear=Vector2.ZERO
    if seated and prev>=SEATED and not reduced:
        var pixels:=Vector2(motion.x,-motion.y)/maxf(.001,2.*tan(deg_to_rad(scoped_fov*.5)))
        pixels.x/=get_viewport().get_visible_rect().size.aspect()
        smear=(pixels*.215).limit_length(.012)
        if smear.length()<.00038:smear=Vector2.ZERO
    update_shutter(view,prone)
    global_transform=axis if seated else Transform3D(view,eye_pos)
    var entry:=rad_to_deg(2.*atan(GLASS/(EYE_GAP*FIELD)))
    fov=scoped_fov if seated else lerpf(base,entry,smoothstep(.767,SEATED,optic))
    near=.25 if seated else (.019 if optic>.26 else .074)
    cull_mask=1 if seated else (7 if optic>.57 or arm<1.13 else 15)
    actor.visible=arm>1.13 or optic>.28
    land.set_optic(1. if seated else 0.)
    update_glass(seated)

func update_glass(seated:bool):
    var active:=optic>.48
    glass.visible=active
    var preview:=active and not seated
    insert.render_target_update_mode=SubViewport.UPDATE_ALWAYS if preview else SubViewport.UPDATE_DISABLED
    opening=smoothstep(SEATED,1.,optic) if wide else 0.
    if not active:return
    lens_material.set_shader_parameter('field_mix',opening)
    lens_material.set_shader_parameter('smear',smear)
    var viewport:=get_viewport().get_visible_rect().size
    if preview:
        optical.global_transform=actor.eye.global_transform
        var center:Vector3=optical.global_position-optical.global_basis.z*EYE_GAP
        var depth:=maxf(EYE_GAP,(global_position-center).dot(global_basis.z))
        pupil=unproject_position(center)/viewport
        radius=GLASS/(2.*depth*tan(deg_to_rad(fov*.5)))
    else:
        pupil=Vector2(.5,.5);radius=.5*FIELD
    lens_material.set_shader_parameter('pupil',pupil)
    lens_material.set_shader_parameter('aspect',viewport.x/viewport.y)
    # Model the observer moving through the field stop. Keep the calibrated
    # glass radius for the etched scale, but let the outer rim pass out of
    # view. The insert sees more scenery as its projected size increases.
    var spread:=smoothstep(.788,1.,optic) if wide else 0.
    var expansion:float=lerpf(1.,sqrt(1.+viewport.aspect()*viewport.aspect())/FIELD*1.16,spread)
    iris=radius*expansion
    if preview:
        optical.fov=rad_to_deg(2.*atan(tan(deg_to_rad(scoped_fov*.5))*FIELD*expansion))
    lens_material.set_shader_parameter('radius',iris)
    lens_material.set_shader_parameter('softness',(.0 if reduced else .92)*smoothstep(.51,.85,optic)*(1.-opening))
    lens_material.set_shader_parameter('progress',optic)
    lens_material.set_shader_parameter('recoil',0. if reduced else shake)
    lens_material.set_shader_parameter('preview',preview)
    var strength:=lerpf(.043,.063,smoothstep(1.6,12.,scoped_fov))
    lens_material.set_shader_parameter('distortion',strength*(.32 if reduced else 1.))

func ready_to_fire() -> bool:return optic>=.999 and absf(fov-target_fov)<.05
