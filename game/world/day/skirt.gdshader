shader_type spatial;
render_mode unshaded,cull_front,depth_draw_never,depth_test_disabled,shadows_disabled;
// Low, hollow skirt of lifted fines; integrate in world space and stop at
// the road or at an opaque foreground object. The wake lags the outer edge.
uniform bool distant=false;
uniform sampler3D flow:filter_linear,repeat_enable;
uniform sampler2D depth_tex:hint_depth_texture,filter_nearest,repeat_disable;
instance uniform float elapsed=0.;
instance uniform float warmth=1.;
varying vec3 end_pos;
varying flat vec3 origin;
varying flat vec3 half_box;
void vertex(){
    end_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    origin=MODEL_MATRIX[3].xyz;
    half_box=.5*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
}
void fragment(){
    if(elapsed>=3.51)discard;
    vec3 ray=normalize(end_pos-CAMERA_POSITION_WORLD);
    vec3 eye=CAMERA_POSITION_WORLD-origin;
    vec3 hit=(-sign(ray)*half_box-eye)/(ray+vec3(.0000001));
    float near_t=max(0.,max(hit.x,max(hit.y,hit.z)));
    float d=textureLod(depth_tex,SCREEN_UV,0.).r;
    vec4 view=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,d,1.);
    float end_t=min(distance(end_pos,CAMERA_POSITION_WORLD),length(view.xyz)/max(.0000001,view.w));
    // Sort the two halves around the opaque region of the thermal. This
    // prevents the far side of the ring cutting across the smoke silhouette.
    float divide=-dot(eye.xz,ray.xz)/max(.000001,dot(ray.xz,ray.xz));
    if(distant)near_t=max(near_t,divide);
    else end_t=min(end_t,divide);
    if(end_t<=near_t)discard;
    // Bound the annular skirt on both sides of the closest approach. Air
    // inside the swept front is fully transparent. Keep the full quadrature
    // for the shorter, occupied segment. At near-vertical incidence the box
    // and the opaque depth are already tight enough.
    float t=elapsed;
    float radius=2.6+16.2*(1.-exp(-2.53*t))+3.7*t;
    float thickness=1.5+min(5.7,3.87*t);
    float factor=dot(ray.xz,ray.xz);
    if(factor>.0001){
        vec2 q=eye.xz+ray.xz*divide;
        float r2=dot(q,q);
        float outer_r=radius+1.23*thickness;
        float inner_r=max(0.,radius-2.*thickness);
        if(r2>outer_r*outer_r)discard;
        float outer_t=sqrt((outer_r*outer_r-r2)/factor);
        float inner_t=sqrt(max(0.,inner_r*inner_r-r2)/factor);
        near_t=max(near_t,distant?divide+inner_t:divide-outer_t);
        end_t=min(end_t,distant?divide+outer_t:divide-inner_t);
        if(end_t<=near_t)discard;
    }
    float dt=(end_t-near_t)/10.;
    float noise=fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
    vec3 p=eye+ray*(near_t+dt*(.33+.34*noise));
    float haze=0.;float lit=0.;
    for(int k=0;k<10;k++){
        float r=length(p.xz);
        float ri=(r-radius)/thickness;
        if(ri> -2. && ri<1.25){
            vec3 q=vec3(p.x*.105-.31*t,p.y*.34-.223*t,p.z*.115+.08*t);
            vec4 eddy=textureLod(flow,q,0.);
            float x=ri+.69*(eddy.g-.5);
            float h=p.y+1.18;
            float top=(.37+min(1.18,t*1.83))*(.35+1.5*eddy.b);
            float profile=(1.-smoothstep(.1,1.12,h/top))*smoothstep(-1.2,-.17,h);
            float w=profile*smoothstep(.18,.77,eddy.r+.13*eddy.b)*smoothstep(-1.87,-.23,x)*(1.-smoothstep(.03,.85,x));
            haze+=w;lit+=w*eddy.a;
        }
        p+=ray*dt;
    }
    float density=haze*dt*.315*(1.-smoothstep(.24,3.51,t));
    ALPHA=1.-exp(-density);
    ALBEDO=vec3(.51,.354,.22)*(.54+lit/max(.01,haze)) + vec3(.81,.253,.053)*warmth*exp(-3.7*t);
}
