shader_type spatial;
render_mode unshaded, depth_draw_never;

// The shell stays at the banking radius. A rising band shows local transfer progress.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
varying vec3 sphere;

void vertex() {
	sphere = normalize(VERTEX);
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float equator = 1.0 - smoothstep(0.004, 0.012, abs(sphere.y));
	float ticks = smoothstep(0.45, 0.6, cos(atan(sphere.z, sphere.x) * 48.0));
	float markers = ticks * (1.0 - smoothstep(0.035, 0.045, abs(sphere.y)));
	float band = 1.0 - smoothstep(0.008, 0.035, abs(sphere.y - (2.0 * progress - 1.0)));
	float fade = smoothstep(1.0, 6.0, length(VERTEX));
	ALBEDO = vec3(0.20, 0.95, 0.79);
	ALPHA = fade * (0.025 + 0.62 * rim + 0.18 * equator + 0.34 * markers + 0.35 * band * step(0.001, progress));
}
