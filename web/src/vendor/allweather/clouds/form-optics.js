// Intensities use a phase function whose spherical *mean* is one. The
// radiometric conversion into scene units happens after this transport.
// Keep the two indirect responses separate for offline error measurements.
export const cloudLobes=/*glsl*/`
float cloudLobe(float cosine,float g){
  float v=1.+g*g-2.*g*cosine;
  return (1.-g*g)/(v*sqrt(v));
}
float firstPhase(float cosine){
  return .87*cloudLobe(cosine,.765)+.13*cloudLobe(cosine,-.295);
}
`;
export const formPhase=cloudLobes+/*glsl*/`
float formDirect(float phase,float optical){
  return .995*phase*exp(-optical);
}
`;
export const formOptics=formPhase+/*glsl*/`
vec2 formIndirect(vec4 physical,vec4 light,float cosine,float elevation,float up){
  float profile=physical.y;
  float slope=physical.z;
  float depth=light.r;
  float narrow=light.g;
  float broad=light.b;
  float roof=light.a;
  float forward=max(cosine,0.);
  float inner=profile*(.64+.36*smoothstep(0.,2.8,physical.w));
  // Angular spreading with successive collisions lets forward-scattered
  // light reach the observer even through an optically thick sunward core.
  float gain=1.-.30*forward*forward;
  float reach=exp(-depth*gain*.288*(1.-.429*inner));
  float probability=1.-exp(-14.*profile);
  // Illumination from a neighbouring head requires both a bright
  // neighbourhood and scattering material along the local light path.
  float scatter=1.-narrow;
  float supply=.369+2.07*physical.x+1.024*(1.-broad)+.084*up+
    elevation*(.495*slope+.516*scatter);
  float local=probability*max(.04,supply)*(1.+.858*pow(forward,7.42))*reach;
  float neighbours=.307*broad*scatter;
  float exposed=.5+.5*slope;
  float sky=sqrt(max(0.,1.-profile))*exp(-.205*roof);
  float ambient=(.176+.558*exposed+.096*broad+.025*up)*exp(-.0063*roof)+sky*.13*(1.+up);
  return vec2(local+neighbours,ambient);
}
`;

export function formColour(atmosphere,layered){
  return /*glsl*/`
${atmosphere?'':'uniform float groundAlbedo;'}
vec3 lightForm(vec3 p,vec4 physical,vec4 light,float mu,float phase,float rise,float h,float sunGain${atmosphere&&layered?',float lowerView':''}){
  float direct=formDirect(phase,light.x);
  vec2 response=formIndirect(physical,light,mu,rise,h);
  ${atmosphere?`float z=clamp(p.y*.001,0.,80.);
  float solarUp=dot(solarDir,skyAxis);
  vec3 beam=airSunAt(z,solarUp)*(airGain*.07957747);
  vec3 diffuse=airSoftAt(z,solarUp)*airGain+skyDiffuse*.5;`:`vec3 beam=cloudBeam;
  vec3 diffuse=skyDiffuse;`}
  float energy=sunGain${layered?'*exp(-2.36*midCover)':''};
  // Convert the directional term into radiance using the incident
  // beam. The downward-facing surface sees reflected irradiance from
  // the ground as well as the sky through the surrounding cloud.
  float down=smoothstep(.04,.77,-physical.z);
  float exposed=down*(1.-exp(-light.a*.32));
  vec3 reflected=(beam*(energy*4.*max(0.,rise))+.54*diffuse)*groundAlbedo;${atmosphere&&layered?`
  if(lowerView>0.){
    // A shadowed wall sees more than the open sky. The broad beam
    // estimates light scattered back from nearby sunlit cloud. Distance
    // must not enter here: only the air in between depends on it.
    vec3 fill=.5*reflected+.25*horizonColor+.25*broadBeam;
    diffuse=mix(diffuse,fill,.12*lowerView*smoothstep(1.,6.,light.r));
  }`:''}
  vec3 lit=beam*(energy*(direct+response.x)*.75)+diffuse*(response.y*(1.-.24*exposed));
  lit+=reflected*(.36*exposed);
  vec3 lunar=horizonColor*response.y+vec3(.024,.037,.067)*lightMix.y*(direct+response.x);
  return mix(lit,lunar,night);
}
`;
}
