#version 450

layout(location = 0) in vec4 fragColor;
layout(location = 1) in vec2 fragUV;

layout(location = 0) out vec4 outColor;

void main() {
    /* Subtle UV-safe pass-through; full texture sampling can be layered via descriptor set 0 */
    outColor = vec4(fragColor.rgb, fragColor.a);
}
