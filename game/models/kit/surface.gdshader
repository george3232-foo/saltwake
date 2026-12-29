shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D base_map:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D n_map:hint_normal,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D orm_map:filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D weave:filter_linear_mipmap,repeat_enable;
uniform vec3 grade=vec3(1.);
uniform bool suit=false;
varying float dust_height;
varying vec3 local_pt;
void vertex(){local_pt=VERTEX;dust_height=VERTEX.y;}
void fragment(){
    vec3 dye=texture(base_map,UV).rgb;
    vec3 packed=texture(orm_map,UV).rgb;
    vec3 near_colour=textureLod(base_map,UV,3.6).rgb;
    float y=dot(dye,vec3(.22,.70,.08));
    float local_y=dot(near_colour,vec3(.22,.70,.08));
    float pocket=clamp((local_y-y)/(.02+local_y),0.,.8);
    float rough=clamp(packed.g,.15,.947);
    float metal=packed.b;
    vec3 normal=texture(n_map,UV).xyz;
    vec3 colour=grade;
    float glint=0.;
    float spec=.41;
    float filament=0.;
    vec3 contrast=dye-near_colour;
    vec3 thread=texture(weave,UV*29.).rgb;
    float sheen=pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
    if(suit){
        // Classify by the material islands laid out by art/field_kit/atlas.py.
        bool textile=(UV.y<.5 && UV.x>.5) || (UV.y>.75 && UV.x<.25);
        bool mask=UV.y>.5 && UV.y<.75 && UV.x>.5 && UV.x<.75;
        bool pouches=UV.y>.5 && UV.y<.75 && UV.x<.5;
        bool boot=UV.y>.75 && UV.x>.25 && UV.x<.5;
        bool shades=UV.y>.75 && UV.x>.75;
        if(UV.y>.75 && UV.x>.5)colour=vec3(1.);
        if(textile || mask || pouches){
            spec=.26;filament=.19;rough=max(.71,rough);
            normal.xy+=(thread.rg-vec2(.56,.50))*.067;
            dye*=.927+.15*thread.b;
        }
        if(textile)colour*=vec3(.85,.91,1.0);
        if(pouches)colour=mix(colour,vec3(.81,.837,.872),.62);
        if(mask){colour=vec3(.87,.94,1.04);rough=.91;spec=.14;}
        if(boot){
            float soil=(1.-smoothstep(.015,.31,dust_height))*(.08+.17*thread.g);
            dye=mix(dye,vec3(.179,.119,.068),soil);rough=.85;
        }
        if(shades){
            dye=mix(vec3(.006,.014,.018),vec3(.034,.066,.077),sheen);
            metal=.37;rough=.126;glint=.82;normal.xy=mix(normal.xy,vec2(.5),.69);
            contrast=vec3(.0);pocket=.0;
        }
    } else {
        // Anodised metal, moulded parts and a dark antireflection coat.
        colour*=vec3(.89,.95,1.02);
        // Blued barrel between the tan fore-end and the dark muzzle device.
        float tube=smoothstep(.417,.451,local_pt.x)*(1.-smoothstep(.621,.662,local_pt.x));
        tube*=1.-smoothstep(.017,.029,length(local_pt.yz-vec2(.0267,0.)));
        dye=mix(dye,vec3(.026,.024,.021)*(.58+.84*thread.g),tube);
        metal=mix(metal,.73,tube);
        rough=clamp(rough*.92+.076*thread.g,.135,.87);
        glint=.15*(1.-metal);
        if(UV.x>.875 && UV.y>.75 && UV.y<.875){
            dye=mix(vec3(.006,.023,.032),vec3(.063,.038,.041),sheen);
            glint=.87;rough=.096;metal=.42;spec=.51;
        }
    }
    ALBEDO=clamp((dye+contrast*.13)*colour,vec3(.004),vec3(.89));
    AO=1.-.49*pocket;AO_LIGHT_AFFECT=.33;
    ROUGHNESS=rough;SPECULAR=spec;METALLIC=metal;
    CLEARCOAT=glint;CLEARCOAT_ROUGHNESS=.107;
    RIM=filament;RIM_TINT=.87;
    NORMAL_MAP=normal;NORMAL_MAP_DEPTH=1.02;
}
