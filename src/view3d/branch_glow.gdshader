shader_type spatial;
// Branch colour "glowing from inside" the carved piece: fresnel rim + soft pulse.
// Used as material_overlay on piece meshes.
render_mode blend_add, unshaded, cull_back, depth_draw_never;

uniform vec4 glow_color : source_color = vec4(1.0, 0.85, 0.4, 1.0);
uniform float strength : hint_range(0.0, 3.0) = 0.8;
uniform float rim_power : hint_range(0.5, 8.0) = 2.5;
uniform float pulse_speed = 1.6;
uniform float flash : hint_range(0.0, 4.0) = 0.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float pulse = 0.75 + 0.25 * sin(TIME * pulse_speed);
	ALBEDO = glow_color.rgb * (rim * strength * pulse + flash * 0.35);
	ALPHA = 1.0;
}
