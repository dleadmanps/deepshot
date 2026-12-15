shader_type canvas_item;
// The light map: one texel per world cell in view (plus a border). For every cell, march toward each
// light in range through the world's light mask (R = how much a cell blocks light), so surfaces facing
// a light are lit and everything behind them is in shadow. Output is light / 4, so bright spots where
// several lights overlap still fit in an 8-bit texture. lighting.gdshader applies it to the picture.

uniform sampler2D mask : filter_nearest, repeat_disable;
uniform vec2 world_size;
uniform vec2 lm_origin;       // world cell of texel (0, 0)
uniform vec2 lm_size;         // texels across and down
uniform int light_count = 0;
uniform vec4 lights[64];      // xy position, z radius, w strength
uniform vec4 light_colors[64];
uniform vec3 ambient = vec3(0.075, 0.072, 0.1);
uniform float surface_y = 34.0;   // above this the open sky lights everything

float block(vec2 p) {
	return texture(mask, p / world_size).r;
}

void fragment() {
	vec2 cell = lm_origin + floor(UV * lm_size) + 0.5;
	vec3 light = ambient + vec3(0.55, 0.6, 0.7) * clamp(1.0 - (cell.y - surface_y) / 50.0, 0.0, 1.0);
	for (int i = 0; i < light_count; i++) {
		vec2 d = lights[i].xy - cell;
		float dist = length(d);
		float r = lights[i].z;
		if (dist > r) {
			continue;
		}
		float att = 1.0 - dist / r;
		att *= att;
		float trans = 1.0;
		int steps = int(dist / 1.5);
		if (steps > 0) {
			vec2 stepv = d / float(steps);
			vec2 p = cell + stepv;
			for (int s = 1; s < steps; s++) {
				trans *= 1.0 - block(p) * 0.9;
				if (trans < 0.03) {
					break;
				}
				p += stepv;
			}
		}
		light += light_colors[i].rgb * lights[i].w * att * trans;
	}
	COLOR = vec4(light * 0.25, 1.0);
}
