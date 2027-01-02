import * as T from 'three';
import {prepareVolumeGL} from '../gpu/volume.js';
import {prepareCloudTexture} from './field.js';
import {quadShader,traceClouds,makeCloudTrace,createCloudPass,isCalm} from './march.js';
import {nextTask} from './preparation.js';
import {createAirVolume,airFragment} from './atmosphere.js';
import {skyLighting,nightHorizon} from './illumination.js';
import {createCloudShadow} from './shadows.js';
import {createSkyHistory,resolveShader} from './history.js';
import {createSkyLens,skyScreen,skyDisplay} from './lens.js';
import {createFormSet} from './forms.js';
import {renderPanorama} from './panorama.js';


const settings={
  low:{height:216,steps:24,lights:3},
  medium:{height:432,steps:48,lights:5},
  high:{height:768,steps:76,lights:6},
};

export function webglPass(uniforms,fragmentShader,vertexShader=quadShader){
  const material=new T.ShaderMaterial({depthWrite:false,depthTest:false,uniforms,vertexShader,fragmentShader});
  const quad=new T.Mesh(new T.PlaneGeometry(2,2),material);
  quad.frustumCulled=false;
  return quad;
}
export const webglTarget=options=>new T.WebGLRenderTarget(1,1,options);

// In WebGL, setRenderTarget restores a target's own rectangles, losing
// overrides set afterwards with setViewport and setScissor. Renderer getters
// return the logical canvas values. Inspect actual scissor state only when
// the two possible rectangles differ. No attachment is read back.
function rasterState(renderer){
  const viewport=new T.Vector4(),scissor=new T.Vector4(),device=new T.Vector4(),actual=new T.Vector4();
  let overrideView,overrideClip,overrideTest,test;
  function save(target){
    overrideView=overrideClip=overrideTest=false;
    test=renderer.getScissorTest?.()??false;
    if(!renderer.isWebGLRenderer){
      if(test)renderer.setScissorTest(false);
      return;
    }
    const ratio=renderer.getPixelRatio();
    renderer.getViewport(viewport);
    renderer.getCurrentViewport(actual);
    overrideView=!actual.equals(target?.viewport??device.copy(viewport).multiplyScalar(ratio).floor());
    renderer.getScissor(scissor);
    device.copy(scissor).multiplyScalar(ratio);
    const expected=target?.scissor??actual.copy(device).floor();
    if(!device.round().equals(expected)){
      const gl=renderer.getContext();
      overrideClip=!device.fromArray(gl.getParameter(gl.SCISSOR_BOX)).equals(expected);
    }
    if(target&&test!==target.scissorTest){
      const gl=renderer.getContext();
      overrideTest=gl.isEnabled(gl.SCISSOR_TEST)===test;
    }
  }
  function restore(){
    if(overrideView)renderer.setViewport(viewport);
    if(overrideClip)renderer.setScissor(scissor);
    if(overrideTest||(!renderer.isWebGLRenderer&&test))renderer.setScissorTest(test);
  }
  // Restore immediately, even when the draw starts an asynchronous read.
  return function offscreen(draw){
    const old=renderer.getRenderTarget(),face=renderer.getActiveCubeFace(),mip=renderer.getActiveMipmapLevel();
    const xr=renderer.xr.enabled,mrt=renderer.getMRT?.();
    save(old);
    renderer.xr.enabled=false;
    try{
      if(mrt)renderer.setMRT(null);
      return draw();
    }finally{
      renderer.xr.enabled=xr;
      if(mrt)renderer.setMRT(mrt);
      renderer.setRenderTarget(old,face,mip);
      restore();
    }
  };
}

