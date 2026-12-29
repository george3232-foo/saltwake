extends Node
## Explicit QA only. Use -- --verify and optionally --out=/absolute/path.
var main
var out:='user://'
var failures:=0
var checks:=0
var report:={}
var travel:=[]
var captures:=true
var tag:=''
var begin_ms:=0
var trace_frames:=[]
func expect(ok:bool,msg:String):
    checks+=1
    if not ok:failures+=1;print('SW [FAIL] ',msg)
    else:print('SW [PASS] ',msg)
func snap(id:String):
    if not captures:return
    main.hud.queue_redraw()
    for i in 3:await RenderingServer.frame_post_draw
    var view:=get_viewport()
    var image:=view.get_texture().get_image()
    var e:=image.save_jpg(out.path_join(tag+id+'.jpg'),.956)
    if e!=OK:print('SW snap error ',e)
    report[id]={'draws':int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),'primitives':int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),'video_MiB':snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.,.1),'px':[image.get_width(),image.get_height()]}
    # CharacterBody3D.move_and_slide() selects the render delta outside a
    # physics frame. Resume the fixture on the 60 Hz clock after readback.
    await get_tree().physics_frame
func tick(n:int):
    for i in n:
        if main.mode!=main.PLAY:break
        main.play_tick(1./60.)
func hold(k:String,flag:bool):main.held[main.mapping[k]]=flag
func run_to(post:String,steps:=1500):
    main.aiming=false;main.low=false;hold('forward',true);hold('sprint',true)
    var elapsed:=0
    var slip:=0.;var supports:=0;var peak_lift:=0.
    var p:Vector3=main.player.position
    for i in steps:
        var goal:Vector3=main.land.waypoint[post]
        var d:Vector3=goal-main.player.position;d.y=0
        if d.length()<.62:break
        main.camera.yaw=atan2(-d.x,-d.z);main.camera.pitch=-.083
        tick(1);elapsed+=1
        if i>40 and i<180 and post=='A':
            for j in 2:
                var foot:Vector3=main.scout.feet[j].global_position
                if main.scout.planted[j]:
                    supports+=1;slip=maxf(slip,foot.distance_to(main.scout.anchors[j]))
                peak_lift=maxf(peak_lift,foot.y-main.land.level(foot.x,foot.z)-.11)
        if i==150:await snap('run_'+post)
        if i%120==119:
            await get_tree().physics_frame
            if p.distance_to(main.player.position)<.25:break
            p=main.player.position
    hold('forward',false);hold('sprint',false);tick(20)
    if post=='A':
        expect(supports>35 and slip<.002 and peak_lift>.17,'sprint swing and world-space stance locks')
        var rest:=0.
        for boot in main.scout.feet:
            var p0:Vector3=boot.global_position
            rest=maxf(rest,absf(p0.y-main.land.level(p0.x,p0.z)-.11))
        expect(rest<.04,'feet ease to ground at rest')
        report['gait']={'support_samples':supports,'max_slip_m':slip,'peak_lift_m':peak_lift,'rest_error_m':rest}
    var diff:float=main.dist(post)
    travel.append({'post':post,'ticks':elapsed,'remaining':diff,'pos':str(main.player.position)})
    expect(diff<1.8,'Navigate to '+post+' · %.2f m remaining'%diff)
    if diff>=1.8:
        print('SW stuck ',main.player.position,' target ',main.land.waypoint[post])
func aim(i:int,core:bool):
    main.aiming=true;main.camera.still=true;main.camera.select(2);tick(44)
    var pos:Vector3=main.fleet.center(main.fleet.for_relay(i),core)
    main.camera.sight(pos);tick(2);main.camera.sight(pos);main.fleet.capture_targets();tick(5)
    var h:Dictionary=main.fleet.closest_hit(main.camera.position,-main.camera.global_basis.z)
    expect(h.type==('core' if core else 'panel') and h.index==i,'Sight R%d %s: '%[i+1,'core' if core else 'panel']+str(h.type))
func click():main.request_shot();tick(1)
func reducer_checks():
    var sim=main.Run.new(main.spec)
    sim.begin();sim.t=60;expect(sim.hit(1,'panel').begins_with('Folded'),'fold lock')
    sim.t=180;expect(sim.hit(0,'core')=='Shield closed','shutter boundary')
    sim.t=480;sim.hit(0,'core');sim.hit(0,'panel');expect(sim.events.size()==1,'single event per relay')
    sim.t=11159;sim.tick();expect(sim.result=='Uplink reached','tick 11160 expiry')
    sim=main.Run.new(main.spec);sim.begin();sim.t=11158;sim.tick();sim.hit(0,'panel');sim.hit(0,'panel');sim.hit(1,'panel');sim.hit(1,'panel');sim.tick()
    expect(sim.active and sim.complete,'both disabled at 11159')
    sim.t=12599;sim.transmit=119;sim.tick();sim.interact(true,false);expect(sim.result=='Channel closed','tick 12600 precedence')
    sim=main.Run.new(main.spec);sim.begin();sim.mag=0;sim.reserve=0
    for i in 180:sim.interact(false,true)
    sim.begin_reload()
    for i in 144:sim.tick()
    expect(sim.mag==3 and sim.reserve==12,'empty reserve and refill')
    for i in 5:
        sim.harm();sim.harm()
        for j in 120:sim.tick()
    expect(sim.result=='Signal lost','damage grace and failure')
    sim=main.Run.new(main.spec);sim.begin();sim.t=3960;sim.hit(1,'panel');sim.hit(1,'panel');sim.hit(0,'core');sim.t=12598;sim.transmit=119;sim.tick();sim.interact(true,false)
    expect(sim.result=='Rescue confirmed','R2 first and last legal send')

