shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D pigment : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D pores : filter_linear_mipmap_anisotropic;
uniform sampler2D oils : filter_linear_mipmap_anisotropic;
void fragment(){
    vec3 melanin=texture(pigment,UV).rgb;
    vec3 grain=texture(pores,UV).rgb;
    vec2 micro=texture(pores, UV*5.23).rg-.5;
    float oil=texture(oils,UV).r;
    vec2 detail=(grain.rg-.5)+.41*micro;
    float variance=clamp(length(fwidth(detail))*.6,0.,.14);
    ALBEDO=melanin*vec3(.41,.315,.26)*COLOR.rgb;
    ROUGHNESS=clamp(.625-.22*oil+variance+.18*length(micro),.441,.76);
    SPECULAR=mix(.25,.349,oil);
    NORMAL_MAP=vec3(.5+detail,1.);
    NORMAL_MAP_DEPTH=.86;
    SSS_STRENGTH=.095;
    BACKLIGHT=vec3(.163,.036,.022);
}
