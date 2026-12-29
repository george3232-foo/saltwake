shader_type spatial;
render_mode cull_disabled,depth_draw_never,specular_schlick_ggx;
uniform sampler2D grit:filter_linear_mipmap,repeat_enable;
instance uniform float burned=0.;
void fragment(){
    vec2 vign=abs(UV*2.-1.);
    float border=smoothstep(.78,1.,max(vign.x,vign.y));
    vec3 streak=texture(grit,UV*vec2(.92,.074)).rgb;
    float grime=clamp(.06+.20*border+.066*streak.r,.0,.55);
    float rim=pow(1.-abs(dot(NORMAL,VIEW)),3.);
    ALBEDO=mix(vec3(.041,.072,.092),vec3(.19,.138,.076),grime+.11*border);
    METALLIC=.24;ROUGHNESS=.097+.13*grime;SPECULAR=.72;
    ALPHA=clamp(.15+grime+.55*rim,.0,.76)*(1.-burned);
}
