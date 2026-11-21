package render3d;

/**
 * The 3D renderer's shaders (GLSL ES 1.00, which phones and computers both read). Each one is made in versions, by what's defined
 * before it (`GL3D.program()`):
 *
 * - SKINNED: bent by the joints of a skeleton (MAX_JOINTS of them).
 * - NORMAL_MAP: the material has a normal map, and the mesh tangents.
 * - ALPHA_MASK: see-through where the texture's alpha is under the material's cutoff (leaves, a sprite's empty parts).
 * - UNLIT: the colors as they are, without lights (glTF's KHR_materials_unlit, and 2D sprites in the 3D world).
 * - SHADOWS: a light of the scene casts shadows.
 * - PREMULTIPLIED_TEXTURE: the texture is one of OpenFL's (a sprite's), whose colors are already multiplied by their alpha.
 *
 * Colors are worked out in linear light and written back in sRGB, with their alpha multiplied in, the way OpenFL draws textures.
 */
class Shaders3D
{
	public static inline var MAX_LIGHTS:Int = 8;

	public static final MESH_VERTEX:String = '
attribute vec3 aPosition;
attribute vec3 aNormal;
attribute vec2 aUV;
attribute vec4 aColor;
attribute vec4 aTangent;
#ifdef SKINNED
attribute vec4 aJoints;
attribute vec4 aWeights;
uniform mat4 uJoints[MAX_JOINTS];
#endif

uniform mat4 uModel;
uniform mat4 uNormalMatrix;
uniform mat4 uViewProjection;
uniform vec4 uUVTransform;
#ifdef SHADOWS
uniform mat4 uShadowMatrix;
varying vec4 vShadowPosition;
#endif

varying vec3 vWorldPosition;
varying vec3 vNormal;
varying vec2 vUV;
varying vec4 vColor;
#ifdef NORMAL_MAP
varying vec3 vTangent;
varying vec3 vBitangent;
#endif

void main()
{
	vec4 position = vec4(aPosition, 1.0);
	vec4 normal = vec4(aNormal, 0.0);
	#ifdef NORMAL_MAP
	vec4 tangent = vec4(aTangent.xyz, 0.0);
	#endif

	#ifdef SKINNED
	mat4 skin = aWeights.x * uJoints[int(aJoints.x)]
		+ aWeights.y * uJoints[int(aJoints.y)]
		+ aWeights.z * uJoints[int(aJoints.z)]
		+ aWeights.w * uJoints[int(aJoints.w)];
	position = skin * position;
	normal = skin * normal;
	#ifdef NORMAL_MAP
	tangent = skin * tangent;
	#endif
	#endif

	vec4 world = uModel * position;
	vWorldPosition = world.xyz;
	vNormal = normalize((uNormalMatrix * normal).xyz);
	#ifdef NORMAL_MAP
	vTangent = normalize((uModel * tangent).xyz);
	vBitangent = cross(vNormal, vTangent) * aTangent.w;
	#endif
	vUV = aUV * uUVTransform.zw + uUVTransform.xy;
	vColor = aColor;
	#ifdef SHADOWS
	vShadowPosition = uShadowMatrix * world;
	#endif
	gl_Position = uViewProjection * world;
}
';