func begin(app):
    main=app;main.queued=true
    for param in OS.get_cmdline_user_args():
        if param.begins_with('--out='):out=param.trim_prefix('--out=')
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
    await get_tree().physics_frame
    if OS.get_cmdline_user_args().has('--trace'):
        await trace();return
    if OS.get_cmdline_user_args().has('--replay'):
        replay();return
    reducer_checks();timing_edges();check_kit();check_daylight()
    await snap('title');main.action('manual');await snap('guide');main.action('credits');await snap('credits');main.action('manual');main.action('back');main.action('options');await snap('options');main.action('back')
    main.action('start');tick(6);await snap('approach')
    await run_to('A');main.clicked_use=true;tick(2);expect(main.run.active,'start')
    main.camera.yaw=-.06;main.camera.pitch=-.105;tick(3);await snap('split')
    main.action('manual');var frozen:int=main.run.t;tick(7);main.action('back');main.action('resume');expect(main.run.t==frozen,'pause freezes clock')
    main.run.t=1442;tick(1);main.locate();tick(30);main.aiming=true
    var approach_radii:=[]
    for i in 38:
        tick(1)
        if i>=27 and i<=34:approach_radii.append(main.camera.radius)
        if i in [0,7,12,16,18,20,22,24,26,28,30,32,34,36]:await snap('scope'+str(i))
        if i==24:
            expect(main.camera.glass.visible and main.camera.fov==main.camera.base and main.camera.insert.render_target_update_mode==SubViewport.UPDATE_ALWAYS,'magnified insert with wide surroundings')
    var radius_step:=0.
    for i in range(1,approach_radii.size()):radius_step=maxf(radius_step,absf(approach_radii[i]-approach_radii[i-1]))
    report['daylight']['approach_radii']=approach_radii
    expect(radius_step<.079 and absf(approach_radii[-1]-approach_radii[-2])<.021,'continuous aperture at the final scope handoff')
    expect(main.camera.iris>main.camera.radius*2. and main.camera.iris>1.,'wide field stop moves beyond the corners')
    await snap('scan');check_scope()
    expect(pose_error(main.scout,true)<.0005,'both skinned wrists stay on the shouldered rifle')
    aim(0,true);await snap('clean')
    expect(main.camera.opening>.999 and main.camera.lens_material.get_shader_parameter('field_mix')>.999,'seated field fills the viewport')
    await measure_wide()
    main.action('opt:wide');main.camera.update_glass(true)
    expect(main.camera.opening==0. and not main.prefs.wide,'classic circular field remains selectable')
    await snap('circular');await measure_glass()
    main.action('opt:wide');main.camera.update_glass(true)
    click();expect(main.run.state[0]=='silent','first clean disable')
    main.aiming=false;tick(34);main.run.t=3800;tick(4)
    await run_to('B');main.run.t=6420;tick(80)
    aim(1,false);await snap('east');click();tick(61);click();expect(main.run.state[1]=='overload','panel pair')
    if main.fleet.for_relay(1).burn:await impact_start(main.fleet.for_relay(1))
    main.aiming=false;tick(38);await snap('survives')
    await run_to('C');hold('use',true);tick(52);hold('use',false);tick(1);expect(main.run.transmit==0,'send interrupted')
    hold('use',true);tick(120);expect(main.run.result=='Rescue confirmed','full run sends');await snap('result')
    await second_pass()
    await rolling_test()
    await single_fall()
    turning_check()
    capture_checks()
    await prone_check()
    crosswind_check()
    var counts:=[]
    for i in 10:
        main.action('retry');tick(1);await get_tree().process_frame;await get_tree().process_frame
        counts.append(get_tree().get_node_count())
    expect(counts.max()==counts.min() and main.fx.explosions.is_empty() and main.run.shots==0,'ten clean resets: '+str(counts))
    report['resets']=counts;report['travel']=travel;report['checks']=checks;report['failures']=failures
    finish('validation')
func finish(kind:String):
    report['checks']=checks;report['failures']=failures
    report['gpu']=RenderingServer.get_video_adapter_name();report['driver']=RenderingServer.get_current_rendering_driver_name();report['method']=RenderingServer.get_current_rendering_method()
    var file:=FileAccess.open(out.path_join(kind+'.json'),FileAccess.WRITE);file.store_string(JSON.stringify(report,'  '));file.close()
    print('SW END ',kind,' ',checks,' checks, failures ',failures)
    main.quit_game(1 if failures else 0)
var tracing:=false
var trace_tick:=0
var segment:=900
func trace():
    # Set the start of each held encounter only. Physics and aiming advance on
    # normal 60 Hz ticks independent of rendering, including on slow frames.
    for param in OS.get_cmdline_user_args():
        if param.begins_with('--duration='):segment=clampi(roundi(float(param.trim_prefix('--duration='))*10),180,900)
    main.action('start');main.player.position=main.land.waypoint.A+Vector3.UP*.04
    main.run.begin();main.run.t=1360;tick(10);main.locate()
    for i in 45:await RenderingServer.frame_post_draw
    begin_ms=Time.get_ticks_msec();main.queued=false;process_physics_priority=-6
    tracing=true;RenderingServer.frame_post_draw.connect(watch_frame)
func trace_physics():
    if trace_tick>=6*segment or main.mode==main.END:
        tracing=false;main.queued=true;RenderingServer.frame_post_draw.disconnect(watch_frame)
        report['viewport']=str(get_viewport().get_texture().get_size());report['frames']=trace_frames
        report['duration_ms']=Time.get_ticks_msec()-begin_ms
        expect(main.run.state==['overload','overload'] and main.run.shots==4,'two overloads in trace')
        expect(main.fx.rows.size()==26 and main.fx.explosions.size()==2,'bounded debris')
        expect(trace_tick==segment*6,'all six trace stages')
        finish('timings');return
    trace_stage=floori(trace_tick/float(segment))
    var frame:=trace_tick%segment
    if frame==0:
        print('SW TRACE ',trace_stage,' tick ',trace_tick,' mission ',main.run.t)
        match trace_stage:
            0:main.camera.yaw=-.22;main.camera.pitch=-.12
            1:main.low=true;main.aiming=true;main.camera.select(0);main.locate()
            2:main.camera.select(2)
            3:main.aiming=false;main.low=false;trigger('reload')
            4:
                hold('forward',false);hold('sprint',false)
                if segment<900:main.player.position=main.land.waypoint.B+Vector3.UP*.04
                else:expect(main.dist('B')<1.8,'timed crossing to Veil')
                main.run.t=6410;main.low=true;main.aiming=true;main.camera.select(2)
            5:main.aiming=false;main.low=false;main.camera.yaw=-.48;main.camera.pitch=-.08
    if trace_stage==3:navigate('B')
    if trace_stage in [2,4] and frame<129:
        var slot:=0 if trace_stage==2 else 1
        main.camera.sight(main.fleet.center(main.fleet.for_relay(slot),false))
        if frame in [55,121]:mouse_event(MOUSE_BUTTON_LEFT)
    trace_tick+=1
func key_event(code:int,pressed:=true):
    var ev:=InputEventKey.new();ev.keycode=code;ev.pressed=pressed;main._input(ev)
func mouse_event(id:int,pressed:=true):
    var ev:=InputEventMouseButton.new();ev.button_index=id;ev.pressed=pressed;main._input(ev)
func trigger(k:String):
    key_event(main.mapping[k]);key_event(main.mapping[k],false)