export async function createVolumeSky(scene,camera,renderer,shared,fields,backend=null,tables=null,initialForms=[],network='',settle=0,staged=false){
  const makePass=backend?.makePass??webglPass;
  const target=()=> (backend?.target??webglTarget)({
    type:T.HalfFloatType,depthBuffer:false,stencilBuffer:false
  });
  const field=prepareCloudTexture(fields),lighting=skyLighting(fields),horizon=new T.Color();
  const midnight=new T.Color().fromArray(nightHorizon);
  if(!backend)prepareVolumeGL(renderer,field.volume.value);
  const uniforms={
    broadBeam:{value:new T.Color()},baseBeam:{value:new T.Color()},crestBeam:{value:new T.Color()},
    airColumn:{value:new T.Matrix3()},returnDepth:{value:new T.Vector3()},bankScreen:{value:new T.Vector4()},
    aerosolReturn:{value:new T.Vector3()},
    midPaths:{value:new T.Matrix3()},icePaths:{value:new T.Matrix3()},
    cloudBeam:{value:new T.Color()},middleBeam:{value:new T.Color()},iceBeam:{value:new T.Color()},skyDiffuse:{value:new T.Color()},
    groundAlbedo:{value:fields.groundAlbedo},
    fairDay:{value:0},aureole:{value:310},
    sheetDepth:{value:0},clearLoss:{value:new T.Vector3()},airGain:{value:1},airNight:{value:0},
    rainfall:{value:0},snowfall:{value:0},rainFront:{value:0},airSpeed:{value:1},
    solarDir:shared.sunDir,moonDir:{value:new T.Vector3(.45,.65,-.5).normalize()},
    lightMix:{value:new T.Vector2(1,0)},
    ...shared,
    weatherFieldMap:{value:field.coverage},cloudNoise:field.volume,daylightAir:field.daylight,
    origin:{value:new T.Vector3()},skyAxis:{value:new T.Vector3()},
    heightASL:{value:0},
    updraft:{value:new T.Vector3()},
    cameraBasis:{value:new T.Matrix4()},aspect:{value:1},tanFov:{value:1},
    steps:{value:0},sampleBudget:{value:1},lightSteps:{value:0},mode:{value:0},
    jitter:{value:0},pixelSize:{value:new T.Vector2()},offset:{value:new T.Vector2()},
  };
  const forms=createFormSet(uniforms,initialForms,renderer);
  if(initialForms.length)await forms.initialize();
  const shadow=createCloudShadow(uniforms,{makePass,target:backend?.target??webglTarget});
  Object.assign(uniforms,shadow.uniforms);
  const raw=target(),passScene=new T.Scene(),passCamera=new T.OrthographicCamera(-1,1,1,-1,0,1);
  const trace=createCloudPass(passScene,makePass,uniforms,
    (layered,count,attenuated,calm,raised)=>!layered&&!tables&&!count&&!calm&&!raised?traceClouds:
      makeCloudTrace({atmosphere:!!tables,layered,forms:count,raised,network,attenuated,calm,terrain:!!shared.terrain}),
    (tables?'traceAir':'trace')+(network?'Neural':''));
  // Translate the initial passes away from the render thread. A layered
  // or storm variant can also be prepared by the host through compile().
  if(backend){
    const count=initialForms.length,raised=count>0;
    const stages=[{pass:'resolve',source:resolveShader},{pass:'display',source:skyDisplay},
      shadow.describe(false,count,false,false,raised),
      trace.describe(false,count,initialForms.some(item=>item.sunLoss>0),staged,raised)];
    if(tables)stages.push({pass:'air',source:airFragment});
    await backend.prepare(stages);
    await nextTask();
  }
  const air=tables&&await createAirVolume(tables,{makePass,target:backend?.target??webglTarget,uniforms,vertex:quadShader});
  if(air)Object.assign(uniforms,air.uniforms);
  const history=createSkyHistory(settle),resolveScene=new T.Scene();
  const resolve=makePass({...history.resolve,pixelSize:uniforms.pixelSize,offset:uniforms.offset,
    cloud:uniforms.cloud},resolveShader,quadShader,'resolve');
  resolveScene.add(resolve);
  let latest=target(),next=target();
  history.resolve.presentFrame.value=raw.texture;
  const lens=createSkyLens();
  const reflection={skyTexture:{value:raw.texture},toSky:lens.projection,waterHorizon:uniforms.horizonColor};
  // Placed forms and a taller bank need the shaders of a deep volume. The
  // ordinary sky keeps its own sampling, light and filter.
  const isRaised=()=>forms.count>0||uniforms.layerScale.value>1||uniforms.greenCast.value>0;
  const skyDither={value:0};
  if(backend)await nextTask();
  const display=makePass({skyDither,...reflection,toSky:lens.screen,skyToWorld:lens.skyToWorld,correctView:lens.correctView,
    aspect:uniforms.aspect,tanFov:uniforms.tanFov,horizonColor:uniforms.horizonColor,
    night:uniforms.night,haze:uniforms.haze,mode:uniforms.mode,layerScale:uniforms.layerScale,
    skyAxis:uniforms.skyAxis},skyDisplay,skyScreen,'display');
  // Don't imprint display quantisation on a host's offscreen target.
  // Three's WebGPU canvas may have an internal linear framebuffer.
  const bindDisplay=display.onBeforeRender;
  display.onBeforeRender=function(){
    const target=renderer.getRenderTarget();
    const canvas=backend?(!target||target.isPostProcessingRenderTarget)&&!renderer.getOutputRenderTarget?.():!target;
    skyDither.value=canvas&&isRaised()?(backend?2:1):0;
    bindDisplay.apply(this,arguments);
  };
  display.name='AllWeatherJS · Sky';
  display.renderOrder=1000;
  display.material.depthTest=true;
  // The trace has already integrated haze. Three's node materials would
  // otherwise apply the host's scene fog again at the far clip plane.
  display.material.fog=false;
  display.raycast=()=>{};
  scene.add(display);
  const offscreen=rasterState(renderer);
  let ready=false,disposed=false,exporting=false;
  const invalidate=()=>{ready=false;history.invalidate();shadow.invalidate();air?.invalidate()};
  const canvas=backend?null:renderer.domElement;
  canvas?.addEventListener('webglcontextrestored',invalidate);

  return {
    uniforms,sky:display,shadow,reflection,air,
    setCloudForms(next){forms.replace(next);invalidate()},
    async prepareCloudForms(next,direction,report,{keepHistory=false,hold}={}){
      if(hold)forms.hold(hold);
      if(!await forms.prepare(next,direction,report)||disposed)return false;
      if(keepHistory)shadow.invalidate();else invalidate();
      return true;
    },
    fadeCloudForms(weights,detail){forms.fade(weights,detail)},
    setMotionScale(value){history.scale=value},
    setMotionFilter(value){history.resolve.soft.value=value},
    // The target and the output state belong to the key of a program.
    async compile({layered=false,forms:count=0,storms=false,raised=false}={}){
      if(!Number.isInteger(count)||count<0||count>4)throw new RangeError('Expected 0 to 4 cloud forms');
      if(backend){
        await backend.prepare([shadow.describe(!!layered,count,false,false,raised||count>0),
          trace.describe(!!layered,count,false,staged&&!storms,raised||count>0)]);
        if(disposed)throw new Error('Sky already disposed');
      }
      await trace.compile(!!layered,count,false,staged&&!storms,stage=>{
        let work;
        offscreen(()=>{
          renderer.setRenderTarget(raw);
          work=renderer.compileAsync(stage,passCamera);
        });
        return work;
      },raised||count>0);
    },
    async exportHDR({width=2048}={}){
      if(width!==2048&&width!==4096)throw new RangeError('Expected an HDR width of 2048 or 4096');
      if(!ready)throw new Error('Call sky.update before exporting');
      if(exporting)throw new Error('Sky export already in progress');
      if(width>(backend?.maxTextureSize??renderer.capabilities.maxTextureSize)){
        throw new RangeError('HDR width exceeds the device texture limit');
      }
      exporting=true;
      try{
        if(forms.finish()){history.invalidate();shadow.invalidate()}
        return await renderPanorama(renderer,uniforms,{
          width,forms:forms.count,raised:isRaised(),atmosphere:!!air,settings:settings.high,offscreen,network,
          makePass,target:backend?.target??webglTarget,disposed:()=>disposed
        });
      }finally{exporting=false}
    },
    invalidateHistory(releaseTargets=false){
      invalidate();
      // On scene teardown, also drop the old draw bindings to the shared
      // shadow and reflection maps. Both are refilled on the next update.
      if(releaseTargets){
        shadow.release();air?.release();
        latest.dispose();next.dispose();
      }
    },
    setCamera(nextCamera){
      if(camera===nextCamera)return;
      camera=nextCamera;
      invalidate();
    },
    render(quality='medium',ambientCover){
      // Input and camera validation can fail before any target changes.
      // Keep the previous frame reusable but block a mixed HDR snapshot.
      ready=false;
      const p=settings[quality]??settings.medium;
      const max=backend?.maxTextureSize??renderer.capabilities.maxTextureSize;
      camera.updateWorldMatrix(true,false);
      uniforms.origin.value.setFromMatrixPosition(camera.matrixWorld);
      uniforms.skyAxis.value.set(0,1,0);
      uniforms.heightASL.value=uniforms.origin.value.y;
      // Publishing a sliced light grid must redraw a paused sky. During
      // continuous motion the normal history tests still apply, avoiding
      // a full-resolution camera cut every eighth frame.
      const lightingChanged=forms.sync(uniforms.flow.value);
      if(lightingChanged)shadow.invalidate();
      const hasMiddle=uniforms.aloft.value.w>0||uniforms.midCover.value>0;
      const light=lighting(uniforms.solarDir.value.y,uniforms.layerScale.value,uniforms.heightASL.value,
        hasMiddle,uniforms.sheetHeights.value,uniforms.cloud.value,
        Math.max(uniforms.rainFront.value,uniforms.rainfall.value,uniforms.snowfall.value,uniforms.stormTiming.value.y),ambientCover);
      uniforms.fairDay.value=light.fairDay;
      uniforms.aureole.value=light.aureole;
      uniforms.airColumn.value.fromArray(light.column);
      uniforms.returnDepth.value.fromArray(light.returnDepth);
      uniforms.aerosolReturn.value.fromArray(light.aerosol);
      uniforms.bankScreen.value.fromArray(light.screen);
      uniforms.airGain.value=light.gain;
      uniforms.airNight.value=uniforms.night.value*light.nightGain;
      uniforms.airSun.value.multiplyScalar(light.disc);
      uniforms.cloudBeam.value.fromArray(light.beam);
      uniforms.broadBeam.value.fromArray(light.broad);
      uniforms.baseBeam.value.fromArray(light.base);
      uniforms.crestBeam.value.fromArray(light.crest);
      uniforms.midPaths.value.fromArray(light.midPaths);
      uniforms.icePaths.value.fromArray(light.icePaths);
      uniforms.middleBeam.value.fromArray(light.middle);
      uniforms.iceBeam.value.fromArray(light.ice);
      uniforms.skyDiffuse.value.fromArray(light.diffuse);
      uniforms.clearLoss.value.fromArray(light.eyeLoss);
      uniforms.sheetDepth.value=light.sheetDepth;
      // Match the clear sky at the horizon, including the night floor.
      // A daytime host colour mixed into twilight makes a bright seam
      // below the horizon. Keep it for weather that obscures the sky.
      const opaque=Math.max(T.MathUtils.smoothstep(uniforms.cloud.value,.5,.9),uniforms.haze.value,
        uniforms.snowfall.value,uniforms.rainfall.value);
      horizon.copy(midnight).multiplyScalar(uniforms.airNight.value);
      horizon.r+=light.horizon[0];horizon.g+=light.horizon[1];horizon.b+=light.horizon[2];
      uniforms.horizonColor.value.lerp(horizon,1-opaque);
      const skyCamera=lens.aim(camera,uniforms,forms.count===0);
      // setViewOffset keeps camera.aspect at the full image's aspect ratio.
      const ratio=uniforms.aspect.value;
      const aspect=Math.abs(camera.aspect-ratio)<1.e-10?camera.aspect:ratio;
      const height=Math.max(1,Math.floor(Math.min(p.height*Math.min(1,Math.sqrt(2.4/aspect)),max/aspect)));
      const width=Math.min(max,Math.max(1,Math.round(height*aspect)));
      const advection=uniforms.airTravel.value;
      uniforms.updraft.value.set(76*Math.sin(advection*.013),
        48*Math.sin(advection*.017),-59*Math.sin(advection*.021));
      const key=height*65536+width;
      const draw=history.prepare(skyCamera,uniforms,width,height,key,lightingChanged);
      if(draw==='hold'){ready=true;return}
      raw.setSize(width,height);latest.setSize(width,height);next.setSize(width,height);
      raw.viewport.set(0,0,...history.stats.traced);
      const raised=isRaised();
      history.resolve.raised.value=raised?1:0;
      const {index,count}=history.strip;
      const cut=draw==='settle'&&count>1;
      raw.scissorTest=cut;
      if(cut){
        const from=Math.floor(height*index/count);
        raw.scissor.set(0,from,width,Math.floor(height*(index+1)/count)-from);
      }else raw.scissor.set(0,0,width,height);
      // Fast flight through a tall bank can reuse a reduced target but
      // still needs the full sampling rate along each grazing ray.
      uniforms.steps.value=draw==='motion'||(draw==='first'&&history.stats.traced[1]<height)?p.steps:Math.round(p.steps*1.5);
      uniforms.sampleBudget.value=p.steps;
      uniforms.lightSteps.value=p.lights;
      history.resolve.previousFrame.value=draw==='first'?null:latest.texture;
      try{
        offscreen(()=>{
          shadow.draw(renderer,quality,forms.count,raised);
          air?.draw(renderer,camera);
          trace.select(uniforms.strata.value.w>0,forms.count,forms.attenuated,staged&&isCalm(uniforms),raised);
          renderer.setRenderTarget(raw);
          // A WebGPU clear ignores the scissor and would drop the strips
          // that are already done.
          const clear=renderer.autoClear,native=cut&&!renderer.isWebGLRenderer;
          renderer.autoClear=clear&&!cut;
          // The WebGPU renderer reads the switch from the canvas and the
          // rectangle from the target.
          const scissor=native&&renderer.getScissorTest();
          if(native)renderer.setScissorTest(true);
          try{renderer.render(passScene,passCamera)}
          finally{
            renderer.autoClear=clear;
            if(native)renderer.setScissorTest(scissor);
          }
          if(cut&&index+1<count)return;
          renderer.setRenderTarget(next);
          renderer.render(resolveScene,passCamera);
        });
        if(cut&&index+1<count){
          // Nothing new to show or to reproject yet.
          ready=true;
          return;
        }
        [latest,next]=[next,latest];
        reflection.skyTexture.value=latest.texture;
        history.save(skyCamera,uniforms,key);
        ready=true;
      }catch(error){
        // A partially rendered or resized target cannot be reused.
        invalidate();
        throw error;
      }
    },
    stats:()=>({
      cloudTarget:[raw.width,raw.height],primarySteps:uniforms.steps.value,
      lightSamples:uniforms.lightSteps.value,layers:uniforms.strata.value.w?3:2,
      integration:uniforms.strata.value.w?'world-space cloud bank, altocumulus and cirrus':
        'world-space volumetric cumulus and high cirrus',
      noiseResolution:field.volume.value?.image.width,cloudForms:forms.count,shadow:shadow.stats(),history:history.stats,
      formLighting:{mode:network?'neural':'analytic',pending:forms.pending,writes:forms.writes},
    }),
    dispose(){
      disposed=true;
      canvas?.removeEventListener('webglcontextrestored',invalidate);
      display.removeFromParent();
      camera=null;
      trace.dispose();forms.dispose();
      for(const quad of [resolve,display]){quad.geometry.dispose();quad.material.dispose()}
      raw.dispose();latest.dispose();next.dispose();shadow.dispose();air?.dispose();field.dispose();
    }
  };
}
