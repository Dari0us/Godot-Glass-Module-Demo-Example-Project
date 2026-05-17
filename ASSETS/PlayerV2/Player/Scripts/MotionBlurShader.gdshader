shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled, world_vertex_coords;

uniform sampler2D depth_texture : hint_depth_texture;
uniform sampler2D screen_texture : hint_screen_texture;

uniform int iteration_count : hint_range(2, 50) = 16;
uniform float intensity = 0.25;

// Blur control in world-space meters
uniform float blur_start : hint_range(0.0, 100.0) = 5.0;   // No blur closer than this
uniform float blur_end   : hint_range(0.0, 1000.0) = 50.0; // Full blur beyond this

uniform vec2 screen_motion = vec2(0.01, 0.0); // Direction + base scale

void vertex() {
	vec2 ndc;
	if      (VERTEX_ID == 0) ndc = vec2(-1.0, -1.0);
	else if (VERTEX_ID == 1) ndc = vec2( 1.0, -1.0);
	else if (VERTEX_ID == 2) ndc = vec2(-1.0,  1.0);
	else                     ndc = vec2( 1.0,  1.0);

	vec4 clip_pos = vec4(ndc, 0.94, 1.0); // Use 0.999 to avoid precision issues at far plane
	vec4 view_pos = INV_PROJECTION_MATRIX * clip_pos;
	view_pos /= view_pos.w;
	VERTEX = (INV_VIEW_MATRIX * view_pos).xyz;
}

void fragment() {
	float motion_vector = length(screen_motion);
	bool motion = (motion_vector>0.1);
	
	if (motion){
	
	float depth_raw = texture(depth_texture, SCREEN_UV).r;
	if (depth_raw >= 1.0) {
		ALBEDO = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
	}

	// ✅ Reconstruct linear view-space depth (in meters)
	vec4 clip = vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
	vec4 view = INV_PROJECTION_MATRIX * clip;
	view /= view.w;
	float linear_depth = -view.z; // positive distance from camera

	// ✅ Compute blur amount based on distance range
	float blur_factor = smoothstep(blur_start, blur_end, linear_depth);
	float effective_intensity = intensity * blur_factor;

	// Sample
	vec3 col = vec3(0.0);
	float weight = 0.0;
	for (int i = 0; i < iteration_count; i++) {
		float t = float(i) / float(max(iteration_count - 1, 1)) - 0.5; // [-0.5, 0.5]
		vec2 offset = screen_motion * t * effective_intensity;
		col += textureLod(screen_texture, SCREEN_UV + offset, 0.0).rgb;
		weight += 1.0;
	}

	ALBEDO = col / weight;
	}else{
		discard;
	}
	
}