func second_pass():
    # Alternate convoy. Follow a moving target at each zoom; resolve a shot against
    # the transforms that were drawn, including when the next tick moves the car.
    main.action('retry');tick(2)
    expect(main.fleet.trucks[2].role=='R1','alternate order')
    main.player.position=main.land.waypoint.A+Vector3.UP*.04;tick(9);trigger('use');tick(1)
    main.run.t=659;tick(1);mouse_event(MOUSE_BUTTON_RIGHT);tick(14)
    mouse_event(MOUSE_BUTTON_LEFT);tick(1)
    expect(main.run.shots==0,'moving lens blocks trigger')
    var raised:float=main.camera.optic
    mouse_event(MOUSE_BUTTON_RIGHT,false);tick(3)
    expect(main.camera.optic>0. and main.camera.optic<raised,'partial raise reverses from current position')
    mouse_event(MOUSE_BUTTON_RIGHT);tick(37)
    var errors:=[]
    for i in 3:
        key_event(KEY_1+i);tick(28)
        var vehicle:Dictionary=main.fleet.for_relay(0)
        var focus:Vector3=main.fleet.center(vehicle,false)
        main.camera.sight(focus);main.fleet.capture_targets()
        var pixel:Vector2=main.camera.unproject_position(focus)
        var diff:float=pixel.distance_to(main.hud.size*.5)
        var h:Dictionary=main.fleet.closest_hit(main.camera.position,-main.camera.global_basis.z)
        errors.append(diff)
        expect(vehicle.speed>1. and main.camera.ready_to_fire() and h.type=='panel' and diff<2.,'moving panel: %.1f degrees, %.3f viewport pixels'%( [main.camera.fov,diff] ))
        await snap('motion_'+str(i))
    report['reticle_error']=errors
    mouse_event(MOUSE_BUTTON_LEFT);tick(1)
    expect(main.run.impacts[0]==1 and main.run.mag==2,'hit on crossing')
    trigger('reload');tick(16);trigger('reload');tick(1)
    expect(main.run.reload==0 and main.run.mag==2 and main.run.reserve==15,'cancel reload')
    expect(main.camera.optic<.72 and not main.camera.ready_to_fire(),'reload lowers rifle from eye')
    trigger('reload');tick(144)
    expect(main.run.mag==3 and main.run.reserve==14,'finish reload')
    main.run.t=6460;tick(3)
    var pt:Vector3=main.fleet.center(main.fleet.for_relay(1))
    main.camera.sight(pt);var obstacle:Dictionary=main.fleet.closest_hit(main.camera.position,-main.camera.global_basis.z)
    expect(obstacle.type=='sand' and obstacle.d<260. and not main.fleet.visible_between(main.camera.position,pt),'fin blocks R2 from Split')
    await snap('obstruction')
    main.player.position=main.land.waypoint.B+Vector3.UP*.04;tick(4)
    expect(main.fleet.visible_between(main.camera.position,pt),'Veil clears fin')
    main.run.t=6460;aim(1,true);mouse_event(MOUSE_BUTTON_LEFT);tick(1)
    expect(main.run.state[1]=='silent' and main.run.state[0]=='live','R2 first through optics')
    aim(0,false);tick(10);click()
    expect(main.run.complete and main.run.state[0]=='overload' and main.run.shots==3,'reverse mixed solution')
    var snap_t:int=main.run.t;var sim_time:float=main.fx.clock
    key_event(KEY_ESCAPE);tick(5)
    expect(main.fx.rows.size()==13 and main.fx.rows[0].freeze and main.run.t==snap_t and main.fx.clock==sim_time,'pause freezes explosion and debris')
    key_event(KEY_ESCAPE);tick(1)
    expect(not main.fx.rows[0].freeze,'resume debris')
    main.action('retry');tick(2)
    expect(main.run.t<0 and main.fx.rows.is_empty() and main.fx.active.is_empty() and main.sound.hot.is_empty(),'restart clears smoke, debris and emitters')

func timing_edges():
    for method in ['core','panel']:
        var sim=main.Run.new(main.spec);sim.begin();sim.t=4080
        sim.hit(1,method);sim.hit(1,method);sim.t=4320;sim.hit(0,method);sim.hit(0,method)
        expect(sim.complete and sim.events.size()==2,'both '+method+' solution')
        sim.transmit=119;sim.harm();sim.interact(false,false)
        expect(sim.transmit==0 and sim.result.is_empty(),'damage interrupts '+method+' send')
    var sim=main.Run.new(main.spec);sim.begin();sim.reserve=0
    for i in 179:sim.interact(false,true)
    sim.interact(false,false)
    expect(sim.refill==0 and sim.reserve==0,'reserve hold interruption')
    sim.t=3719;var folded:bool=not sim.up(1);sim.tick()
    expect(folded and sim.up(1),'deploy exactly at 3720')
    sim.t=11159;sim.hp=20;sim.tick();sim.harm();sim.hit(0,'core')
    expect(sim.result=='Uplink reached' and sim.hp==20 and sim.events.is_empty(),'expiry precedes lethal damage and hit')
# The driver supplies movement, pointer and button commands before the live
# physics tick. No positions, clock, ammunition or hit outcomes are assigned.
var replaying:=false
var leg:='A'
var events:=[]
var replay_tick:=0
var last_us:=0
var trace_stage:=0
func mark(label:String):
    events.append([main.run.t,label,str(main.player.position),main.run.hp,main.run.mag])
    print('SW EVENT ',events[-1])
func navigate(id:String)->bool:
    var d:Vector3=main.land.waypoint[id]-main.player.position;d.y=0.
    var move:=d.length()>.72
    if move:
        main.camera.yaw=atan2(-d.x,-d.z);main.camera.pitch=-.088
    hold('forward',move);hold('sprint',move)
    return not move and main.walking.length()<.05
func watch_frame():
    var now:=Time.get_ticks_usec()
    if last_us>0:
        trace_frames.append([trace_stage,(now-last_us)/1000.,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.,.1)])
    last_us=now
func replay():
    main.action('start');main.queued=false;process_physics_priority=-6
    replaying=true;begin_ms=Time.get_ticks_msec()
    RenderingServer.frame_post_draw.connect(watch_frame)
    mark('begin')
func _physics_process(_dt):
    if tracing:trace_physics();return
    if not replaying:return
    replay_tick+=1
    var stamp:int=main.run.t
    if main.mode==main.END or replay_tick>13700:
        replaying=false;main.queued=true;RenderingServer.frame_post_draw.disconnect(watch_frame)
        mark('end: '+main.run.result)
        expect(main.run.result=='Rescue confirmed' and main.run.shots==3,'continuous mission')
        expect(main.run.state==['silent','overload'],'continuous mixed solution')
        report['events']=events;report['frames']=trace_frames;report['duration_ms']=Time.get_ticks_msec()-begin_ms
        report['viewport']=str(get_viewport().get_texture().get_size());report['elapsed_ticks']=replay_tick
        finish('replay');return
    if leg=='A':
        if navigate('A'):
            trigger('use');leg='west';mark('start at Split')
    elif leg=='west':
        if stamp==850:trigger('focus');mouse_event(MOUSE_BUTTON_RIGHT);trace_stage=1
        if stamp==1380:key_event(KEY_3)
        if stamp>=1380 and stamp<=1500:main.camera.sight(main.fleet.center(main.fleet.for_relay(0)))
        if stamp==1499:mouse_event(MOUSE_BUTTON_LEFT);mark('west core');trace_stage=2
        if stamp==1575:
            mouse_event(MOUSE_BUTTON_RIGHT,false);trigger('reload');leg='B';trace_stage=3
    elif leg=='B':
        if navigate('B'):
            trigger('crouch');leg='east';mark('Veil')
    elif leg=='east':
        if stamp==3640:trace_stage=4;trigger('focus');key_event(KEY_1);mouse_event(MOUSE_BUTTON_RIGHT)
        if stamp>3720 and stamp<=6480:
            main.camera.sight(main.fleet.center(main.fleet.for_relay(1),false))
            if stamp==4920:key_event(KEY_2)
            if stamp==6270:key_event(KEY_3)
            if stamp in [6400,6468]:mouse_event(MOUSE_BUTTON_LEFT);mark('east panel');trace_stage=4
        if stamp==6720:
            mouse_event(MOUSE_BUTTON_RIGHT,false);trigger('crouch');leg='C';trace_stage=5
    elif leg=='C':
        if navigate('C'):
            hold('use',true);leg='send';mark('transmit')
