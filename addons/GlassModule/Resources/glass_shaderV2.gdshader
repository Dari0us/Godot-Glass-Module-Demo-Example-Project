shader_type spatial;
render_mode blend_mix,depth_draw_opaque, cull_disabled, shadows_disabled;

group_uniforms general_parameters;
uniform float cell_size : hint_range(0.1, 2.0) = 0.425;
uniform float crack_width : hint_range(0.001, 0.2) = 0.001;

group_uniforms visual_composition;
uniform vec3 base_tint : source_color = vec3(0.475, 0.493, 0.5);
uniform float transparency : hint_range(0.0,1.0) = 0.475;
uniform float base_roughness : hint_range(0.0,1.0) = 0.0;
uniform sampler2D albedo_texture;

group_uniforms impacts;
// *** NOW vec4: xyz = position, w = radius multiplier (0→1) ***
uniform vec4 impact_points[64];
uniform int impact_count : hint_range(0, 64) = 0;
uniform float impact_radius : hint_range(0.0, 5.0) = 0.675;

group_uniforms light_displacement;
uniform float shatter_tilt_multiplier = -0.25;
uniform float point_pull_multiplier = 0.05;
uniform float point_pull_power = 1.125;

group_uniforms point_compression;
uniform float compression_strength : hint_range(0.0, 2.5) = 1.375;
uniform float compression_radius : hint_range(0.1, 5.0) = 1.05;

group_uniforms edge_sheen;
uniform float edge_sheen_amount : hint_range(0.0, 1.0) = 0.675;
uniform float edge_roughness : hint_range(0.0, 1.0) = 0.25;
uniform float edge_specular_boost : hint_range(0.0, 2.0) = 2.0;
uniform float edge_metallic : hint_range(0.0, 1.0) = 0.985;

group_uniforms edge_directional;
uniform float vertical_thickness_scale : hint_range(1.0, 3.0) = 3.0;
uniform float vertical_brightness : hint_range(1.0, 2.5) = 1.75;
uniform float horizontal_darkness : hint_range(0.1, 1.0) = 1.0;

// 3 pre‑defined random offsets – zero sin/fract
const vec3 RAND_OFFSETS[3] = vec3[](
    vec3(0.13,0.79,0.27), vec3(0.46,0.33,0.88), vec3(0.91,0.15,0.62)
);

vec3 cell_offset(ivec3 cell) {
    uint h = uint(cell.x) * 73856093u ^ uint(cell.y) * 19349663u ^ uint(cell.z) * 83492791u;
    return RAND_OFFSETS[h % 3u];
}

// Voronoi using squared distances – only two square roots at the end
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

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    cam_pos = CAMERA_POSITION_WORLD;
    cam_dist = distance(world_pos, cam_pos);
}

