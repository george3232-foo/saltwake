shader_type spatial;
render_mode cull_disabled,diffuse_burley;
uniform sampler2D atlas:source_color,repeat_disable,filter_linear_mipmap_anisotropic;
uniform bool blade=false;
uniform float breeze=0.;
varying float tone;
varying vec3 up;
void vertex(){
    vec3 p=MODEL_MATRIX[3].xyz;
    float phase=dot(p.xz,vec2(3.12,7.91));
    tone=sin(phase);
    float gust=sin(.66*p.x+.354*p.z+breeze*1.86)+.36*sin(breeze*4.2+phase);
    float tip=COLOR.r*COLOR.r;
    VERTEX.xz+=vec2(.018,-.007)*tip*(.63+gust)*(blade?.91:.61);
    up=mat3(VIEW_MATRIX)*vec3(0.,1.,0.);
}
void fragment(){
    vec4 tile=texture(atlas,UV);
    float tip=COLOR.r;
    ALPHA=max(tile.a,COLOR.g);ALPHA_SCISSOR_THRESHOLD=.33;
    float warm=smoothstep(-.78,.92,tone);
    vec3 dye=blade ? mix(vec3(.58,.65,.25),vec3(.95,.69,.31),warm) : mix(vec3(.52,.56,.25),vec3(.83,.64,.37),warm);
    vec3 shade=mix(dye*(.34+1.24*tile.g),tile.rgb*vec3(1.06,1.04,.93),COLOR.g);
    shade*=mix(vec3(.761,.795,.53),vec3(1.096,.939,.856),smoothstep(-.8,.7,tone));
    ALBEDO=shade*mix(.29,1.,sqrt(tip))*(blade?.88:.61);
    NORMAL=normalize(mix(FRONT_FACING?NORMAL:-NORMAL,up,blade?.69:.60));
    BACKLIGHT=ALBEDO*(.21+.40*tip)*(1.-.76*COLOR.g);
    AO=.35+.65*tip;SPECULAR=.16;ROUGHNESS=.93;
}
