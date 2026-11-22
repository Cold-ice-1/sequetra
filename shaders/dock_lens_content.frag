#version 460 core
// Sequetra custom Dock lens-content shader — original implementation.
//
// Bends ONLY the offscreen copy of the selected glyph inside the
// lens (spec section A.3 / C.4): refraction 14, bevel 11.2,
// dispersion 3.6, rimBlur 2.5, brightness 1 / 1.33 dark. No haze, no
// contrast, no capture — this program is applied with ImageFiltered
// to the child raster, never to the page backdrop. The Dart side
// only clips (no bend) at standard.
//
// Uniform order (floats, in declaration order) MUST match
// XushiDockLensContentUniforms in lib/ui/liquid_glass.dart:
//   uSize(2), uRadius, uRefraction, uBevel, uDispersion, uRimBlur,
//   uBrightness, uLift
// Total: 9 floats. uInput is the child raster bound by ImageFiltered.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uRadius;
uniform float uRefraction;
uniform float uBevel;
uniform float uDispersion;
uniform float uRimBlur;
uniform float uBrightness;
uniform float uLift;
uniform sampler2D uInput;

out vec4 fragColor;

// Spec A.12 constants (same values as dock_glass.frag).
const float kPartReach = 10.0;
const float kPartHold = 7.0;

float roundedRectSdf(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 fragCoord = FlutterFragCoord();
  vec2 uv = fragCoord / uSize;
  vec2 centered = fragCoord - uSize * 0.5;
  float sdf = roundedRectSdf(centered, uSize * 0.5, uRadius);
  float inset = -sdf;
  float halfMinor = min(uSize.x, uSize.y) * 0.5;

  float e = 1.0;
  float gx = roundedRectSdf(centered + vec2(e, 0.0), uSize * 0.5, uRadius) -
             roundedRectSdf(centered - vec2(e, 0.0), uSize * 0.5, uRadius);
  float gy = roundedRectSdf(centered + vec2(0.0, e), uSize * 0.5, uRadius) -
             roundedRectSdf(centered - vec2(0.0, e), uSize * 0.5, uRadius);
  vec2 normal = vec2(gx, gy);
  float nl = length(normal);
  if (nl > 0.0001) normal /= nl;

  // Positive-refraction circular profile over the bevel.
  float bevel = max(uBevel, 0.001);
  float rise = clamp(1.0 - inset / bevel, 0.0, 1.0);
  float profile = 1.0 - sqrt(max(0.0, 1.0 - rise * rise));
  // Rim blur: within uRimBlur dp of the edge the bend ramps in
  // instead of shearing hard at the rim, so the copy edge softens.
  float rimSoft = smoothstep(0.0, max(uRimBlur, 0.001), inset);
  vec2 offset = -normal * uRefraction * profile * uLift * rimSoft;

  // Dispersion along the mirrored normal, rim-only (10 dp reach,
  // full strength inside 7 dp), strongest at the sides — the same
  // side weighting as dock_glass.frag (mix 0.35..1.0 by side).
  float part = 0.0;
  if (uDispersion > 0.0 && inset >= 0.0) {
    float reach = 1.0 - smoothstep(kPartHold, kPartReach, inset);
    float side = 1.0 - abs(normal.y);
    part = uDispersion * reach * mix(0.35, 1.0, side) * uLift * rimSoft;
  }
  vec2 splitDir = normal.yx;
  vec3 color;
  color.r = texture(uInput, uv + (offset + splitDir * part) / uSize).r;
  color.g = texture(uInput, uv + offset / uSize).g;
  color.b = texture(uInput, uv + (offset - splitDir * part) / uSize).b;

  // Lens-content brightness (spec A.3: 1 light / 1.33 dark),
  // eased from 1 with the lift like the main shader's brightness.
  float bri = 1.0 + (uBrightness - 1.0) * uLift;
  color *= bri;

  fragColor = vec4(color, 1.0);
}
