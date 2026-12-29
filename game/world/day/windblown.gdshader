shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
uniform sampler2D motes:filter_linear_mipmap,repeat_enable;
uniform float breeze=0.;
varying float coverage;
varying float seed;
void vertex(){
    vec3 origin=MODEL_MATRIX[3].xyz;
    float w=length(MODEL_MATRIX[0].xyz);
    float h=length(MODEL_MATRIX[1].xyz);
    seed=fract(dot(origin.xz,vec2(.253,.38)));
    float low=1.-step(1.,h);
    float cycle=fract(breeze*(.038+.143*low)+seed*13.);
    float fade=sin(cycle*PI);
    vec3 right=normalize(cross(vec3(0.,1.,0.),normalize(CAMERA_POSITION_WORLD-origin)));
    vec3 centre=origin+vec3(.91,.021,-.318)*(cycle-.5)*w;
    float dist=distance(centre,CAMERA_POSITION_WORLD);
    coverage=fade*fade*mix(smoothstep(44.,124.,dist)*(1.-smoothstep(490.,900.,dist)),2.36*smoothstep(2.,6.,dist)*(1.-smoothstep(24.,45.,dist)),low);
    VERTEX=centre;
    if(coverage>0.)VERTEX+=w*right*VERTEX.x+vec3(0.,h*VERTEX.y,0.);
    MODELVIEW_MATRIX=VIEW_MATRIX;
}
void fragment(){
    vec2 p=(UV-.5)*2.;float kernel=max(0.,1.-dot(p,p));
    vec3 mist=texture(motes,UV*vec2(.48,.27)+vec2(seed-.007*breeze,seed*7.)).rgb;
    vec3 streak=texture(motes,UV*vec2(.57,1.36)+vec2(seed*2.-.042*breeze,seed)).rgb;
    float comb=smoothstep(.215,.852,.73*streak.g+.36*streak.b);
    ALBEDO=mix(vec3(.67,.473,.30),vec3(.99,.797,.553),streak.r);
    ALPHA=coverage*kernel*kernel*.277*(.47+.67*comb)*smoothstep(.23,.68,.66*mist.g+.31*mist.r);
}
