shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D cloth:source_color,filter_linear_mipmap,repeat_enable;
uniform vec3 inertia=vec3(0.);
uniform float clock=0.;
uniform float stride=0.;
uniform sampler2D grain:filter_linear_mipmap, repeat_enable;
void vertex(){
    float tip=UV.y*UV.y;
    float q=COLOR.g*TAU+VERTEX.x*17.;
    float flutter=sin(clock*5.1+q)+stride*sin(clock*14.7+q*.71);
    float fine=1.-smoothstep(.47,.96,COLOR.a);
    vec3 lift=vec3(.019*inertia.x+.025*inertia.z,-.028*inertia.y,.031*inertia.y);
    float wave=sin(clock*2.1+VERTEX.y*14.+q*.31);
    VERTEX+=tip*(lift+vec3(.018+.014*wave,.009*wave,.011*wave))*mix(.76,1.43,fine);
    VERTEX+=tip*vec3(.009*flutter,.009*flutter+.019*stride,.012*flutter+.025*stride);
}
void fragment(){
    vec2 strand=vec2(UV.x*.078+COLOR.g,UV.y*.28+COLOR.r);
    vec3 weave=texture(cloth,strand).rgb;
    vec3 fleck=texture(grain,strand*vec2(2.67,1.94)).rgb;
    vec3 fibre=texture(grain,vec2(UV.x*.41+COLOR.g,UV.y*.015+COLOR.r)).rgb;
    float v=UV.y;
    float tuft=abs(UV.x-.5)*2.;
    float split=smoothstep(.54,.95,v)*(.82*fibre.b+.36*fleck.b);
    // Split threads, a torn edge and intermittent longitudinal creases.
    float ragged=1.08-.20*fleck.r-.16*fibre.r+.125*sin(16.*v+COLOR.g*17.);
    ALPHA=COLOR.a<.7?1.:mix(.18,1.,step(tuft,ragged))*step(.07+split,.22+fibre.r);
    ALPHA_SCISSOR_THRESHOLD=.43;
    vec3 tone=mix(vec3(.026,.023,.014),vec3(.285,.207,.122),COLOR.r);
    if(COLOR.g>.65)tone*=vec3(.627,.841,.69);
    tone*=.23+.85*weave.g+.32*fibre.r+.47*fleck.b;
    tone*=.78+.228*cos(UV.x*13.+fleck.r*2.+v*7.1);
    ALBEDO=tone*(.40+.76*v);
    ROUGHNESS=.93;SPECULAR=.18;
    vec3 face=NORMAL;
    if(dot(face,VIEW)<0.)face=-face;
    NORMAL=normalize(face+mat3(VIEW_MATRIX)*vec3(.0,.79,.0));
    BACKLIGHT=ALBEDO*.72;AO=.69+.31*UV.y;
    EMISSION=ALBEDO*.13;
}
