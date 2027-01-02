import {broadRadius,formExtinction} from './form-light-grid.js';
import {formMedium} from './form-medium.js';
// The transpiler and WebGL both need statically named 3D samplers. Build
// just the slots in use. The common case (no placements) has no form code.
const slots=(count,emit)=>Array.from({length:count},(_,i)=>emit(i)).join('');

// The atlas blur counts space outside a placement as open for its own
// ambient light. At a shadow receiver the same rays continue outside
// the box. Divide the blocked fraction by the in-bounds kernel weight.
const bankVisibility=/*glsl*/`
float bankVisibility(vec3 q,vec3 dims,vec3 scale,float wide){
  vec3 radius=min(dims-1.,floor(${broadRadius}.*scale*dims+.5));
  vec3 cell=clamp(q*dims-.5,vec3(0.),dims-1.);
  vec3 weight=(1.+min(cell,radius)+min(dims-1.-cell,radius))/(1.+radius*2.);
  return max(0.,1.-(1.-wide)/(weight.x*weight.y*weight.z));
}
`;

export function formField(count,shadow=false,layered=false){
  if(!count)return '';
  return /*glsl*/`
uniform highp sampler3D formLightGrid;
uniform vec4 formAtlas,formFade;
${shadow?'':'uniform vec4 formEdge;\nuniform float formRelief;\n'}${slots(count,i=>`${shadow?'':`uniform highp sampler3D formData${i};
uniform highp sampler3D formBounds${i};
uniform vec4 formGrain${i},formCells${i};
`}uniform vec4 formCentre${i},formScale${i},formMap${i};
uniform vec2 formTurn${i};
`)}
// Bearing is clockwise from -Z. Do not normalize the transformed ray:
// the slab parameters must remain world metres under non-uniform scale.
vec3 formLocal(vec3 p,vec2 turn,vec3 scale){
  return vec3(dot(p.xz,turn),p.y,p.z*turn.x-p.x*turn.y)*scale;
}
vec2 formInterval(vec3 p,vec3 dir){
  vec3 safe=mix(vec3(-1.),vec3(1.),step(vec3(0.),dir))/max(abs(dir),vec3(1.e-12));
  vec3 a=-p*safe;
  vec3 b=(vec3(1.)-p)*safe;
  vec3 lo=min(a,b),hi=max(a,b);
  return vec2(max(lo.x,max(lo.y,lo.z)),min(hi.x,min(hi.y,hi.z)));
}
vec4 formGrid(vec3 q,vec4 box){
  vec3 cell=clamp(q*box.xyz,vec3(.5),box.xyz-.5);
  cell.z+=box.w;
  vec4 v=textureLod(formLightGrid,cell*formAtlas.xyz,0.);
  return vec4((exp2(v.r*16.)-1.)/64.,v.g,v.b,(exp2(v.a*16.)-1.)/64.);
}
// A placement that is still forming casts only its share of the shadow.
vec4 formFaded(vec4 v,float fade){
  return vec4(v.r*fade,mix(vec2(1.),v.gb,fade),v.a*fade);
}
${shadow?`
// Ground receivers see the complete column in either direction along
// the projection, clipped at ground height.
float formColumn(vec3 p){
  float optical=0.;
  ${slots(count,i=>`
  vec3 pos${i}=formLocal(p-formCentre${i}.xyz,formTurn${i},formScale${i}.xyz)+.5;
  vec3 dir${i}=formLocal(sunDir,formTurn${i},formScale${i}.xyz);
  vec2 hit${i}=formInterval(pos${i},dir${i});
  if(sunDir.y>.00001)hit${i}.x=max(hit${i}.x,-p.y/sunDir.y);
  if(sunDir.y<-.00001)hit${i}.y=min(hit${i}.y,-p.y/sunDir.y);
  if(hit${i}.y>hit${i}.x)optical+=formGrid(pos${i}+dir${i}*hit${i}.x,formMap${i}).x*formFade.${'xyzw'[i]};
  `)}
  return optical;
}
`:`
${formMedium}${layered?bankVisibility:''}
// A form can reach the sides of its box. Fray it there, so that a visitor
// who comes round the side does not see where the volume ends.
float formFray(vec3 q,float edge){
  vec2 rim=min(q.xz,1.-q.xz);
  float room=min(rim.x,rim.y);
  if(room>=edge*2.2)return 1.;
  vec4 wide=textureLod(formNoise,q.zxy*vec3(1.9,.7,1.3)+.23,0.);
  vec4 fine=textureLod(formNoise,q.yzx*vec3(3.1,5.3,2.3)+.61,1.);
  float cut=edge*(.12+1.55*smoothstep(.3,.72,.62*wide.r+.38*fine.b));
  return smoothstep(cut,cut+.3*edge,room);
}
// Evaporation at the supercell's base leaves a low veil between scraps
// of denser water. Shear the noise in box space so it moves with the wall.
float formSkirt(vec3 q,float range){
  if(range>=1.08)return 1.;
  vec3 uv=vec3(q.x*4.43+q.z*.38-q.y*2.7,q.z*2.05,q.y*4.38+q.x*.47);
  vec4 eddy=textureLod(formNoise,uv,1.);
  float billow=.65*eddy.x+.35*eddy.y;
  float level=(q.y-.08)*5.4+billow+.62*(eddy.w-.44);
  float water=.001+.006*billow+.4*smoothstep(.65,1.02,level);
  // Fade optical thickness gradually as the box recedes past one width.
  float weight=(1.-smoothstep(.95,1.08,range))*(1.-smoothstep(.112,.165,q.y));
  return pow(water,weight);
}
// The first part of the solar path is marched with detail. The lookup
// starts *after* that part to avoid counting the first two samples twice.
// Other boxes intercept the light even when the point lies outside them.
vec4 formLighting(vec3 p,float footprint,float eye,vec4 centreWater){
  vec4 light=vec4(0.,1.,1.,0.);
  ${slots(count,i=>`
  vec3 pos${i}=formLocal(p-formCentre${i}.xyz,formTurn${i},formScale${i}.xyz)+.5;
  vec3 dir${i}=formLocal(sunDir,formTurn${i},formScale${i}.xyz);
  vec2 hit${i}=formInterval(pos${i},dir${i});
  vec4 sky${i}=vec4(0.,1.,1.,0.);
  if(pos${i}.y<1.&&pos${i}.x>0.&&pos${i}.x<1.&&pos${i}.z>0.&&pos${i}.z<1.){
    sky${i}=formFaded(formGrid(pos${i},formMap${i}),formFade.${'xyzw'[i]});
    light.a+=sky${i}.a;
  }
  if(hit${i}.y>max(0.,hit${i}.x)){
    float end=max(0.,hit${i}.x);
    vec4 farLight=vec4(0.,1.,1.,0.);
    float variation=0.;
    if(hit${i}.x<=0.){
      // Reuse the primary density, then take just two more probes.
      // The weights sum to one, with a first moment of half the chord.
      end=min(hit${i}.y,min(297.5,3.5/length(dir${i}*formCells${i}.xyz)));
      float mip=max(0.,log2(max(.001,footprint*128./formCells${i}.w)));
      float startMass=centreWater.${'xyzw'[i]};
      float mass=.08*startMass;
      for(int tap=0;tap<2;tap++){
        float f=tap==0?.25:.70;
        vec3 q=pos${i}+dir${i}*(end*f);
        vec4 block=textureLod(formBounds${i},q,0.);
        if(block.x<.50196){
          float profile=textureLod(formData${i},q,0.).x;
          if(profile>.001){
            float amount=formSample(q,formGrain${i},formScale${i}.w,profile,block,mip,eye);
            mass+=(tap==0?.32:.60)*amount;
          }
        }
      }
      variation=min(1.,24.*abs(startMass-mass));
      light.r+=mass*end*${formExtinction}*formCentre${i}.w;
    }
    if(end<hit${i}.y)farLight=formFaded(formGrid(pos${i}+dir${i}*end,formMap${i}),formFade.${'xyzw'[i]});
    // Exponentiating a filtered column underestimates transmission at
    // a grazing boundary. Limit this correction to varying densities
    // and partially transmitting columns. Preserve solid shadows.
    light.r+=farLight.r*(1.-.30*variation*max(0.,1.-.25*farLight.r));
    vec2 spread=hit${i}.x<=0.?sky${i}.gb:farLight.gb;${layered?`
    if(spread.y>0.&&spread.y<1.&&dot(centreWater,vec4(1.))==0.){
      vec3 entry=pos${i}+dir${i}*max(0.,hit${i}.x);
      spread.y=bankVisibility(entry,formMap${i}.xyz,formScale${i}.xyz,spread.y);
    }`:''}
    light.g*=spread.x;
    light.b*=spread.y;
  }
  `)}
  return light;
}
// A saturated core seen from within is an even grey. Real towers are
// stirred by dry air, so open rooms, walls and passing shreds around an
// eye inside one. The outside view never samples this field.
float formFold(vec3 p,bool fine,float level){
  vec4 wide=textureLod(formNoise,p.xzy/1390.+.31,0.);
  float wall=.64*wide.r+.36*wide.b;
  if(fine){
    vec4 fold=textureLod(formNoise,p.zxy/431.+.19*wide.gba,max(0.,level-1.));
    vec4 thread=textureLod(formNoise,p.yzx/113.+.23*fold.gbr,level+.1);
    wall+=.21*(fold.b-.46)+.1*(fold.r-.54)+.15*(thread.a-.46);
  }
  return wall;
}
float formShred(vec3 p,float level){
  vec4 bend=textureLod(formNoise,p/610.,0.);
  vec4 thread=textureLod(formNoise,p.yzx*vec3(2.1,1.,1.)/217.+.31*bend.rgb,level);
  return smoothstep(.5,.78,.5*thread.a+.5*bend.b);
}
// A span ends at the next entry or exit, including across nested boxes.
vec2 formEvent(float cursor,vec2 interval,vec2 state){
  if(interval.y<=interval.x||cursor>=interval.y)return state;
  if(cursor<interval.x)return vec2(min(state.x,interval.x),state.y);
  return vec2(min(state.x,interval.y),state.y+1.);
}
`}
`;
}

