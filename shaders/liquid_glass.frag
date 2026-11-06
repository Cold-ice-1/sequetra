#version 460 core
// Sequetra liquid glass — original implementation.
//
// Rounded-rect SDF field over the element's own rect. Inside the edge
// band the backdrop is sampled with an SDF-gradient offset (refraction),
// a tangential chromatic split, a saturation lift, a specular streak
// whose position is driven by uHighlightX (the dock feeds it from lens
// velocity/press state), and a bright rim line on the SDF iso-contour.
//
// Uniforms (set from Dart, physical pixels where spatial):
//   uSize        input texture size, supplied by ImageFilter.shader
//   uRadius      corner radius * devicePixelRatio
//   uTint        tint color (rgb)
//   uTintStrength
//   uRefraction  max refraction offset at the edge (physical px)
//   uRim         rim light strength
//   uHighlightX  specular streak center, 0..1 across the element
//   uHighlightStrength
#include <flutter/runtime_effect.glsl>

// ImageFilter.shader overwrites the first vec2 with its input texture size.
// The current shape calculation also treats it as the lens size; these can
// differ. See the opt-in translation regression in glass_filter_update_test.
uniform vec2 uSize;
uniform float uRadius;
uniform vec3 uTint;
uniform float uTintStrength;
uniform float uRefraction;
uniform float uRim;
uniform float uHighlightX;
uniform float uHighlightStrength;
uniform sampler2D uInput; // backdrop (bound by the engine for ImageFilter)

out vec4 fragColor;

float roundedRectSdf(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 fragCoord = FlutterFragCoord();
  vec2 centered = fragCoord - uSize * 0.5;
  float sdf = roundedRectSdf(centered, uSize * 0.5, uRadius);

  // Wider refraction band than v1 (2 radii) so the bend stays visible
  // over real, textured content — not just at a hairline edge.
  float edge = smoothstep(-max(uRadius * 2.0, 1.0), 0.0, sdf);
  float e = 1.25;
  float gx = roundedRectSdf(centered + vec2(e, 0.0), uSize * 0.5, uRadius) -
             roundedRectSdf(centered - vec2(e, 0.0), uSize * 0.5, uRadius);
  float gy = roundedRectSdf(centered + vec2(0.0, e), uSize * 0.5, uRadius) -
             roundedRectSdf(centered - vec2(0.0, e), uSize * 0.5, uRadius);
  vec2 grad = vec2(gx, gy);
  float gl = length(grad);
  if (gl > 0.0001) grad /= gl;

  // Refraction gathers samples toward the interior (magnifying feel)
  // and peaks inside the edge band.
  vec2 offset = -grad * edge * uRefraction;
  float split = edge * 2.2;
  vec2 uv = fragCoord / uSize;
  vec3 color;
  color.r = texture(uInput, uv + offset * (1.0 + split * 0.02) / uSize).r;
  color.g = texture(uInput, uv + offset / uSize).g;
  color.b = texture(uInput, uv + offset * (1.0 - split * 0.02) / uSize).b;

  float lum = dot(color, vec3(0.299, 0.587, 0.114));
  color = mix(vec3(lum), color, 1.14);
  color = mix(color, uTint, uTintStrength);

  // Specular streak: a soft vertical light whose center the caller
  // moves with the interaction (lens velocity / press), strongest near
  // the edge band and the top of the element.
  float uvx = fragCoord.x / uSize.x;
  float uvy = fragCoord.y / uSize.y;
  float streak = exp(-pow((uvx - uHighlightX) * 3.2, 2.0));
  float topLight = pow(1.0 - uvy, 2.0) * 0.10;
  color += (streak * (0.05 + edge * 0.13) + topLight * edge) *
           uHighlightStrength;

  // Rim light hugging the contour.
  float rim = (1.0 - smoothstep(0.0, 3.0, abs(sdf + 0.75))) * uRim;
  color += rim * vec3(1.0);

  fragColor = vec4(color, 1.0);
}
