import * as T from 'three';

// Only the atmospheric colour is accumulated, before buildings and foliage
// have been drawn. Depth is the extinction-weighted hit distance along the
// ray. A clear pixel is effectively at infinity, so its reprojection follows
// the camera rotation without inheriting the movement of a near cloud.
export const resolveShader=/*glsl*/`
precision highp float;
varying vec2 uvSky;
uniform sampler2D presentFrame,previousFrame;
uniform mat3 toPrevious,previousBasis;
uniform int scaledView;
uniform vec3 moved;
uniform vec2 oldLens,pixelSize,offset,scale;
uniform vec4 oldOffset;
uniform float retention,cloud,tracking,settle,wide,raised,soft;
vec4 tap(vec2 p){
  return texture2D(presentFrame,scale*clamp(p,pixelSize*.5,1.-pixelSize*.5));
}
// Average all nine strata around a traced pixel, then interpolate between
// pixel centres. In an enlarged target the plain taps fall between them
// and leave a comb.
vec4 strata(vec2 c){
  vec2 d=pixelSize*.6666667,p=(c+.5)*pixelSize;
  return .25*(tap(p+d)+tap(p-d)+tap(p+vec2(d.x,-d.y))+tap(p-vec2(d.x,-d.y)));
}
vec4 enlarged(vec2 p){
  vec2 g=p/pixelSize-.5,c=floor(g),f=g-c;
  return mix(mix(strata(c),strata(c+vec2(1.,0.)),f.x),
    mix(strata(c+vec2(0.,1.)),strata(c+1.),f.x),f.y);
}
void main(){
  // A still view averages subpixel samples in place. Undoing their
  // offset would blur the edges that this pass is here to clean up.
  vec2 p=uvSky-offset*pixelSize*(1.-step(.5,settle));
  vec4 now=tap(p);
  // Four bilinear taps at +/- 2/3 pixel average nine strata on a cut.
  // Widen the footprint during fast travel too. Otherwise the pattern
  // can show through the thin, backlit edge of a moving bank. Tall banks
  // are marched in long cells and need it at any speed.
  float bank=raised*smoothstep(.02,.23,cloud)*(retention<=0.?1.:max(tracking,wide));
  vec2 ds=pixelSize*(.5+bank/6.);
  vec4 s0=tap(p+vec2(ds.x,ds.y));
  vec4 s1=tap(p+vec2(-ds.x,ds.y));
  vec4 s2=tap(p-vec2(ds.x,ds.y));
  vec4 s3=tap(p-vec2(-ds.x,ds.y));
  // Transport the same footprint to a terrain receiver using depth.
  vec4 filtered=(s0+s1+s2+s3)*.25;
  if(settle>.5){
    // Start from the filtered frame and sharpen as the average fills up.
    // The first pass replaces the reduced picture that filled the wait.
    vec4 fresh=mix(filtered,now,min(1.,settle*.2));
    gl_FragColor=settle<1.5?fresh:mix(texture2D(previousFrame,uvSky),fresh,1./settle);
    return;
  }
  if(retention<=0.){
    vec4 cut=mix(now,scale.y<.99?enlarged(p):filtered,.38+.62*bank);
    gl_FragColor=vec4(cut.rgb,mix(now.a,cut.a,raised));
    return;
  }
  // Use the wider average on uncertain depth and distant cells.
  // Keep the detail on the face of a solid head.
  if(bank>0.){
    float highDepth=max(max(s0.a,s1.a),max(s2.a,s3.a));
    float lowDepth=min(min(s0.a,s1.a),min(s2.a,s3.a));
    float contrast=(highDepth-lowDepth)/max(500.,filtered.a);
    float scatter=max(smoothstep(.003,.084,contrast),.77*smoothstep(3600.,6000.,filtered.a));
    now=mix(now,filtered,bank*scatter);
  }
  // Inside a cloud every ray is random and nothing has an outline.
  if(soft>0.){
    vec4 round=enlarged(p)*.2;
    for(int k=0;k<8;k++){
      float a=float(k)*.7853982+.39;
      round+=.1*tap(p+pixelSize*(k%2==0?1.9:3.7)*vec2(cos(a),sin(a)));
    }
    now=mix(now,round,soft);
    filtered=mix(filtered,now,soft);
    s0=mix(s0,enlarged(p+ds*2.),soft);s1=mix(s1,enlarged(p+vec2(-ds.x,ds.y)*2.),soft);
    s2=mix(s2,enlarged(p-ds*2.),soft);s3=mix(s3,enlarged(p+vec2(ds.x,-ds.y)*2.),soft);
  }
  vec3 mean=filtered.rgb;
  vec3 low=min(min(s0.rgb,s1.rgb),min(s2.rgb,s3.rgb));
  vec3 high=max(max(s0.rgb,s1.rgb),max(s2.rgb,s3.rgb));
  // The lens transform carries rotation exactly. Translation is correct
  // at the measured cloud depth and tends to zero against clear sky.
  vec3 ray=normalize(toPrevious*vec3(uvSky*2.-1.,-1.));
  // Extinction distance is in world metres, even under a scaled rig.
  if(scaledView!=0)ray/=length(previousBasis*ray);
  vec3 prev=ray*now.a+moved;
  vec2 q=.5+(oldLens*prev.xy+oldOffset.zw*prev.yx)/max(.01,-prev.z)-oldOffset.xy;
  vec2 margin=min(q,1.-q);
  if(prev.z>=0.||min(margin.x,margin.y)<=0.){
    gl_FragColor=now;
    return;
  }
  vec4 history=texture2D(previousFrame,q);
  vec3 span=high-low;
  vec3 guard=span*.43+.056*mean+.009;
  vec3 limited=clamp(history.rgb,low-guard,high+guard);
  vec2 local=fract(p/pixelSize)-.5;
  float contribution=1.-smoothstep(.0,.62,dot(local,local));
  float miss=length(limited-history.rgb)/(length(mean)+.14);
  float reuse=retention-.167*contribution;
  reuse*=1.-.81*smoothstep(.031,.28,miss);
  // Very bright sources such as the small solar disc do not follow the wind.
  reuse*=1.-.75*smoothstep(1.7,5.1,max(now.r,history.r));
  // A soft edge seen against a different background has unreliable
  // parallax. Reject its history in proportion to the depth change.
  if(max(tracking,soft)>0.){
    float change=abs(history.a-now.a)/max(1.,max(now.a,history.a));
    reuse*=1.-max(.72*tracking,.5*soft)*smoothstep(.055,.4,change);
  }
  // Where a flash or a new edge leaves no history, hide the strata.
  float bare=bank*(1.-smoothstep(.3,.66,reuse));
  if(bare>0.)now.rgb=mix(now.rgb,enlarged(p).rgb,bare);
  float depth=mix(now.a,history.a,clamp(reuse,0.,.77));
  gl_FragColor=vec4(mix(now.rgb,limited,reuse),depth);
}`;

