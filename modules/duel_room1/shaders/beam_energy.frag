#version 460 core
// 决斗光束能量着色器（duel_room1）。
//
// 一次性铺满整条光束的包围矩形，在片元里解析地画出：
//   1. 核心白热亮带 + 外层辉光（按到二次贝塞尔中心线的垂直距离衰减）
//   2. 沿光束方向流动的能量条纹（相位锯齿 + 拖尾衰减）
//   3. 低频脉冲波前（更宽更柔，速度略慢）
//   4. 沿光束从施法者色过渡到目标色，两端收尖
//
// 不使用「描边 path + shader」的原因：描边几何不携带路径参数化，
// 片元里拿不到沿路径的进度 t；矩形铺满后由本着色器自己算最近点。
#include <flutter/runtime_effect.glsl>

// 绘制矩形（光束包围盒）左上角在画布局部坐标系中的位置。
uniform vec2 uRectOrigin;
// 绘制矩形尺寸（逻辑像素），用于丢弃矩形外的片元。
uniform vec2 uSize;
// 光束起点 / 控制点 / 终点（矩形局部坐标，逻辑像素）。
uniform vec2 uStart;
uniform vec2 uControl;
uniform vec2 uEnd;
// 累计时间（秒），驱动能量流动与波前推进。
uniform float uTime;
// 核心亮带半宽（像素），由 Dart 侧 pulse 调制。
uniform float uWidth;
// 外层辉光半径（像素）。
uniform float uGlow;
// 施法者端 / 中段 / 目标端颜色（非预乘 RGB）。
uniform vec3 uColorStart;
uniform vec3 uColorMid;
uniform vec3 uColorEnd;
// 整体强度（0..1），受 pulse 与受击状态影响。
uniform float uIntensity;

out vec4 fragColor;

// 二次贝塞尔求值。
vec2 bezierAt(float t) {
  float it = 1.0 - t;
  return it * it * uStart + 2.0 * it * t * uControl + t * t * uEnd;
}

void main() {
  // FlutterFragCoord 与画布局部坐标同空间，减去矩形原点得到矩形局部坐标。
  vec2 p = FlutterFragCoord().xy - uRectOrigin;

  // 矩形外直接丢弃：辉光不需要溢出到画面其他区域。
  if (p.x < -1.0 || p.y < -1.0 || p.x > uSize.x + 1.0 || p.y > uSize.y + 1.0) {
    fragColor = vec4(0.0);
    return;
  }

  // ── 求片元到光束中心线的最近点 ──
  // 以「弦上投影」为初值，牛顿迭代解 f(t) = dot(B(t) - p, B'(t)) = 0。
  // 3 次迭代对浅弧已收敛到亚像素精度，比逐点采样便宜且 t 连续无台阶。
  vec2 chord = uEnd - uStart;
  float chordLen2 = max(dot(chord, chord), 1e-4);
  float t = clamp(dot(p - uStart, chord) / chordLen2, 0.0, 1.0);

  vec2 d1a = 2.0 * (uControl - uStart);
  vec2 d1b = 2.0 * (uEnd - uControl);
  vec2 d2 = 2.0 * (uEnd - 2.0 * uControl + uStart);
  for (int i = 0; i < 3; i++) {
    vec2 diff = bezierAt(t) - p;
    float it = 1.0 - t;
    vec2 d1 = it * d1a + t * d1b;
    float den = dot(d1, d1) + dot(diff, d2);
    if (abs(den) < 1e-4) {
      den = 1e-4;
    }
    t = clamp(t - dot(diff, d1) / den, 0.0, 1.0);
  }

  float dist = length(p - bezierAt(t));

  // ── 核心亮带 + 外层辉光 ──
  float coreHalf = max(uWidth, 0.75);
  float glowHalf = max(uGlow, coreHalf + 1.0);
  // 核心：中心实心，边缘 smoothstep 柔化（白热中轴靠 heat 项叠出来）。
  float core = 1.0 - smoothstep(coreHalf * 0.2, coreHalf, dist);
  // 辉光：距离越远越暗，指数衰减近似高斯模糊。
  float glow = pow(clamp(1.0 - dist / glowHalf, 0.0, 1.0), 2.2);

  // ── 能量流动：沿 t 的锯齿相位，亮头暗尾形成拖尾 ──
  // 波前头部用短 smoothstep 柔化：否则锯齿回绕处会出现一刀切的矩形硬边。
  float flowFast = fract(t * 5.0 - uTime * 1.5);
  float streakFast = smoothstep(0.0, 0.05, flowFast) * pow(1.0 - flowFast, 7.0);
  // 第二层更慢更细的流带，制造前后层次。
  float flowSlow = fract(t * 2.0 - uTime * 0.75);
  float streakSlow = smoothstep(0.0, 0.1, flowSlow) * pow(1.0 - flowSlow, 14.0);
  // 脉冲波前：低频宽包向目标推进，比流带更柔更宽。
  float wave = smoothstep(0.0, 0.18, flowSlow) * pow(1.0 - flowSlow, 3.0) * 0.5;

  // ── 沿光束配色：黄白 → 橙 → 青 ──
  // 分色位置与旧 LinearGradient 的 stops 对齐（0.2 黄白 / 0.5 橙 / 0.8 青），
  // 这样换成着色器后整体配色观感不变。
  vec3 rgb;
  if (t < 0.25) {
    rgb = uColorStart;
  } else if (t < 0.55) {
    rgb = mix(uColorStart, uColorMid, smoothstep(0.25, 0.55, t));
  } else {
    rgb = mix(uColorMid, uColorEnd, smoothstep(0.55, 0.95, t));
  }

  float mask = clamp(core + glow, 0.0, 1.0);
  float flowLight =
      clamp(streakFast * 0.5 + streakSlow * 0.78 + wave, 0.0, 1.0) * mask;

  // 主体亮度随流动明暗调制：条纹要在整条光束上都看得出来，
  // 而不是只叠在最亮处（那里已经饱和，叠加不可见）。
  float body = clamp(core * 0.82 + glow * 0.6, 0.0, 1.0);
  float alpha = clamp(
      (body * (0.68 + 0.62 * flowLight) + flowLight * 0.22) * uIntensity,
      0.0, 1.0);
  // 端部收尖：起点快速淡入，终点提前收束（与原渐变两端透明一致）。
  alpha *= smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.94, 1.0, t));
  if (alpha <= 0.001) {
    fragColor = vec4(0.0);
    return;
  }

  // 白热只给核心与条纹波前，其余保留黄白 / 橙 / 青的色相，
  // 避免整条光束被白光糊成一根奶油色实心条。
  float heat = clamp(core * core * 0.32 + flowLight * 0.3, 0.0, 1.0);
  rgb = mix(rgb, vec3(1.0, 0.972, 0.882), heat);

  // Flutter 的运行时着色器输出按预乘 alpha 解释。
  fragColor = vec4(rgb * alpha, alpha);
}
