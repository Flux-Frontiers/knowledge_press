import {coverageMap,coverageRows} from './weather/coverage.js';
import {rememberLevels,ensureLevels} from './gpu/volume.js';
import {bakeInWorker,inSlices} from './clouds/preparation.js';
import {airRows,grainRows} from './clouds/bake.js';
import {optics} from './weather/optics.js';
import {airSize} from './weather/solar-air.js';
import {airTables,atmosphereRows} from './weather/atmosphere.js';
import {volumeWidth} from './clouds/noise.js';

// The arrays can be cached or distributed by the host. Textures, in
// contrast, belong to a renderer and are never shared across contexts.
export function checkFields({daylight,noise}){
  if(!(daylight instanceof Uint8Array)||daylight.length!==4*airSize.view*airSize.sun*airSize.back||
    !(noise instanceof Uint8Array)||noise.length!==2*volumeWidth**3){
    throw new TypeError('Expected RGBA8 daylight and RG8 volume data from prepareSky()');
  }
}
export function checkAtmosphere({beam,bounce}){
  const size=([w,h])=>4*w*h;
  if(!(beam instanceof Float32Array)||beam.length!==size(airTables.beam)||
    !(bounce instanceof Float32Array)||bounce.length!==size(airTables.bounce)){
    throw new TypeError('Expected atmosphere:true or the tables from prepareAtmosphere()');
  }
}

// A single recent profile per builder keeps a slider sweep bounded. The
// much larger, weather-independent noise and its mips are always reused.
function cachedBake(build){
  let last;
  return ({worker=true,...options}={})=>{
    const {turbidity,groundAlbedo}=optics(options);
    const useWorker=worker&&typeof Worker!=='undefined';
    if(last&&last.turbidity===turbidity&&last.groundAlbedo===groundAlbedo&&last.useWorker===useWorker){
      return last.task;
    }
    const task=build({turbidity,groundAlbedo},useWorker);
    last={turbidity,groundAlbedo,useWorker,task};
    task.catch(()=>{if(last?.task===task)last=null});
    return task;
  };
}

export const prepareAtmosphere=cachedBake((options,worker)=>{
  const rows=()=>atmosphereRows(options);
  if(!worker)return inSlices(rows());
  return bakeInWorker(
    ()=>new Worker(new URL('./clouds/atmosphere-worker.js',import.meta.url),{type:'module'}),rows,options);
});

let grain,covered=false;
const prepareLight=cachedBake(async(options,worker)=>{
  const withCoverage=!covered,rows=()=>airRows(options,withCoverage);
  const {coverage,...light}=worker?await bakeInWorker(
    ()=>new Worker(new URL('./clouds/bake-worker.js',import.meta.url),{type:'module',name:'air'}),
    rows,{...options,withCoverage}):await inSlices(rows());
  if(coverage){coverageMap(coverage);covered=true}
  return light;
});

export const prepareSky=cachedBake(async(options,worker)=>{
  const air=prepareLight({...options,worker});
  grain??=(worker?bakeInWorker(
    ()=>new Worker(new URL('./clouds/bake-worker.js',import.meta.url),{type:'module',name:'grain'}),
    grainRows):inSlices(grainRows())).catch(error=>{grain=null;throw error});
  const [light,levels]=await Promise.all([air,grain]);
  rememberLevels(levels);
  return {...light,noise:levels[0].data};
});

// A host may restore only the public arrays from disk. Rebuild derived
// fields cooperatively before either renderer can request a synchronous
// coverage map or a mip chain. Never edit the host's arrays.
export async function restoreSky(fields,profile){
  checkFields(fields);
  const old=optics(fields);
  // Untagged caches predate the change of LUT coordinates. Their
  // dimensions still match, so validate the optical metadata as well.
  if(fields.turbidity===undefined||fields.groundAlbedo===undefined||
    old.turbidity!==profile.turbidity||old.groundAlbedo!==profile.groundAlbedo){
    const light=await prepareLight(profile);
    fields={...light,noise:fields.noise};
  }else if(!covered){
    await inSlices(coverageRows());
    covered=true;
  }
  await ensureLevels(fields.noise,volumeWidth);
  return fields;
}
