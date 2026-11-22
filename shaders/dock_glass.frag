#version 460 core
// Sequetra custom Dock glass — original implementation.
//
// One program, two uniform tables (light / dark switch the table in
// Dart; the shader never branches on brightness). Parameter numbers
// are from the FlClash read-code report (refraction -4.3, bevel 5.5,
// dispersion 6.5, haze 0.72 @ 15.6, rim tail 4.5 dp, 0.67 dp line);
// the GLSL below is our own writing — no GPL shader source was
// copied, and no GPL-licensed code is vendored.
//
// Pipeline (spec section B): superellipse-ish rounded-rect geometry
// (rounded-rect SDF stands in for the true superellipse — see
// IMPLEMENTATION_NOTES.md) -> negative-refraction lens envelope /
// positive-refraction circular profile -> dispersion (mirrored
// normal, 10 dp reach / 7 dp hold) -> haze mix ->
// saturation / brightness + endShade -> glow-clash -> rim highlight
// (top/bottom, 4.5 dp tail, width scaled by uRimWidth) -> 0.67 dp
// dark line -> touch glow. There is no veil uniform: the host has
// no veil source (fix record L).
//
// Uniform order (floats, in declaration order) MUST match
// XushiDockUniforms in lib/ui/liquid_glass.dart:
//   uSize(2), uRadius, uTint(3), uTintAlpha, uRefraction, uBevel,
//   uDispersion, uHaze, uHazeBlur, uSaturation, uBrightness,
//   uContrast, uRim, uRimWidth, uRimBlur, uHairline, uHairlineSide,
//   uEndShade, uGlowX, uGlowY, uGlowStrength, uGlowReach, uGlowWash,
//   uLift
// Total: 27 floats. uInput is the backdrop bound by ImageFilter.shader.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uRadius;
uniform vec3 uTint;
uniform float uTintAlpha;
uniform float uRefraction;
uniform float uBevel;
uniform float uDispersion;
uniform float uHaze;
uniform float uHazeBlur;
uniform float uSaturation;
uniform float uBrightness;
uniform float uContrast;
uniform float uRim;
uniform float uRimWidth;
uniform float uRimBlur;
uniform float uHairline;
uniform float uHairlineSide;
uniform float uEndShade;
uniform float uGlowX;
uniform float uGlowY;
uniform float uGlowStrength;
uniform float uGlowReach;
uniform float uGlowWash;
uniform float uLift;
uniform sampler2D uInput;

out vec4 fragColor;

// Spec A.12 constants.
const float kLine = 0.67;
const float kLineCap = 0.298;
const float kPartReach = 10.0;
const float kPartHold = 7.0;
const float kRimTail = 4.5;
const float kEndShadeReach = 3.0;
const vec3 kLuma = vec3(0.2126, 0.7152, 0.0722);

