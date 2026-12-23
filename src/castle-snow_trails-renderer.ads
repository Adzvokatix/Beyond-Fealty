--  Only the world shader reads the cache. Figures, foliage, water,
--  backs of steps and the low-detail map keep their own shading.
package Castle.Snow_Trails.Renderer is
   Enabled : Boolean := False;   --  fixed before shader compilation
   procedure Bind;
   procedure Report;

   LF : constant Character := ASCII.LF;
   Shader : constant String :=
     "#ifdef SNOW_TRAILS" & LF &
     "layout(std430, binding = 15) readonly buffer Trails { uint page[65536]; uint tracks[]; };" & LF &
     "float snow_sample(ivec2 p, uint row) {" & LF &
     "  if (any(lessThan(p, ivec2(0))) || any(greaterThanEqual(p, ivec2(32768)))) return 0.0;" & LF &
     "  uint tile = page[(p.y >> 7) * 256 + (p.x >> 7)];" & LF &
     "  if (tile == 0u) return 0.0;" & LF &
     "  ivec2 b = (p >> 2) & 31;" & LF &
     "  uint i = (tile - 1u) * 5120u + uint((b.y * 32 + b.x) * 5);" & LF &
     "  if (tracks[i] != row) return 0.0;" & LF &
     "  uint line = tracks[i + 1u + uint(p.y & 3)];" & LF &
     "  return float((line >> ((p.x & 3)*8)) & 255u) / 255.0;" & LF &
     "}" & LF &
     --  Bilinear wear plus its two slopes from the same four reads.
     --  Look up each neighbour separately across a page or step.
     "vec3 snow_press(vec3 world) {" & LF &
     "  vec2 uv = world.xy * 16.0 - vec2(0.5);" & LF &
     "  ivec2 p = ivec2(floor(uv)); vec2 f = fract(uv);" & LF &
     "  uint h = uint(round(world.z * 4.0));" & LF &
     "  float a = snow_sample(p, h);" & LF &
     "  float b = snow_sample(p + ivec2(1,0), h);" & LF &
     "  float c = snow_sample(p + ivec2(0,1), h);" & LF &
     "  float d = snow_sample(p + ivec2(1,1), h);" & LF &
     "  return vec3(mix(mix(a,b,f.x),mix(c,d,f.x),f.y), mix(b-a,d-c,f.y), mix(c-a,d-b,f.x));" & LF &
     "}" & LF &
     "#endif" & LF;

   Shade : constant String :=
     "#ifdef SNOW_TRAILS" & LF &
     "    float trail_fade = 1.0 - smoothstep(24.0, 31.5, length(v_world.xy - u_focus.xy));" & LF &
     "    if (v_face == 4 && v_lod == 0 && trail_fade > 0.0 && coat > 0.0 && in_set(u_ground, f_mat) && fb < 0.55) {" & LF &
     "      vec3 mark = snow_press(v_world) * trail_fade * (1.0 - smoothstep(0.20, 0.55, fb));" & LF &
     "      float packed_snow = smoothstep(0.035, 0.15, snow);" & LF &
     "      coat *= 1.0 - mix(0.98, 0.05, packed_snow) * smoothstep(0.01, 0.58, mark.x);" & LF &
     "      mantle -= vec3(0.36,0.30,0.21) * packed_snow * mark.x;" & LF &
     "      sun = max(0.0, sun + dot(u_lamp.xy, mark.yz) * packed_snow * coat * 0.42);" & LF &
     "    }" & LF &
     "#endif" & LF;
end Castle.Snow_Trails.Renderer;
