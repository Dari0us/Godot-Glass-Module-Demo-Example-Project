shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

group_uniforms general_parameters;
uniform float cell_size : hint_range(0.1, 2.0) = 0.425;
uniform float crack_width : hint_range(0.001, 0.2) = 0.001;

group_uniforms visual_composition;
uniform vec3 base_tint : source_color = vec3(0.475, 0.493, 0.5);
uniform float transparency : hint_range(0.0,1.0) = 0.475;
uniform float base_roughness : hint_range(0.0,1.0) = 0.0;
uniform sampler2D albedo_texture;

group_uniforms shard_tilt;
uniform float tilt_strength : hint_range(0.0, 1.5) = 0.35;    // max random tilt angle in radians

group_uniforms edge_sheen;
uniform float edge_sheen_amount : hint_range(0.0, 1.0) = 0.675;
uniform float edge_roughness : hint_range(0.0, 1.0) = 0.25;
uniform float edge_specular_boost : hint_range(0.0, 2.0) = 2.0;
uniform float edge_metallic : hint_range(0.0, 1.0) = 0.985;

group_uniforms edge_directional;
uniform float vertical_thickness_scale : hint_range(1.0, 3.0) = 3.0;
uniform float vertical_brightness : hint_range(1.0, 2.5) = 1.75;
uniform float horizontal_darkness : hint_range(0.1, 1.0) = 1.0;

// 3 pre‑defined random offsets – no sin/fract
const vec3 RAND_OFFSETS[3] = vec3[](
    vec3(0.13,0.79,0.27), vec3(0.46,0.33,0.88), vec3(0.91,0.15,0.62)
);

vec3 cell_offset(ivec3 cell) {
    uint h = uint(cell.x) * 73856093u ^ uint(cell.y) * 19349663u ^ uint(cell.z) * 83492791u;
    return RAND_OFFSETS[h % 3u];
}

void voronoi3d(vec3 p, float scale,
               out float d1, out float d2,
               out vec3 seed1, out vec3 seed2,
               out vec3 shard_cell) {
    const ivec3 offsets[27] = ivec3[](
        ivec3(-1,-1,-1), ivec3(-1,-1, 0), ivec3(-1,-1, 1),
        ivec3(-1, 0,-1), ivec3(-1, 0, 0), ivec3(-1, 0, 1),
        ivec3(-1, 1,-1), ivec3(-1, 1, 0), ivec3(-1, 1, 1),
        ivec3( 0,-1,-1), ivec3( 0,-1, 0), ivec3( 0,-1, 1),
        ivec3( 0, 0,-1), ivec3( 0, 0, 0), ivec3( 0, 0, 1),
        ivec3( 0, 1,-1), ivec3( 0, 1, 0), ivec3( 0, 1, 1),
        ivec3( 1,-1,-1), ivec3( 1,-1, 0), ivec3( 1,-1, 1),
        ivec3( 1, 0,-1), ivec3( 1, 0, 0), ivec3( 1, 0, 1),
        ivec3( 1, 1,-1), ivec3( 1, 1, 0), ivec3( 1, 1, 1)
    );

    vec3 i = floor(p / scale);
    float d1_sq = 1e20, d2_sq = 1e20;
    seed1 = vec3(0.0); seed2 = vec3(0.0);
    shard_cell = vec3(0.0);

    for (int idx = 0; idx < 27; idx++) {
        vec3 neighbour = i + vec3(offsets[idx]);
        vec3 point = (neighbour + cell_offset(ivec3(neighbour))) * scale;
        float d_sq = dot(p - point, p - point);
        if (d_sq < d1_sq) {
            d2_sq = d1_sq; seed2 = seed1;
            d1_sq = d_sq;   seed1 = point;
            shard_cell = neighbour;
        } else if (d_sq < d2_sq) {
            d2_sq = d_sq;   seed2 = point;
        }
    }
    d1 = sqrt(d1_sq);
    d2 = sqrt(d2_sq);
}

float surface_edge_dist(float d1, float d2, vec3 a, vec3 b, vec3 surface_normal, float L) {
    if (L < 1e-5) return 1e5;
    float D_plane = abs(d1*d1 - d2*d2) / (2.0 * L);
    vec3 bisector_normal = (b - a) / L;
    float sin_angle = length(cross(bisector_normal, surface_normal));
    return D_plane / max(sin_angle, 0.0001);
}

float get_cell_size() {
    return cell_size * 0.5;
}

float get_crack_width(float cam_dist) {
    float min_width = crack_width * 0.5;
    float max_width = crack_width * 3.0;
    float max_dist  = 30.0;
    float t = clamp(cam_dist / max_dist, 0.0, 1.0);
    return mix(min_width, max_width, t);
}

