shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene:hint_screen_texture,filter_linear,repeat_disable;
uniform vec2 drift;
uniform float rush;
// Finite shutter from angular travel and forward speed. The player and HUD
// need a stable visual anchor. Taper the gather across the central field.
void fragment(){
    vec2 q=SCREEN_UV;
    vec2 from_focus=q-vec2(.472,.51);
    float edge=smoothstep(.07,.576,length(from_focus*vec2(1.12,.87)));
    vec2 drag=drift*(.27+.73*edge)+rush*from_focus*edge;
    vec3 c=texture(scene,q).rgb;
    if(dot(drag,drag)>.00000012){
        c*=.244;
        c+=.19*(texture(scene,q+drag*.29).rgb+texture(scene,q-drag*.29).rgb);
        c+=.121*(texture(scene,q+drag*.63).rgb+texture(scene,q-drag*.63).rgb);
        c+=.067*(texture(scene,q+drag).rgb+texture(scene,q-drag).rgb);
    }
    COLOR=vec4(c,1.);
}
