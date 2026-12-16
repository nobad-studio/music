#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 resolution;
uniform float phase;
uniform vec4 crop;
uniform sampler2D art;
out vec4 fragColor;
void main() {
  vec2 uv = FlutterFragCoord().xy / resolution;
  vec2 p = uv - .5;
  vec2 q = abs(p) - vec2(.418);
  float sd = length(max(q,0.)) + min(max(q.x,q.y),0.) - .082;
  float depth = max(-sd,0.);
  float edge = 1. - smoothstep(0.,.063,depth);
  vec2 n = normalize(p + vec2(.00001));
  float theta = atan(n.y,n.x);
  float sweep = .5+.5*cos(2.*theta+phase);
  vec2 v = clamp(uv-n*edge*(.018+.008*sweep),.002,.998);
  vec2 st = crop.xy+v*crop.zw;
  vec3 color = texture(art,st).rgb;
  color.r = texture(art,st-n*edge*.004*crop.zw).r;
  color.b = texture(art,st+n*edge*.004*crop.zw).b;
  color += edge*edge*(.025+.18*pow(sweep,3.));
  color += vec3(.72,.82,1.)*(1.-smoothstep(0.,.005,depth))*(.14+.50*sweep);
  fragColor = vec4(color,1.);
}
