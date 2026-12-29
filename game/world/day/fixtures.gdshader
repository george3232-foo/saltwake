shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D grit:repeat_enable,filter_linear_mipmap;
uniform sampler2D oxide:source_color,repeat_enable,filter_linear_mipmap;
uniform vec4 base:source_color=vec4(.42,.372,.29,1.);
uniform int kind=0;
instance uniform float burned=0.;
varying vec3 pos;
varying vec3 n;
void vertex(){pos=VERTEX;n=NORMAL;}
void fragment(){
    vec2 p=vec2(pos.x+pos.z*.71,pos.y-pos.z*.54);
    vec3 dirt=texture(grit,p*vec2(.67,.39)).rgb;
    vec3 chips=texture(oxide,p*.97).rgb;
    vec3 fine=texture(grit,p*vec2(6.87,2.12)).rgb;
    vec3 paint=base.rgb;
    vec2 edge=min(UV,1.-UV);
    float rim=1.-smoothstep(.0,.063,min(edge.x,edge.y));
    float scratch=smoothstep(.78,.91,.21*chips.r+.77*dirt.r+.28*fine.g+.20*rim);
    float metal=.12;float rough=.61;
    if(kind==1){
        // Split dry timber with darkened end grain.
        float ring=texture(grit,p*vec2(6.81,.124)).r;
        paint*=.43+ring*.83+.18*fine.g;rough=.91;metal=0.;
    }else if(kind==2){
        metal=.66;rough=.32+.26*chips.g;
    }else if(kind==3){
        // Panel rows with a perimeter frame and silver collectors.
        vec2 cell=abs(fract(UV*vec2(16.,10.))-.5);
        float seam=smoothstep(.44,.486,max(cell.x,cell.y));
        paint=mix(vec3(.022,.04,.073),vec3(.29,.263,.21),max(seam,step(.92,rim)));
        rough=.24;metal=.33;
    }else if(kind==4){
        // Powder-coated relay panel and rubber gasket. UVs stay on the box.
        vec2 corner=abs(edge-vec2(.083,.107))*vec2(2.10,1.);
        float bolt=1.-smoothstep(.021,.026,length(corner));
        paint=mix(paint,vec3(.034,.027,.024),smoothstep(.33,.84,rim));
        paint=mix(paint,vec3(.094,.084,.069),bolt);
        paint*=.94+.06*cos(pos.y*125.);
        rough=.51;
    }else if(kind==5){
        vec2 cell=abs(fract(UV*20.)-.5);
        paint*=.50+.66*smoothstep(.2,.45,max(cell.x,cell.y));
        metal=.51;rough=.34;
    }
    paint=mix(paint,vec3(.084,.044,.026),scratch*(.63+.34*rim));
    paint*=.73+.23*chips.g+.18*fine.g+.12*dirt.b;
    ALBEDO=mix(paint,vec3(.014,.013,.011)*(.54+.81*dirt.g),burned);
    ROUGHNESS=mix(rough+.052*dirt.g,.94,burned);
    METALLIC=metal*(1.-burned);SPECULAR=.36;
}
