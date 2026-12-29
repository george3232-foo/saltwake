extends Node
# Staged mission times. Both views of the last shot share one live World3D.
var app
var time:=0
var truck:Dictionary
var subject:Dictionary
var box:=SubViewport.new()
var close:=Camera3D.new()
var where:='user://'
var sample:=false
var stamps:=[24,52,71,82,86,103,127,147,161,174,189,192,195,201,208,217,225,236,248,263,279,300,319,335]
var set_time:=1325
const FIRE:=192
const FIRST:=FIRE-31
const LAST:=FIRE+151
const END:=365
var images:=0
var prev_time:=-1
var origin:Vector3
var side:Vector3
var front:Vector3
var records:=[]
var photo_mode:=1

# Opening tracking shots and live gameplay are staged at different mission
# times. The last camera is simultaneous with the scope view.
const LEAD:=1120
var cine:=Camera3D.new()
var heading:=Basis.IDENTITY
var reel:=0

func begin(game):
    app=game;process_physics_priority=-6
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with('--out='):where=arg.trim_prefix('--out=')
        if arg=='--sample':sample=true
    if where=='user://' or not DirAccess.dir_exists_absolute(where):
        push_error('Set --out to a dedicated capture directory.');app.quit_game(1);return
    app.action('start');app.hud.hide();add_child(cine);cine.current=true;cine.near=.06;cine.far=3200.
    var start:Vector3=app.land.waypoint.S
    var stop:Vector3=app.land.waypoint.A
    var travel:Vector3=(stop-start).normalized()
    app.player.position=app.land.on_ground(start.lerp(stop,.46))+Vector3.UP*.025
    app.camera.yaw=atan2(-travel.x,-travel.z)
    heading=Basis(Vector3.UP,app.camera.yaw);app.scout.rotation.y=app.camera.yaw;app.info_time=0.
    RenderingServer.frame_post_draw.connect(grab)

func button(code:int,down:=true):
    var e:=InputEventKey.new();e.keycode=code;e.pressed=down;app._input(e)

func roll():
    if reel<=360:
        if reel==1:button(app.mapping.forward)
        if reel==58:button(app.mapping.sprint)
        if reel==151:
            button(app.mapping.forward,false);button(app.mapping.sprint,false)
            button(app.mapping.prone);button(app.mapping.prone,false)
        if reel==212:
            print('STANCE grounded=',app.prone,' pose=',app.scout.lowering)
            if not app.prone:app.quit_game(5);return
        if reel==219:button(app.mapping.forward);button(app.mapping.sprint)
        var p:Vector3=app.player.position
        var a:=smoothstep(6.,302.,float(reel))
        var phi:=2.905-2.81*a
        var radius:=4.11+1.26*a
        var settle:=smoothstep(146.,200.,float(reel))-smoothstep(214.,263.,float(reel))
        var eye:=p+heading*Vector3(sin(phi)*radius,1.24+.68*a-.59*settle,cos(phi)*radius)
        eye.y=maxf(eye.y,app.land.level(eye.x,eye.z)+.55)
        if reel==276:app.camera.current=true
        cine.position=eye;cine.fov=32.+9.*a
        cine.look_at(p+Vector3.UP*(.94+.23*a-.54*settle)-heading.z*.47)
    elif reel<=540:
        if reel==361:
            cine.current=true
            app.held.clear();app.run.begin();app.run.t=889;app.low=true
            truck=app.fleet.for_relay(0);app.fleet.motion(0.)
        var u:=smoothstep(350.,555.,float(reel))
        var p:Vector3=truck.node.position
        var x:Vector3=truck.node.global_basis.x;var z:Vector3=truck.node.global_basis.z
        cine.position=p+x*(6.19-7.81*u)+z*(6.54+1.83*u)+Vector3.UP*(1.06+.53*u)
        cine.look_at(p+Vector3.UP*1.33);cine.fov=27.65
    else:
        overload_scene(reel-540)

