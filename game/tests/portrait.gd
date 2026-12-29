extends Node
## Optional photo mode for release review. Pose the same crew and weapons
## on the ridge using their in-game constraints. No edits to saves or mission.
var game
var actors:=[]
var camera:=Camera3D.new()
var out:='user://'
var origin:Vector3
var frame_basis:=Basis.IDENTITY

func begin(app):
    game=app;app.queued=true;app.action('start');app.hud.hide();app.scout.hide()
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with('--out='):out=arg.trim_prefix('--out=')
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
    add_child(camera);camera.current=true;camera.near=.05;camera.far=3200.
    for id in [1,3,4]:
        var actor:Node3D=app.fleet.humans[id].node
        actor.scale=Vector3.ONE;actor.rifle.show();actor.reset_pose();actors.append(actor)
        actor.skin.body.lod_bias=8.;actor.rifle.lod_bias=8.
    app.land.sun.directional_shadow_max_distance=44.
    app.land.sun.shadow_bias=.018
    await get_tree().physics_frame
    for n in 3:
        var pt:Vector3=app.land.waypoint.S.lerp(app.land.waypoint.A,[.48,.72,.30][n])
        var yaw:float=[1.42,1.76,1.28][n]
        frame_basis=Basis(Vector3.UP,yaw)
        origin=app.land.on_ground(pt)
        for j in 3:
            var actor:Node3D=actors[j]
            actor.visible=true
            actor.position=app.land.on_ground(origin+frame_basis*[Vector3(0.,0.,-.24),Vector3(1.37,0.,.28),Vector3(-1.36,0.,.34)][j])
            actor.rotation.y=yaw+[-.1,-.25,.025][j]
            actor.reset_pose();actor.glance=[.10,.50,-.095][j]
            for step in 48:actor.pose(1./60.,Vector3.ZERO,j==2 and n!=2,0.,0.,app.land)
            var stagger:float=[.125,-.086,.065][j]
            for k in 2:
                var ankle:Node3D=actor.feet[k]
                ankle.position+=Vector3((k*2-1)*(.049+.018*j),0.,(k*2-1)*stagger)
                var at:=ankle.global_position
                at.y=app.land.level(at.x,at.z)+actor.BOOT;ankle.global_position=at
            actor.solve_legs(actor.jacket.position.y)
            var load:Transform3D=actor.rifle.transform
            var elevation:float=[-.18,.22,-.26][j]
            load.origin=Vector3(.035,actor.jacket.position.y+.327+.028*j,-.388)
            load.basis=Basis(Vector3.UP,[2.78,2.75,2.21][j])*Basis(Vector3.BACK,elevation)*Basis(Vector3.RIGHT,-.048)
            actor.rifle.transform=load;actor.grips()
        await shoot('squad'+str(n),Vector3(-.212,1.01,-5.92),Vector3(-.212,.926,0.),24.5)
        actors[2].hide()
        await shoot('pair'+str(n),Vector3(.39,1.24,-4.38),Vector3(.39,1.249,0.),23.9)
        actors[1].hide()
        await shoot('close'+str(n),Vector3(-.114,1.38,-3.53),Vector3(-.114,1.288,0.),21.9)
        if n==1:
            # A lens perpendicular to the receiver keeps the full prop and
            # both grip hands in frame, including the open scope covers.
            var item:Transform3D=actors[0].rifle.global_transform
            var ctr:=item*Vector3(.209,.002,.0)
            var eye:=ctr+item.basis.z*2.48+Vector3.UP*.15
            await shoot('rifle',frame_basis.inverse()*(eye-origin),frame_basis.inverse()*(ctr-origin),20.0)
    app.quit_game()

func shoot(label:String,delta:Vector3,target:Vector3,angle:float):
    camera.position=origin+frame_basis*delta;camera.fov=angle
    camera.look_at(origin+frame_basis*target)
    for i in 5:await RenderingServer.frame_post_draw
    var img:=get_viewport().get_texture().get_image()
    var error:=img.save_png(out.path_join(label+'.png'))
    print('PORTRAIT ',label,' ',img.get_size(),' ',error_string(error))
