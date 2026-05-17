shader_type canvas_item;

// Line settings
uniform float line_half_height = 0.05;    // Half height of each vertical line (relative to screen height)
uniform float line_half_width  = 0.0015;  // Half width of each line (relative to screen width)
uniform float line_offset      : hint_range(0.0, 0.6, 0.001) = 0.1;    // Horizontal offset from center to each line
uniform vec4 line_color : source_color = vec4(1.0); // RGBA
uniform float aa_smoothness    = 0.0015;  // Edge softness

// Center dot settings
uniform float dot_radius_base  = 0.004;   // Base radius at zero separation
uniform float dot_radius_scale = 0.02;    // How much the dot radius grows with line separation
uniform float dot_blur_base    = 0.001;   // Minimum blur amount
uniform float dot_blur_scale   = 0.02;    // How much the blur increases with separation
uniform float dot_alpha_base   = 1.0;     // Max alpha at zero separation
uniform float dot_alpha_fade   = 2.0;     // How quickly alpha fades with separation

// Outline settings (NEW)
uniform float outline_thickness = 0.002;
uniform vec4 outline_color : source_color = vec4(0.0, 1.0, 0.0, 1.0);

// Utility function for a vertical line alpha
float vertical_line_alpha(vec2 uv, vec2 center, float half_width, float half_height, float smoothness) {
    vec2 diff = uv - center;
    float dx = abs(diff.x);
    float dy = abs(diff.y);

    // Smooth horizontal edge
    float edge_x = 1.0 - smoothstep(half_width - smoothness, half_width + smoothness, dx);

    // Smooth vertical edge
    float edge_y = 1.0 - smoothstep(half_height - smoothness, half_height + smoothness, dy);

    return edge_x * edge_y;
}

// Smooth circular alpha for the dot
float dot_alpha(vec2 uv, vec2 center, float radius, float blur) {
    float dist = length(uv - center);
    return 1.0 - smoothstep(radius - blur, radius + blur, dist);
}

void fragment() {
    // Get original UV coordinates
    vec2 uv = SCREEN_UV;

    // Compute screen size and aspect ratio
    vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
    float aspect = screen_size.x / screen_size.y;

    // Adjust UV space to square
    vec2 adj_uv       = vec2(uv.x * aspect, uv.y);
    vec2 adj_center   = vec2(0.5 * aspect, 0.5);

    // Position left and right vertical line centers
    vec2 left_center  = adj_center + vec2(-line_offset, 0.0);
    vec2 right_center = adj_center + vec2( line_offset, 0.0);

    // Calculate alpha for the main lines and dot (the "fill")
    float alpha_left  = vertical_line_alpha(adj_uv, left_center,  line_half_width, line_half_height, aa_smoothness);
    float alpha_right = vertical_line_alpha(adj_uv, right_center, line_half_width, line_half_height, aa_smoothness);
    float alpha_dot   = dot_alpha(adj_uv, adj_center, dot_radius_base + (line_offset * dot_radius_scale), dot_blur_base + (line_offset * dot_blur_scale));
    
    // Total alpha for the "fill" of the shapes
    float fill_alpha = max(alpha_dot, max(alpha_left, alpha_right));
    
    // Now, calculate the alpha for the outline
    // Use the same logic, but with the outline_thickness added to the shape dimensions
    float outline_dot_radius = (dot_radius_base + (line_offset * dot_radius_scale)) + outline_thickness*0.01;
    float outline_dot_blur   = (dot_blur_base   + (line_offset * dot_blur_scale)) + outline_thickness*0.01;
    
    float outline_left_alpha  = vertical_line_alpha(adj_uv, left_center,  line_half_width + outline_thickness*0.01, line_half_height + outline_thickness*0.01, aa_smoothness);
    float outline_right_alpha = vertical_line_alpha(adj_uv, right_center, line_half_width + outline_thickness*0.01, line_half_height + outline_thickness*0.01, aa_smoothness);
    float outline_dot_alpha   = dot_alpha(adj_uv, adj_center, outline_dot_radius, outline_dot_blur);
    
    // Total alpha for the "outline" of the shapes
    float outline_alpha = max(outline_dot_alpha, max(outline_left_alpha, outline_right_alpha));
    
    // The final color is a mix of the fill color and the outline color, based on which alpha is dominant
    // We use a smoothstep to create a soft transition between the outline and the fill
    float final_alpha = max(fill_alpha, outline_alpha);
    vec4 final_color = mix(outline_color, line_color, smoothstep(outline_alpha - aa_smoothness, outline_alpha + aa_smoothness, fill_alpha));
    
    // Apply the final color and alpha
    COLOR = vec4(final_color.rgb, final_alpha);
}
