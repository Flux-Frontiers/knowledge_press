import {FloatType,NearestFilter,OrthographicCamera,Scene,Source,Vector2} from 'three';
import {prepareVolumeGL} from '../gpu/volume.js';
import {makeCloudTrace,quadShader} from './march.js';
import {createCloudShadow} from './shadows.js';
import {createRadianceWriter} from './rgbe.js';

// Freeze all moving values before yielding. The noise, weather and air
// textures are immutable. Forms can be removed between stripes, so give
// their GPU handles and the mutable shadow map an independent lifetime.
function snapshot(renderer,inputs,copies){
  const u={};
  for(const [name,{value}] of Object.entries(inputs)){
    if(name.startsWith('form')&&value?.isTexture){
      if(!copies.has(value)){
        const copy=value.clone();
        // Texture.copy carries the two planar axes only in Three r185.
        // The third axis must tile exactly as it does in the live march.
        copy.wrapR=value.wrapR;
        const image=value.image;
        copy.source=new Source(name==='formLightGrid'?{...image,data:image.data.slice()}:image);
        if(name==='formNoise'){
          copy.generateMipmaps=true;
          if(renderer.isWebGLRenderer)prepareVolumeGL(renderer,copy);
        }
        copy.needsUpdate=true;
        copies.set(value,copy);
      }
      u[name]={value:copies.get(value)};
    }else u[name]={value:value?.isTexture?value:value?.clone?.()??value};
  }
  return u;
}

export async function renderPanorama(renderer,inputs,{
  width,forms,raised=forms>0,atmosphere,settings,makePass,target,offscreen,disposed,network
}){
  // Bound both the number of rays submitted at once and the CPU work
  // to encode a strip. Each readback waits for the previous 512 KiB
  // of RGBA32F data. Both sizes keep WebGPU rows naturally aligned.
  const height=width/2,rows=32768/width;
  const writer=createRadianceWriter(width,height);
  const buffer=renderer.isWebGLRenderer?new Float32Array(4*rows*width):null;
  const view=new OrthographicCamera(-1,1,1,-1,0,1),scene=new Scene();
  const copies=new Map();
  let shadow,quad,strip;
  try{
    const u=snapshot(renderer,inputs,copies);
    const layered=u.strata.value.w>0;
    u.stripe={value:new Vector2(0,rows/height)};
    u.pixelSize.value.set(1/width,1/height);
    // The exported still has no temporal resolve. Use four strata per
    // nominal step, keeping the live view's filtering and light budget.
    u.steps.value=settings.steps*4;
    u.sampleBudget.value=settings.steps;
    u.lightSteps.value=settings.lights;
    u.jitter.value=u.mode.value=0;
    shadow=createCloudShadow(u,{makePass,target});
    Object.assign(u,shadow.uniforms);
    const source=makeCloudTrace({atmosphere,layered,forms,raised,panorama:true,network});
    const name='panorama'+(atmosphere?'Air':'')+(layered?'Layers':'')+forms+(raised&&!forms?'Raised':'')+(network?'Neural':'');
    quad=makePass(u,source,quadShader,name);
    quad.material.toneMapped=false;
    scene.add(quad);
    strip=target({type:FloatType,minFilter:NearestFilter,magFilter:NearestFilter,
      depthBuffer:false,stencilBuffer:false});
    strip.setSize(width,rows);
    for(let y=0;y<height;y+=rows){
      u.stripe.value.x=y/height;
      const pixels=await offscreen(()=>{
        if(y===0)shadow.draw(renderer,'high',forms,raised);
        renderer.setRenderTarget(strip);
        renderer.render(scene,view);
        return buffer?renderer.readRenderTargetPixelsAsync(strip,0,0,width,rows,buffer):
          renderer.readRenderTargetPixelsAsync(strip,0,0,width,rows);
      });
      if(disposed())throw new Error('Sky disposed during export');
      if(!(pixels instanceof Float32Array)||pixels.length!==width*rows*4){
        throw new Error('Expected linear RGBA float pixels from sky export');
      }
      for(let j=0;j<rows;j++)writer.writeRow(pixels,4,j*width*4);
    }
    return writer.finish();
  }finally{
    quad?.geometry.dispose();quad?.material.dispose();
    strip?.dispose();shadow?.dispose();
    for(const texture of copies.values())texture.dispose();
  }
}
