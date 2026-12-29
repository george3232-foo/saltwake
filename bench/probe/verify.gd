extends Node3D
## Single-purpose native renderer, scale and lens check. Exits automatically.
func _ready() -> void:
    var gpu := RenderingServer.get_video_adapter_name()
    var driver := RenderingServer.get_current_rendering_driver_name()
    var method := RenderingServer.get_current_rendering_method()
    print("SW_CHECK engine=", Engine.get_version_info().string, " device=", gpu, " driver=", driver, " renderer=", method, " physics_setting=", ProjectSettings.get_setting("physics/3d/physics_engine"))
    var passed := gpu.contains("GTX 1650") and driver == "vulkan" and method == "forward_plus"
    var camera := Camera3D.new()
    camera.keep_aspect = Camera3D.KEEP_HEIGHT
    camera.near = 0.25
    camera.far = 3200.0
    add_child(camera)
    camera.current = true
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-28, 12, 0)
    add_child(sun)
    var card := preload("res://calibration.glb").instantiate() as Node3D
    add_child(card)
    var mesh := card.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
    var box: AABB = mesh.global_transform * mesh.get_aabb()
    print("SW_CHECK panel_m=", box.size, " materials=", mesh.mesh.get_surface_count())
    passed = passed and box.size.distance_to(Vector3(0.60, 0.60, 0.18)) < 0.001
    card.position = Vector3(0.0, 0.0, -350.0) - box.get_center()
    await get_tree().process_frame
    for deg: float in [12.0, 4.0, 1.6]:
        camera.fov = deg
        await RenderingServer.frame_post_draw
        var w := box.size.x
        var p := camera.unproject_position(Vector3(w * 0.5, 0.0, -350.0))
        var q := camera.unproject_position(Vector3(-w * 0.5, 0.0, -350.0))
        var h := get_viewport().get_visible_rect().size.y
        var measured := absf(p.x - q.x) * 1080.0 / h
        var expected := 1080.0 * 0.6 / (700.0 * tan(deg_to_rad(deg) * 0.5))
        print("SW_CHECK vfov=", deg, " width_at_1080=", snappedf(measured, 0.01))
        passed = passed and absf(measured - expected) < 0.1
    print("SW_CHECK PASS=", passed)
    get_tree().quit(0 if passed else 2)
