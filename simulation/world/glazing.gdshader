shader_type spatial;
uniform float night = 0.0;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec3 bay = floor(world/vec3(4.1,3.3,4.1));
	float seed = fract(sin(dot(bay,vec3(124.7,7.2,387.5)))*431.72);
	float fresnel = pow(1.0-abs(dot(NORMAL,VIEW)),3.0);
	float window = step(0.59,seed);
	ALBEDO = vec3(0.125,0.225,0.29)*(0.70+seed*0.58);
	EMISSION = vec3(0.23,0.36,0.46)*(0.24+0.7*fresnel)*(1.0-night);
	EMISSION += night*window*vec3(0.85,0.61,0.31)*(0.43+0.53*seed);
	ROUGHNESS = 0.3;
}