func check_scope():
    var cam=main.camera
    var character=main.scout
    var diff:float=cam.global_position.distance_to(character.eye.global_position)
    var axis:float=cam.global_basis.z.dot(-character.rifle.global_basis.x)
    var muzzle_error:float=character.muzzle.global_position.distance_to(character.rifle.to_global(character.BARREL))
    expect(diff<.0003 and axis>.99999 and muzzle_error<.0003,'eye relief, rifle axis and barrel registration')
    expect(cam.glass.visible and cam.radius>.427 and cam.insert.render_target_update_mode==SubViewport.UPDATE_DISABLED,'full ocular returns to a single view')
    report['optic']={'socket_error_m':diff,'axis_dot':axis,'radius_fraction':cam.radius}

func impact_start(tr:Dictionary):
    var crew:Array=tr.actors.map(func(i):return main.fleet.humans[i])
    expect(crew[0].seated and not crew[1].seated and not crew[2].seated and crew.all(func(m):return m.down and m.node.visible),'driver retained and both dismounts react')
    var prev:Vector3=crew[1].node.position
    var driver:Transform3D=crew[0].node.jacket.transform
    await step_jolt(12);await snap('lift')
    await step_jolt(12);await snap('blast')
    var body=tr.wreck
    var wheel_gap:=0.
    for wheel in tr.wheels:
        var pt:Vector3=wheel.global_position
        wheel_gap=maxf(wheel_gap,pt.y-main.land.level(pt.x,pt.z)-.422)
    expect(body.peak>.33 and wheel_gap>.38 and absf(body.tilt.z)>.1,'tyre lift and chassis pitch during overload')
    expect(crew[1].node.position.distance_to(prev)>.43 and crew[0].node.jacket.transform!=driver,'crew impulse and independent cabin brace')
    expect(main.fleet.humans.any(func(m):return not m.down and m.node.brace>.12),'nearby survivors flinch')
    await step_jolt(17);await snap('crown')
    var pyro:Dictionary=tr.wreck.plume
    var voxels:Texture3D=pyro.crown.material_override.get_shader_parameter('fields')
    expect(voxels.get_depth()==128 and voxels.get_width()==128 and pyro.crown.visible and pyro.column.visible and main.fx.sprites.size()==128,'finite thermal and continuous column share a true 3D density field')
    var atlas:Texture3D=pyro.crown.material_override.get_shader_parameter('stages')
    var dust:MeshInstance3D=pyro.dust
    var dust_back:MeshInstance3D=dust.get_node('Behind')
    var size:float=dust.scale.x
    expect(atlas.get_width()==160 and atlas.get_depth()==672 and main.fx.smoke.phase(.4).x==1. and main.fx.smoke.phase(1.4).x==4.,'seven volumetric key fields advance and interpolate')
    expect(dust.visible and dust_back.material_override.get_shader_parameter('distant') and dust_back.material_override.render_priority<pyro.crown.material_override.render_priority and dust.material_override.render_priority>pyro.crown.material_override.render_priority,'the raised dust ring is split around the thermal')
    expect(main.fx.rows.size()==13 and main.fx.rows.any(func(m):return m.get_child(1).mesh is TorusMesh),'bounded mixture of tumbling debris')
    report['thermal']={'stages':7,'key_at_0_4':str(main.fx.smoke.phase(.4)),'start_dust_diameter_m':size,'width_m':pyro.crown.scale.x,'glare':main.camera.glare}
    var y0:float=pyro.crown.position.y
    var masked=main.land.terrain.get_shader_parameter('smoke0')
    expect(masked.w>.9 and Vector2(masked.x,masked.y).distance_to(Vector2(pyro.pos.x,pyro.pos.z))<.01,'smoke ground shadow follows the wreck')
    await step_jolt(24);await snap('touchdown')
    expect(dust.scale.x>size+2.,'ground front advances away from ignition')
    report.thermal['later_dust_diameter_m']=dust.scale.x
    await step_jolt(189);await snap('column')
    expect(pyro.crown.position.y>y0+12. and pyro.column.visible and pyro.column.global_basis.z.normalized().dot(Vector3.BACK)>.999,'thermal lifts clear; plume stays on world axes')
    var ground_error:=0.
    for w in tr.wheels:
        var pt:Vector3=w.global_position
        ground_error=maxf(ground_error,absf(pt.y-main.land.level(pt.x,pt.z)-.422))
    var drift:float=body.start.distance_to(tr.node.position)
    var flame:Vector3=tr.model.to_global(Vector3(-1.26,.14,0.))
    expect(drift>.6 and body.landed and body.settled and ground_error<.09,'grounded rest after skid, tyre error %.3f m'%ground_error)
    expect(body.plume.pos.distance_to(flame)<.02 and body.fuel.position.distance_to(flame)<.02,'smoke and fire sound stay with wreck')
    var seated:=rag_report(crew[0].rig)
    var free:=rag_report(crew[1].rig);var other:=rag_report(crew[2].rig)
    report['ragdolls']=[seated,free,other]
    expect(free.torso_above_terrain<.46 and other.torso_above_terrain<.46 and crew[1].node.visible,'fallen crew stays down and visible')
    expect(seated.bodies==6 and seated.joints==6 and seated.anchor_error<.044,'restrained torso, head and arms')
    expect(free.bodies==14 and free.joints==12 and free.anchor_error<.044 and other.anchor_error<.044,'limited limb joints remain connected')
    expect(free.resting and other.resting,'both exposed ragdolls come to rest')
    report['parked']={'lift_m':body.peak,'tyre_gap_m':wheel_gap,'drift_m':drift,'settled_tyre_error_m':ground_error,'pitch':body.tilt.z,'roll':body.tilt.x}