// A 2³ brick's filtered footprint fits within 1.5 sqrt(3) voxels.
// Interpolating centre distances is bounded by the RMS corner distance,
// with variance <= 3. Therefore sqrt(1.5² * 3 + 3) < 3.5 is sufficient.
// The encoded field and offline tracer retain the wider 4.5-voxel guard.
export const viewMargin=3.5;

// Split at each bank and box boundary. March both media in the same
// integral. An empty-space jump may never step past the next bank probe.
export function formSegments(count,layered=false){
  return /*glsl*/`
    vec2 bank=bounds.xy;
    if(cloud<=0.&&stormTiming.y<=0.&&vortexDisc.w<=0.)bank.y=bank.x;
    float bankRate=1./max(.0001,span);
    float limit=groundLimit(h);
    ${slots(count,i=>`
    vec3 localRay${i}=formLocal(ray,formTurn${i},formScale${i}.xyz);
    vec3 localEye${i}=formLocal(origin-formCentre${i}.xyz,formTurn${i},formScale${i}.xyz)+.5;
    vec2 box${i}=formInterval(localEye${i},localRay${i});
    box${i}.x=max(0.,box${i}.x);
    box${i}.y=formFade.${'xyzw'[i]}>0.?min(limit,box${i}.y):-1.;
    float metres${i}=1./max(.0000001,length(localRay${i}*formCells${i}.xyz));`)}
    // How deep the eye itself sits in a cloud. It starts a little outside,
    // so that a wall opens into shreds on the approach.
    float within=0.;
    ${slots(count,i=>`if(box${i}.y>0.&&box${i}.x<=0.){
      float gap=(textureLod(formBounds${i},localEye${i},0.).r*255.-110.)*.25/(formScale${i}.x*formCells${i}.x);
      within=max(within,(1.-smoothstep(-90.,210.,gap))*formFade.${'xyzw'[i]});
    }
    `)}
    float cursor=0.;
    // Both reduced targets use subpixel jitter. Cuts and exports set
    // jitter to zero and keep metre-scale strides throughout.
    float coneSpacing=jitter>0.&&jitter<1.?halfPixel*1.43:0.;
    float qualityStep=1.+.42*max(0.,6.-float(lightSteps));
    for(int part=0;part<${2*count+2};part++){
      if(trans<.008)break;
      vec2 edge=formEvent(cursor,bank,vec2(limit,0.));
      ${slots(count,i=>`edge=formEvent(cursor,box${i},edge);
      `)}
      float start=cursor;
      cursor=edge.x;
      if(cursor<=start)break;
      if(edge.y<=0.)continue;
      float width=cursor-start;
      bool inBank=start>=bank.x&&start<bank.y;
      bool inForm=!inBank||edge.y>1.5;
      float cell=width,nearEye=0.,samples=1.;
      if(inBank&&layerScale<=1.){
        float portion=sqrt((cursor-bank.x)*bankRate)-sqrt((start-bank.x)*bankRate);
        samples=max(1.,ceil(mix(width*bankRate,portion,focus)*float(steps)));
        cell=width/samples;
        nearEye=.94*(1.-smoothstep(0.,170.,start));
      }
      float growth=2.*nearEye*cell/samples;
      float bankStep=cell*(1.-nearEye)+.5*growth;
      if(inBank&&layerScale>1.){
        // Count cells in the same reciprocal coordinates used by the
        // unsplit bank. Re-entering after a form keeps its local rate.
        float depth=anchor+(start-bank.x);
        samples=max(1.,ceil(width/(unit*depth*(depth+width))));
        bankStep=projectedStride(depth,unit);
      }
      float bankLeft=bankStep;${layered?`
      // Bring in the longest cells first on a climb or a grazing ray.
      // Never rewind a span that contains a placed volume.
      float bankDetail=inBank&&!inForm&&layerScale>1.?overBank*smoothstep(.05,.15,-h):0.;
      float dryWidth=0.,fineStride=0.;`:''}
      // Keep one last step for each remaining bank cell.
      float reserve=inBank?samples-1.:0.;
      float frontEdge=start;
      // Only the coarse bank cells move on in motion. The fine steps of a
      // form have no visible pattern, and moving them would shimmer.
      float roam=step(1.,jitter);
      if(inBank)roam=max(roam,far);
      if(within>0.)roam=1.;
      float litAt=-100.,lightDepth=0.,ceiling=0.;
      vec4 sampledLight=vec4(0.,0.,0.,-1.);
      float denseStep=1.;
      vec4 weighted=vec4(0.),waterSum=vec4(0.);
      float sumWeight=0.,atLight=0.,formMass=0.;
      ${slots(count,i=>`bool activeBox${i}=start>=box${i}.x&&start<box${i}.y;
      `)}
      for(int i=0;i<1536;i++){
        if(frontEdge>=cursor||trans<.008)break;
        float stepSize=bankLeft;
        if(inForm){
          float adaptive=max(qualityStep*max(1.,.08*sqrt(frontEdge)),min(14.,coneSpacing*frontEdge));
          // A saturated interior has no moving silhouette. Take longer
          // steps there, keeping the minimum rate at all interfaces.
          float budget=(cursor-frontEdge)/max(1.,float(1536-i)-reserve);
          stepSize=min(bankLeft,max(budget,max(adaptive,denseStep)));
        }${layered?`else if(fineStride>0.)stepSize=min(stepSize,fineStride);`:''}
        stepSize=min(stepSize,cursor-frontEdge);
        float nearby=1.-smoothstep(70.,150.,frontEdge);
        float close=formRelief*(1.-smoothstep(120.,1100.,frontEdge));
        float phase=fract(n+jitter*max(roam,nearby));
        ${layered?'if(fineStride==0.)':''}phase=.054+.892*phase;
        float distance=frontEdge+stepSize*phase;
        vec4 local=vec4(0.);
        vec4 centreWater=vec4(0.);
        if(inForm){
          float skip=cursor-frontEdge;
          ${slots(count,i=>`
          if(activeBox${i}){
            vec3 q=localEye${i}+localRay${i}*distance;
            vec4 block=textureLod(formBounds${i},q,0.);
            float signedVoxels=(block.r*255.-110.)*.25;
            float sdf=signedVoxels-${viewMargin};
            skip=min(skip,sdf*metres${i});
            if(sdf<0.){
              float profile=textureLod(formData${i},q,0.).r;
              if(formEdge.${'xyzw'[i]}>0.)profile*=formFray(q,formEdge.${'xyzw'[i]});
              if(profile>.091*formScale${i}.w){
                float mip=max(0.,log2(max(.001,distance*halfPixel*128./formCells${i}.w)));
                float water=formSample(q,formGrain${i},formScale${i}.w,profile,block,mip,nearby+close);
                // Only supercells have a downwind stretch (grain.w).
                if(formGrain${i}.w>0.&&q.y<.165&&water>0.){
                  water*=formSkirt(q,length(origin-formCentre${i}.xyz)*formScale${i}.x);
                }
                centreWater.${'xyzw'[i]}=water;
                local+=water*formCentre${i}.w*vec4(1.,profile,2.*block.a-1.,max(0.,-signedVoxels));
              }
            }
          }`)}
          if(within>0.&&local.x>0.){
            float open=within*(1.-smoothstep(420.,1250.,distance));
            vec3 place=origin+flow+ray*distance;
            float level=log2(1.+distance*.011);
            float wall=smoothstep(.54,.645,formFold(place,true,level));
            float thin=mix(1.,.0006+.015*formShred(place,level)+.4*wall*wall,open);
            local*=thin;centreWater*=thin;
          }
          // Measured at a jittered point within the cell. The whole
          // proposed wider interval lies inside the safe radius.
          // Never average light across the gap left by a jump.
          if(skip>stepSize&&sumWeight==0.){
            stepSize=min(skip+stepSize*phase,min(cursor-frontEdge,bankLeft));
            distance=frontEdge+stepSize*phase;
          }
        }
        frontEdge+=stepSize;
        // A form can split one bank interval into many short
        // steps. Grow the next interval only after consuming this one.
        if(inBank){
          bankLeft-=stepSize;
          if(bankLeft<.005){
            reserve=max(0.,reserve-1.);
            if(layerScale>1.)bankStep=projectedStride(anchor+(frontEdge-bank.x),unit);
            else bankStep+=growth;
            bankLeft=bankStep;${layered?'fineStride=0.;':''}
          }
        }
        denseStep=(1.+4.*smoothstep(.65,.97,local.y))*(1.+1.6*within);
        if(within>0.)denseStep=max(denseStep,5.*within);
        // Outside a bank, combine up to four adjacent primary samples.
        // Each keeps its exact Beer weight. Evaluate the light once at
        // their opacity-weighted centre and flush at the span boundary.
        // Bank overlaps still integrate the two sources at every step.
        if(!inBank){
          if(local.x>.002){
            float opacity=1.-exp(-stepSize*local.x*${formExtinction});
            float piece=(1.-sumWeight)*opacity;
            weighted+=vec4(local.x,local.yzw/local.x)*piece;
            atLight+=distance*piece;
            sumWeight+=piece;
            waterSum+=centreWater*piece;
          }
          if(i%4!=3&&frontEdge<cursor&&i<1535)continue;
          if(sumWeight<=0.)continue;
          float invPiece=1./sumWeight;
          local=weighted*invPiece;
          local.yzw*=local.x;
          distance=atLight*invPiece;
          nearby=1.-smoothstep(70.,150.,distance);
          centreWater=waterSum*invPiece;
          formMass=sumWeight;
          sumWeight=0.;
          weighted=vec4(0.);
          waterSum=vec4(0.);
          atLight=0.;
        }`;
}
