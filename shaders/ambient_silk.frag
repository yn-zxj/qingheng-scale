#version 460 core
#include <flutter/runtime_effect.glsl>

precision mediump float;

uniform vec2 uSize;      // 画布宽高 (px)
uniform float uTime;     // 时间 (s)，减弱动画时传 0.0
uniform vec3 uBase;      // 卡片底色 RGB (0..1)
uniform vec3 uAccent;    // 主题高亮色 RGB (0..1)
uniform float uIsDark;   // 1.0 = 深色模式, 0.0 = 浅色模式
uniform float uEnergy;   // 0.0 = 待机微光, 1.0 = 称重实时活跃态

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / max(uSize, vec2(1.0));
  float speed = mix(0.32, 1.05, clamp(uEnergy, 0.0, 1.0));
  float t = uTime * speed;

  // 2 层低成本解析流光波（单帧 GPU < 0.5ms）
  float w1 = sin(uv.x * 3.2 + t + cos(uv.y * 2.5 - t * 0.72));
  float w2 = cos((uv.x * 2.1 - uv.y * 2.9) + t * 0.64);
  float glow = smoothstep(-0.35, 1.0, (w1 + w2) * 0.5);

  // 右上角与边缘聚光，保持左下/中心大数字区极高对比度
  float cornerBias = smoothstep(0.0, 1.15, uv.x * 0.72 + (1.0 - uv.y) * 0.58);
  float baseStrength = mix(0.11, 0.21, uIsDark);
  float activeBoost = mix(1.0, 1.48, clamp(uEnergy, 0.0, 1.0));
  float mixFactor = clamp(glow * cornerBias * baseStrength * activeBoost, 0.0, 0.34);

  vec3 color = mix(uBase, uAccent, mixFactor);
  fragColor = vec4(color, 1.0);
}
