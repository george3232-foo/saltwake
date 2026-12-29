extends Node
## Staged daylight review on the playable route. Each view uses the engine camera.
var app
var out:='user://'
var cam:=Camera3D.new()
var samples:=[]

func begin(game):
    app=game;app.queued=true;app.action('start');app.run.begin();app.run.t=1640
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with('--out='):out=arg.trim_prefix('--out=')
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
    app.hud.hide();app.scout.hide();add_child(cam);cam.current=true;cam.near=.055;cam.far=3200.
    for j in 35:app.fleet.motion(1./60.)
    var world=app.land
    await get_tree().physics_frame
    var a:Vector3=world.waypoint.A
    var s:Vector3=world.waypoint.S
    var b:Vector3=world.waypoint.B
    var path:Vector3=world.on_ground(s.lerp(a,.37))
    await photo('trail',path+Vector3.UP*1.41,a+Vector3.UP*.68,50.)
    await photo('reverse',a+Vector3.UP*1.75,s-Vector3.UP*1.9,53.)
    await photo('basin',a+Vector3.UP*2.02,a+Vector3(84.,-52.,-361.),37.)
    await photo('shelter',b+Vector3(-.5,1.46,2.93),b+Vector3(-2.4,1.,-.88),44.)
    await photo('gravel',path+Vector3(1.6,.58,-1.28),path+Vector3(3.73,-.20,-2.85),38.)
    var truck:Dictionary=app.fleet.for_relay(0)
    var p:Vector3=truck.node.position
    var front:Vector3=truck.node.basis.x
    var side:Vector3=truck.node.basis.z
    await photo('pickup',p+front*5.03+side*6.92+Vector3.UP*1.49,p+front*.32+Vector3.UP*1.19,26.)
    await photo('road',p+front*7.52+side*2.33+Vector3.UP*.77,p+Vector3.UP*1.21,37.)
    await photo('window',p+front*1.38+side*3.28+Vector3.UP*1.41,p+front*.62+Vector3.UP*1.12,35.)
    var door:Node3D=truck.door
    var orig:=door.transform
    door.rotation.y=.68
    await photo('half-door',p+front*2.52+side*3.51+Vector3.UP*1.61,p+front*.52+side+Vector3.UP*1.21,31.)
    door.rotation.y=1.36
    await photo('open-door',p+front*.92+side*4.18+Vector3.UP*1.65,p+front*.35+side+Vector3.UP*1.28,37.)
    await photo('inside',p+front*.835+side*.13+Vector3.UP*1.582,p+front*.728+side*1.37+Vector3.UP*1.45,82.)
    door.transform=orig
    var person=app.fleet.humans[truck.actors[1]].node
    await photo('guard',person.global_position+Vector3(-1.73,1.45,3.28),person.global_position+Vector3.UP*.73,28.)
    await photo('backlight',b+Vector3.UP*1.83,b+Vector3(-66.,12.4,28.),52.)
    # Prone is procedural. Check the entire descent from the side, away from
    # the follow camera, then orbit a frozen instant of the 3D blast.
    app.scout.show();app.scout.position=world.on_ground(s.lerp(a,.50));app.scout.rotation.y=-.72;app.scout.reset_pose()
    var post:Vector3=app.scout.position
    var right:Vector3=app.scout.global_basis.x
    var back:Vector3=app.scout.global_basis.z
    for j in 42:
        app.scout.lowering=minf(1.,j/36.)
        app.scout.pose(1./60.,Vector3.ZERO,true,0.,0.,world)
        if j in [0,10,19,26,32,40]:
            var h:=lerpf(.91,.39,smoothstep(.0,36.,j))
            await photo('stance-%02d'%j,post+right*3.88+back*.33+Vector3.UP*(h+.26),post+Vector3.UP*h-back*.216,35.)
    app.scout.hide()
    # A stable time slice is useful for detecting camera-facing sheets.
    app.fleet.overload(truck,p+side*.72)
    for j in 86:
        app.fx.advance(1./60.)
        if j in [0,3,11,24,36,48,60,72]:
            var aim:=p+Vector3.UP*(2.23+smoothstep(0.,72.,j)*3.)
            await photo('roll-%02d'%j,aim+side*63.+Vector3.UP*10.,aim,18.)
    var o:Vector3=p+Vector3.UP*5.82
    for j in 4:
        var dp:Vector3=side.rotated(Vector3.UP,(float(j)-.5)*1.29)
        await photo('thermal-'+str(j),o+dp*43.+Vector3.UP*2.67,o,34.)
    var file:=FileAccess.open(out.path_join('views.json'),FileAccess.WRITE)
    file.store_string(JSON.stringify(samples,'  '));file.close()
    app.quit_game()

func photo(label:String,pos:Vector3,look:Vector3,angle:float):
    cam.position=pos;cam.look_at(look);cam.fov=angle
    for j in 5:await RenderingServer.frame_post_draw
    var image:=get_viewport().get_texture().get_image()
    var ok:=image.save_jpg(out.path_join(label+'.jpg'),.974)
    samples.append([label,str(pos),str(look),angle,str(image.get_size())])
    print('DAY ',label,' ',image.get_size(),' ',error_string(ok))
