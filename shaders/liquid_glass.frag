// Xushi liquid-glass backdrop effect (original implementation).
//
// Samples the backdrop through a rounded-rect SDF: only an edge band is
// refracted (pushed toward the rect interior along the SDF gradient), the
// rim catches a soft highlight, and the body gets a gentle saturation lift.
// Written from the underlying optics (SDF + gradient), not copied from any
// existing shader.

#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;        // effect region size in px
uniform float uRadius;     // corner radius in px
uniform vec4 uTint;        // rgb tint, a = tint strength 0..1
uniform float uRefraction; // edge refraction depth in px (signed)
uniform float uRim;        // rim highlight strength 0..1
uniform sampler2D uInput;  // backdrop (bound by the engine for ImageFilter)

out vec4 fragColor;

// Signed distance to a centered rounded rect.
float roundedRectSdf(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - (halfSize - vec2(radius));
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / uSize;
  vec2 centered = frag - uSize * 0.5;
  float sdf = roundedRectSdf(centered, uSize * 0.5, uRadius);

  // Edge band: 0 deep inside, 1 at the border. Refraction lives only here.
  float band = 1.0 - smoothstep(-uRadius * 1.6, 0.0, sdf);
  float edge = pow(band, 2.0);

  // SDF gradient (numeric) points outward; refract inward along it.
  vec2 e = vec2(1.25, 0.0);
  vec2 grad = normalize(vec2(
      roundedRectSdf(centered + e.xy, uSize * 0.5, uRadius) -
          roundedRectSdf(centered - e.xy, uSize * 0.5, uRadius),
      roundedRectSdf(centered + e.yx, uSize * 0.5, uRadius) -
          roundedRectSdf(centered - e.yx, uSize * 0.5, uRadius)) +
      vec2(1e-5));

  vec2 offsetPx = -grad * (uRefraction * edge);
  vec4 color = texture(uInput, uv + offsetPx / uSize);

  // Slight chromatic split inside the band: red/blue drift apart tangentially.
  vec2 tangent = vec2(-grad.y, grad.x);
  vec2 split = tangent * (edge * 1.5) / uSize;
  color.r = texture(uInput, uv + offsetPx / uSize + split).r;
  color.b = texture(uInput, uv + offsetPx / uSize - split).b;

  // Saturation lift so the glass reads alive over flat backgrounds.
  float luma = dot(color.rgb, vec3(0.299, 0.587, 0.114));
  color.rgb = mix(vec3(luma), color.rgb, 1.12);

  // Tint, then a rim that brightens toward the top edge of the band.
  color.rgb = mix(color.rgb, uTint.rgb, uTint.a);
  float rimLine = smoothstep(2.5, 0.0, abs(sdf + 0.75));
  float topBias = clamp(0.5 - centered.y / uSize.y, 0.0, 1.0);
  color.rgb += vec3(1.0) * rimLine * uRim * (0.35 + 0.65 * topBias);

  fragColor = color;
}