func overload_scene(frame:int):
    if frame==1:
        app.order=0;app.action('retry');app.hud.show();cine.current=false;app.camera.current=true
        app.run.begin();app.player.position=app.land.waypoint.A+Vector3.UP*.04
        app.run.t=1480;app.fleet.motion(0.);truck=app.fleet.for_relay(0)
        app.info_time=0.;app.camera.yaw=-.19;app.scout.rotation.y=-.19;app.camera.pitch=-.133
    if frame==24:button(app.mapping.prone);button(app.mapping.prone,false)
    if frame==68:click(MOUSE_BUTTON_RIGHT)
    if frame==112:click(MOUSE_BUTTON_WHEEL_UP)
    if frame==139:click(MOUSE_BUTTON_WHEEL_UP)
    if frame<263:
        var focus:Vector3=app.fleet.center(truck,false)
        track(focus,.14 if frame<100 else .32)
    if frame==182 or frame==262:click(MOUSE_BUTTON_LEFT)
    if frame==183 or frame==263:
        click(MOUSE_BUTTON_LEFT,false)
        print('PANEL ',frame,' shots=',app.run.shots,' hits=',app.run.impacts[0],' state=',app.run.state,' low=',app.prone)
    if frame==214:click(MOUSE_BUTTON_WHEEL_DOWN)
    if frame==263:
        if not truck.burn or app.run.shots!=2 or not app.prone:app.quit_game(6);return
        origin=truck.wreck.plume.pos;front=truck.node.global_basis.x;side=truck.node.global_basis.z
    if frame>=263 and frame<375:
        track(origin+Vector3.UP*(1.52+smoothstep(264.,358.,frame)*5.13),.132)
    if frame>=375:
        if frame==375:
            app.hud.get_parent().hide();cine.current=true;click(MOUSE_BUTTON_RIGHT,false)
        # Continue in the same world; the camera moves, the plume does not turn.
        var t:=float(frame-375)/float(LEAD-540-375)
        var yaw:=-.841+1.927*t
        var ray:=side*cos(yaw)+front*sin(yaw)
        cine.position=origin+ray*(55.-27.1*t)+Vector3.UP*(6.+4.2*t)
        cine.look_at(origin+Vector3.UP*(11.34-5.95*t+3.15*sin(PI*t))+front*(1.1+t))
        cine.fov=42.-6.3*t
func scope_scene():
    cine.current=false;app.camera.current=true;app.order=0;app.action('retry');app.hud.get_parent().show();app.hud.show()
    app.player.position=app.land.waypoint.A+Vector3.UP*.04
    app.low=true;app.info_time=0.
    app.run.begin();truck=app.fleet.for_relay(0);subject=app.fleet.humans[truck.actors[1]]
    app.run.t=set_time+truck.id*6
    app.fleet.motion(0.)
    app.camera.yaw=-.21;app.camera.pitch=-.135
    front=truck.node.global_basis.x;side=truck.node.global_basis.z
    origin=app.land.on_ground(truck.node.to_global(Vector3(3.73,0,1.42)))
    app.camera.sight(origin+Vector3.UP)
    app.scout.rotation.y=app.camera.yaw;app.scout.prev_yaw=app.camera.yaw
    box.size=Vector2i(960,540) if sample else Vector2i(1920,1080)
    box.gui_disable_input=true;box.own_world_3d=false;box.render_target_update_mode=SubViewport.UPDATE_DISABLED
    box.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
    add_child(box);box.add_child(close);close.current=true;close.near=.05;close.far=1100.
    close.fov=30.5
    print('SAMPLE start: ',app.run.t,' pos=',origin,' truck=',truck.id,' actor=',subject.id,' front=',front,' side=',side)

func click(button:int,down:=true):
    var e:=InputEventMouseButton.new();e.button_index=button;e.pressed=down;app._input(e)

func track(at:Vector3,w:float):
    var dir:Vector3=(at-app.camera.global_position).normalized()
    app.camera.yaw=lerp_angle(app.camera.yaw,atan2(-dir.x,-dir.z),w)
    app.camera.pitch=lerpf(app.camera.pitch,asin(dir.y),w)

func set_close():
    var t:=float(time-FIRE)/60.
    var a:=smoothstep(-.75,1.10,t)
    var b:=smoothstep(.11,1.07,t)
    var land:=origin+front*lerpf(-1.03,.78,a)+side*lerpf(.41,-.70,a)
    var drift:=smoothstep(-.12,1.79,t)
    var look:Vector3=app.land.on_ground(land)+Vector3.UP*lerpf(.91,.23,b)
    look+=front*lerpf(-.13,-.16,b)+side*.095*b
    var eye:=origin+front*(2.21-.65*a)+side*(4.35-.43*a)+Vector3.UP*(1.38+.45*b)
    if photo_mode==1:eye=origin+front*(-1.96+2.11*a+2.21*drift)+side*(5.06-1.19*a-1.74*drift)+Vector3.UP*(1.25+1.60*b+.15*drift)
    if photo_mode==2:eye=origin+front*(.17+1.40*a)+side*(4.82-.84*a)+Vector3.UP*(1.03+1.0*b)
    close.global_position=eye;close.look_at(look)

