extends Node
## Native camera study. Driven through ordinary movement input on the ridge,
## then staged at the first convoy stop. No preferences or best times are saved.
var app
var t:=0
var cam:=Camera3D.new()
var folder:=''
var sample:=false
var stamps:=[72,84,96,108,120,132,144,156,204,218,249,255,261,267,273,279,285,291,320,380,439,495,552,580,604,643,706,746,784,828,868,890,930,965,992,1020,1044,1056,1064,1072,1080,1088,1096,1104,1112,1120,1130,1150,1190]
var heading:=Basis.IDENTITY
var max_weight:=0.
var cover_guard
var truck:Dictionary

func begin(game):
    app=game;process_physics_priority=-6
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with('--out='):folder=arg.trim_prefix('--out=')
        if arg=='--sample':sample=true
    if sample:RenderingServer.frame_post_draw.connect(grab)
    app.action('start');app.hud.visible=false;add_child(cam)
    cam.current=true;cam.fov=33.;cam.near=.055;cam.far=3200.
    heading=Basis(Vector3.UP,app.camera.yaw)

func grab():
    if stamps.is_empty() or t<stamps[0]:return
    var label:int=stamps.pop_front()
    get_viewport().get_texture().get_image().save_jpg(folder.path_join('%04d.jpg'%label),.95)

func _physics_process(_dt:float):
    if not app or app.quit_pending:return
    t+=1
    if t==842:
        app.held.clear();app.low=false;app.player.position=app.land.waypoint.A+Vector3.UP*.04
        app.player.velocity=Vector3.ZERO;app.walking=Vector3.ZERO
        app.run.begin();app.run.t=1240;app.low=true
        truck=app.fleet.for_relay(0);cover_guard=app.fleet.humans[truck.actors[1]]
        print('GAIT first stop ',t)
    if t<842:
        app.held[app.mapping.forward]=t>=19 and t<783
        app.held[app.mapping.sprint]=t>=212 and t<553
        if t==566:app.low=true
        if t==731:app.low=false
        var p:Vector3=app.player.position
        var a:=smoothstep(26.,185.,t)
        var b:=smoothstep(296.,489.,t)
        var c:=smoothstep(552.,772.,t)
        var angle:=lerpf(2.94,1.33,a)-1.13*b+1.28*c
        var offset:=heading*Vector3(sin(angle)*4.98,1.32-.25*c,cos(angle)*4.98)
        var pos:=p+offset
        pos.y=maxf(pos.y,app.land.level(pos.x,pos.z)+.37)
        cam.position=pos
        cam.look_at(p+Vector3.UP*(.91-.135*app.scout.kneel)-heading.z*.17)
    else:
        var stage:=t-842
        if stage==0:
            app.fleet.motion(0.)
        var point:Vector3=truck.node.position
        var side:Vector3=truck.node.basis.z
        var forward:Vector3=truck.node.basis.x
        var blend:=smoothstep(143.,266.,stage)
        var a:Vector3=point+forward*lerpf(.45,3.68,blend)+side*lerpf(.0,1.46,blend)
        cam.position=a+side*lerpf(8.94,5.66,blend)+forward*lerpf(1.6,.59,blend)+Vector3.UP*1.3
        cam.look_at(a+Vector3.UP*(1.18-.36*blend))
        max_weight=maxf(max_weight,cover_guard.node.capture.weight)
        if stage==360:
            print('GAIT complete: crew capture weight ',max_weight,' guard out ',cover_guard.out)
            app.quit_game(0 if max_weight>.94 and cover_guard.out>.99 else 1)