varying vec3 world_pos;
varying vec3 cam_pos;
varying float cam_dist;
varying vec3 center_cell;   // Voronoi cell that contains the object's origin

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    cam_pos = CAMERA_POSITION_WORLD;
    cam_dist = distance(world_pos, cam_pos);
	
    // Find the Voronoi cell that owns the particle's pivot point.
    // This becomes the shard's identity – only fragments inside this cell are kept.
    vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
    float d1, d2;
    vec3 s1, s2;
    vec3 cell_tmp;
    voronoi3d(center, get_cell_size(), d1, d2, s1, s2, cell_tmp);
    center_cell = cell_tmp;
	
	
    
    // 2. Get the object position in world space
    vec3 obj_pos = MODEL_MATRIX[3].xyz;
    
    // 3. Calculate the look direction (from object to camera) and normalize it
    vec3 look_dir = normalize(cam_pos - obj_pos);
    
    // 4. Define a temporary up vector (usually world up)
    vec3 up_dir = vec3(0.0, 1.0, 0.0);
    
    // Handle the edge case where look_dir is perfectly aligned with up_dir
    if (abs(dot(look_dir, up_dir)) > 0.999) {
        up_dir = vec3(0.0, 0.0, 1.0); // Fallback to forward/backward
    }
    
    // 5. Reconstruct the orthogonal basis vectors using cross products
    vec3 right = normalize(cross(up_dir, look_dir));
    vec3 up = cross(look_dir, right);
    
    // 6. Scale the basis vectors by the object's original local scale
    // This prevents the billboard from losing its scale when rotated
    right *= length(MODEL_MATRIX[0].xyz);
    up    *= length(MODEL_MATRIX[1].xyz);
    look_dir  *= length(MODEL_MATRIX[2].xyz);
    
    // 7. Construct the new world matrix with our custom rotation
    mat4 custom_model_matrix = mat4(
        vec4(right, 0.0),
        vec4(up, 0.0),
        vec4(look_dir, 0.0),
        vec4(obj_pos, 1.0)
    );
    
    // 8. Apply it to Godot's internal MODELVIEW matrices
    MODELVIEW_MATRIX = VIEW_MATRIX * custom_model_matrix;
    MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	
}



void fragment() {
	ALBEDO = vec3(1.0,0.25,0.25);
	
	if (cam_dist<1.0){
		discard;
	}
    vec3 base_albedo = base_tint;
    vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);

    // --- 1. Voronoi identity & edge distance (only once, no compression) ---
    float d1, d2;
    vec3 s1, s2, shard_cell;
    voronoi3d(world_pos, get_cell_size(), d1, d2, s1, s2, shard_cell);

    // Discard fragments that don't belong to this shard
    if (ivec3(shard_cell) != ivec3(center_cell)) {
        discard;
    }

    float L = sqrt(dot(s2 - s1, s2 - s1));
    float edge_sdist = surface_edge_dist(d1, d2, s1, s2, world_normal, L);
    if (edge_sdist < get_crack_width(cam_dist) * 0.5) {
        discard;    // thin crack gap at the cell boundary
    }

    // --- 2. Edge direction & sheen mask ---
    vec3 edge_dir_3d = normalize(s2 - s1);
    vec3 edge_tangent = normalize(edge_dir_3d - world_normal * dot(edge_dir_3d, world_normal));
    float verticalness = abs(edge_tangent.y);

    float thickness_factor = mix(1.0, vertical_thickness_scale, verticalness);
    float half_width = get_crack_width(cam_dist) * 0.5;
    float falloff_end = get_crack_width(cam_dist) * 2.0 * thickness_factor;
    float edge_mask = 1.0 - smoothstep(half_width, falloff_end, edge_sdist);

    // --- 3. Random per‑shard tilt (instead of impact‑based tilt) ---
    vec3 rand1 = cell_offset(ivec3(ivec3(shard_cell) + ivec3(17, 31, 47)));
    vec3 rand2 = cell_offset(ivec3(ivec3(shard_cell) + ivec3(53, 71, 89)));
    float angle = (rand1.x * 2.0 - 1.0) * tilt_strength;

    // Build a random rotation axis in the surface tangent plane
    vec3 up = abs(world_normal.y) < 0.999 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 tangent = normalize(cross(world_normal, up));
    vec3 bitangent = cross(world_normal, tangent);
    vec3 axis = tangent * (rand2.x * 2.0 - 1.0) + bitangent * (rand2.y * 2.0 - 1.0);
    axis = normalize(axis);

    vec3 tilted_normal = world_normal * cos(angle) + cross(axis, world_normal) * sin(angle);
    NORMAL = normalize(mat3(VIEW_MATRIX) * tilted_normal);

    // --- 4. Edge sheen colouring ---
    vec3 edge_color_vertical = vec3(0.98, 0.99, 1.0);
    vec3 edge_color_horizontal = vec3(0.15, 0.18, 0.2);
    vec3 directional_edge_color = mix(edge_color_horizontal, edge_color_vertical, verticalness);
    vec3 edge_sheen_color = mix(directional_edge_color, vec3(0.92, 0.97, 1.0), 0.3);
    float edge_brightness = mix(-horizontal_darkness * vertical_thickness_scale, vertical_brightness, verticalness);
    edge_sheen_color *= edge_brightness;

    ALBEDO = mix(base_albedo, edge_sheen_color,
                 edge_mask * edge_sheen_amount / transparency * 8.0);

    // --- 5. View‑dependent brightening ---
    vec3 view_dir = normalize(cam_pos - world_pos);
    float NdotV = abs(dot(world_normal, view_dir));
    ALBEDO *= vec3(smoothstep(0.0, 0.5, NdotV) + pow(NdotV, 8.0) * 0.5);

    // --- 6. PBR channels ---
    ROUGHNESS = mix(base_roughness, edge_roughness, edge_mask);
    SPECULAR = mix(0.5, edge_specular_boost, edge_mask);
    METALLIC = mix(1.0, edge_metallic, edge_mask);
    ALPHA = transparency;

    // --- 7. Clearcoat & texture ---
    CLEARCOAT = 1.0;
    CLEARCOAT_ROUGHNESS = 0.1;
    vec3 atex = texture(albedo_texture, UV).rgb;
    ALBEDO *= atex;
}