func rolling_test():
    main.action('retry');main.player.position=main.land.waypoint.A+Vector3.UP*.04
    main.run.begin();main.run.t=601;main.low=true;main.aiming=true;main.camera.still=true;main.camera.select(2)
    await step_jolt(45)
    var truck:Dictionary=main.fleet.for_relay(0)
    for i in 2:
        main.camera.sight(main.fleet.center(truck,false));click()
        if i==0:await step_jolt(61)
    expect(truck.burn and main.run.state[0]=='overload','moving two-hit overload')
    if not truck.burn:return
    var reaction=truck.wreck
    var start_speed:float=reaction.velocity.dot(reaction.forward)
    await step_jolt(15);await snap('rolling')
    var prev:Transform3D=truck.model.global_transform
    var driver=main.fleet.humans[truck.actors[0]]
    var prior:Transform3D=driver.node.jacket.transform
    key_event(KEY_ESCAPE);tick(9)
    expect(truck.model.global_transform==prev and driver.node.jacket.transform==prior,'pause holds chassis and driver pose in flight')
    key_event(KEY_ESCAPE);await step_jolt(12)
    expect(truck.model.global_transform!=prev and truck.actors.all(func(id):return main.fleet.humans[id].seated and main.fleet.humans[id].node.visible),'all three occupants move with wreck')
    await step_jolt(225)
    expect(start_speed>6. and reaction.distance>4. and reaction.settled,'moving wreck carries momentum then settles')
    var settled:Transform3D=truck.model.global_transform
    tick(135);expect(settled==truck.model.global_transform,'wreck persists after braking')
    report['cabin']=rag_report(driver.rig)
    expect(driver.rig.peak_belt_error<.001 and driver.rig.peak_error<.12 and driver.rig.gap()<.036 and driver.rig.torso.position.distance_to(truck.node.position)<2.1,'belt anchor follows rolling vehicle')
    report['rolling']={'launch_mps':start_speed,'lift_m':reaction.peak,'forward_m':reaction.distance,'finished':reaction.settled}
    main.run.t=1630;tick(10)
    var passenger=main.fleet.humans[main.fleet.trucks[0].actors[1]]
    expect(passenger.out>.99,'first dismount')
    main.run.t=3630;tick(100);expect(passenger.out==0. and not passenger.node.rifle.visible,'reboard before departure')
    main.run.t=6360;tick(236);expect(passenger.out>.99 and passenger.node.position.distance_to(main.fleet.trucks[0].node.position)<5.,'new cover at east stop')

func turning_check():
    main.action('retry');tick(34)
    main.camera.yaw+=1.44
    var steps:=0;var lift:=0.;var fixed:=0
    for i in 70:
        var left:Vector3=main.scout.feet[0].global_position
        var right:Vector3=main.scout.feet[1].global_position
        tick(1)
        if main.scout.pivot>=0:
            steps+=1
            var a:Vector3=main.scout.feet[0].global_position
            var b:Vector3=main.scout.feet[1].global_position
            lift=maxf(lift,maxf(a.y-main.land.level(a.x,a.z),b.y-main.land.level(b.x,b.z))-.11)
            if minf(a.distance_to(left),b.distance_to(right))<.001:fixed+=1
    expect(steps>=10 and fixed>=steps-2 and lift>.035 and main.scout.pivot==-1,'alternating steps when pivoting, one stationary foot')
    main.low=true;tick(36);main.aiming=true;tick(42)
    expect(main.camera.ready_to_fire() and main.camera.position.distance_to(main.scout.eye.global_position)<.001 and main.camera.position.y-main.player.position.y<1.22,'crouched eye drops with rifle')
    main.aiming=false;tick(40)
    expect(not main.camera.glass.visible and is_equal_approx(main.camera.fov,main.camera.base) and main.scout.visible,'release clears aperture and restores shoulder camera')
func optics_sample()->Image:
    for n in 3:await RenderingServer.frame_post_draw
    return get_viewport().get_texture().get_image()

func measure_glass():
    # Two frames of one frozen camera and scene, varying only the lens response.
    var shader:ShaderMaterial=main.camera.lens_material
    var strength:float=shader.get_shader_parameter('distortion')
    var through:Image=await optics_sample()
    shader.set_shader_parameter('distortion',0.)
    var flat:Image=await optics_sample()
    shader.set_shader_parameter('distortion',strength)
    var size:=through.get_size();var middle:=Vector2(size)*.5
    var radius:float=size.y*main.camera.radius
    var error:=[0.,0.,0.];var samples:=[0,0,0]
    for y in range(0,size.y,4):
        for x in range(0,size.x,4):
            var r:=Vector2(x,y).distance_to(middle)/radius
            var group:=-1
            if r<.18:group=0
            if r>.68 and r<.935:group=1
            if r>1.12:group=2
            if group<0:continue
            var d:=through.get_pixel(x,y)-flat.get_pixel(x,y)
            error[group]+=255.*(absf(d.r)+absf(d.g)+absf(d.b))/3.
            samples[group]+=1
    for j in 3:error[j]/=maxi(1,samples[j])
    expect(error[0]<.2 and error[2]<.2 and error[1]>.8,'distortion affects the outer glass only: '+str(error))
    report['distortion']={'mean_delta_8bit':error,'samples':samples,'strength':strength}
    if captures:
        through.save_png(out.path_join('optics.png'));flat.save_png(out.path_join('reference.png'))
    await get_tree().physics_frame

# A manual tick is enough to test the reducer. Rigid bodies need an actual
# Jolt step for every gameplay tick, even on displays slower than 60 Hz.
func step_jolt(count:int):
    for i in count:
        await get_tree().physics_frame
        tick(1)

func rag_report(rig)->Dictionary:
    var t:Vector3=rig.torso.global_position
    var ground:float=t.y-main.land.level(t.x,t.z)
    var max_speed:=0.
    for b in rig.bodies:max_speed=maxf(max_speed,b.linear_velocity.length())
    return {'bodies':rig.bodies.size(),'joints':rig.links.size(),'torso_above_terrain':ground,'travel':rig.start.distance_to(t),'resting':rig.at_rest,'speed':max_speed,'max_anchor_error':rig.peak_error,'belt_visual_error':rig.peak_belt_error,'anchor_error':rig.gap()}

func single_fall():
    main.action('retry');main.player.position=main.land.waypoint.A+Vector3.UP*.04
    main.run.begin();main.run.t=1711;main.low=true;main.aiming=true;main.camera.select(2);main.camera.still=true
    tick(55)
    var car:Dictionary=main.fleet.for_relay(0)
    var guard:Dictionary=main.fleet.humans[car.actors[1]]
    var chest:Vector3=guard.node.jacket.to_global(Vector3.UP*.28)
    main.camera.sight(chest);tick(2);main.camera.sight(chest);click()
    expect(main.fx.active.any(func(p):return p[7]==0) and not main.fx.active.any(func(p):return p[7]==2),'fabric hit raises dust without the hot metal flash')
    expect(guard.down and not car.burn and main.run.state[0]=='live','crew hit remains independent of relay')
    if not guard.down:return
    var rig=guard.rig
    var before:Vector3=rig.skull.global_position
    var leg:Basis=guard.node.shins[0].global_basis
    await step_jolt(19);await snap('knees')
    expect(pose_error(guard.node,false)<.0005,'Jolt drives the same skinned boots and hands after release')
    expect(before.distance_to(rig.skull.global_position)>.11 and leg!=guard.node.shins[0].global_basis,'head and knee move under gravity')
    var held_pose:Transform3D=rig.torso.global_transform
    key_event(KEY_ESCAPE);await step_jolt(8)
    expect(rig.torso.global_transform.is_equal_approx(held_pose),'pause freezes live Jolt body')
    key_event(KEY_ESCAPE);await step_jolt(27);main.aiming=true;await step_jolt(56)
    main.camera.sight(rig.torso.position);await step_jolt(2);await snap('fallen')
    await step_jolt(142)
    var data:=rag_report(rig);report['direct_hit']=data
    expect(data.torso_above_terrain>.08 and data.torso_above_terrain<.45 and data.anchor_error<.044 and data.resting,'jointed body lies on terrain and stops')
    var dropped:float=rig.loose.position.distance_to(rig.torso.position)
    expect(dropped>.24 and rig.loose.position.y-main.land.level(rig.loose.position.x,rig.loose.position.z)<.25,'dropped rifle collides independently')
    main.action('retry');await get_tree().process_frame;await get_tree().process_frame
    expect(not is_instance_valid(rig),'retry releases bodies and joints')

