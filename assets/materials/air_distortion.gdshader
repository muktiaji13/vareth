shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float distortion_strength : hint_range(0.0, 0.08) = 0.022;
uniform float wave_speed = 9.0;
uniform float wave_frequency = 14.0;
uniform vec4 tint_color : source_color = vec4(0.65, 0.92, 1.0, 0.22);
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float fresnel = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.4);
	float t = TIME * wave_speed;
	float w1 = sin(UV.y * wave_frequency - t + UV.x * 6.28318);
	float w2 = cos(UV.x * wave_frequency * 0.7 + t * 1.3);
	vec2 offset = vec2(w1, w2) * distortion_strength * (0.35 + 0.65 * fresnel) * intensity;
	vec2 sample_uv = clamp(SCREEN_UV + offset, vec2(0.002), vec2(0.998));
	vec3 refracted = texture(screen_tex, sample_uv).rgb;
	vec3 mixed = mix(refracted, tint_color.rgb, tint_color.a * (0.35 + 0.65 * fresnel) * intensity);
	ALBEDO = mixed;
	ALPHA = clamp((0.25 + 0.75 * fresnel) * intensity, 0.0, 0.92);
}
