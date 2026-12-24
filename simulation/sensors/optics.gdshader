shader_type canvas_item;
render_mode unshaded;
uniform sampler2D frame : hint_screen_texture, filter_linear, repeat_disable;
uniform bool effects;
uniform float stamp;
uniform float wet;
uniform float darkness;
uniform float noise_strength;
uniform float smear;
uniform int profile;

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(43.17,79.31))) * 17423.1);
}
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 block = floor(uv / (px * 8.0));
	float grain = hash(FRAGCOORD.xy + stamp) - 0.5;
	vec3 c = texture(frame,uv).rgb;
	if (effects) {
		c = mix(c,texture(frame,uv+vec2(px.x*2.0,0)).rgb,smear);
		float y = dot(c,vec3(0.299,0.587,0.114));
		c += max(y-0.88,0.0) * vec3(0.30,0.24,0.16);
		c += (hash(block)-0.5)*0.012;
		c = floor(c*96.0+0.5)/96.0;
		if (profile == 1) {
			c = mix(c,sqrt(max(c,vec3(0.0)))*vec3(0.81,1.15,0.91),darkness);
		} else if (profile == 2) {
			// False colour from image luminance only. No temperature labels.
			c = mix(vec3(0.09,0.04,0.22),vec3(0.88,0.16,0.25),smoothstep(0.1,0.7,y));
			c = mix(c,vec3(1.0,0.92,0.49),smoothstep(0.62,1.0,y));
		}
		c += grain*noise_strength*(1.0+darkness*3.0);
	}
	if (wet > 0.0) {
		vec2 rain = uv*vec2(185.0,15.0);
		rain += vec2(uv.y*29.0,-stamp*3.0);
		c += step(0.968,hash(floor(rain)))*(1.0-smoothstep(0.0,0.5,abs(fract(rain.y)-0.5)))*wet*0.26;
	}
	COLOR = vec4(c,1);
}
