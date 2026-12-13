shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform sampler2D threads : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dye : source_color;

void fragment() {
    vec3 flax = texture(threads, UV).rgb;
    vec3 uneven = texture(threads, UV*.37+vec2(.073,.28)).rgb;
    vec2 normal = texture(weave, UV).rg-.5;
    float yarn = dot(flax, vec3(.25,.60,.15));
    float wash = clamp(1. + 1.45*(yarn-.45) + .82*(uneven.r-.55), .56, 1.6);
    ALBEDO = dye * flax * wash;
    NORMAL_MAP = vec3(normal+.5, 1.);
    NORMAL_MAP_DEPTH = .74;
    ROUGHNESS = clamp(.96-.23*yarn,.68,.97);
    SPECULAR = .22;
    RIM = .19;
    RIM_TINT = .80;
}