func grab():
    if sample and reel in [12,55,87,129,150,164,173,185,205,226,241,262,291,333,358,375,402,452,510,543,590,626,645,665,712,732,799,802,804,805,817,826,832,847,850,861,874,886,908,926,949,995,1040,1090,1117]:
        get_viewport().get_texture().get_image().save_jpg(where.path_join('start-%04d.jpg'%reel),.95)
    if time<=0 or time==prev_time:return
    prev_time=time
    var key:=time in stamps
    if key:
        var p:Vector3=subject.node.jacket.global_position
        var h:Vector3=subject.node.hood.global_position
        print('FRAME ',time,' out=',snappedf(subject.out,.001),' state=',subject.down,' hip=',front.dot(p-origin),' / ',side.dot(p-origin),' / ',p.y-origin.y,' neck=',h.y-origin.y,'  ',app.camera.zoom_idx,'  ',app.run.shots)
        if sample:get_viewport().get_texture().get_image().save_jpg(where.path_join('scope-%03d.jpg'%time),.96)
    if time>=FIRST and time<=LAST:
        if not sample or key:
            var img:=box.get_texture().get_image()
            if img.save_jpg(where.path_join('close-%03d.jpg'%time),.988)!=OK:app.quit_game(4);return
            images+=1
        if subject.down:
            var rig=subject.rig
            var seat:Vector3=rig.torso.global_position
            records.append([time,seat.x,seat.y,seat.z,rig.skull.global_position.y-origin.y,rig.loose.global_position.distance_to(seat),rig.gap(),rig.at_rest])

func _physics_process(_dt:float):
    if not app or app.quit_pending:return
    reel+=1
    if reel<=LEAD:roll();return
    if reel==LEAD+1:scope_scene()
    time+=1
    if time==47:click(MOUSE_BUTTON_RIGHT)
    if time==89:click(MOUSE_BUTTON_WHEEL_UP)
    if time==131:click(MOUSE_BUTTON_WHEEL_UP)
    var chest:Vector3=subject.node.jacket.to_global(Vector3.UP*.28)
    if time<FIRE:
        var lead:Vector3=truck.node.position+Vector3.UP*1.29
        chest+=subject.motion*.046*smoothstep(135.,172.,time)
        var at:=lead.lerp(chest,smoothstep(77.,139.,time))
        track(at,.1 if time<126 else .33)
    if time==FIRE:
        print('FIRE ',time,' ',app.camera.ready_to_fire(),' ',app.fleet.closest_hit(app.camera.global_position,-app.camera.global_basis.z),' ',app.run.t)
        click(MOUSE_BUTTON_LEFT)
    if time==FIRE+1:
        click(MOUSE_BUTTON_LEFT,false)
        if not subject.down or app.run.shots!=1 or truck.burn:
            print('SHOT FAILED ',app.info,' ',app.run.shots);app.quit_game(3);return
        print('IMPACT shot=',app.run.shots,' magazine=',app.run.mag,' bodies=',subject.rig.bodies.size(),' joints=',subject.rig.links.size(),' velocity=',subject.motion)
    if time>FIRE+6 and subject.down:
        track(subject.rig.torso.global_position+Vector3.UP*.06,.095)
    if time==FIRST-6:
        box.render_target_update_mode=SubViewport.UPDATE_ALWAYS
        subject.node.skin.body.lod_bias=5.;subject.node.rifle.lod_bias=5.
    if time>=FIRST-6 and time<=LAST:set_close()
    if time==LAST+1:box.render_target_update_mode=SubViewport.UPDATE_DISABLED
    if time==END:
        var rig=subject.rig
        var dist:float=rig.torso.global_position.distance_to(rig.loose.global_position)
        var height:float=rig.torso.global_position.y-app.land.level(rig.torso.global_position.x,rig.torso.global_position.z)
        var success:bool=subject.down and app.run.shots==1 and rig.bodies.size()==14 and rig.links.size()==12 and dist>.24 and height<.5
        print('END sampling=',sample,' frames=',images,' valid=',success,' torso height=',height,' rifle distance=',dist,' resting=',rig.at_rest)
        var file:=FileAccess.open(where.path_join('motion.json'),FileAccess.WRITE)
        file.store_string(JSON.stringify(records));file.close()
        app.quit_game(0 if success and (sample or images==LAST-FIRST+1) else 2)
