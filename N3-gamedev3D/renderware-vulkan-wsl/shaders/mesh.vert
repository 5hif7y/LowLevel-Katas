#version 450

layout(location = 0) in vec3 inPos;
layout(location = 1) in vec3 inNormal;
layout(location = 2) in vec4 inColor;
layout(location = 3) in vec2 inUV;

layout(push_constant) uniform PushConstants {
    mat4 mvp;
    vec4 lightDir;      /* xyz = normalized light direction, w = lit flag */
    vec4 lightColor;    /* rgb = directional color, a = ambient intensity */
    vec4 matColor;      /* rgba = material tint */
} pc;

layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec2 fragUV;

void main() {
    gl_Position = pc.mvp * vec4(inPos, 1.0);
    vec3 n = normalize(inNormal);
    float ndotl = max(dot(n, normalize(-pc.lightDir.xyz)), 0.0);
    float shade = (pc.lightDir.w > 0.5) ? (pc.lightColor.a + (1.0 - pc.lightColor.a) * ndotl) : 1.0;
    vec3 baseCol = inColor.rgb * pc.matColor.rgb;
    fragColor = vec4(clamp(baseCol * (pc.lightColor.rgb * shade), 0.0, 1.0), inColor.a * pc.matColor.a);
    fragUV = inUV;
}