void fragment() {
    vec3 base_albedo = base_tint;
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
    if (impact_count == 0) {
        ALBEDO = base_albedo;
        ROUGHNESS = base_roughness;
        SPECULAR = 0.5;
        METALLIC = 1.0;
        ALPHA = transparency;
    } else {
        

        // Base influence radius multiplier (same as before)
        float base_ir = impact_radius * 5.0;

        float min_dist_sq = 1e20;
        vec3  nearest_impact = vec3(0.0);
        float nearest_w = 0.0;
        vec3  pull = vec3(0.0);

        // ----- Single loop: nearest + pull (only impacts with w > 0) -----
        for (int i = 0; i < impact_count; i++) {
            vec4 imp = impact_points[i];
            float w = imp.w;
            if (w <= 0.0) continue;  // ignore inactive/growing-from-zero impacts

            vec3 pos = imp.xyz;
            vec3 d_w = world_pos - pos;
            float dist_sq = dot(d_w, d_w);

            // Nearest for compression/tilt
            if (dist_sq < min_dist_sq) {
                min_dist_sq = dist_sq;
                nearest_impact = pos;
                nearest_w = w;
            }

            // Pull contribution – scaled by w (both radius and strength)
            float ir_eff = base_ir * w;
            if (dist_sq < ir_eff * ir_eff) {
                float dist_world = sqrt(dist_sq);
                float w_pull = 1.0 - smoothstep(0.0, ir_eff, dist_world);
                vec3 dir = (pos - world_pos) / dist_world;
                pull += dir * w_pull;
            }
        }

        float min_dist = sqrt(min_dist_sq);
        float ir_eff_tilt = base_ir * nearest_w; // effective radius for tilt & compression

        // ----- Compression (uses nearest impact with w>0) -----
        float compress_rad = compression_radius * clamp(impact_radius * nearest_w, 0.0, 2.0);
		float cprs = compression_strength;
		if (cell_size<0.5){
			cprs = 0.885;
		}
        float t = clamp(1.0 - pow(min_dist, 0.75) / compress_rad, 0.0, 1.0) * -cprs;
        vec3 compressed_pos = mix(world_pos, nearest_impact, t);

        // ----- Voronoi -----
        float d1, d2;
        vec3 s1, s2, cell;
        voronoi3d(compressed_pos, get_cell_size(), d1, d2, s1, s2, cell);
        vec3 seed_pos = (cell + cell_offset(ivec3(cell))) * get_cell_size();

        // ----- Seed discard – per‑impact radius (scaled by w) -----
        for (int i = 0; i < impact_count; i++) {
            vec4 imp = impact_points[i];
            if (imp.w <= 0.0) continue;
            vec3 d_seed = seed_pos - imp.xyz;
            float rad = impact_radius * imp.w;
            if (dot(d_seed, d_seed) < rad * rad) {
                discard;
            }
        }

        // ----- Edge distance & crack discard (unchanged) -----
        float L = sqrt(dot(s2 - s1, s2 - s1));
        float edge_sdist = surface_edge_dist(d1, d2, s1, s2, world_normal, L);
        if (edge_sdist < get_crack_width(cam_dist) * 0.5) discard;

        // ----- Edge direction -----
        vec3 edge_dir_3d = normalize(s2 - s1);
        vec3 edge_tangent = normalize(edge_dir_3d - world_normal * dot(edge_dir_3d, world_normal));
        float verticalness = abs(edge_tangent.y);

        // ----- Shard tilt rotation (uses nearest_w) -----
        vec3 rand_seed1 = cell_offset(ivec3(cell + 10.0));
        vec3 rand_seed2 = cell_offset(ivec3(cell + 20.0));
        float raw_factor = 1.0 - clamp(min_dist / ir_eff_tilt, 0.0, 1.0);
        float tilt_factor = pow(raw_factor, 4.0);
        const float tilt_angle_min = 0.075;
        const float tilt_angle_max = 1.125;
        float current_angle = mix(tilt_angle_min, tilt_angle_max, tilt_factor) * shatter_tilt_multiplier;
        float angle = (rand_seed1.x * 2.0 - 1.0) * current_angle;

        vec3 up = abs(world_normal.y) < 0.999 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
        vec3 tangent = normalize(cross(world_normal, up));
        vec3 bitangent = cross(world_normal, tangent);
        vec3 axis = tangent * (rand_seed2.x * 2.0 - 1.0) + bitangent * (rand_seed2.y * 2.0 - 1.0);
        axis = normalize(axis);
        vec3 rot_normal = world_normal * cos(angle) + cross(axis, world_normal) * sin(angle);

        const float pull_strength = 0.3375;
        vec3 warped_normal = normalize(rot_normal + pull * pull_strength * point_pull_multiplier / clamp(impact_radius, 0.001, 25.0));
        NORMAL = normalize(mat3(VIEW_MATRIX) * warped_normal);

        // ----- Edge sheen with directional variation (unchanged) -----
        float thickness_factor = mix(1.0, vertical_thickness_scale, verticalness);
        float half_width = get_crack_width(cam_dist) * 0.5;
        float falloff_end = get_crack_width(cam_dist) * 2.0 * thickness_factor;
        float edge_mask = 1.0 - smoothstep(half_width, falloff_end, edge_sdist);

        vec3 edge_color_vertical = vec3(0.98, 0.99, 1.0);
        vec3 edge_color_horizontal = vec3(0.15, 0.18, 0.2);
        vec3 directional_edge_color = mix(edge_color_horizontal, edge_color_vertical, verticalness);
        vec3 edge_sheen_color = mix(directional_edge_color, vec3(0.92, 0.97, 1.0), 0.3);
        float edge_brightness = mix(-horizontal_darkness * vertical_thickness_scale, vertical_brightness, verticalness);
        edge_sheen_color *= edge_brightness;

        ALBEDO = mix(base_albedo, edge_sheen_color, edge_mask * edge_sheen_amount / transparency * shatter_tilt_multiplier * 8.0);


        ROUGHNESS = mix(base_roughness, edge_roughness, edge_mask);
        SPECULAR = mix(0.5, edge_specular_boost, edge_mask);
        METALLIC = mix(1.0, edge_metallic, edge_mask);
        ALPHA = transparency;
    }

        vec3 view_dir = normalize(cam_pos - world_pos);
        float NdotV = abs(dot(world_normal, view_dir));
        ALBEDO *= vec3(smoothstep(0.0, 0.3375, NdotV) + pow(NdotV, 6.0) * 0.35);

    CLEARCOAT = 1.0;
    CLEARCOAT_ROUGHNESS = 0.1;
    vec3 atex = texture(albedo_texture, UV).rgb;
    ALBEDO *= atex;
}