func capture_checks():
    # Test every band at its intended speed. Measure visible output, not just
    # the sampled file, and include the wrap between the fourth and first gait.
    var rig=main.scout
    var data:=[]
    var worst:=0.
    for index in 4:
        main.action('retry')
        var speed:float=rig.capture.NOMINAL[index]
        var velocity:=Vector3.FORWARD*speed
        rig.rotation=Vector3.ZERO;rig.position=Vector3.ZERO;rig.reset_pose()
        var low:=100.;var high:=-100.;var peak:=0.;var drift:=0.;var count:=0
        var joint_range:=0.;var shoulder_range:=0.;var wrap:=false;var m:=0.
        var previous:=Vector3.ZERO;var previous_lock:=false
        var count_frames:=ceili(4.5*rig.capture.STRIDES[index]/speed*60.)+60
        for i in count_frames:
            var phase:float=rig.capture.phase
            rig.position+=velocity/60.
            rig.pose(1./60.,velocity,false,0.,0.,null)
            if i<60:continue
            worst=maxf(worst,pose_error(rig,true))
            var ankle:Vector3=rig.feet[0].global_position
            if i>60:
                peak=maxf(peak,ankle.distance_to(previous))
                if phase>rig.capture.phase:wrap=true
            if rig.planted[0] and previous_lock:
                drift=maxf(drift,ankle.distance_to(previous));count+=1
            previous=ankle;previous_lock=rig.planted[0]
            low=minf(low,rig.jacket.position.y);high=maxf(high,rig.jacket.position.y)
            joint_range=maxf(joint_range,absf(rig.shins[0].position.z-rig.shins[1].position.z))
            shoulder_range=maxf(shoulder_range,absf(rig.jacket.rotation.y))
            m=maxf(m,absf(rig.capture.band-index))
        var label:String=['walk','brisk','jog','run'][index]
        expect(wrap and count>=12 and drift<.002 and m<.005 and peak<.36,label+' · continuous capture and planted stance')
        expect(high-low>.015 and joint_range>.15 and shoulder_range>.025,label+' · live pelvis, knees and shoulder rotation')
        data.append({'trial':label,'pin_pairs':count,'drift_m':drift,'vert_span_m':high-low,'peak_foot_step_m':peak,'knee_span_m':joint_range,'peak_yaw_rad':shoulder_range,'band_error':m})
    report['locomotion']=data
    report['field_kit']['max_marker_error_m']=worst
    expect(worst<.0005,'skin follows ankles and both grips at every tested gait')
    main.action('retry');main.run.begin();main.run.t=1320
    var truck:Dictionary=main.fleet.for_relay(0)
    var passenger:Dictionary=main.fleet.humans[truck.actors[1]]
    var driver:Dictionary=main.fleet.humans[truck.actors[0]]
    var max_crew:=0.;var max_seated:=0.;var sampled:=0
    for i in 322:
        tick(1)
        if passenger.node.capture.weight>.8:sampled+=1
        max_crew=maxf(max_crew,passenger.node.capture.weight)
        max_seated=maxf(max_seated,driver.node.capture.weight)
    expect(max_crew>.97 and sampled>50 and max_seated<.001 and passenger.node.capture.weight<.01,'capture blends onto dismounted passenger and off at rest')
    expect(pose_error(driver.node,false)<.0005 and not driver.node.rifle.visible and pose_error(passenger.node,true)<.0005,'cabin pose and on-foot crew stay bound to the skeleton')
    report['crew_capture']={'walking_ticks':sampled,'walk_weight':max_crew,'driver_weight':max_seated,'rest_weight':passenger.node.capture.weight}
    main.action('retry');hold('forward',true);tick(84)
    var at:float=rig.capture.phase
    key_event(KEY_ESCAPE);tick(12);expect(is_equal_approx(at,rig.capture.phase),'pause holds locomotion phase')
    key_event(KEY_ESCAPE);tick(32)
    expect(rig.capture.weight<.01,'idle releases motion capture')
    main.action('retry');expect(rig.capture.phase==0. and rig.capture.weight==0.,'retry clears clip phase and weight')

func check_kit():
    var scout=main.scout
    var actors=[scout]
    for h in main.fleet.humans:actors.append(h.node)
    var good:=true;var independent:={};var fingers:=true
    for person in actors:
        var s:Skeleton3D=person.skin.skeleton
        independent[s.get_instance_id()]=true
        good=good and s.get_bone_count()==48 and person.skin.body.skin!=null and person.skin.body.mesh==scout.skin.body.mesh and person.rifle.mesh==scout.rifle.mesh
        for side in ['L','R']:
            for digit in ['Thumb','Index','Mid','Ring','Pinky']:
                var k:=s.find_bone(digit+'2'+side)
                fingers=fingers and k>=0 and s.get_bone_pose_rotation(k).angle_to(s.get_bone_rest(k).basis.get_rotation_quaternion())>.08
    expect(good and actors.size()==11 and independent.size()==11,'eleven independent skins share the operator and rifle meshes')
    expect(fingers,'thumb and finger controls are posed on both grips')
    var lens:Vector3=scout.rifle.to_local(scout.eye.global_transform*(Vector3.FORWARD*.074))
    var tip:float=scout.rifle.get_aabb().end.x
    expect(lens.distance_to(Vector3(-.160,.102,0.))<.0003 and absf(tip-scout.BARREL.x)<.0003,'sight meets the rear lens and marker meets the tip of the new mesh')
    var surfaces:=true
    for mesh in [scout.skin.body,scout.rifle]:
        for key in ['base_map','n_map','orm_map']:
            var tex=mesh.material_override.get_shader_parameter(key)
            surfaces=surfaces and tex is Texture2D and tex.get_width()==4096 and tex.get_height()==4096
    expect(surfaces,'both atlas materials have 4K colour, normal and surface maps')
    report['field_kit']={'actors':actors.size(),'bones':scout.skin.skeleton.get_bone_count(),'length_m':scout.rifle.get_aabb().size.x,'height_m':scout.skin.body.mesh.get_aabb().size.y,'rear_lens':str(lens)}

