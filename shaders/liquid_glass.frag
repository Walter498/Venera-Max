#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// Single-pass Impeller Liquid Glass optical refraction shader for iOS 26 look.
// Runs inside Flutter's single Metal compositor via ImageFilter.shader —
// zero UiKitView hybrid composition, zero clipping black holes.
uniform vec2 uRes;          // 0..1  engine-provided backdrop size (device px)
uniform vec4 uRect;         // 2..5  glass body rect x, y, w, h (device px)
uniform float uRadius;      // 6     corner radius (device px)
uniform float uBezel;       // 7     curved refractive rim width (device px)
uniform float uDisp;        // 8     optical refraction displacement (device px)
uniform float uFrost;       // 9     frosted blur weight 0..1
uniform float uRim;         // 10    Fresnel specular rim intensity
uniform float uPress;       // 11    interactive touch intensity 0..1
uniform vec2 uTouch;        // 12..13 touch point (device px)
uniform vec4 uFill;         // 14..17 tint color (r, g, b, a)
uniform sampler2D uBackdrop;// sampler 0: engine-provided backdrop texture

out vec4 fragColor;

float sdRoundBox(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec3 sampleBackdrop(vec2 px) {
  vec2 safeRes = max(uRes, vec2(1.0));
  vec2 uv = clamp(px / safeRes, vec2(0.001), vec2(0.999));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uBackdrop, uv).rgb;
}

void main() {
  vec2 px = FlutterFragCoord().xy;
  vec2 hb = max(uRect.zw * 0.5, vec2(1.0));
  vec2 center = uRect.xy + hb;
  float r = clamp(uRadius, 1.0, min(hb.x, hb.y));
  vec2 p = px - center;
  float d = sdRoundBox(p, hb, r);

  vec3 back = sampleBackdrop(px);
  if (d >= 1.5) {
    fragColor = vec4(back, 1.0);
    return;
  }

  // Smooth outward SDF normal (guarded against zero gradient at the exact center).
  vec2 e = vec2(0.75, 0.0);
  vec2 grad = vec2(
    sdRoundBox(p + e.xy, hb, r) - sdRoundBox(p - e.xy, hb, r),
    sdRoundBox(p + e.yx, hb, r) - sdRoundBox(p - e.yx, hb, r)
  );
  float gLen = length(grad);
  vec2 n = gLen > 1e-4 ? (grad / gLen) : vec2(0.0, -1.0);

  // Curved meniscus refraction across the glass bezel.
  float bezel = max(uBezel, 1.0);
  float depth = clamp(-d / bezel, 0.0, 1.0);
  float edge = 1.0 - depth;
  float bend = edge * edge * (1.0 + uPress * 0.28);
  vec2 off = -n * bend * uDisp;

  // Prismatic chromatic dispersion concentrated along the curved rim.
  float dispK = 0.028 * bend * bend;
  vec3 refracted = vec3(
    sampleBackdrop(px + off * (1.0 - dispK)).r,
    sampleBackdrop(px + off).g,
    sampleBackdrop(px + off * (1.0 + dispK)).b
  );

  // Silky 8-tap radial frost blur around the refracted sample.
  vec3 glass = refracted;
  if (uFrost > 0.01) {
    float br = 2.0 + 4.2 * uFrost;
    vec2 bp = px + off;
    vec3 blur = (
      sampleBackdrop(bp + vec2(br, 0.0)) +
      sampleBackdrop(bp + vec2(-br, 0.0)) +
      sampleBackdrop(bp + vec2(0.0, br)) +
      sampleBackdrop(bp + vec2(0.0, -br)) +
      sampleBackdrop(bp + vec2(br * 0.707, br * 0.707)) +
      sampleBackdrop(bp + vec2(-br * 0.707, br * 0.707)) +
      sampleBackdrop(bp + vec2(br * 0.707, -br * 0.707)) +
      sampleBackdrop(bp + vec2(-br * 0.707, -br * 0.707))
    ) * 0.125;
    glass = mix(refracted, blur, clamp(uFrost * 0.72, 0.0, 0.85));
  }

  // Jewel-like vibrance boost on refracted content before glass tinting.
  float luma = dot(glass, vec3(0.2126, 0.7152, 0.0722));
  glass = clamp(mix(vec3(luma), glass, 1.26), 0.0, 1.0);

  // Subtle meniscus edge depth + vertical light gradient across the pill.
  float vert = clamp((px.y - uRect.y) / max(uRect.w, 1.0), 0.0, 1.0);
  glass *= 1.0 - 0.04 * vert - 0.05 * edge * edge;

  // Glass tint composite (clear/regular frost or prominent crystal accent).
  glass = mix(glass, uFill.rgb, clamp(uFill.a, 0.0, 0.96));

  // Directional Fresnel dual-light specular rim (top-left key + bottom-right counter).
  vec2 keyLight = normalize(vec2(-0.85, -1.0));
  float keyFace = dot(n, keyLight);
  float rimLine = 1.0 - smoothstep(0.0, 1.75, -d);
  float rimLight = keyFace > 0.0
    ? mix(0.42, 0.96, keyFace)
    : mix(0.22, 0.50, max(-keyFace, 0.0));
  float innerSheen = (1.0 - smoothstep(0.0, 0.42, depth)) * max(keyFace, 0.0) * 0.22;
  glass += vec3(uRim * (rimLine * rimLight * 0.65 + innerSheen));

  // Interactive iOS 26 touch illumination centered on the active finger position.
  if (uPress > 0.001) {
    float touchRadius = max(max(uRect.z, uRect.w) * 0.55, 24.0);
    float distToTouch = length(px - uTouch) / touchRadius;
    float glow = exp(-distToTouch * distToTouch * 1.8) * 0.30 * uPress;
    glass += vec3(glow);
  }

  glass = clamp(glass, 0.0, 1.0);
  float alpha = clamp(0.75 - d, 0.0, 1.0);
  fragColor = vec4(mix(back, glass, alpha), 1.0);
}
