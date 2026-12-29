extends RefCounted
## Cut strips hang from the helmet cover and the back of the shoulder yoke.
## Root loops stay buried in the gear. Free ends move on the pose clock.
var rng:=RandomNumberGenerator.new()
var material:=ShaderMaterial.new()

func f(a:float,b:float)->float:return rng.randf_range(a,b)

func install(hood:Node3D,torso:Node3D):
    rng.seed=654973
    material.shader=preload('res://models/kit/scrim.gdshader')
    material.set_shader_parameter('grain',preload('res://world/noise.png'))
    material.set_shader_parameter('cloth',preload('res://world/denim_fabric.jpg'))
    for part in 2:
        var node:=MeshInstance3D.new();node.name='Yoke' if part else 'HelmetCover'
        var g:=SurfaceTool.new();g.begin(Mesh.PRIMITIVE_TRIANGLES);g.set_material(material)
        for i in (298 if part else 168):
            var angle:=f(-1.82,1.82) if part else f(-2.48,2.48)
            var outward:=Vector3(sin(angle),0.,cos(angle))
            var base:Vector3;var drop:float;var reach:float;var crest:float
            if part:
                base=Vector3(.231*outward.x,.471-.07*absf(outward.x)+f(-.042,.055),.063+.079*outward.z)
                drop=f(.064,.26);reach=f(.048,.12);crest=f(.007,.067)
            else:
                var arc:=f(.015,1.63)
                base=Vector3(.125*outward.x*sin(arc),.184+.139*cos(arc),-.012+.136*outward.z*sin(arc))
                drop=f(.03,.131);reach=f(.047,.097)+.037*(1.-sin(arc));crest=f(.003,.037)
                if absf(angle)>1.53:drop*=.28;reach*=.59
            var width:=f(.003,.0198);var dye:=f(.18,.99);var phase:=f(.0,TAU)
            var axis:=outward.cross(Vector3.UP)
            var tip:=f(-.064,.073)
            var prev:Vector3;var across:Vector3
            for k in 6:
                var t:=float(k)*.2
                var centre:=base+outward*(reach*sqrt(t))+Vector3.UP*(crest*sin(t*PI)-drop*t*t)+axis*(tip*t+.012*sin(phase+9.*t)*t)
                var edge:=axis.rotated(Vector3.DOWN,.69*sin(phase+3.*t))*width*(1.-.69*t*t)
                edge.y+=.004*sin(phase+4.*t)
                if k>0:
                    for j in [0,1,2,2,1,3]:
                        var u:=float(j%2);var v:=t if j>1 else t-.2
                        var q:Vector3=centre+(u*2.-1.)*edge if j>1 else prev+(u*2.-1.)*across
                        g.set_uv(Vector2(u,v));g.set_color(Color(dye,phase/TAU,v,1.))
                        g.add_vertex(q)
                prev=centre;across=edge
        # Frayed raffia bundles share a buried root. Each strand twists about
        # its own axis and takes a different path out of the main cloth mass.
        for tuft in (164 if part else 96):
            var angle:=f(-1.95,1.95) if part else f(-2.12,2.12)
            var outward:=Vector3(sin(angle),0.,cos(angle))
            var across:=outward.cross(Vector3.UP)
            var origin:Vector3
            var reach:float;var drop:float
            if part:
                origin=Vector3(.231*outward.x,.463-.078*absf(outward.x)+f(-.055,.061),.056+.091*outward.z)
                reach=f(.071,.169);drop=f(.144,.371)
            else:
                var arc:=f(.06,1.62)
                origin=Vector3(.12*outward.x*sin(arc),.179+.149*cos(arc),-.015+.137*outward.z*sin(arc))
                reach=f(.059,.149);drop=f(.058,.159)
            var comb:=f(-.115,.098);var tint:=f(.02,.84)
            for strand in rng.randi_range(3,6):
                var size:=f(.54,1.11)
                var width:=f(.0011,.0047)
                var phase:=f(-PI,PI);var pigment:=clampf(tint+f(-.13,.21),.07,.99)
                var curl:=f(.009,.029);var bias:=f(-.046,.046)
                var height:=f(.006,.063);var rot:=f(-1.2,1.2)
                var left:Vector3;var right:Vector3
                for step in 6:
                    var u:=step*.2
                    var q:=origin+outward*(sqrt(u)*reach*size)+Vector3.UP*(height*sin(PI*u)-drop*size*u*u)
                    q+=across*((comb+bias)*u+curl*sin(phase+u*8.)*u)
                    q+=outward*.017*sin(phase+u*12.)*u
                    var half_span:=across.rotated(outward,rot+sin(u*4.1+phase)*.74)*width*(1.-.81*u*u)
                    if step>0:
                        for j in [0,1,2,2,1,3]:
                            var v:=u if j>1 else u-.2
                            g.set_uv(Vector2(j%2,v));g.set_color(Color(pigment,.5+phase/TAU,v,.48))
                            g.add_vertex([left,right,q-half_span,q+half_span][j])
                    left=q-half_span;right=q+half_span
        g.generate_normals();g.index();node.mesh=g.commit();node.layers=8
        node.extra_cull_margin=.07
        (torso if part else hood).add_child(node)

func move(clock:float,stride:float,lag:Vector3):
    material.set_shader_parameter('inertia',lag)
    material.set_shader_parameter('clock',clock)
    material.set_shader_parameter('stride',stride)