func pose_error(person,holding:bool)->float:
    var solver=person.skin
    var s:Skeleton3D=solver.skeleton
    var error:float=s.get_bone_global_pose(solver.joint.Pelvis).origin.distance_to(person.jacket.position)
    for j in 2:
        var side:String=['L','R'][j]
        var boot:Vector3=s.get_bone_global_pose(solver.joint['Boot'+side]).origin
        var expected:Vector3=person.feet[j].transform.orthonormalized()*(Vector3.UP*.0193)
        error=maxf(error,boot.distance_to(expected))
        var actual:Vector3=s.get_bone_global_pose(solver.joint['Hand'+side]).origin
        var wrist:Vector3=person.gloves[j].position
        if holding:wrist=person.rifle.transform*(solver.LEFT_WRIST if j==0 else solver.RIGHT_WRIST)
        error=maxf(error,actual.distance_to(wrist))
    return error

func check_daylight():
    var world=main.land
    var env:Environment=world.get_world_3d().environment
    var sky:Texture2D=env.sky.sky_material.get_shader_parameter('daylight')
    expect(sky!=null and sky.get_size()==Vector2(4096,1024) and env.ambient_light_source==Environment.AMBIENT_SOURCE_SKY and env.ambient_light_sky_contribution>.5,'floating-point sky bake drives ambient light')
    var map:Texture2D=world.terrain.get_shader_parameter('drainage')
    var shade:Texture2D=world.terrain.get_shader_parameter('roots')
    expect(map.get_size()==Vector2(1921,1441) and shade.get_size()==Vector2(2560,1280),'drainage and ground contact masks bound')
    var faces:=[]
    for i in 5:
        var mesh:Mesh=world.meshes['Flora'+str(i)]
        faces.append(mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3 if mesh.get_surface_count()==1 else -1)
    expect(faces==[2684,1193,147,128,268],'all five plant surfaces decoded in this executable')
    var seen:=[0,0];var max_error:=0.;var max_above:=-999.
    var min_margin:=99.;var rays:=0
    var ray_space:PhysicsDirectSpaceState3D=world.get_world_3d().direct_space_state
    for batch in world.get_children():
        if not batch is MultiMeshInstance3D:continue
        var k:=-1
        for j in 5:
            if batch.multimesh.mesh==world.meshes['Flora'+str(j)]:k=j
        if k<0:continue
        var grass:=k>1;var group:=int(grass)
        seen[group]+=batch.multimesh.instance_count
        for i in batch.multimesh.instance_count:
            var xf:Transform3D=batch.multimesh.get_instance_transform(i)
            var root:Vector3=xf.origin
            var plant:Vector3=world.on_ground(root)
            max_error=maxf(max_error,absf(plant.y-root.y-.009-xf.basis.y.length()*(.005 if grass else .022)))
            min_margin=minf(min_margin,plant.distance_to(world.path_near(plant))-(.74 if grass else 2.04))
            if grass and i%7!=0:continue
            # The ground is piecewise triangular in Jolt. Check the actual
            # anchor against the collision surface independently of bilinear Y.
            var hit:=ray_space.intersect_ray(PhysicsRayQueryParameters3D.create(plant+Vector3.UP*.6,plant-Vector3.UP*.6,1))
            if hit.is_empty():continue
            rays+=1
            max_above=maxf(max_above,root.y-hit.position.y)
    expect(seen==world.living and seen[0]>=100 and seen[1]>=1400 and max_error<.0001 and min_margin>=-.0001,'native shrub and grass instances follow the terrain and leave the path clear')
    expect(rays>300 and max_above<.002,'vegetation bases meet the physics surface')
    var roof:Mesh=main.fleet.trucks[0].model.find_child('Coachwork',true,false).mesh
    var arr:=roof.surface_get_arrays(0)
    var pts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
    var dyes:PackedColorArray=arr[Mesh.ARRAY_COLOR]
    var gap:=1.;var width:=0.;var supports:=0
    for i in pts.size():
        if absf(dyes[i].r-.106)>.004 or absf(dyes[i].g-.134)>.004:continue
        var p:Vector3=pts[i]
        width=maxf(width,absf(p.z))
        for j in 5:
            if absf(p.z-(-.69+.34*j))<=.0205:
                gap=minf(gap,p.y-1.956)
                if absf(p.y-1.956)<.002:supports+=1
    expect(absf(gap)<.002 and supports>=4 and width<.78,'stowed fabric touches rack within the rails: %d contacts, %.4f m, %.3f m'%[supports,gap,width])
    var hinged:=true;var clearance:=99.;var poses:=0
    for tr in main.fleet.trucks:
        for door in [tr.door,tr.other]:
            var pane:MeshInstance3D=null
            for moving in door.get_children():
                if moving is MeshInstance3D and moving.mesh.get_aabb().size.z<.001:pane=moving
            if pane==null:hinged=false;continue
            var verts:PackedVector3Array=pane.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
            var uv:PackedVector2Array=pane.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
            var side:=signf(door.position.z)
            var start:Transform3D=door.transform
            for j in 41:
                var yaw:=side*float(j)/40.*(1.36 if side>0. else 1.34)
                door.rotation.y=yaw;poses+=1
                var glass:Transform3D=door.transform*pane.transform
                for vertex in verts:
                    var pos:=glass*vertex
                    clearance=minf(clearance,pos.z*side-.839)
                    hinged=hinged and absf((pos-door.position).length()-(pane.transform*vertex).length())<.0001 and pos.y<1.78 and pos.y>1.22
            door.transform=start
            hinged=hinged and pane.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]==uv
    expect(hinged and clearance>.012 and poses==328,'glazing and local UVs move with all eight doors through a full sweep')
    report['daylight']={'plant_triangles':faces,'shrub_and_grass':seen,'max_anchor_error_m':max_error,'plant_rays':rays,'max_root_above_collision_m':max_above,'trail_clearance_margin_m':min_margin,'glass_sweep_poses':poses,'glass_to_cabin_m':clearance,'sky_contribution':env.ambient_light_sky_contribution}

func measure_wide():
    var shader:ShaderMaterial=main.camera.lens_material
    var strength:float=shader.get_shader_parameter('distortion')
    var seen:Image=await optics_sample()
    shader.set_shader_parameter('distortion',0.)
    var flat:Image=await optics_sample()
    shader.set_shader_parameter('distortion',strength)
    var size:=seen.get_size();var changed:=0;var centre:=0;var lit:=0;var samples:=0
    for y in range(0,size.y,6):
        for x in range(0,size.x,6):
            var uv:=Vector2(x,y)/Vector2(size)-Vector2(.5,.5)
            var col:=seen.get_pixel(x,y)
            if absf(uv.x)>.41:
                samples+=1
                if col.get_luminance()>.1:lit+=1
                if col!=flat.get_pixel(x,y):changed+=1
            if uv.length()<.075 and col!=flat.get_pixel(x,y):centre+=1
    expect(samples>100 and lit>.91*samples and changed>.24*samples and centre==0,'full image at the sides, distortion outside a flat centre')
    report.daylight['wide']={'samples':samples,'lit':lit,'distorted':changed,'centre_delta_pixels':centre}
    await get_tree().physics_frame

