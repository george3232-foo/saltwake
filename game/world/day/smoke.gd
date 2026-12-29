extends RefCounted
## Shared 3D textures; independent, world-aligned simulation bounds.
const VOLUME=preload('res://world/day/billow.gdshader')
var materials:Array[ShaderMaterial]=[]
var rear_silt:ShaderMaterial
var silt:=ShaderMaterial.new()
var cube:=BoxMesh.new()

func read_texture(f:FileAccess,n:int)->ImageTexture3D:
    var slices:Array[Image]=[]
    for i in n:
        slices.append(Image.create_from_data(n,n,false,Image.FORMAT_RGBA8,f.get_buffer(n*n*4)))
    var tex:=ImageTexture3D.new()
    var status:=tex.create(Image.FORMAT_RGBA8,n,n,n,false,slices)
    if status!=OK:push_error('Could not create the 3D smoke field: '+error_string(status))
    return tex

var times:=PackedFloat32Array()

func load_rolls()->ImageTexture3D:
    var file:=FileAccess.open('res://world/day/rolls.dat',FileAccess.READ)
    var magic:=file.get_buffer(4).get_string_from_ascii()
    var w:=file.get_32();var h:=file.get_32();var d:=file.get_32();var count:=file.get_32()
    if magic!='SWR1' or w!=160 or h!=96 or d!=96 or count!=7 or file.get_length()!=48+w*h*d*4*count:
        push_error('Invalid thermal animation file');return null
    times=file.get_buffer(4*count).to_float32_array()
    var slices:Array[Image]=[]
    for i in d*count:
        slices.append(Image.create_from_data(w,h,false,Image.FORMAT_RGBA8,file.get_buffer(w*h*4)))
    var tex:=ImageTexture3D.new()
    var status:=tex.create(Image.FORMAT_RGBA8,w,h,d*count,false,slices)
    if status!=OK:push_error('Could not create the thermal atlas: '+error_string(status))
    return tex

func phase(t:float)->Vector2:
    var index:=0
    while index<times.size()-2 and t>times[index+1]:index+=1
    return Vector2(index,clampf(inverse_lerp(times[index],times[index+1],t),0.,1.))

func load_fields():
    var rolls:=load_rolls()
    var envelope:=FileAccess.get_file_as_bytes('res://world/day/rolls-bounds.dat')
    var limits:=ImageTexture.create_from_image(Image.create_from_data(160,1152,false,Image.FORMAT_RG8,envelope))
    var f:=FileAccess.open('res://world/day/plume.dat',FileAccess.READ)
    var magic:=f.get_buffer(4).get_string_from_ascii()
    var n:=f.get_32();var detail:=f.get_32()
    assert(magic=='SWV1' and n==128 and detail==64)
    var field:=read_texture(f,n);var flow:=read_texture(f,detail)
    f.close()
    silt.shader=preload('res://world/day/skirt.gdshader');silt.render_priority=2
    silt.set_shader_parameter('flow',flow)
    rear_silt=silt.duplicate();rear_silt.render_priority=-2
    rear_silt.set_shader_parameter('distant',true)
    for k in 2:
        var m:=ShaderMaterial.new();m.shader=VOLUME
        m.set_shader_parameter('fields',field);m.set_shader_parameter('flow',flow)
        m.set_shader_parameter('depth_bounds',limits)
        m.set_shader_parameter('stages',rolls);m.render_priority=0 if k else 1
        m.set_shader_parameter('column',k==1);materials.append(m)

func make(root:Node3D,k:int)->MeshInstance3D:
    var node:=MeshInstance3D.new();node.name='Column' if k else 'Thermal'
    node.mesh=cube;node.material_override=materials[k];node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(node);return node

func skirt(root:Node3D)->MeshInstance3D:
    var node:=MeshInstance3D.new();node.name='PressureDust';node.mesh=cube
    node.material_override=silt;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(node)
    var rear:=MeshInstance3D.new();rear.mesh=cube;rear.name='Behind'
    rear.material_override=rear_silt;rear.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.add_child(rear);return node

func step(e:Dictionary,age:float,reduced:bool):
    var ball:MeshInstance3D=e.crown;var column:MeshInstance3D=e.column
    ball.visible=age<5.92;column.visible=age>.17 and age<54.
    var dust:MeshInstance3D=e.dust
    dust.visible=age>.022 and age<3.51
    if dust.visible:
        var r:=4.8+16.2*(1.-exp(-2.53*age))+3.7*age+minf(6.6,4.5*age)
        dust.scale=Vector3(2.*r,5.2,2.*r);dust.position=Vector3(age*1.84,1.18,-age*.63)
        for layer in [dust,dust.get_child(0)]:
            layer.set_instance_shader_parameter('elapsed',age)
            layer.set_instance_shader_parameter('warmth',.0 if reduced else 1.)
    if ball.visible:
        var spread:=.199+.81*(1.-exp(-age*5.35))+.038*age
        var height:=.179+.673*(1.-exp(-age*5.34))+.342*minf(1.29,age)+.087*maxf(0.,age-1.29)
        var rise:=maxf(0.,age-1.21)
        ball.scale=Vector3(30.*spread,18.*height,18.*spread)
        ball.position=Vector3(age*age*.51,7.*height+1.66*rise*rise+.18,-age*.49)
        ball.set_instance_shader_parameter('key_mix',phase(age))
        ball.set_instance_shader_parameter('elapsed',age)
        ball.set_instance_shader_parameter('warmth',.40 if reduced else 1.)
    if column.visible:
        column.scale=Vector3(15.,21.,13.)
        column.position=e.pos-e.root.position+Vector3(1.607,10.45,-.608)
        column.set_instance_shader_parameter('elapsed',age)
        column.set_instance_shader_parameter('warmth',.40 if reduced else 1.)

# Submit the real translucent material variants during startup. Even a loaded
# ShaderMaterial can otherwise defer a Vulkan pipeline compile to first use.
# These tiny volumes have zero density beyond their normal lifetime. Keep
# them on the current camera for the first frames, even on an immediate start.
func prepare(camera:Camera3D):
    var warm:=Node3D.new();warm.name='PrepareVolumes';camera.add_child(warm)
    warm.position=Vector3(0.,0.,-.62)
    var front:=skirt(warm)
    for shape in [front,front.get_child(0),make(warm,0),make(warm,1)]:
        if shape.get_parent()==warm:shape.scale=Vector3.ONE*.001
        shape.set_instance_shader_parameter('elapsed',70.)
        shape.set_instance_shader_parameter('warmth',0.)
    for frame in 4:await RenderingServer.frame_post_draw
    if is_instance_valid(warm):warm.queue_free()
