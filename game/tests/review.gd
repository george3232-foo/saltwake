extends Node
## Three short, staged encounters for inspecting motion. Uses the running game's
## controls and physics after each setup. No changes to the saved game.
var app
var frame:=0
var clock:=-1
var rolling:=false
var third:=0
var target:Dictionary
var sampling:=false
var folder:='user://'
var snapshots:=[32,87,126,168,191,206,219,255,300,327,356,367,372,377,382,388,394,440,485,540,620,669,707,725,748,767,787,818,864,922,981,1022,1060,1074,1086,1094,1102,1118,1144,1198,1250,1340,1406,1430,1480,1525,1544,1560,1575,1599,1610,1624,1640,1656,1688,1733,1785,1927,1970,2010,2035,2048,2066,2085,2100,2150,2210]

func begin(game):
    app=game;process_physics_priority=-6
    sampling=OS.get_cmdline_user_args().has('--sample')
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with('--out='):folder=arg.trim_prefix('--out=')
    if sampling:RenderingServer.frame_post_draw.connect(snapshot)
    stage(false)

func snapshot():
    if snapshots.is_empty() or frame<snapshots[0]:return
    var id:int=snapshots.pop_front()
    get_viewport().get_texture().get_image().save_jpg(folder.path_join('%04d.jpg'%id),.93)

func stage(moving:bool):
    rolling=moving
    app.action('start');target=app.fleet.for_relay(0)
    var approach:Vector3=app.land.waypoint.S.lerp(app.land.waypoint.A,.646)
    var start:Vector3=app.land.waypoint.A if moving else approach
    app.player.position=app.land.on_ground(start)+Vector3.UP*.035
    app.camera.yaw=-.68;app.camera.pitch=-.102
    if moving:
        app.clicked_use=true;clock=0
    print('REVIEW ',frame,' rolling=',moving)

func key(code:int):
    var event:=InputEventKey.new();event.keycode=code;event.pressed=true;app._input(event)
    event.pressed=false;app._input(event)

func click(button:int,pressed:=true):
    var event:=InputEventMouseButton.new();event.button_index=button;event.pressed=pressed;app._input(event)

func track(at:Vector3,w:float):
    var dir:Vector3=(at-app.camera.global_position).normalized()
    app.camera.yaw=lerp_angle(app.camera.yaw,atan2(-dir.x,-dir.z),w)
    app.camera.pitch=lerpf(app.camera.pitch,asin(dir.y),w)

func _physics_process(_dt:float):
    if not app or app.quit_pending:return
    frame+=1
    if third>0:dismount_review(third);third+=1;return
    if clock<0:
        var delta:Vector3=app.land.waypoint.A-app.player.position;delta.y=0.
        var go:=delta.length()>.71
        app.held[app.mapping.forward]=go
        app.held[app.mapping.sprint]=go and frame>60
        if go:app.camera.yaw=atan2(-delta.x,-delta.z)
        if not go and app.walking.length()<.05:clock=0;key(app.mapping.use)
        return
    clock+=1
    if clock==1:
        app.run.t=470 if rolling else 920
        print('REVIEW ',frame,' staged start ',app.run.t)
    if clock==24:key(app.mapping.focus)
    if clock==61:click(MOUSE_BUTTON_RIGHT)
    if clock==145:key(KEY_2)
    if clock==215:key(KEY_3)
    var middle:Vector3=target.model.to_global(Vector3(.05,1.34,0.))
    var panel:Vector3=app.fleet.center(target,false)
    var shot:=260 if rolling else 748
    var impact:=shot+81
    if clock>48 and clock<shot-88:
        track(middle+Vector3(.56*sin(clock*.022),.093*sin(clock*.03),0.),.13)
    if clock==307 and not rolling:key(app.mapping.crouch)
    if clock>=shot-88 and clock<=impact+3:
        track(panel+Vector3(.026*sin(clock*.023),.02,0.),.51 if rolling else .091)
    if clock==shot or clock==impact:click(MOUSE_BUTTON_LEFT)
    if clock==impact+1:
        print('REVIEW ',frame,' overload ',app.run.events,' / ',app.run.shots)
        if not target.burn:app.quit_game(2);return
    if clock>impact+3 and clock<impact+170:
        track(middle+Vector3(-.76,.38,0.),.142 if rolling else .042)
    if clock==impact+(16 if rolling else 8):key(KEY_2)
    if clock==impact+175:click(MOUSE_BUTTON_RIGHT,false)
    if clock==impact+225:
        if rolling:third=1
        else:stage(true)

func dismount_review(t:int):
    # Last setup: keep the whole body and the landing in the visible field.
    if t==1:
        app.action('retry');app.player.position=app.land.waypoint.A+Vector3.UP*.04
        app.run.begin();app.run.t=1600;target=app.fleet.for_relay(0);app.info_time=0.
        app.low=true;app.camera.yaw=-.21;app.camera.pitch=-.135;key(KEY_3)
    var guard:Dictionary=app.fleet.humans[target.actors[1]]
    if t==2:app.camera.sight(guard.node.jacket.global_position)
    if t==18:click(MOUSE_BUTTON_RIGHT)
    if t>2 and t<138:track(guard.node.jacket.to_global(Vector3.UP*.28),.146)
    if t==128:click(MOUSE_BUTTON_LEFT)
    if t==130:
        print('REVIEW ',frame,' crew ',guard.down)
        if not guard.down:app.quit_game(3)
    if t>139 and guard.down:track(guard.rig.torso.global_position+Vector3.UP*.23,.062)
    if t==325:app.quit_game()
