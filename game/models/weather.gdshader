shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D pattern:repeat_enable,filter_linear_mipmap;
uniform sampler2D texture_map:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D skyline:repeat_enable,filter_linear_mipmap;
uniform sampler2D plates:source_color,repeat_disable,filter_linear_mipmap_anisotropic;
uniform vec3 tint=vec3(1.);
uniform float fleet_id=0.;
instance uniform float burned=0.;
instance uniform float part_id=0.; // body 0, doors 1, tyres 2, radio 3
varying vec3 p;
varying vec3 local_normal;
void vertex(){
    p=VERTEX;local_normal=NORMAL;
    if (part_id>.5 && part_id<1.5) p+=vec3(1.099,.984,0.);
}
float key(vec3 s,vec3 target){return 1.-smoothstep(.005,.011,distance(s,target));}
float inside(vec2 uv){vec2 d=abs(uv-.5);return 1.-step(.5,max(d.x,d.y));}
void fragment(){
    vec3 n=normalize(local_normal);
    vec2 tc=vec2(p.x+.74*p.z,p.y-.51*p.z);
    vec3 dirt=texture(pattern,tc*vec2(.41,.238)).rgb;
    vec3 fine=texture(pattern,tc*vec2(3.4,2.56)).rgb;
    vec3 chip=texture(texture_map,tc*.853).rgb;
    vec3 raw=COLOR.rgb;
    float enamel=key(raw,vec3(.320,.173,.087));
    float trim=key(raw,vec3(.087,.087,.074));
    float window=key(raw,vec3(.032,.053,.062));
    float lamp=key(raw,vec3(.680,.542,.330))*(1.-step(.5,part_id));
    float wheel=step(1.5,part_id)*(1.-step(2.5,part_id));
    float rubber=wheel*(1.-smoothstep(.021,.042,raw.r));
    float door=step(.5,part_id)*(1.-step(1.5,part_id));
    float side=smoothstep(.78,.96,abs(n.z));
    float debris=smoothstep(.71,.912,dirt.b+.25*fine.g+.35*chip.b);
    float lip=(1.-max(abs(n.x),max(abs(n.y),abs(n.z))))*2.6;
    float wear=clamp(debris*.75+lip*.72*smoothstep(.52,.8,fine.r),0.,1.);
    float dust=clamp(.34*dirt.g+.19*(chip.r-.3)+.27*(fine.g-.5)+.18*max(n.y,0.),0.,.61);
    float lower=1.-smoothstep(.52,1.02,p.y+.185*(dirt.b-.48)+.091*(fine.g-.45));
    dust+=.47*lower*(1.-wheel)*(1.-step(2.5,part_id));
    vec3 paint=tint*(.82+.25*chip.r+.24*dirt.g);
    // Paint loss gathers around pressed seams and on side panels. Each
    // truck samples a different part of the oxide scan in its own frame.
    vec2 sheet=vec2(p.x-.57*p.z,p.y+.19*p.z)+vec2(.239,.46)*fleet_id;
    vec3 oxide=texture(texture_map,sheet*.472).rgb;
    vec3 stain=texture(pattern,sheet*vec2(.625,.316)).rgb;
    vec3 streak=texture(pattern,sheet*vec2(3.13,.157)).rgb;
    float scour=clamp(.67*stain.b+.29*fine.b+.33*streak.g+.18*lip+.21*lower+.23*oxide.r,0.,1.);
    float patina=smoothstep(.71,.84,scour);
    float bare=smoothstep(.77,.91,scour);
    vec3 iron=mix(vec3(.041,.017,.008),vec3(.221,.054,.016),smoothstep(.17,.72,chip.r+.23*streak.g));
    vec3 primer=vec3(.488,.345,.181)*(.69+.51*stain.r);
    float repair=door*step(.5,mod(fleet_id,2.))*.36;
    paint=mix(paint,tint.brg*vec3(.84,.85,.97),repair);
    paint=mix(paint,primer,patina*.75);
    paint=mix(paint,iron,bare*.92);
    paint*=.52+.42*oxide.r+.45*stain.g+.085*streak.g;
    float canvas=key(raw,vec3(.106,.134,.079));
    float strap=key(raw,vec3(.041,.030,.018));
    vec3 textile=mix(vec3(.066,.064,.036),vec3(.034,.058,.078),mod(fleet_id,2.));
    raw=mix(raw,textile*(.55+fine.r*.32+dirt.g*.51+.13*sin(p.x*457.)),canvas);
    raw*=1.-strap*.46;
    vec3 base=mix(raw,paint,enamel);
    // Continuous recessed trim, fleet stripe and a printed service label.
    float trimline=1.-smoothstep(.004,.008,abs(p.y-1.043));
    float band=1.-smoothstep(.023,.027,abs(p.y-.999));
    base=mix(base,paint*.34,side*enamel*(.83*band+.72*trimline));
    vec2 id=vec2((p.x-.783)/.28+.5,(.851-p.y)/.116+.5);
    vec4 mark=texture(plates,vec2(clamp(id.x,0.,1.),(clamp(id.y,0.,1.)+fleet_id)*.25));
    base=mix(base,mark.rgb,mark.a*inside(id)*door*side*enamel*.9);
    vec2 plate=vec2(-sign(p.x)*p.z/.448+.5,(.608-p.y)/.118+.5);
    vec4 reg=texture(plates,vec2(clamp(plate.x,0.,1.),(clamp(plate.y,0.,1.)+fleet_id)*.25));
    base=mix(base,reg.rgb,reg.a*inside(plate)*step(2.405,abs(p.x)));
    // Cab paint chips expose undercoat. Glass and rubber have separate responses.
    base=mix(base,mix(vec3(.079,.04,.018),vec3(.29,.23,.155),fine.r),wear*enamel);
    base*=.83+.21*dirt.r+.14*chip.g;
    base=mix(base,vec3(.181,.124,.073)*(.66+.54*fine.g),dust*.37*(1.-window)*(1.-.61*wheel));
    vec2 ring=p.xy;
    float radius=length(ring);
    float ridges=.78+.22*cos(radius*417.);
    float studs=step(.975,sin(atan(ring.y,ring.x+.000001)*58.))*smoothstep(.355,.384,radius);
    base=mix(base,(vec3(.014,.0135,.012)+dirt.b*vec3(.043,.032,.021))*(.66+.52*fine.r)*mix(1.,ridges+.32*studs,side),rubber);
    vec3 ref=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
    float grazing=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),4.);
    vec3 pane=mix(vec3(.014,.021,.026),vec3(.025,.046,.067),smoothstep(.14,.77,ref.y));
    vec3 cloud=textureLod(skyline,vec2(atan(ref.x,-ref.z+.000001)/TAU+.0123,clamp(.941-.60*asin(clamp(ref.y,0.,1.)),.01,.98)),3.).rgb;
    float grime=clamp(.12*chip.r+.15*dirt.g+.12*fine.r,0.,1.);
    base=mix(base,pane+vec3(.195,.135,.09)*grime*.26,window);
    float lamp_r=length(vec2(mod(abs(p.z)-.489,.173)-.086,p.y-.942));
    float rib=.53+.31*sin(434.*p.z)+.13*sin(273.*p.y);
    base=mix(base,mix(vec3(.026),vec3(.88,.81,.59)*(.31+.73*rib),(1.-smoothstep(.051,.076,lamp_r))),lamp);
    base*=mix(1.,.52+.48*smoothstep(.085,.29,radius),wheel);
    float metal=clamp(.67*trim+enamel*(.18+.45*wear)+.66*lamp+.25*wheel*(1.-rubber),0.,.91);
    float rough=mix(.66,.34+.10*fine.b,enamel);
    rough=mix(rough,.31,trim);rough+=dust*.23;
    rough=mix(rough,.83,max(rubber,canvas));rough=mix(rough,.162+.13*grime,window+lamp);
    base*=1.-.38*enamel*(1.-smoothstep(.654,.872,p.y));
    base*=1.-.28*enamel*(1.-smoothstep(0.,.066,abs(p.y-1.145)));
    vec3 charred=vec3(.014,.011,.010)*(.54+.78*dirt.b+.77*chip.g);
    // Pressed steel: shallow dents catch a moving highlight. Speckled chips
    // expose primer first, then rough iron near sills and seam returns.
    vec3 face_bend=vec3(.083*(chip.g-.5),.105*(stain.g-.47)+.029*(streak.r-.5),.073*(oxide.r-.35));
    face_bend+=vec3(.027*(fine.g-.54),.012*(dirt.b-.5),.029*(fine.b-.51));
    NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX*MODEL_MATRIX)*face_bend*enamel);
    float red_dust=smoothstep(.51,.85,stain.g+.31*dirt.r+.18*oxide.r);
    float chalk=smoothstep(.18,.32,n.y)*enamel*(.21+.35*red_dust);
    base=mix(base,base*vec3(.77,.84,.89)+vec3(.112,.092,.069),chalk);
    rough+=.16*chalk+.095*(red_dust-.5);
    float scorch=burned*clamp(.71+dirt.g*.48,.0,1.);
    ALBEDO=clamp(mix(base,charred,scorch),vec3(.004),vec3(.83));
    ROUGHNESS=clamp(mix(rough,.9,scorch),.12,.98);
    METALLIC=metal*(1.-scorch);
    CLEARCOAT=clamp(enamel*(1.-dust)*.34+.66*window+.57*lamp,.0,.9)*(1.-scorch);
    CLEARCOAT_ROUGHNESS=.19;
    SPECULAR=.43+.13*window;
    AO=mix(.97,.56,(1.-wheel)*lower*.84);
    EMISSION=window*(1.-scorch)*mix(vec3(.009,.017,.025),vec3(.081,.115,.132),grazing+.19*ref.y)+lamp*vec3(.065,.056,.044)*rib;
    EMISSION+=window*cloud*cloud*.64*(1.-grime)*(1.-burned);
}
