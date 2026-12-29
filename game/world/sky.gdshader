shader_type sky;
// Upper hemisphere encoded with sqrt(linear radiance / 5). The azimuth of
// the sun in the original capture is 0.701 turns. Use the same light below.
uniform sampler2D daylight : filter_linear_mipmap, repeat_enable;
uniform vec3 sun = vec3(-.887,.292,.358);
void sky() {
    vec3 ray=normalize(EYEDIR);
    vec3 key=normalize(sun);
    float alt=asin(clamp(ray.y,-1.,1.));
    float longitude=atan(ray.x,-ray.z+.000001)/TAU+.0123;
    float h=clamp(alt*(2./PI),0.,1.);
    // Dry air above the basin, with long rather than towering clouds. Use
    // the same encoded radiance and azimuth for lighting and visible sky.
    vec2 uv=vec2(longitude,clamp(.902-h*1.38,.003,.997));
    vec3 encoded=textureLod(daylight,uv,.38).rgb;
    vec3 cloud=5.*encoded*encoded;
    float a=max(0.,dot(ray,key));
    vec3 blue=mix(vec3(.59,.635,.647),vec3(.063,.189,.495),smoothstep(-.031,.286,h));
    blue=mix(blue,vec3(.021,.091,.285),smoothstep(.16,.69,h));
    float filaments=smoothstep(.33,.91,cloud.g)*smoothstep(.003,.137,h);
    vec3 colour=blue+min(cloud,vec3(1.61))*filaments*vec3(.29,.226,.168);
    colour+=vec3(.024,.028,.03)*smoothstep(.035,.24,h)*cloud.g;
    vec3 scatter=vec3(1.,.833,.631);
    colour+=scatter*(.21*pow(a,4.)+.74*pow(a,21.)+1.78*pow(a,130.)+4.0*pow(a,1300.));
    // The key light already supplies direct illumination. Keep the solar disc
    // out of the prefiltered environment so reflections do not double it.
    if (!AT_CUBEMAP_PASS) colour+=vec3(12.,9.,6.)*smoothstep(.999982,.999995,a);
    vec3 lower=mix(vec3(.14,.102,.071),vec3(.32,.249,.173),smoothstep(-.9,-.08,ray.y));
    COLOR=mix(lower,colour,smoothstep(-.105,.004,ray.y));
}
