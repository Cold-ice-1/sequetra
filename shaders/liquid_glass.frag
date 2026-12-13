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
//   uShapeOrigin shape top-left within the input texture (physical px)
//   uShapeSize   shape size (physical px); zero retains legacy input sizing
//   uShapeTransform local-to-input affine linear transform (row-major)
#include <flutter/runtime_effect.glsl>

// ImageFilter.shader overwrites the first vec2 with its input texture size.
uniform vec2 uSize;
uniform float uRadius;
uniform vec3 uTint;
uniform float uTintStrength;
uniform float uRefraction;
uniform float uRim;
uniform float uHighlightX;
uniform float uHighlightStrength;
uniform vec2 uShapeOrigin;
uniform vec2 uShapeSize;
uniform vec4 uShapeTransform; // row-major local-to-input linear transform
uniform sampler2D uInput; // backdrop (bound by the engine for ImageFilter)

out vec4 fragColor;

float roundedRectSdf(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 fragCoord = FlutterFragCoord();
  bool hasShape = uShapeSize.x > 0.0 && uShapeSize.y > 0.0;
  vec2 shapeSize = hasShape ? uShapeSize : uSize;
  vec2 rel = fragCoord - (hasShape ? uShapeOrigin : vec2(0.0));
  float a = uShapeTransform.x, b = uShapeTransform.y;
  float c = uShapeTransform.z, d = uShapeTransform.w;
  float determinant = a * d - b * c;
  bool transformed = hasShape && abs(determinant) > 0.000001;
  vec2 shapeCoord = transformed
      ? vec2(d * rel.x - b * rel.y, -c * rel.x + a * rel.y) / determinant
      : rel;
  vec2 centered = shapeCoord - shapeSize * 0.5;
  float sdf = roundedRectSdf(centered, shapeSize * 0.5, uRadius);

  // Wider refraction band than v1 (2 radii) so the bend stays visible
  // over real, textured content — not just at a hairline edge.
  float edge = smoothstep(-max(uRadius * 2.0, 1.0), 0.0, sdf);
  float e = 1.25;
  float gx = roundedRectSdf(centered + vec2(e, 0.0), shapeSize * 0.5, uRadius) -
             roundedRectSdf(centered - vec2(e, 0.0), shapeSize * 0.5, uRadius);
  float gy = roundedRectSdf(centered + vec2(0.0, e), shapeSize * 0.5, uRadius) -
             roundedRectSdf(centered - vec2(0.0, e), shapeSize * 0.5, uRadius);
  vec2 grad = vec2(gx, gy);
  float gl = length(grad);
  if (gl > 0.0001) grad /= gl;

  // Refraction gathers samples toward the interior (magnifying feel)
  // and peaks inside the edge band.
  vec2 offset = -grad * edge * uRefraction;
  if (transformed) offset = vec2(a * offset.x + b * offset.y,
                                 c * offset.x + d * offset.y);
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
  float uvx = shapeCoord.x / shapeSize.x;
  float uvy = shapeCoord.y / shapeSize.y;
  float streak = exp(-pow((uvx - uHighlightX) * 3.2, 2.0));
  float topLight = pow(1.0 - uvy, 2.0) * 0.10;
  color += (streak * (0.05 + edge * 0.13) + topLight * edge) *
           uHighlightStrength;

  // Rim light hugging the contour.
  float rim = (1.0 - smoothstep(0.0, 3.0, abs(sdf + 0.75))) * uRim;
  color += rim * vec3(1.0);

  fragColor = vec4(color, 1.0);
}