func prone_check():
    main.action('retry');tick(24)
    var start:Vector3=main.player.position
    trigger('prone');tick(18);await snap('lowering')
    var mid:float=main.scout.lowering
    tick(28);await snap('prone')
    var ground_camera:float=main.camera.position.y-main.land.level(main.camera.position.x,main.camera.position.z)
    expect(ground_camera<1.12 and ground_camera>.20 and main.camera.arm<2.3,'shoulder drops within the swept arm in prone')
    var folded=main.scout
    var y:float=folded.jacket.position.y
    var length:float=folded.feet[1].position.z-folded.hood.position.z
    expect(main.prone and main.low and mid>.34 and mid<.66 and folded.lowering==1. and y<.21 and length>1.20,'prone flows through a supported intermediate pose')
    var fixed:Vector3=folded.jacket.global_position
    key_event(KEY_ESCAPE);tick(6);expect(folded.jacket.global_position==fixed and main.prone,'pause holds prone pose');key_event(KEY_ESCAPE)
    main.aiming=true;tick(22);await snap('prone_aim');tick(21)
    var h:float=main.camera.position.y-main.player.position.y
    expect(h>.28 and h<.71 and main.camera.ready_to_fire() and pose_error(folded,true)<.001 and main.camera.position.distance_to(folded.eye.global_position)<.001,'prone uses the same eye and grip constraints')
    main.aiming=false;tick(38);trigger('crouch');tick(37)
    expect(not main.prone and main.low and folded.lowering==0. and folded.kneel>.99,'crouch recovers to supported knee')
    trigger('prone');tick(42);key_event(main.mapping.forward);tick(48);key_event(main.mapping.forward,false)
    expect(not main.low and not main.prone and folded.lowering==0. and main.player.position.distance_to(start)>.56,'movement releases prone and returns to locomotion')
    trigger('prone');tick(12);main.action('retry')
    expect(not main.prone and not main.start_prone and main.scout.lowering==0. and not main.low,'retry clears new stance')
    report['prone']={'transition_18':mid,'pelvis_height':y,'foot_to_head_z':length,'eye_height':h,'camera_height_m':ground_camera}

func crosswind_check():
    main.action('retry');tick(3)
    var cam=main.camera;var rig=main.scout;var land=main.land
    var shoulder:=0.;var lag:=0.;var projection:=0.;var lift_min:=1e4;var lift_max:=-1e4
    hold('forward',true);hold('sprint',true)
    for i in 80:
        tick(1)
        if i<31:continue
        shoulder=maxf(shoulder,absf(rig.weight_shift))
        lag=maxf(lag,rig.shoulder_lag.distance_to(rig.weapon_lag))
        var tip:Vector3=rig.to_local(rig.muzzle.global_position)
        projection=maxf(projection,-tip.x);lift_min=minf(lift_min,tip.y);lift_max=maxf(lift_max,tip.y)
    expect(projection>.7 and shoulder>.018 and lag>.11 and lift_max-lift_min>.08,'gait transfers weight and load settles independently through the wrists')
    expect(cam.rush>.006 and cam.shutter_layer.visible and cam.travel_lag.length()>.025,'sprint activates shutter behind the HUD and compresses the arm')
    var breeze:float=land.terrain.get_shader_parameter('breeze')
    var old_lag:Vector3=cam.travel_lag
    var iris:float=land.air.tonemap_exposure
    key_event(KEY_ESCAPE);tick(16)
    expect(land.terrain.get_shader_parameter('breeze')==breeze and cam.travel_lag==old_lag and land.air.tonemap_exposure==iris,'pause holds the wind, camera response and iris')
    key_event(KEY_ESCAPE);tick(49)
    expect(not cam.shutter_layer.visible and cam.shutter.length()<.0003 and cam.travel_lag.length()<.005,'shutter closes at idle without a drifting shoulder')
    cam.pitch=.29;tick(54);var sky:float=land.air.tonemap_exposure
    cam.pitch=-.47;tick(60);var ground:float=land.air.tonemap_exposure
    expect(sky+.062<ground and sky>.69 and ground<.95,'exposure adapts within limits from sky to sand')
    main.prefs.reduced=true;main.apply_settings()
    hold('forward',true);hold('sprint',true);tick(40)
    var event:Dictionary=main.fx.blast(main.land.road_point(260.));tick(1)
    var light:Vector4=land.terrain.get_shader_parameter('flash0')
    expect(not cam.shutter_layer.visible and cam.smear==Vector2.ZERO and is_equal_approx(land.air.tonemap_exposure,.86) and light.w==0. and event.lamp.light_energy==0.,'reduced motion disables shutter, exposure excursions and road flash')
    main.prefs.reduced=false;main.apply_settings();main.action('retry')
    expect(rig.weapon_lag.length()<.001 and cam.travel_lag.length()<.001 and cam.glare==.0 and main.fx.rows.is_empty(),'retry clears springs, glare and particles')
    main.run.begin();main.run.t=1600;tick(65)
    var tr:Dictionary=main.fleet.for_relay(0)
    var left=main.fleet.humans[tr.actors[1]].node;var right=main.fleet.humans[tr.actors[2]].node
    var height:=0.;var rotation_gap:=0.
    for j in 121:
        tick(1)
        height=maxf(height,absf(left.jacket.position.y-right.jacket.position.y))
        rotation_gap=maxf(rotation_gap,absf(left.hood.rotation.y-right.hood.rotation.y))
    expect(absf(tr.door.rotation.y+tr.other.rotation.y)>.08 and height>.18 and rotation_gap>.23,'individual cover poses, glance timing and parked door angles')
    expect(land.beds>30 and land.fragments>600 and land.living[0]>150 and land.living[1]>1700,'grouped rock shelves and lee stands have been decoded')
    var strands:=0
    for mesh in [rig.hood.get_node('HelmetCover'),rig.jacket.get_node('Yoke')]:
        strands+=mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/30
    expect(strands>1300,'fine fibres and wider torn strips share two moving assemblies')
    report['crosswind']={'shoulder_m':shoulder,'max_lag':lag,'muzzle_left_m':projection,'muzzle_lift_m':lift_max-lift_min,'sky_exposure':sky,'ground_exposure':ground,'fibres_and_strips':strands,'ledges':land.beds,'fragments':land.fragments,'guard_height_delta_m':height,'glance_gap_rad':rotation_gap,'door_angles_rad':[tr.door.rotation.y,tr.other.rotation.y]}
    main.action('retry')
