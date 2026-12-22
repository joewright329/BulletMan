shader_type spatial;
// Deep Shaft rock (graphics swarm wave 2). The rock photo laid on from three sides, so
// sculpted walls, lumps and props never smear, with slow layers of colour through the stone.
// Vertex colour (scripts/art/detail/mine.gd): r = open (1) to deep crack (0), g = crystal light.
// Fine bumps and contrast fade with distance, so nothing crawls on Medium.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float metres = 3.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float rough = 0.85;
uniform float metal : hint_range(0.0, 1.0) = 0.0;
uniform float bump = 1.0;
uniform float layers : hint_range(0.0, 1.0) = 1.0;
uniform bool local = false;   // things that move carry their texture with them
uniform bool baked = true;    // the mesh has the vertex colours above
uniform float chisel : hint_range(0.0, 1.0) = 0.6;   // how flat-sided the broken stone looks
uniform float mute : hint_range(0.0, 1.0) = 0.0;   // pulls strong colours toward grey
uniform vec3 crystal_col : source_color = vec3(0.25, 0.62, 1.0);

varying vec3 pos;
varying vec3 nrm;
varying vec3 vx;
varying vec3 vy;
varying vec3 vz;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	mat3 m = mat3(MODEL_MATRIX);
	mat3 frame = mat3(1.0);
	if (local) {
		pos = VERTEX * vec3(length(m[0]), length(m[1]), length(m[2]));
		nrm = NORMAL;
		frame = mat3(normalize(m[0]), normalize(m[1]), normalize(m[2]));
	} else {
		pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	}
	frame = mat3(VIEW_MATRIX) * frame;
	vx = frame[0];
	vy = frame[1];
	vz = frame[2];
}

void fragment() {
	vec3 n = normalize(nrm);
	if (chisel > 0.0) {
		vec3 g = normalize(cross(dFdy(pos), dFdx(pos)));
		n = normalize(mix(n, g * sign(dot(g, n)), chisel));
	}
	vec3 face = n;
	if (!baked) {   // props have soft, bent normals: lay the picture on by their true faces
		face = local ? n : normalize(cross(dFdy(pos), dFdx(pos)));
	}
	vec3 w = pow(abs(face), vec3(5.0));
	w /= w.x + w.y + w.z;
	w = max(w - 0.06, 0.0);
	w /= w.x + w.y + w.z;
	vec3 p = pos / metres;
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 col = vec3(0.0);
	vec3 d = vec3(0.0);
	if (w.x > 0.0) {
		vec2 uv = vec2(p.z, -p.y) + 0.37;
		vec2 gx = vec2(dx.z, -dx.y);
		vec2 gy = vec2(dy.z, -dy.y);
		col += textureGrad(albedo_tex, uv, gx, gy).rgb * w.x;
		vec2 t = textureGrad(normal_tex, uv, gx, gy).xy * 2.0 - 1.0;
		d += vec3(0.0, t.y, t.x) * w.x;
	}
	if (w.y > 0.0) {
		vec2 uv = p.xz;
		col += textureGrad(albedo_tex, uv, dx.xz, dy.xz).rgb * w.y;
		vec2 t = textureGrad(normal_tex, uv, dx.xz, dy.xz).xy * 2.0 - 1.0;
		d += vec3(t.x, 0.0, -t.y) * w.y;
	}
	if (w.z > 0.0) {
		vec2 uv = vec2(p.x, -p.y) + 0.71;
		vec2 gx = vec2(dx.x, -dx.y);
		vec2 gy = vec2(dy.x, -dy.y);
		col += textureGrad(albedo_tex, uv, gx, gy).rgb * w.z;
		vec2 t = textureGrad(normal_tex, uv, gx, gy).xy * 2.0 - 1.0;
		d += vec3(t.x, t.y, 0.0) * w.z;
	}
	float far = smoothstep(9.0, 34.0, length(VERTEX));
	col = mix(col, vec3(dot(col, vec3(0.3, 0.55, 0.15))), mute) * tint;
	if (layers > 0.0) {
		// Beds of stone: grey, brown and rusty layers that dip and wander.
		float dip = pos.y * 0.95 + pos.x * 0.11 - pos.z * 0.07;
		float wander = vnoise(pos.xz * 0.22 + 7.0);
		float bed = vnoise(vec2(dip * 1.15 + wander * 3.0, wander * 2.0));
		float bed2 = vnoise(vec2(dip * 0.45 - wander * 2.0 + 31.0, 4.0));
		vec3 cool = col * vec3(0.72, 0.80, 0.90);
		vec3 rust = col * vec3(1.22, 0.92, 0.68);
		vec3 c = mix(col, cool, smoothstep(0.45, 0.62, bed));
		c = mix(c, rust, smoothstep(0.62, 0.8, bed2) * 0.8);
		c *= 0.80 + 0.38 * bed2;
		col = mix(col, c, layers);
	}
	float open = 1.0;
	if (baked) {
		open = COLOR.r;
		col *= mix(0.30, 1.12, open);
		EMISSION = crystal_col * (0.12 + col * 3.6) * COLOR.g * mix(0.4, 1.0, open);
	}
	n = normalize(n + d * bump * (1.0 - far * 0.65));
	NORMAL = normalize(vx * n.x + vy * n.y + vz * n.z);
	ALBEDO = col;
	METALLIC = metal;
	SPECULAR = 0.3;
	ROUGHNESS = min(rough + far * 0.12, 1.0);
	AO = mix(0.35, 1.0, open);
	AO_LIGHT_AFFECT = 0.35;
}
