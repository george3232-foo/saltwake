extends RefCounted
## Transfer the controller's foot contacts, weapon grips and Jolt anchors to
## the same skinned render skeleton. All transforms are relative to the actor.
const BODY=preload('res://models/kit/Operator.glb')
const GUN=preload('res://models/kit/Ballista.glb')
const SURFACE=preload('res://models/kit/surface.gdshader')
const SIDES=['L','R']
const FINGERS=['Thumb','Index','Mid','Ring','Pinky']
const RIGHT_WRIST=Vector3(-.269,-.060,.037)
const LEFT_WRIST=Vector3(.067,-.059,-.056)
const HIP=Vector3(0.,.93989,0.)
var skeleton:Skeleton3D
var body:MeshInstance3D
var rifle:MeshInstance3D
var joint:Dictionary={}
var rest:Dictionary={}
var palm:Array[Basis]=[]
var glove_basis:Array[Basis]=[]
static var gun_material:ShaderMaterial

static func surface(is_suit:bool,grade:Vector3)->ShaderMaterial:
    var mat:=ShaderMaterial.new()
    mat.shader=SURFACE
    mat.set_shader_parameter('base_map',preload('res://models/kit/soldier_base.jpg') if is_suit else preload('res://models/kit/rifle_base.jpg'))
    mat.set_shader_parameter('n_map',preload('res://models/kit/soldier_normal.png') if is_suit else preload('res://models/kit/rifle_normal.png'))
    mat.set_shader_parameter('orm_map',preload('res://models/kit/soldier_orm.png') if is_suit else preload('res://models/kit/rifle_orm.png'))
    mat.set_shader_parameter('weave',preload('res://world/noise.png'))
    mat.set_shader_parameter('grade',grade);mat.set_shader_parameter('suit',is_suit)
    return mat

func install(pivot:Node3D,hero:bool,tint:Vector3):
    var character=BODY.instantiate();pivot.add_child(character)
    skeleton=character.find_child('Skeleton3D')
    body=skeleton.find_child('Operator')
    var model=GUN.instantiate()
    rifle=model.find_child('Ballista');model.remove_child(rifle);model.free()
    pivot.add_child(rifle);rifle.transform=Transform3D.IDENTITY
    for i in skeleton.get_bone_count():
        var n:=skeleton.get_bone_name(i)
        joint[n]=i;rest[n]=skeleton.get_bone_global_rest(i)
    var colour=Vector3(1.38,1.32,1.28) if hero else Vector3(1.47,1.36,1.31)*tint
    body.material_override=surface(true,colour)
    if gun_material==null:gun_material=surface(false,Vector3.ONE)
    rifle.material_override=gun_material
    if hero:
        body.layers=2;rifle.layers=4
    else:
        body.lod_bias=.52;rifle.lod_bias=.42
    for s in SIDES:
        var wrist:Vector3=rest['Hand'+s].origin
        var index:Vector3=rest['Index1'+s].origin
        var pinky:Vector3=rest['Pinky1'+s].origin
        var axis:Vector3=((index+pinky)*.5-wrist).normalized()
        var up:Vector3=(index-pinky).slide(axis).normalized()
        var hand:=Basis(axis,up,axis.cross(up))
        palm.append(hand)
        # Each phalanx curls around the palm, preserving the artist's spacing.
        # These are local pose offsets: they follow the wrist even in a fall.
        for f in FINGERS:
            for k in 3:
                var bone:int=joint[f+str(k+1)+s]
                var parent:=skeleton.get_bone_global_rest(skeleton.get_bone_parent(bone)).basis
                var amount:float=[43.,59.,44.][k]
                if s=='L':amount=[-43.,-52.,-39.][k]
                elif f=='Index':amount=[22.,31.,23.][k]
                var bend:=Basis(up,deg_to_rad(amount))
                if f=='Thumb':
                    bend=Basis(hand.x,deg_to_rad((1. if s=='L' else -1.)*[45.,15.,10.][k]))
                var local:=parent.inverse()*bend*parent*skeleton.get_bone_rest(bone).basis
                skeleton.set_bone_pose_rotation(bone,local.get_rotation_quaternion())
        var d:=Vector3(.68,.12,.73).normalized() if s=='L' else Vector3(.99,-.035,-.12).normalized()
        var top:Vector3=(Vector3.FORWARD if s=='L' else Vector3.UP).slide(d).normalized()
        glove_basis.append(Basis(d,top,d.cross(top))*hand.inverse())

func set_joint(n:String,base:Vector3,delta:Basis):
    skeleton.set_bone_global_pose(joint[n],Transform3D(delta*rest[n].basis,base))

func between(a:String,b:String,from:Vector3,to:Vector3)->Basis:
    var axis:Vector3=rest[b].origin-rest[a].origin
    return Basis(Quaternion(axis.normalized(),(to-from).normalized()))

func apply(actor):
    var torso:Transform3D=actor.jacket.transform.orthonormalized()
    var neck:Transform3D=actor.hood.transform.orthonormalized()
    set_joint('Pelvis',torso.origin,torso.basis)
    set_joint('Chest',torso*(rest.Chest.origin-HIP),torso.basis)
    set_joint('Head',neck.origin,neck.basis)
    for j in 2:
        var s:String=SIDES[j]
        var hip:Vector3=actor.thighs[j].position
        var knee:Vector3=actor.shins[j].position
        var foot:Transform3D=actor.feet[j].transform.orthonormalized()
        var ankle:=foot.origin+foot.basis.y*.0193
        set_joint('Thigh'+s,hip,between('Thigh'+s,'Shin'+s,hip,knee))
        set_joint('Shin'+s,knee,between('Shin'+s,'Boot'+s,knee,ankle))
        set_joint('Boot'+s,ankle,foot.basis)
        var shoulder:Vector3=actor.sleeves[j].position
        var elbow:Vector3=actor.forearms[j].position
        var hand:Transform3D=actor.gloves[j].transform.orthonormalized()
        var upper:=between('Arm'+s,'Fore'+s,shoulder,elbow)
        var lower:=between('Fore'+s,'Hand'+s,elbow,hand.origin)
        # Roll the cuff toward the hand around the forearm axis, not across it.
        var along:Vector3=(hand.origin-elbow).normalized()
        var ref:Vector3=(lower*palm[j].y).slide(along).normalized()
        var tip:Vector3=(hand.basis*palm[j].y).slide(along).normalized()
        var twist:=clampf(ref.signed_angle_to(tip,along),-1.6,1.6)
        set_joint('Arm'+s,shoulder,upper)
        set_joint('Fore'+s,elbow,Basis(along,.18*twist)*lower)
        set_joint('Twist'+s,elbow.lerp(hand.origin,.50),Basis(along,.76*twist)*lower)
        set_joint('Hand'+s,hand.origin,hand.basis)