	public static final MESH_FRAGMENT:String = '
uniform vec4 uBaseColor;
uniform sampler2D uBaseTexture;
uniform sampler2D uMetalRoughTexture;
uniform sampler2D uNormalTexture;
uniform sampler2D uOcclusionTexture;
uniform sampler2D uEmissiveTexture;
uniform vec4 uMaterial;
uniform vec3 uEmissive;
uniform float uAlphaCutoff;

uniform vec3 uCameraPosition;
uniform int uLightCount;
uniform vec4 uLightPosition[MAX_LIGHTS];
uniform vec4 uLightDirection[MAX_LIGHTS];
uniform vec4 uLightColor[MAX_LIGHTS];
uniform vec4 uLightCone[MAX_LIGHTS];
uniform vec3 uAmbientTop;
uniform vec3 uAmbientBottom;
uniform vec4 uFogColor;
uniform vec2 uFogRange;
uniform float uExposure;

#ifdef SHADOWS
uniform sampler2D uShadowMap;
uniform vec4 uShadowParams;
varying vec4 vShadowPosition;
#endif

varying vec3 vWorldPosition;
varying vec3 vNormal;
varying vec2 vUV;
varying vec4 vColor;
#ifdef NORMAL_MAP
varying vec3 vTangent;
varying vec3 vBitangent;
#endif

const float PI = 3.14159265;

vec3 toLinear(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
vec3 toSRGB(vec3 c) { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }

#ifdef SHADOWS
float unpackDepth(vec4 c) { return dot(c, vec4(1.0, 1.0 / 255.0, 1.0 / 65025.0, 1.0 / 16581375.0)); }

float shadowLight()
{
	vec3 p = vShadowPosition.xyz / vShadowPosition.w;
	p = p * 0.5 + 0.5;
	if(p.x < 0.0 || p.x > 1.0 || p.y < 0.0 || p.y > 1.0 || p.z > 1.0) return 1.0;
	#ifdef LOW_QUALITY
	// (one sample: hard edges, a ninth of the work)
	float stored = unpackDepth(texture2D(uShadowMap, p.xy));
	return (p.z - uShadowParams.x > stored) ? 1.0 - uShadowParams.z : 1.0;
	#else
	float lit = 0.0;
	for(int x = -1; x <= 1; x++)
	{
		for(int y = -1; y <= 1; y++)
		{
			float stored = unpackDepth(texture2D(uShadowMap, p.xy + vec2(float(x), float(y)) * uShadowParams.y));
			lit += (p.z - uShadowParams.x > stored) ? 0.0 : 1.0;
		}
	}
	return mix(1.0, lit / 9.0, uShadowParams.z);
	#endif
}
#endif

void main()
{
	vec4 texel = texture2D(uBaseTexture, vUV);
	#ifdef PREMULTIPLIED_TEXTURE
	if(texel.a > 0.0) texel.rgb /= texel.a;
	#endif
	vec4 base = uBaseColor * vColor * vec4(toLinear(texel.rgb), texel.a);

	#ifdef ALPHA_MASK
	if(base.a < uAlphaCutoff) discard;
	base.a = uBaseColor.a;
	#endif
	if(base.a <= 0.0) discard;

	#ifdef UNLIT
	vec3 color = base.rgb;
	#else
	vec4 metalRough = texture2D(uMetalRoughTexture, vUV);
	float metallic = clamp(uMaterial.x * metalRough.b, 0.0, 1.0);
	float roughness = clamp(uMaterial.y * metalRough.g, 0.04, 1.0);
	float occlusion = mix(1.0, texture2D(uOcclusionTexture, vUV).r, uMaterial.w);

	vec3 N = normalize(vNormal);
	if(!gl_FrontFacing) N = -N;
	#ifdef NORMAL_MAP
	vec3 mapped = texture2D(uNormalTexture, vUV).xyz * 2.0 - 1.0;
	mapped.xy *= uMaterial.z;
	vec3 T = normalize(vTangent);
	vec3 B = normalize(vBitangent);
	if(!gl_FrontFacing) { T = -T; B = -B; }
	N = normalize(mat3(T, B, N) * mapped);
	#endif

	vec3 V = normalize(uCameraPosition - vWorldPosition);
	float NdotV = max(dot(N, V), 0.0001);
	vec3 F0 = mix(vec3(0.04), base.rgb, metallic);
	vec3 diffuseColor = base.rgb * (1.0 - metallic);
	float alpha = roughness * roughness;
	float alpha2 = alpha * alpha;
	float k = (roughness + 1.0) * (roughness + 1.0) / 8.0;

	vec3 lit = vec3(0.0);
	for(int i = 0; i < MAX_LIGHTS; i++)
	{
		if(i >= uLightCount) break;
		vec4 lightPosition = uLightPosition[i];
		vec4 lightDirection = uLightDirection[i];
		vec3 L;
		float attenuation = 1.0;
		if(lightPosition.w < 0.5)
		{
			L = -normalize(lightDirection.xyz);
		}
		else
		{
			vec3 toLight = lightPosition.xyz - vWorldPosition;
			float distance = length(toLight);
			L = toLight / max(distance, 0.0001);
			attenuation = 1.0 / max(distance * distance, 0.0001);
			if(lightDirection.w > 0.0)
			{
				float r = distance / lightDirection.w;
				attenuation *= clamp(1.0 - r * r * r * r, 0.0, 1.0);
			}
			if(lightPosition.w > 1.5)
			{
				float cosAngle = dot(-L, normalize(lightDirection.xyz));
				attenuation *= smoothstep(uLightCone[i].y, uLightCone[i].x, cosAngle);
			}
		}
		float NdotL = max(dot(N, L), 0.0);
		if(NdotL <= 0.0 || attenuation <= 0.0) continue;

		vec3 H = normalize(L + V);
		float NdotH = max(dot(N, H), 0.0);
		float shadow = 1.0;
		#ifdef SHADOWS
		if(uLightColor[i].w > 0.5) shadow = shadowLight();
		#endif

		#ifdef LOW_QUALITY
		// (a simple shine instead of the full physically based one)
		float shine = pow(NdotH, mix(96.0, 4.0, roughness)) * (1.0 - roughness * 0.8);
		lit += (diffuseColor + F0 * shine * 4.0) * uLightColor[i].rgb * NdotL * attenuation * shadow;
		#else
		float VdotH = max(dot(V, H), 0.0);
		float d = NdotH * NdotH * (alpha2 - 1.0) + 1.0;
		float D = alpha2 / (PI * d * d);
		float G = (NdotV / (NdotV * (1.0 - k) + k)) * (NdotL / (NdotL * (1.0 - k) + k));
		vec3 F = F0 + (1.0 - F0) * pow(1.0 - VdotH, 5.0);
		vec3 specular = D * G * F / (4.0 * NdotV * NdotL + 0.0001);
		// (a light of intensity 1 lights a surface facing it fully: what scripts expect of "1")
		lit += ((1.0 - F) * diffuseColor + specular * PI) * uLightColor[i].rgb * NdotL * attenuation * shadow;
		#endif
	}

	vec3 ambient = mix(uAmbientBottom, uAmbientTop, N.y * 0.5 + 0.5);
	vec3 color = lit + ambient * (diffuseColor + F0 * (1.0 - roughness) * 0.5) * occlusion;
	color += uEmissive * toLinear(texture2D(uEmissiveTexture, vUV).rgb);
	color *= uExposure;
	#endif

	if(uFogColor.a > 0.0)
	{
		float distance = length(vWorldPosition - uCameraPosition);
		float fog = clamp((distance - uFogRange.x) / max(uFogRange.y - uFogRange.x, 0.0001), 0.0, 1.0) * uFogColor.a;
		color = mix(color, toLinear(uFogColor.rgb), fog);
	}

	gl_FragColor = vec4(toSRGB(color) * base.a, base.a);
}
';

	/** The shadow map: how far from the light each pixel is, packed in a color (phones may not have depth textures). */
	public static final DEPTH_VERTEX:String = '
attribute vec3 aPosition;
attribute vec2 aUV;
#ifdef SKINNED
attribute vec4 aJoints;
attribute vec4 aWeights;
uniform mat4 uJoints[MAX_JOINTS];
#endif
uniform mat4 uModel;
uniform mat4 uViewProjection;
uniform vec4 uUVTransform;
varying vec2 vUV;

void main()
{
	vec4 position = vec4(aPosition, 1.0);
	#ifdef SKINNED
	mat4 skin = aWeights.x * uJoints[int(aJoints.x)]
		+ aWeights.y * uJoints[int(aJoints.y)]
		+ aWeights.z * uJoints[int(aJoints.z)]
		+ aWeights.w * uJoints[int(aJoints.w)];
	position = skin * position;
	#endif
	vUV = aUV * uUVTransform.zw + uUVTransform.xy;
	gl_Position = uViewProjection * uModel * position;
}
';

	public static final DEPTH_FRAGMENT:String = '
uniform sampler2D uBaseTexture;
uniform vec4 uBaseColor;
uniform float uAlphaCutoff;
varying vec2 vUV;

vec4 packDepth(float depth)
{
	vec4 packed = fract(depth * vec4(1.0, 255.0, 65025.0, 16581375.0));
	packed -= packed.yzww * vec4(1.0 / 255.0, 1.0 / 255.0, 1.0 / 255.0, 0.0);
	return packed;
}

void main()
{
	#ifdef ALPHA_MASK
	if(texture2D(uBaseTexture, vUV).a * uBaseColor.a < uAlphaCutoff) discard;
	#endif
	gl_FragColor = packDepth(gl_FragCoord.z);
}
';

	/** The sky: a gradient from the ground to the top, or a 360 picture (equirectangular), behind everything. */
	public static final SKY_VERTEX:String = '
attribute vec3 aPosition;
varying vec2 vScreen;

void main()
{
	vScreen = aPosition.xy;
	gl_Position = vec4(aPosition.xy, 0.0, 1.0);
}
';

	public static final SKY_FRAGMENT:String = '
uniform mat4 uInverseViewProjection;
uniform vec3 uCameraPosition;
uniform vec3 uSkyTop;
uniform vec3 uSkyHorizon;
uniform vec3 uSkyBottom;
uniform sampler2D uSkyTexture;
uniform vec2 uSkyPicture;
uniform float uSkyAlpha;
varying vec2 vScreen;

const float PI = 3.14159265;

void main()
{
	vec4 far = uInverseViewProjection * vec4(vScreen, 1.0, 1.0);
	vec3 direction = normalize(far.xyz / far.w - uCameraPosition);
	vec3 color;
	if(uSkyPicture.x > 0.5)
	{
		float u = atan(direction.z, direction.x) / (2.0 * PI) + 0.5 + uSkyPicture.y;
		float v = acos(clamp(direction.y, -1.0, 1.0)) / PI;
		color = texture2D(uSkyTexture, vec2(fract(u), v)).rgb;
	}
	else if(direction.y >= 0.0) color = mix(uSkyHorizon, uSkyTop, pow(direction.y, 0.6));
	else color = mix(uSkyHorizon, uSkyBottom, pow(-direction.y, 0.6));
	gl_FragColor = vec4(color * uSkyAlpha, uSkyAlpha);
}
';
}
