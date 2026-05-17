shader_type canvas_item;

uniform float pixel_size = 0.01; // Adjust based on your resolution
uniform float sigma_s = 1.0; // Spatial sigma
uniform float sigma_r = 0.1; // Range sigma

uniform sampler2D stex : hint_screen_texture;

void fragment() {
    vec2 texel_size = vec2(pixel_size);

    vec4 center_color = texture(stex, SCREEN_UV.xy);
    vec4 color_sum = vec4(0.0);
    float weight_sum = 0.0;

    for (int x = -1; x <= 1; x++) {
        for (int y = -1; y <= 1; y++) {
            vec2 offset = texel_size * vec2(float(x), float(y));
            vec4 sample_color = texture(stex, SCREEN_UV.xy + offset);

            // Compute spatial weight
            float spatial_weight = exp(-(float(x*x + y*y)) / (2.0 * sigma_s * sigma_s));

            // Compute range weight
            float range_weight = exp(-distance(center_color.rgb, sample_color.rgb) / (2.0 * sigma_r * sigma_r));

            // Compute combined weight
            float weight = spatial_weight * range_weight;

            // Accumulate color and weight
            color_sum += sample_color * weight;
            weight_sum += weight;
        }
    }

    // Compute final color
    vec4 final_color = color_sum / weight_sum;

    // Set the output color
    COLOR = final_color;
}