// settle: how many full-size passes a still view may average. Each pass is
// traced in strips of about 210 000 rays, one per frame. The picture on
// screen changes only after the last strip, so no seam is ever visible.
export function createSkyHistory(settle=0){
  const strip={index:0,count:1};
  // A fixed share of the target for every moving frame. The host may nudge
  // it in small steps: the average on screen keeps its size and carries on.
  let scale=null;
  let settled=0,open=false,stride=Math.max(1,Math.round(settle*.618));
  const divides=(a,b)=>b?divides(b,a%b):a;
  while(divides(stride,settle)>1)stride++;
  const view=new T.Matrix4(),oldView=new T.Matrix4(),world=new T.Matrix4();
  let charge=0,bow=0,scaled=false;
  const projection=new T.Matrix4(),horizon=new T.Color(),sun=new T.Vector3(),eye=new T.Vector3(),wind=new T.Vector3();
  const prevLens=new T.Vector2(),oldForward=new T.Vector3(),forward=new T.Vector3();
  const prevOffset=new T.Vector4(0,0,0,0);
  const weights=new T.Vector2(),groundWind=new T.Vector2();
  const timing=new T.Vector4(0,0,0,0),axis=new T.Vector4(0,0,0,0),disc=new T.Vector4(0,0,0,0),spin=new T.Vector4(0,0,0,0);
  const toPrevious=new T.Matrix3(),moved=new T.Vector3(),turn=new T.Matrix3();
  const samples=[[-.25,.25],[.25,-.25],[-.25,-.25],[.25,.25]];
  const resolve={
    presentFrame:{value:null},previousFrame:{value:null},
    toPrevious:{value:toPrevious},oldLens:{value:prevLens},oldOffset:{value:prevOffset},moved:{value:moved},
    previousBasis:{value:new T.Matrix3()},scaledView:{value:0},
    retention:{value:0},tracking:{value:0},settle:{value:0},wide:{value:0},raised:{value:0},soft:{value:0},scale:{value:new T.Vector2(1,1)},
  };
  const stats={first:0,reused:0,stationary:0,settling:0,traced:[0,0]};
  let time=-1,phase=0,mode=-1,noise,weather,cover,mist,night,evening,rain,snow,front,speed,previousKey;
  function prepare(camera,u,width,height,key,lightingChanged=false){
    const same=previousKey===key&&noise===u.cloudNoise.value&&weather===u.weatherFieldMap.value&&mode===u.mode.value;
    const shear=u.showerCell?.value.z>0?groundWind.distanceTo(u.groundWind.value):0;
    const dt=u.clock.value-time;
    const change=same?Math.max(
      sun.distanceTo(u.sunDir.value),weights.distanceTo(u.lightMix.value),Math.abs(u.cloud.value-cover),
      Math.abs(u.night.value-night),Math.abs(u.sunset.value-evening),Math.abs(u.haze.value-mist),
      // A distant storm lights a small part of the view. Follow its
      // flashes within the history instead of restarting the frame.
      Math.min((u.flashScale?.value??1)>1?.05:1,Math.abs((u.charge?.value??0)-charge)*.8),Math.abs(u.rainfall.value-rain),Math.abs(u.snowfall.value-snow),
      Math.abs((u.bow?.value??0)-bow),
      Math.abs(u.rainFront.value-front),Math.abs(u.airSpeed.value-speed)*.25,shear*.15
    ):Infinity;
    const lens=camera.projectionMatrix.elements,old=projection.elements;
    // Clip distances and the GL/GPU depth convention do not change sky
    // rays. A changed focal length, shift or skew does.
    const shift=Math.max(Math.abs(lens[8]-old[8]),Math.abs(lens[9]-old[9]),
      Math.abs(lens[1]-old[1]),Math.abs(lens[4]-old[4]));
    const still=same&&dt===0&&change===0&&(!u.stormTiming||timing.equals(u.stormTiming.value)&&axis.equals(u.stormAxis.value))&&
       (!u.vortexDisc||disc.equals(u.vortexDisc.value)&&spin.equals(u.vortexTurn.value))&&
       wind.equals(u.flow.value)&&horizon.equals(u.horizonColor.value)&&
       camera.matrixWorld.equals(world)&&shift<1.e-12&&
       Math.abs(lens[0]-old[0])<1.e-12&&Math.abs(lens[5]-old[5])<1.e-12;
    if(still&&(!lightingChanged||(settle&&mode===0))){
      // New light on a still view starts the average again and keeps the
      // current picture until its first pass is complete.
      if(lightingChanged){settled=0;open=false}
      if(open&&strip.index+1<strip.count){
        strip.index++;stats.settling--;
        return 'settle';
      }
      open=false;
      if(settled>=settle||mode!==0){stats.settling=0;stats.stationary++;return 'hold'}
      strip.index=0;strip.count=Math.max(1,Math.min(8,Math.round(width*height/210000)));
      open=true;
      // R2 sequence for the pixel. Along the ray visit equal strata, in an
      // order that spreads the early ones. Values from one upwards move the
      // samples on the whole ray, not just near the eye.
      const k=++settled;
      stats.settling=(settle-k+1)*strip.count-1;
      u.offset.value.set((.5+k*.7548776662)%1-.5,(.5+k*.5698402910)%1-.5);
      u.jitter.value=1+(k*stride%settle)/settle;
      resolve.settle.value=k;
      resolve.retention.value=resolve.tracking.value=0;
      u.pixelSize.value.set(1/width,1/height);resolve.scale.value.set(1,1);
      stats.traced[0]=width;stats.traced[1]=height;
      return 'settle';
    }
    settled=0;open=false;stats.settling=settle;
    strip.index=0;strip.count=1;
    resolve.wide.value=(u.layerScale?.value??1)>1?.75:0;
    resolve.settle.value=0;
    forward.setFromMatrixColumn(camera.matrixWorld,2);
    if(camera.scaled)forward.normalize();
    // A taller bank serves much longer tracking shots. Scale the
    // allowable translation with its physical depth. A teleport
    // or a new lens still uses the full target.
    const travel=eye.distanceToSquared(u.origin.value);
    const reach=6+12*((u.layerScale?.value??1)-1);
    const valid=same&&mode===0&&dt>0&&dt<.19&&change<.058&&wind.distanceToSquared(u.flow.value)<9&&
      travel<reach*reach&&forward.dot(oldForward)>.925&&
      shift<.25&&Math.abs(lens[5]/old[5]-1)<.13&&Math.abs(lens[0]/old[0]-1)<.13;
    if(valid){
      turn.setFromMatrix4(oldView);
      view.multiplyMatrices(oldView,camera.matrixWorld);
      toPrevious.setFromMatrix4(view);
      if(camera.asymmetric)toPrevious.multiply(camera.rayBasis);
      const e=toPrevious.elements;
      for(let j=0;j<3;j++){e[j]/=lens[0];e[3+j]/=lens[5]}
      prevLens.set(old[0]*.5,old[5]*.5);
      prevOffset.set(old[8]*.5,old[9]*.5,old[4]*.5,old[1]*.5);
      resolve.scaledView.value=scaled?1:0;
      if(scaled)resolve.previousBasis.value.setFromMatrix4(world);
      moved.copy(u.origin.value).sub(eye).add(u.flow.value).sub(wind).applyMatrix3(turn);
      resolve.retention.value=Math.max(.56,.928-change*3.1-dt*.43-.11*T.MathUtils.smoothstep(travel,36,900));
      u.offset.value.fromArray(samples[phase%4]);
      phase++;
      u.jitter.value=(phase*.61803398875)%1;
      stats.reused++;
    }else{
      phase=0;
      resolve.retention.value=0;
      u.offset.value.set(0,0);
      // Too small to move a sample. It selects the coarser steps that
      // belong to a reduced target.
      u.jitter.value=settle?1.e-5:0;
      stats.first++;
    }
    const rapid=valid&&travel>=36;
    resolve.tracking.value=rapid?T.MathUtils.smoothstep(travel,36,103):0;
    // With a refinement to follow, a cut is a quick, reduced frame.
    const ratio=valid?(scale??(rapid?.6:.5)):settle&&u.mode.value===0?.6:1;
    const w=Math.ceil(width*ratio),h=Math.ceil(height*ratio);
    u.pixelSize.value.set(1/w,1/h);resolve.scale.value.set(w/width,h/height);
    stats.traced[0]=w;stats.traced[1]=h;
    if(!valid)return 'first';
    return rapid&&scale===null?'rapid':'motion';
  }
  function save(camera,u,key){
    eye.copy(u.origin.value);sun.copy(u.sunDir.value);wind.copy(u.flow.value);
    weights.copy(u.lightMix.value);
    if(u.groundWind)groundWind.copy(u.groundWind.value);
    oldView.copy(camera.matrixWorldInverse);
    oldForward.copy(forward);
    scaled=camera.scaled;
    world.copy(camera.matrixWorld);projection.copy(camera.projectionMatrix);
    horizon.copy(u.horizonColor.value);
    charge=u.charge?.value??0;
    bow=u.bow?.value??0;
    if(u.vortexDisc){disc.copy(u.vortexDisc.value);spin.copy(u.vortexTurn.value)}
    if(u.stormTiming){timing.copy(u.stormTiming.value);axis.copy(u.stormAxis.value)}
    time=u.clock.value;mode=u.mode.value;noise=u.cloudNoise.value;weather=u.weatherFieldMap.value;
    cover=u.cloud.value;mist=u.haze.value;night=u.night.value;evening=u.sunset.value;
    rain=u.rainfall.value;snow=u.snowfall.value;
    front=u.rainFront.value;speed=u.airSpeed.value;
    previousKey=key;
  }
  return {resolve,stats,strip,prepare,save,set scale(value){scale=value},invalidate:()=>{previousKey=undefined}};
}
