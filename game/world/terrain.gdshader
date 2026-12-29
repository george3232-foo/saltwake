shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D talus:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D beds:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D gravel:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D grit:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D grit_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D sand:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D sand_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D masks:repeat_disable,filter_linear_mipmap;
uniform sampler2D drainage:repeat_disable,filter_linear_mipmap;
uniform sampler2D footing:repeat_disable,filter_linear_mipmap;
uniform sampler2D roots:repeat_disable,filter_linear_mipmap;
uniform sampler2D noise_map:repeat_enable,filter_linear_mipmap;
// Approximate the shadow of the elevated smoke on the flats. The two rays
// follow the directional light; these parameters share the pause clock.
uniform float breeze=0.;
uniform vec4 smoke0=vec4(0.);
uniform vec4 smoke1=vec4(0.);
// A short overexposure spills out along the road. Only the first few
// simulation ticks can reach white. The low-flash option sends zero.
uniform vec4 flash0=vec4(0.);
uniform vec4 flash1=vec4(0.);
float road_flash(vec4 src,vec2 here){
    if(src.w<=0.)return 0.;
    vec2 q=here-src.xy;
    float r=dot(q,q);
    return src.w*(10.8*exp(-.067*r)+1.65*exp(-.014*r));
}
float smoke_shadow(vec4 source,vec2 world,vec3 dust){
    if(source.w<=0.)return 0.;
    vec2 rel=world-source.xy;
    if(abs(rel.x)>89. || abs(rel.y)>47.)return 0.;
    float along=dot(rel,vec2(.928,-.372));
    float across=dot(rel,vec2(.372,.928));
    float end=min(59.,4.+source.z*13.5);
    float v=clamp(along/end,0.,1.);
    float radius=1.77+v*4.8+(dust.r-.49)*2.23;
    float head=smoothstep(-4.,3.,along)*(1.-smoothstep(.65*end,1.12*end,along));
    float plume=head*(1.-smoothstep(.13,1.14,abs(across)/radius));
    vec2 crown=vec2((along-3.2-source.z*12.4)*.56,across);
    float early=(1.-smoothstep(2.35,5.,source.z))*(1.-smoothstep(.33,1.,length(crown)/(2.1+12.*min(1.,source.z*2.))));
    return max(plume,early)*source.w*(.53+.41*dust.g);
}
varying vec3 pos;
varying vec3 slope;
void vertex(){pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;slope=NORMAL;}
void fragment(){
    vec3 n=normalize(slope);
    vec2 p=pos.xz+vec2(480.,360.);
    vec2 uv=p/vec2(960.,720.);
    float belt=smoothstep(.498,.62,max(abs(uv.x-.5),abs(uv.y-.5)));
    vec3 map=texture(masks,uv).rgb;
    vec4 soil=texture(drainage,(p+.25)/vec2(960.5,720.5));
    vec2 root_uv=(p-vec2(124.,520.))/vec2(320.,160.);
    vec2 foot_uv=p/vec2(960.,432.);
    vec2 rx=dFdx(root_uv),ry=dFdy(root_uv),fx=dFdx(foot_uv),fy=dFdy(foot_uv);
    float contact=0.;
    if(abs(root_uv.x-.5)<.54 && abs(root_uv.y-.5)<.54)contact=textureGrad(roots,root_uv,rx,ry).r;
    if(abs(foot_uv.x-.5)<.54 && abs(foot_uv.y-.5)<.54)contact=max(contact,textureGrad(footing,foot_uv,fx,fy).r);
    vec3 dune=texture(noise_map,p*.0068).rgb;
    vec3 strata=texture(noise_map,p*.027+vec2(.071,.293)).rgb;
    vec3 fleck=texture(noise_map,p*.158).rgb;
    float sandbar=map.b*(1.-belt);
    float wash=mix(soil.g,.36,belt);
    float rain=clamp(1.16*wash+.45*(strata.g-.53)+.28*(fleck.b-.4),0.,1.);
    float scarp=smoothstep(.042,.5,1.-n.y);
    float wind=clamp(.66*dune.g+.54*strata.b+.31*fleck.g-.19,.0,1.);
    vec2 coord=p+pos.y*vec2(.162,.475)+.088*strata.rg;
    vec2 a=coord/2.69;
    vec2 b=vec2(coord.x*.791+coord.y*.612,coord.y*.791-coord.x*.612)/3.86;
    vec2 c=coord*.49;
    vec3 stones=texture(grit,b).rgb;
    vec3 pebbles=texture(gravel,a).rgb;

    float trail=(1.-smoothstep(.61,2.65,soil.a*6.+(fleck.r-.56)*1.07))*(1.-belt);
    float road=(1.-smoothstep(2.87,4.65,soil.b*6.+fleck.g*.7))*(1.-belt);
    float loose=smoothstep(.27,.85,.45*map.g+.29*strata.r+.21*fleck.g+.3*wind+.075*trail-.21*rain);
    float salt=clamp(sandbar*(.74+.32*strata.r)+.52*(1.-smoothstep(2.,35.,pos.y))*smoothstep(.19,.83,wind),0.,1.)*(1.-road);
    // On high ground the sand weights are exactly zero. Derivatives stay
    // outside divergent flow so anisotropic filtering is unchanged.
    vec2 cx=dFdx(c),cy=dFdy(c);
    vec3 fines=vec3(0.);
    vec2 sand_dir=vec2(0.);
    if(salt>0. || trail>0.){
        fines=textureGrad(sand,c,cx,cy).rgb;
        if(salt>0.)sand_dir=textureGrad(sand_n,c,cx,cy).rg*2.-1.;
    }
    vec3 aggregate=mix(stones*vec3(1.03,1.14,1.27),pebbles*vec3(1.04,1.25,1.39),loose);
    vec3 land=mix(aggregate,fines*vec3(2.85,2.83,2.72),salt);
    land*=mix(vec3(.60,.59,.56),vec3(1.24,1.20,1.12),.68*wind+.32*map.g);
    land*=1.-.32*rain-.18*contact;
    land=mix(land,vec3(.62,.577,.48)*(.65+.61*fleck.g),sandbar*smoothstep(.45,.83,strata.g+.4*dune.g)*.77);
    // Different minerals exposed on the folded basin wall, in world metres.
    vec2 strata_uv=vec2(p.x+.64*p.y,pos.y+.035*p.x+.012*p.y+.98*dune.r);
    vec2 cut_uv=strata_uv*vec2(.012,.084);
    vec2 wall_uv=strata_uv*vec2(.035,.062);
    vec2 belt_uv=vec2(strata_uv.x*.014,(pos.y+strata.r*9.+dune.b*34.+.04*p.x-.18*p.y)*.016);
    vec2 wx=dFdx(wall_uv),wy=dFdy(wall_uv);
    vec2 gx=dFdx(cut_uv),gy=dFdy(cut_uv);
    vec2 mx=dFdx(belt_uv),my=dFdy(belt_uv);
    vec2 fans=(p+pos.y*vec2(.57,-.31)+strata.rb*1.18)*.017;
    vec2 tx=dFdx(fans),ty=dFdy(fans);
    float foothills=smoothstep(24.,145.,length(CAMERA_POSITION_WORLD-pos))*(1.-road)*(1.-sandbar);
    float cuts=foothills*clamp(.15+2.7*(1.-n.y)+.60*(1.-wind),0.,1.);
    float chips=0.;
    if(cuts>0. || belt>0.){
        vec3 shelf=textureGrad(talus,fans,tx,ty).rgb;
        chips=dot(shelf,vec3(.33,.58,.09));
        land*=mix(1.,clamp(.41+chips*5.4,.46,1.69),cuts);
    }
    if(scarp>0. || belt>0.){
        vec3 grain=textureGrad(noise_map,cut_uv,gx,gy).rgb;
        vec3 wall=vec3(0.);
        if(scarp>0. && belt<1.)wall=textureGrad(beds,wall_uv,wx,wy).rgb;
        float seam=smoothstep(.18,.79,.58*grain.r+.54*grain.g);
        vec3 mountain=vec3(0.);
        if(belt>0.)mountain=textureGrad(beds,belt_uv,mx,my).rgb;
        vec3 sandstone=wall*mix(vec3(.51,.65,.76),vec3(1.28,1.55,1.87),seam)*(.77+.32*strata.b);
        land=mix(land,sandstone,scarp);
        // Mottled, cooler shaded folds and sunlit mineral fans in the outer belt.
        vec3 far_rock=mix(mountain,vec3(dot(mountain,vec3(.38,.50,.12))),.43)*mix(vec3(.30,.39,.51),vec3(.61,.68,.79),seam);
        far_rock*=(.56+.64*dune.b+.36*strata.g)*clamp(.61+chips*3.76,.66,1.44);
        land=mix(land,far_rock,belt);
    }
    // Wheel tracks follow the same polyline as the trucks. A little drift
    // and interrupted foreground grooves break up the compressed bands.
    float off=soil.b*6.+(strata.r-.53)*.46+(fleck.g-.48)*.101;
    float rut=1.-smoothstep(.096,.326,abs(off-.844));
    float edge=smoothstep(2.24,3.48,off);
    vec3 lane=mix(stones,pebbles,.37)*vec3(.69,.76,.86)*(.75+.40*fleck.g);
    lane*=1.-rut*(.16+.19*fleck.r)+edge*.15;
    lane*=.97+.14*cos(off*32.)*rut*(.41+.4*strata.b);
    land=mix(land,lane,road);
    land=mix(land,mix(pebbles,fines*1.91,.19)*vec3(1.08,1.23,1.45)*(.76+.35*fleck.g),.43*trail);
    // Wind streaks and asymmetric ripple fronts in the lee of the road.
    // Sample width is in cycles per fragment, so ripples appear in the long
    // lens and give way to a stable average on the same distant sand in play.
    float distance_m=length(CAMERA_POSITION_WORLD-pos);
    float flats=(1.-smoothstep(5.,24.,pos.y))*(1.-scarp)*(1.-belt);
    float drift=flats*smoothstep(4.,9.,soil.b*6.+4.*strata.g)*(1.-.71*sandbar);
    vec2 flow=vec2(.747,.665);
    float u=dot(p,flow)+.57*strata.g+.105*fleck.b+sin(p.y*.49+p.x*.23)*.58;
    float swell=u*.112+.082*dune.r+.091*sin(.94*p.y-.32*p.x);
    float ridge=sin(swell*TAU);
    float lee=smoothstep(.498,.822,wind+.088*strata.b+.143*ridge)*drift;
    lee*=smoothstep(4.31,5.96,soil.b*6.);
    float phase=u*3.95+.6*ridge+.47*strata.r;
    float weight=(1.-smoothstep(.17,.48,fwidth(phase)))*lee;
    float wave=cos(phase*TAU);
    float lip=smoothstep(.28,.95,wave);
    float ripple=(wave-.58*lip)*weight;
    float facet=(cos(swell*TAU)+.44*cos(swell*TAU*2.+.82))*lee;
    land=mix(land,vec3(.365,.281,.202)*(.829+.23*fleck.r+.21*strata.b),.21*lee);
    land*=1.+.073*facet+.173*ripple;
    // Broken, cooler highlights on the player trail. Keep pebbles at their
    // scanned scale. Deep gravel pockets have a second, larger aggregate.
    float local_rock=(1.-smoothstep(22.,84.,distance_m))*(1.-road);
    vec2 bed_uv=vec2(b.y,-b.x)*.53+vec2(.173,.251);
    vec2 bx=dFdx(bed_uv),by=dFdy(bed_uv);
    if(local_rock>0.){
        vec3 bed=textureGrad(grit,bed_uv,bx,by).rgb;
        float silt=dot(bed,vec3(.31,.59,.10));
        float breaks=local_rock*(.33+.67*smoothstep(.33,.724,wind-.16*strata.r+.17*fleck.b));
        land*=mix(1.,clamp(.19+3.82*silt,.36,1.74),breaks);
    }
    land*=mix(vec3(1.,.979,1.015),vec3(.975,1.105,1.35),local_rock);
    land=mix(land,vec3(dot(land,vec3(.33,.58,.09))),.11*(1.-road));
    float occlusion=mix(clamp(.23+soil.r*.90,.39,1.),.92,belt);
    land*=occlusion*(1.-.34*contact);
    // Large-scale penumbra over the basin, stable as the camera moves.
    float shade=smoothstep(.35,.80,.71*dune.g+.43*dune.r+.105*strata.b);
    land*=mix(vec3(.635,.704,.82),vec3(1.09,1.05,.997),shade);
    float horizon=belt*smoothstep(460.,1390.,length(pos-CAMERA_POSITION_WORLD));
    // Dust accumulates on the km-long rays beyond the traffic. The lower
    // elevations disappear first, leaving stratified peaks in silhouette.
    float air=horizon*(1.-.31*smoothstep(55.,230.,pos.y))+.175*smoothstep(405.,780.,distance_m);
    air=min(1.,air);
    land*=mix(vec3(1.),vec3(.315,.37,.412),air);
    EMISSION=vec3(.363,.398,.451)*air;
    // Project the two moving sand layers onto actual terrain, so the edge of
    // a gully, a tire rut or a ridge never acquires a floating horizontal card.
    vec2 wind_uv=mat2(vec2(.941,.339),vec2(-.339,.941))*p;
    vec2 ux=dFdx(wind_uv),uy=dFdy(wind_uv);
    vec3 roll=texture(noise_map,(wind_uv-vec2(2.71,-.071)*breeze)*vec2(.012,.039)).rgb;
    float drift_cover=0.;
    if(distance_m<148.){
        vec2 scale=vec2(.023,.206);
        vec3 sweep=textureGrad(noise_map,(wind_uv-vec2(4.86,.039)*breeze)*scale,ux*scale,uy*scale).rgb;
        float gust=smoothstep(.54,.802,.65*roll.g+.48*roll.r+.072*sin(.82*breeze+.3*wind_uv.y));
        float grains=smoothstep(.44,.799,.36*sweep.r+.46*sweep.g+.26*sweep.b);
        drift_cover=grains*gust*(1.-smoothstep(45.,148.,distance_m))*(1.-.64*contact)*(1.-scarp);
    }
    float low_air=(1.-smoothstep(1.,64.,pos.y))*smoothstep(93.,541.,distance_m);
    float veil=low_air*(.22+.91*smoothstep(.37,.74,roll.r*.38+dune.g*.62));
    float sand_haze=clamp(.162*drift_cover+.177*veil+.083*horizon,0.,.33);
    land*=1.-sand_haze;
    EMISSION+=vec3(.93,.684,.424)*sand_haze;
    EMISSION+=vec3(1.,.828,.61)*max(road_flash(flash0,pos.xz),road_flash(flash1,pos.xz));
    float cast=max(smoke_shadow(smoke0,pos.xz,fleck),smoke_shadow(smoke1,pos.xz,fleck));
    land*=1.-cast*vec3(.73,.67,.58);
    ALBEDO=clamp(land,vec3(.009),vec3(.81));
    vec2 n1=texture(grit_n,b).rg*2.-1.;
    n1=vec2(n1.x*.791+n1.y*.612,-n1.x*.612+n1.y*.791);
    vec2 nm=mix(mix(n1,texture(gravel_n,a).rg*2.-1.,loose),sand_dir,salt);
    nm+=vec2(1.,-1.)*flow*(.303*ripple+.129*facet);
    vec3 detail=vec3(nm.x,.0,-nm.y);
    vec3 local=normalize(n+(detail-n*dot(n,detail))*(1.36-.11*trail-.48*road)*(1.-.68*scarp));
    NORMAL=normalize(mat3(VIEW_MATRIX)*local);
    AO=clamp(occlusion*(1.-.39*contact),.12,1.);
    ROUGHNESS=clamp(.78+.18*fleck.r+.056*rain-.11*road*rut,.6,.99);
    SPECULAR=.245;
}
