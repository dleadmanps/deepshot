shader_type canvas_item;
// Darkness, light and shadow over the whole picture (world, background and actors; the HUD is on a
// layer above). The light itself is worked out per world cell in a small light map
// (lightmap.gdshader); this pass runs at full screen resolution and only looks it up, so the cost of
// shadows doesn't grow with the window. Glowing cells shine at full brightness whatever the light.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D mask : filter_nearest, repeat_disable;
uniform sampler2D light_map : filter_nearest, repeat_disable;
uniform vec2 world_size;
uniform vec2 view_origin;     // world position of the screen's top-left corner
uniform vec2 view_span;       // world units across the screen
uniform vec2 lm_origin;
uniform vec2 lm_size;

void fragment() {
	vec3 base = texture(screen_tex, SCREEN_UV).rgb;
	vec2 wp = view_origin + SCREEN_UV * view_span;
	vec2 cell = floor(wp) + 0.5;
	float glow = texture(mask, cell / world_size).g;
	vec3 light = texture(light_map, (cell - lm_origin) / lm_size).rgb * 4.0;
	COLOR = vec4(base * light + base * glow * 1.1, 1.0);
}
