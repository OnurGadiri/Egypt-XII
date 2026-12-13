shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D pigment : source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D pores : filter_linear_mipmap_anisotropic;
void fragment(){
    vec3 melanin=texture(pigment,UV).rgb;
    vec3 grain=texture(pores,UV).rgb;
    vec3 fine=texture(pores,UV*5.2).rgb;
    vec3 stain=texture(pigment,UV*2.76).rgb;
    float tone=clamp(stain.r*.171+.861,.88,1.058);
    ALBEDO=melanin*vec3(.397,.30,.244)*COLOR.rgb*tone;
    ROUGHNESS=clamp(.536+.13*(grain.g-.5)+.144*(fine.g-.5),.36,.73);
    SPECULAR=.31;
    NORMAL_MAP=vec3(grain.rg+.33*(fine.rg-.5),1.);
    NORMAL_MAP_DEPTH=.62;
    SSS_STRENGTH=.064;
    BACKLIGHT=vec3(.194,.042,.021);
}
