shader_type canvas_item;
render_mode unshaded;
uniform sampler2D through : source_color, filter_linear, repeat_disable;
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform float distortion;
uniform float softness=0.;
uniform vec2 pupil;
uniform float radius;
uniform float aspect;
uniform float progress;
uniform float recoil;
uniform bool preview;

uniform float field_mix=0.;
uniform vec2 smear=vec2(0.);

// Once the eye is in the exit pupil the same render already spans the
// monitor. Keep native sampling in the centre; let only the edges fall off.
vec3 full_field(vec2 uv){
    vec2 d=(uv-.5)*2.;
    float r=length(d*vec2(.78,.62));
    float edge=smoothstep(.25,1.,r);
    float bend=distortion*edge*edge*.34;
    vec2 q=uv-d*bend;
    vec2 drag=smear*(.72+.28*edge);
    vec3 c=texture(scene,q).rgb;
    if(dot(drag,drag)>.00000011){
        c*=.32;
        c+=.227*(texture(scene,q+drag*.44).rgb+texture(scene,q-drag*.44).rgb);
        c+=.113*(texture(scene,q+drag).rgb+texture(scene,q-drag).rgb);
    }
    if(edge>.015){
        vec2 offset=d*(.055*bend);
        vec3 outside=texture(scene,q-offset).rgb;
        vec3 inside=texture(scene,q+offset).rgb;
        c=mix(c,vec3(outside.r,.5*(outside.g+inside.g),inside.b),edge*.65);
    }
    float vignette=smoothstep(.52,1.08,length(d*vec2(.825,.61)+recoil*vec2(.01,-.067)));
    return c*(1.-vignette*vignette*vec3(.318,.358,.394));
}
float band(float r,float a,float b,float w){
    return smoothstep(a-w,a+w,r)*(1.-smoothstep(b-w,b+w,r));
}
// The same radial mapping is used for the little image on the gun and for
// the direct full-resolution view. Only the world passes through this glass:
// the etched reticle and text are painted afterwards, at the true aim point.
vec3 image_at(vec2 uv){
    if(preview){return texture(through,uv).rgb;}
    return texture(scene,uv).rgb;
}
vec3 refract_field(vec2 xy,float r,vec2 screen){
    vec2 uv=preview ? .5+xy*.5 : screen;
    // Preserve an optically flat central field. Outside it, inverse sample a
    // pincushion curve, with slightly different focal scales per wavelength.
    float q=max(0.,(r*r-.04)/.96);
    float bend=q*(.74+.26*q)*distortion;
    vec2 radial=xy*(preview ? vec2(.5) : vec2(radius/aspect,radius));
    vec2 green=uv-radial*bend;
    vec2 spread=radial*(.042*bend*q);
    vec3 rgb=image_at(green);
    if(q>.01 && distortion>0.){
        rgb.r=image_at(green-spread).r;
        rgb.b=image_at(green+spread).b;
        // The last few millimetres of glass are softer across the radius.
        vec2 edge=radial*(.087*bend*q);
        vec3 peripheral=.5*(image_at(green-edge)+image_at(green+edge));
        rgb=mix(rgb,peripheral,.31*q*q);
    }
    if(softness>.0){
        vec2 radial_blur=radial*(.018*softness*smoothstep(.23,.96,r));
        rgb=.44*rgb+.28*(image_at(green-radial_blur)+image_at(green+radial_blur));
    }
    if(!preview && dot(smear,smear)>.00000012){
        rgb=.5*rgb+.25*(image_at(green+smear*.7)+image_at(green-smear*.7));
    }
    return rgb;
}
vec4 ocular(vec2 uv,vec2 screen_uv){
    vec2 xy=(uv-pupil)*vec2(aspect,1.)/max(radius,.001);
    float r=length(xy);
    float w=max(fwidth(r),.001)+.029*softness;
    float angle=atan(xy.y,xy.x+.00001);
    float side=.5+.5*cos(angle+2.24);
    float aperture=1.-smoothstep(1.-w,1.+w,r);
    float settle=smoothstep(.705,.91,progress);
    float show=smoothstep(.48,.56,progress);
    float offset=.18*(1.-settle)+.047*recoil;
    float rim=length(xy+vec2(-offset,offset*.48));
    float shadow=.20*smoothstep(.71,1.,rim)+.84*smoothstep(.922,1.01,rim);
    vec3 lens=vec3(.022,.046,.048);
    float alpha=shadow;
    if(r<1.+w){
        lens=mix(refract_field(xy,r,screen_uv),lens,clamp(shadow,0.,1.));
        alpha=1.;
    }
    // Nested seal, machined retaining lip, knurled outside wall. All dimensions
    // are fractions of the real projected rear element, including on ultrawide.
    vec3 metal=vec3(.013,.018,.021);
    float gloss=pow(side,5.)+.24*pow(1.-side,7.);
    metal+=vec3(.087,.104,.112)*gloss*band(r,1.003,1.092,w);
    metal+=vec3(.21,.24,.23)*(.21+gloss)*band(r,1.012,1.017,w);
    metal+=vec3(.28,.23,.16)*(.19+gloss)*band(r,1.044,1.048,w);
    metal+=vec3(.057,.053,.046)*(.8+.2*cos(210.*angle))*band(r,1.098,1.192,w);
    metal+=vec3(.106,.105,.093)*gloss*band(r,1.193,1.208,w);
    metal+=vec3(.035,.042,.045)*smoothstep(1.25,1.43,r)*side*.23;
    // A thin anti-reflection coating, a dark bore and fine ridges on the
    // field stop. Leave the inner ray, scene geometry and HUD untouched.
    float edge=smoothstep(.60,.999,r);
    float tint=pow(max(.0,cos(angle+1.62)),4.);
    lens*=vec3(1.)-vec3(.081,.042,.026)*edge;
    lens+=vec3(.009,.026,.042)*tint*edge*edge;
    metal+=vec3(.012,.014,.015)*band(r,1.031,1.185,w)*(.5+.5*cos(r*334.));
    metal+=vec3(.029,.043,.051)*band(r,1.003,1.018,w)*(.55+.45*sin(angle-.5));
    float surround=mix(1.-smoothstep(1.24,1.26+.065*softness,r),1.,settle*(preview?.27:1.));
    float inner=aperture*alpha;
    float outer=(1.-aperture)*surround;
    vec3 field=(inner*lens+outer*metal)/max(.0001,inner+outer);
    if(field_mix>0.)field=mix(field,full_field(screen_uv),field_mix);
    return vec4(field,show*(inner+outer));
}
void fragment(){
    if(field_mix>=1.)COLOR=vec4(full_field(SCREEN_UV),1.);
    else COLOR=ocular(UV,SCREEN_UV);
}
