shader_type spatial;
// Floor under the character, styled by the UI theme (see ThemeManager).
// pattern 0: neon grid with rings. pattern 1: flagstones with a carved ring.
// Invisible when the camera is below it.

uniform int pattern = 0;
uniform vec3 base_color : source_color = vec3(0.2);
uniform vec3 line_color : source_color = vec3(0.5);
uniform vec3 edge_color : source_color = vec3(0.1);
uniform float line_glow = 0.0;
uniform float fade_start = 2.0;
uniform float fade_end = 5.5;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 1 on the line, 0 away from it; width in pixels.
float aa_line(float d, float width) {
	return 1.0 - smoothstep(0.0, width * fwidth(d) + 1e-5, abs(d));
}

float grid(vec2 p, float cell, float width) {
	vec2 q = p / cell;
	vec2 g = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(1e-5));
	return 1.0 - min(min(g.x, g.y) / width, 1.0);
}

void fragment() {
	// See-through from underneath: when the camera drops below the top face,
	// drop the whole floor so it never blocks the view of the character.
	float top_y = (MODEL_MATRIX * vec4(0.0, 0.01, 0.0, 1.0)).y;
	if (CAMERA_POSITION_WORLD.y < top_y) {
		discard;
	}
	vec2 p = world_pos.xz;
	float r = length(p);
	vec3 col = base_color;
	float line = 0.0;
	float rough = 0.6;

	if (pattern == 0) {
		line = grid(p, 0.5, 1.0) * 0.55;
		line = max(line, grid(p, 0.1, 0.8) * 0.12);
		line = max(line, aa_line(r - 0.75, 1.5));
		line = max(line, aa_line(r - 1.15, 1.0) * 0.6);
		line = max(line, aa_line(r - 2.2, 1.0) * 0.45);
		// Tick marks around the inner ring.
		float ang = atan(p.y, p.x);
		float ticks = step(0.8, fract(ang * 72.0 / 6.28318)) * step(0.82, r) * step(r, 0.95);
		line = max(line, ticks * 0.5);
		col = mix(col, line_color, line * 0.6);
		rough = 0.35;
	} else {
		// Flagstones: rows of offset slabs with dark mortar.
		vec2 q = p / vec2(0.55, 0.4);
		float row = floor(q.y);
		q.x += hash(vec2(row, 3.0)) ;
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float edge = min(min(f.x, 1.0 - f.x) * 0.55, min(f.y, 1.0 - f.y) * 0.4);
		float mortar = 1.0 - smoothstep(0.0, 0.012 + fwidth(edge) * 1.5, edge);
		float shade = 0.75 + 0.45 * hash(cell);
		float grain = 0.9 + 0.2 * hash(floor(p * 40.0));
		col = base_color * shade * grain;
		// A carved ring around the feet.
		float ring = max(aa_line(r - 0.95, 2.0), aa_line(r - 1.05, 1.2));
		line = max(mortar, ring * 0.8);
		col = mix(col, line_color, line);
		// Warm firelight pooling near the character.
		col *= 1.0 + 0.35 * (1.0 - smoothstep(0.0, 1.8, r)) * vec3(1.0, 0.7, 0.45);
		rough = 0.85;
	}

	float fade = smoothstep(fade_start, fade_end, r);
	ALBEDO = mix(col, edge_color, fade);
	EMISSION = line_color * line * line_glow * (1.0 - fade);
	ROUGHNESS = rough;
}