float roundedRectSdf(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 fragCoord = FlutterFragCoord();
  vec2 uv = fragCoord / uSize;
  vec2 centered = fragCoord - uSize * 0.5;
  float sdf = roundedRectSdf(centered, uSize * 0.5, uRadius);
  // inset = distance from the edge, inward.
  float inset = -sdf;
  float halfMinor = min(uSize.x, uSize.y) * 0.5;

  // Edge normal via the SDF gradient (finite differences).
  float e = 1.0;
  float gx = roundedRectSdf(centered + vec2(e, 0.0), uSize * 0.5, uRadius) -
             roundedRectSdf(centered - vec2(e, 0.0), uSize * 0.5, uRadius);
  float gy = roundedRectSdf(centered + vec2(0.0, e), uSize * 0.5, uRadius) -
             roundedRectSdf(centered - vec2(0.0, e), uSize * 0.5, uRadius);
  vec2 normal = vec2(gx, gy);
  float nl = length(normal);
  if (nl > 0.0001) normal /= nl;

  float bevel = max(uBevel, 0.001);
  float rise = clamp(1.0 - inset / bevel, 0.0, 1.0);

  // Refraction offset. Negative refraction (raised lens): the
  // envelope rises over the bevel then falls back toward the centre.
  // Positive refraction (pill): a circular profile, sampling inward.
  vec2 offset;
  if (uRefraction < 0.0) {
    float envelope = smoothstep(0.0, bevel, inset) *
                     (1.0 - smoothstep(bevel, halfMinor, inset));
    offset = normal * uRefraction * envelope;
  } else {
    float profile = 1.0 - sqrt(max(0.0, 1.0 - rise * rise));
    offset = -normal * uRefraction * profile;
  }
  // Frost grows near the rim, like the square of the rise.
  float frost = rise * rise * uRimBlur;

  // Dispersion: green reads the displaced position; red/blue split
  // along the MIRRORED normal (normal.yx), only inside the rim band
  // (10 dp reach, full strength inside 7 dp), strongest at the sides.
  float part = 0.0;
  if (uDispersion > 0.0 && inset >= 0.0) {
    float reach = 1.0 - smoothstep(kPartHold, kPartReach, inset);
    float side = 1.0 - abs(normal.y);
    part = uDispersion * reach * mix(0.35, 1.0, side);
  }
  vec2 splitDir = normal.yx;
  vec2 uvG = uv + offset / uSize;
  vec2 uvR = uv + (offset + splitDir * part) / uSize;
  vec2 uvB = uv + (offset - splitDir * part) / uSize;
  vec3 color;
  color.r = texture(uInput, uvR).r;
  color.g = texture(uInput, uvG).g;
  color.b = texture(uInput, uvB).b;

  // Haze: a second, much wider blur mixed in. There is no second
  // capture in this host, so the wide blur is approximated by a
  // 16-tap Vogel disk at the haze radius (see IMPLEMENTATION_NOTES.md).
  if (uHaze > 0.0) {
    vec3 wide = vec3(0.0);
    float taps = 16.0;
    float golden = 2.39996;
    for (int i = 0; i < 16; i++) {
      float fi = float(i);
      float r = sqrt((fi + 0.5) / taps) * uHazeBlur;
      float a = fi * golden;
      vec2 d = vec2(cos(a), sin(a)) * r / uSize;
      wide += texture(uInput, uv + d).rgb;
    }
    wide /= taps;
    // Frost near the rim pushes the mix further toward the wide blur.
    color = mix(color, wide, clamp(uHaze + frost * 0.1, 0.0, 1.0));
  }

  // Saturation / brightness, eased from 1 by the lift (scale(t)).
  float sat = 1.0 + (uSaturation - 1.0) * uLift;
  float bri = 1.0 + (uBrightness - 1.0) * uLift;
  float lum = dot(color, kLuma);
  color = mix(vec3(lum), color, sat) * bri;

  // End shade: the lens ends darken inside 3 dp of the rim, scaled
  // by |normal.x|.
  float endShade = uEndShade * abs(normal.x) *
                   exp(-max(inset, 0.0) / kEndShadeReach);
  color *= (1.0 - endShade);

  // Glow-clash: sample the backdrop brightness at 5 points; when the
  // tint is much darker (light, contrast > 0) or much brighter (dark,
  // contrast < 0) than the backdrop, thicken the tint toward opaque.
  float clash = 0.0;
  if (uContrast != 0.0) {
    float l0 = dot(texture(uInput, uv).rgb, kLuma);
    float l1 = dot(texture(uInput, uv + vec2(6.0, 0.0) / uSize).rgb, kLuma);
    float l2 = dot(texture(uInput, uv - vec2(6.0, 0.0) / uSize).rgb, kLuma);
    float l3 = dot(texture(uInput, uv + vec2(0.0, 6.0) / uSize).rgb, kLuma);
    float l4 = dot(texture(uInput, uv - vec2(0.0, 6.0) / uSize).rgb, kLuma);
    float back = (l0 + l1 + l2 + l3 + l4) / 5.0;
    float tintLum = dot(uTint, kLuma);
    float diff = uContrast > 0.0 ? (back - tintLum) : (tintLum - back);
    clash = clamp((diff - 0.3) / 0.7, 0.0, 1.0);
  }
  float cover = uTintAlpha + (1.0 - uTintAlpha) * clash * abs(uContrast);
  color = mix(color, uTint, clamp(cover, 0.0, 1.0));

  // Rim highlight: top and bottom only, with a 4.5 dp tail scaled
  // by the rim width (uRimWidth 1.1), fading at the rounded corners.
  float rimBand = (1.0 - smoothstep(0.0, kRimTail * uRimWidth, inset)) *
                  abs(normal.y) * uRim;
  color = mix(color, vec3(1.0), clamp(rimBand, 0.0, 1.0));

  // 0.67 dp dark line just outside the edge: darkest at the sides
  // (|normal.x|^3), never taking more than kLineCap, floored at 22%
  // of the underlying colour.
  float line = (1.0 - smoothstep(0.0, kLine, abs(sdf))) *
               (uHairline * pow(abs(normal.x), 3.0) +
                uHairlineSide * (1.0 - pow(abs(normal.x), 3.0)));
  color *= 1.0 - min(line, kLineCap);
  color = max(color, vec3(0.0));

  // Touch glow: gaussian falloff around the finger, washed across
  // the whole pane.
  if (uGlowStrength > 0.0) {
    vec2 glowPos = vec2(uGlowX, uGlowY) * uSize;
    float d2 = dot(fragCoord - glowPos, fragCoord - glowPos);
    float glow = exp(-d2 / max(uGlowReach, 1.0)) * uGlowStrength;
    color += vec3(1.0) * glow;
    color = mix(color, vec3(1.0), uGlowWash * uGlowStrength * 0.06);
  }

  fragColor = vec4(color, 1.0);
}
