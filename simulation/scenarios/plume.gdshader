shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform bool smoke;
uniform bool steam;
uniform float age;

varying float phase;

void vertex() {
	// Face each camera independently while retaining the particle's world centre and size.
	phase = fract(dot(MODEL_MATRIX[3].xyz,vec3(0.217,0.0,0.343)));
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),1.0);
	MODELVIEW_MATRIX = mat4(vec4(size.x,0,0,0),vec4(0,size.y,0,0),vec4(0,0,1,0),
		VIEW_MATRIX*MODEL_MATRIX[3]);
}

void fragment() {
	vec2 local = UV*2.0-1.0;
	vec2 drift = vec2(phase,age*(smoke ? 0.09 : 0.46));
	vec2 p = UV*vec2(0.55,0.37)+drift;
	float cloud = texture(turbulence,p).r;
	float detail = texture(turbulence,p*2.7+drift*0.22).r;
	float field = cloud*0.7+detail*0.3;
	if (smoke) {
		float edge = 1.0-length(local);
		float alpha = smoothstep(0.0,0.65,edge+0.75*(field-0.58));
		ALBEDO = (steam ? vec3(0.93,0.95,0.99) : vec3(0.32,0.31,0.30))*(0.38+field);
		ALPHA = alpha*field*(steam ? 0.58 : 1.28);
	} else {
		local.x += 0.46*(detail-0.5)*(1.0-local.y);
		float shape = 1.0-length(vec2(local.x*(1.72-0.68*local.y),local.y));
		float intensity = shape+1.3*(field-0.57);
		vec3 hot = mix(vec3(1.0,0.14,0.01),vec3(1.0,0.66,0.055),smoothstep(0.0,0.64,intensity));
		ALBEDO = mix(hot,vec3(1.0,0.98,0.69),smoothstep(0.55,1.0,intensity));
		ALPHA = smoothstep(0.02,0.4,intensity)*smoothstep(0.0,0.13,UV.y)*smoothstep(0.0,0.15,1.0-UV.y);
	}
}
