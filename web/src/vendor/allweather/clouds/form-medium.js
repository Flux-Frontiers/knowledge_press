// Shared by the live march and the offline transport reference. The
// coordinate is attached to the placement, including the stretched ice.
export const formMedium=/*glsl*/`
uniform highp sampler3D formNoise;
vec3 grainPosition(vec3 q,vec4 tiles){
  vec3 uv=(q-.5)*tiles.xyz;
  // Stretch downwind of the updraft. Varying the horizontal scale with
  // height instead would flatten the noise at the top of a tall tower.
  float wake=max(0.,q.x-.43);
  uv.x-=tiles.x*tiles.w*wake*wake/(.098+wake);
  return vec3(.83*uv.x+.47*uv.z-.35*uv.y,.72*uv.y+.64*uv.x+.21*uv.z,
    .87*uv.z-.45*uv.x+.33*uv.y);
}
float formErosion(float profile,vec4 block,float amount,vec4 grain,float nearWeight){
  // Let the outermost caps keep their curvature. Introduce the short
  // wavelengths in the interior, not at every change of silhouette.
  float inside=sqrt(sqrt(profile));
  float high=smoothstep(.53,.98,inside);
  float roundness=mix(grain.x,grain.y,high);
  float fibres=mix(grain.z,grain.w,.29+.57*high);
  float keep=mix(fibres,roundness,block.y);
  float fold=abs(2.*abs(2.*keep-1.)-1.);
  keep+=nearWeight*.115*(fold-.5);
  float cut=amount*clamp((1.-keep)*mix(.64,.43,block.y)+.026,.091,.68);
  float remapped=clamp((profile-cut)/(1.-cut),0.,1.);
  // Thin ice has a sharp optical boundary but less material per metre.
  float scale=block.z;
  return scale*pow(remapped*scale,.30+.30*scale);
}
float formSample(vec3 q,vec4 tiles,float amount,float profile,vec4 block,float level,float nearWeight){
  vec4 grain=textureLod(formNoise,grainPosition(q,tiles),level);
  return formErosion(profile,block,amount,grain,nearWeight);
}
`;
