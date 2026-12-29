shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
// Render the exit faces. A ray may start inside the plume, and opaque scene
// depth (including the body of the truck) truncates the integral in metres.
uniform sampler2D depth_bounds:filter_nearest,repeat_disable;
uniform sampler3D fields:filter_linear,repeat_enable;
uniform sampler3D flow:filter_linear,repeat_enable;
uniform sampler3D stages:filter_linear,repeat_disable;
uniform sampler2D surface_depth:hint_depth_texture,filter_nearest,repeat_disable;
uniform bool column=false;
instance uniform float elapsed=0.;
instance uniform float warmth=1.;
instance uniform vec2 key_mix=vec2(0.);
varying vec3 face;
varying flat vec3 centre;
varying flat vec3 size;
void vertex(){
    face=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    centre=MODEL_MATRIX[3].xyz;
    size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
}
float dither(vec2 pos){return fract(52.982*fract(dot(pos,vec2(.06711056,.00583715))));}
void fragment(){
    if(elapsed>=54.)discard;
    vec3 view_ray=normalize(face-CAMERA_POSITION_WORLD);
    vec3 dir=view_ray/size;
    vec3 eye=(CAMERA_POSITION_WORLD-centre)/size+.5;
    vec3 first=(step(dir,vec3(0.))-eye)/(dir+vec3(.0000001));
    float enter=max(0.,max(first.x,max(first.y,first.z)));
    float depth=textureLod(surface_depth,SCREEN_UV,0.).r;
    vec4 view=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
    float opaque=length(view.xyz)/max(view.w,.0000001);
    float span=min(opaque,length(face-CAMERA_POSITION_WORLD))-enter;
    if(span<=.0)discard;
    vec3 start=eye+dir*enter;
    float t=elapsed;
    float fade=column ? smoothstep(.43,1.97,t)*(1.-smoothstep(25.,54.,t)) : 1.-smoothstep(2.51,5.92,t);
    float step_m=column?.33:size.z*.0165;
    float dt=min(span/8.,max(step_m,span/78.));
    vec3 offset=dir*dt;
    vec3 p=start+offset*(.24+.52*dither(FRAGCOORD.xy));
    float limit=span/dt;
    vec3 radiance=vec3(0.);float tr=1.;
    float attenuation=dt*(column?2.58:44./size.z)*fade;
    float lift=column?min(1.,(t+.19)*.294):1.;
    // Clip the integral to the highest possible density. At long focal
    // lengths parts of the continuous column fill the screen before the
    // hot flow has actually reached them.
    if(column && abs(dir.y)>.000001){
        vec2 heights=(vec2(0.,lift)-start.y)/dir.y;
        float skip=max(0.,floor(min(heights.x,heights.y)/dt)-1.);
        p+=offset*skip;
        limit=min(limit,max(heights.x,heights.y)/dt+1.)-skip;
        if(limit<=0.)discard;
    }
    if(column){
        float high=clamp(max(start.y,start.y+dir.y*span),0.,1.);
        vec2 mid=vec2(.5)+vec2(.233,-.103)*(high*.5-.46);
        vec2 half_size=.54*(.237+.571*sqrt(high))+vec2(.233,.103)*high*.5;
        vec2 lo=(mid-half_size-p.xz)/(dir.xz+.0000001);
        vec2 hi=(mid+half_size-p.xz)/(dir.xz+.0000001);
        vec2 front=min(lo,hi),back=max(lo,hi);
        float skip=max(0.,floor(max(front.x,front.y)/dt)-1.);
        p+=offset*skip;
        limit=min(limit,min(back.x,back.y)/dt+1.)-skip;
        if(limit<=0.)discard;
    }
    // CPU bake projects conservative occupied depth spans for each adjacent
    // key pair. Use only where the ray stays inside the padded footprint.
    // Subtract whole step counts: same jitter phase as the full integral.
    if(!column && abs(dir.z)>.00001){
        vec2 mid=start.xy+.5*span*dir.xy;
        vec2 reach=abs(.5*span*dir.xy)*vec2(160.,96.);
        float radius=max(reach.x,reach.y);
        if(radius<10.){
            vec2 cell=clamp(floor(mid*vec2(160.,96.)),vec2(0.),vec2(159.,95.));
            float row=key_mix.x*2.+step(3.,radius);
            vec2 q=(cell+vec2(.5,.5+row*96.))/vec2(160.,1152.);
            vec2 ends=textureLod(depth_bounds,q,0.).rg*255.;
            if(ends.x>=ends.y)discard;
            vec2 interval=((ends+vec2(-3.8,3.8))/96.-start.z)/dir.z;
            float skip=max(0.,floor(min(interval.x,interval.y)/dt)-1.);
            p+=offset*skip;
            limit=min(limit,max(interval.x,interval.y)/dt+1.)-skip;
            if(limit<=0.)discard;
        }
    }
    vec3 travel=vec3(-.053,-.26,.067)*t;
    float stage=key_mix.x+step(1.,key_mix.y);
    bool blend_keys=key_mix.y>0. && key_mix.y<1.;
    float pulse=warmth>.9 ? 13.*exp(-max(0.,t-.018)*38.) : 0.;
    for(int i=0;i<80;i++){
        if(float(i)>=limit || tr<.012)break;
        vec3 uv=p;p+=offset;
        float shape=1.;
        if(column){
            float h=clamp(uv.y,.0,1.);
            float diameter=.237+.571*sqrt(h);
            uv.xz=(uv.xz-.5-vec2(.233,-.103)*(h-.46))/diameter+.5;
            shape=smoothstep(.0,.078,h)*(1.-smoothstep(lift*.73,lift,h));
            uv.y=h*1.78-.286*t+.085*sin(5.2*h-1.26*t);
            if(shape<.002 || max(abs(uv.x-.5),abs(uv.z-.5))>.54)continue;
        }
        vec3 domain=uv*(column?vec3(1.49):vec3(3.34,2.,2.));
        vec4 wind=textureLod(flow,domain+travel,0.);
        vec3 warped=uv+(wind.rgb-.5)*(column?vec3(.148):vec3(.033,.054,.054));
        vec4 v;
        if(column){
            if(max(abs(warped.x-.5),abs(warped.z-.5))>.492)continue;
            v=textureLod(fields,warped,0.).baba;
        }else{
            // Adjacent key volumes are packed along Z. A guard band stops
            // trilinear filtering from leaking into the next simulation time.
            if(abs(warped.z-.5)>.494)continue;
            vec3 q=vec3(warped.xy,(warped.z+stage)/7.);
            vec4 a=textureLod(stages,q,0.);
            v=a;
            if(blend_keys){
                vec4 b=textureLod(stages,q+vec3(0.,0.,1./7.),0.);
                v=mix(a,b,key_mix.y);
            }
        }
        if(v.r<(column?.012:.125))continue;
        vec4 fine=textureLod(flow,domain*5.91+travel*2.76,0.);
        float curl=.88*(wind.a-.5)+.71*(fine.a-.5)+.51*(fine.r-.5);
        float density=column? v.r+.68*(wind.a-.60)+.89*(fine.a-.625) : (v.r-.478)*5.2+curl;
        if(density<.004)continue;
        density=clamp(density,0.,1.)*shape;
        float sun=clamp(v.g+.52*(fine.g-.53)+.28*(wind.r-.49),.0,1.);
        vec3 scatter=vec3(.012,.014,.020)+vec3(.235,.207,.191)*sun*sun;
        if(column){
            float fuel=1.-smoothstep(.028,.129+.063*wind.r+.076*wind.a,p.y);
            fuel*=1.-smoothstep(11.,20.,t);
            float flame=clamp(fuel*(.96+1.44*curl),0.,1.26);
            scatter+=warmth*vec3(3.55,.454+.19*flame,.024)*flame*flame*flame;
        }else{
            // Separate surface incandescence from diffuse illumination inside
            // the smoke. Narrow tongues of flame survive under a cooled skin.
            float fuel=v.b+.417*curl+.146*(v.r-.6)+.24*(fine.b-.52)+.065*smoothstep(.39,.83,t)*(1.-smoothstep(.83,1.41,t));
            float flame=clamp(1.53*fuel-.277,0.,1.084);
            float heat=flame*flame;
            float core=smoothstep(.8,1.24,fuel);
            vec3 emit=vec3(2.82,.259,.005)+vec3(.15,.181,.019)*core;
            scatter+=warmth*(emit*heat*heat+vec3(.91,.169,.018)*v.a*(.48+.52*sun));
            scatter+=vec3(1.,.836,.581)*pulse;
        }
        float a=1.-exp(-density*attenuation);
        radiance+=tr*a*scatter;tr*=1.-a;
    }
    ALPHA=1.-tr;
    ALBEDO=radiance/max(ALPHA,.0001);
}
