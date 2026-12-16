#include <flutter/runtime_effect.glsl>

uniform vec2 size;
uniform vec2 uvScale;
uniform float phase;
uniform sampler2D cover;
out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / size;
  vec2 delta = uv - .5;
  vec2 corner = abs(delta) - .43;
  float edge = length(max(corner, .0)) + min(max(corner.x, corner.y), 0.) - .07;
  float bevel = 1. - smoothstep(0., .069, -edge);
  vec2 direction = normalize(delta + vec2(.00001));
  float reflection = .5 + .5 * cos(2. * atan(direction.y, direction.x) + phase);
  vec2 bent = clamp(uv - direction * bevel * .021, .002, .998);
  vec2 point = (bent - .5) * uvScale + .5;
  vec3 art = texture(cover, point).rgb;
  art.r = texture(cover, point - direction * bevel * .003).r;
  art.b = texture(cover, point + direction * bevel * .003).b;
  art += vec3(.83,.87,1.) * bevel * bevel * (.04 + pow(reflection, 3.) * .13);
  fragColor = vec4(art, 1.);
}
