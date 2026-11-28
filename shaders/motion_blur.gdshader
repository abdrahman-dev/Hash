shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec2 blur_dir = vec2(0.0);

void fragment() {
	// Godot's canvas_item fragment processor does not allow an early return,
	// so this is the same single-branch check written as if/else.
	if (dot(blur_dir, blur_dir) < 0.00000001) {
		COLOR = texture(screen_tex, UV);
	} else {
		vec4 sum = texture(screen_tex, UV - blur_dir * 0.5);
		sum += texture(screen_tex, UV - blur_dir * 0.17);
		sum += texture(screen_tex, UV + blur_dir * 0.17);
		sum += texture(screen_tex, UV + blur_dir * 0.5);
		COLOR = sum * 0.25;
	}
}
