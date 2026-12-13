shader_type spatial;
render_mode cull_disabled;
uniform vec3 stripe : source_color = vec3(.13,.28,.27);
uniform sampler2D relief : filter_linear_mipmap,repeat_enable;
void vertex(){
    float t=TIME*1.67+MODEL_MATRIX[3].z*.7+VERTEX.x*1.3;
    float u=UV.y;
    VERTEX.z+=u*(.18*sin(7.*UV.x+3.*u+t)+.065*sin(22.*UV.x+4.*u+t*1.7)+.027*cos(31.*UV.x+.1*t));
    VERTEX.x+=.09*u*sin(t*.7+u*4.);
    VERTEX.y+=.06*u*u*cos(t+UV.x*4.);
}
void fragment(){
    float x=abs(UV.x-.5);
    float y=1.-UV.y;
    float line=(1.-smoothstep(.002,.006,abs(y-.073)))+(1.-smoothstep(.004,.012,abs(y-.098)))+(1.-smoothstep(.003,.006,abs(x-.449)));
    vec3 col=mix(stripe,vec3(.795,.441,.172),clamp(line,.0,1.));
    float symbol=abs(length((UV-vec2(.5,.59))*vec2(1.,2.4))-.118);
    col=mix(col,vec3(.85,.66,.32),1.-smoothstep(.012,.016,symbol));
    vec3 thread=texture(relief,UV*vec2(1.4,3.6)).rgb;
    ALBEDO=col*(.8+.41*thread.r);
    NORMAL_MAP=thread;
    NORMAL_MAP_DEPTH=.44;
    BACKLIGHT=col*.42;
    ROUGHNESS=.83;
}
