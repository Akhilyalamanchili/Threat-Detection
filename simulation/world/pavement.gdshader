shader_type spatial;
uniform float block_m = 96.0;
uniform float night = 0.0;
uniform float rain = 0.0;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec2 cell = mod(p + block_m*0.5,block_m) - block_m*0.5;
	bool bridge = world.y > 4.0;
	bool horizontal = bridge || abs(cell.y) < abs(cell.x);
	float along = horizontal ? p.x : p.y;
	float across = bridge ? p.y+block_m*0.5 : (horizontal ? cell.y : cell.x);
	float tracks = abs(mod(across,3.6)-1.8);
	float wear = 1.0-smoothstep(0.03,0.43,abs(tracks-0.74));
	float lane = smoothstep(7.0,13.0,abs(horizontal ? cell.x : cell.y));
	float aggregate = texture(grit,p*0.19).r-0.5;
	float patch = texture(grit,p*0.006).r-0.5;
	float value = 1.0+aggregate*0.59+patch*0.25-0.13*wear*lane;
	value -= 0.16*smoothstep(6.7,8.0,abs(across))*lane;
	vec3 asphalt = vec3(0.246,0.271,0.30);
	if (!OUTPUT_IS_SRGB) {
		asphalt = pow(asphalt,vec3(2.2));
	}
	ALBEDO = asphalt*value*(1.0-rain*0.28);
	ROUGHNESS = mix(0.92,0.26,rain);
	// Warm pools under the repeating streetlights without per-lamp shadow maps.
	vec2 offset = vec2(mod(along-18.0+16.0,32.0)-16.0,abs(across)-5.8);
	float glow = exp(-dot(offset,offset)/38.0);
	EMISSION = vec3(0.19,0.14,0.078)*night*glow;
}
