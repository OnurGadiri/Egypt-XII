shader_type spatial;
uniform sampler2D iris : source_color,filter_linear_mipmap;
void fragment(){
    vec2 center=UV.x<.5 ? vec2(.292,.708) : vec2(.705,.297);
    // Subtle eye movements during the portrait idle.
    float glance=smoothstep(.79,.97,sin(TIME*1.27+.56*sin(TIME*1.93)));
    vec2 shift=vec2(.012*glance-.004*sin(TIME*1.99),.006*glance);
    vec2 delta=UV-center-shift;
    float radius=length(delta);
    vec2 cornea=delta*(1.+.12*(1.-smoothstep(.055,.122,radius)));
    vec3 base=texture(iris,center+cornea).rgb;
    float ring=1.-smoothstep(.112,.126,length(delta));
    float brown=dot(base,vec3(.63,.30,.07));
    vec3 pigment=vec3(.985,.473,.15)*brown;
    pigment*=1.-.53*smoothstep(.088,.112,radius);
    vec3 sclera=base*vec3(.62,.57,.51);
    ALBEDO=mix(sclera,pigment,ring)*(.78+.22*smoothstep(-.07,.063,delta.y));
    float glint=1.-smoothstep(.005,.021,length(delta-vec2(-.035,-.031)));
    EMISSION=vec3(1.,.89,.72)*glint*.46+pigment*ring*vec3(.19,.14,.09);
    SPECULAR=.49;
    ROUGHNESS=mix(.295,.142,ring);
}
