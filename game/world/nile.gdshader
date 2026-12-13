shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint : source_color = vec3(0.11,0.33,0.34);
varying vec3 p;
float hash(vec2 a){
    vec3 p3=fract(a.xyx*.1031);
    p3+=dot(p3,p3.yzx+33.33);
    return fract((p3.x+p3.y)*p3.z);
}
float wave(vec2 q){
    vec2 a=floor(q),b=fract(q);
    b=b*b*(3.-2.*b);
    return mix(mix(hash(a),hash(a+vec2(1.,0.)),b.x),mix(hash(a+vec2(0.,1.)),hash(a+1.),b.x),b.y);
}
void vertex(){
    p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    vec2 q=p.xz*vec2(1.2,6.4);
    float h=wave(q+TIME*vec2(.31,-1.5));
    float c=wave(q*2.78+TIME*vec2(-.71,1.)+h);
    float v=wave(q*6.82+TIME*vec2(.84,2.6)+h);
    vec3 delta=mat3(VIEW_MATRIX)*vec3(.056*(c-.5),0.,.26*(h-.5)+.16*(c-.5)+.07*(v-.5));
    NORMAL=normalize(NORMAL+delta);
    ALBEDO=tint*(.68+.42*c);
    METALLIC=.27;
    ROUGHNESS=.142+.087*c;
    SPECULAR=.65;
}
