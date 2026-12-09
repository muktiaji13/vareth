shader_type spatial;
// World-space grid for greybox levels: makes speed, scale and slopes readable.
// Cheap: one fragment pass, no textures, works in the Compatibility renderer.

uniform vec4 base_color : source_color = vec4(0.45, 0.6, 0.4, 1.0);
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 0.35);
uniform float cell_size = 2.0;
uniform float line_width = 0.025;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 uv;
	if (n.y >= n.x && n.y >= n.z) {
		uv = world_pos.xz;
	} else if (n.x >= n.z) {
		uv = world_pos.zy;
	} else {
		uv = world_pos.xy;
	}
	uv /= cell_size;
	vec2 fw = fwidth(uv);
	vec2 d = min(fract(uv), 1.0 - fract(uv));
	vec2 l = 1.0 - smoothstep(vec2(line_width), vec2(line_width) + fw * 1.5, d);
	float line = max(l.x, l.y);
	// Fade lines out when they get thinner than a pixel to avoid shimmer.
	line *= 1.0 - clamp(max(fw.x, fw.y) * 2.0 - 0.5, 0.0, 1.0);
	ALBEDO = mix(base_color.rgb, line_color.rgb, line * line_color.a);
	ROUGHNESS = 0.9;
}
