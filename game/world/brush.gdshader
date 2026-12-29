shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D plant:source_color,filter_linear_mipmap,repeat_disable;
uniform float breeze=0.;
varying float tone;
varying vec3 up_dir;
void vertex(){
    vec3 root=MODEL_MATRIX[3].xyz;
    float key=dot(root.xz,vec2(4.15,8.83));
    float gust=0.026*sin(dot(root.xz,vec2(.6,.85))+breeze*1.78)+0.012*sin(key+breeze*3.2);
    VERTEX.x+=(.06+gust)*(1.-UV.y)*(1.-UV.y);
    tone=.68+.32*sin(key*7.4);
    up_dir=normalize(mat3(VIEW_MATRIX)*vec3(.02,1.,-.17));
}
void fragment(){
    vec4 s=texture(plant,UV);
    ALPHA=s.a;
    ALPHA_SCISSOR_THRESHOLD=.213;
    float tips=1.-smoothstep(.13,.98,UV.y);
    s.rgb=mix(s.rgb,vec3(dot(s.rgb,vec3(.26,.68,.06))),.52);
    ALBEDO=s.rgb*mix(vec3(.28,.29,.25),vec3(.87,.79,.73),tips)*tone;
    ALBEDO*=mix(vec3(.89,.828,.71),vec3(.94,.96,.98),smoothstep(.62,.93,tone));
    AO=.34+.66*tips;BACKLIGHT=ALBEDO*.42*tips;
    NORMAL=normalize(mix(FRONT_FACING ? NORMAL:-NORMAL,up_dir,.8));
    SPECULAR=.15;
    ROUGHNESS=.96;
}
