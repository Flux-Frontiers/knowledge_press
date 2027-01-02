import {Data3DTexture,LinearFilter,LinearMipmapLinearFilter,RedFormat,RepeatWrapping,Vector2,Vector3,Vector4} from 'three';
import {formDetail,prepareDetail,tileWidth} from './form-detail.js';
import {finish,inSlices} from './preparation.js';
import {formLights,lightRows,slopeRows} from './form-light-grid.js';
import {prepareVolume,prepareVolumeGL} from '../gpu/volume.js';

// Each asset is a separate URL so the ordinary sky never downloads a form.
// The header also catches an HTML fallback or a stale, mislabelled asset.
const files={
  congestus:new URL('./forms/congestus.bin',import.meta.url),
  supercell:new URL('./forms/supercell.bin',import.meta.url),
  lenticular:new URL('./forms/lenticular.bin',import.meta.url),
  'kelvin-helmholtz':new URL('./forms/kelvin-helmholtz.bin',import.meta.url),
  mammatus:new URL('./forms/mammatus.bin',import.meta.url)
};
export const cloudFormKinds=Object.freeze(Object.keys(files));

async function download(url){
  const response=await fetch(url);
  if(!response.ok)throw new Error('Cloud form request failed ('+response.status+'): '+url);
  return new Uint8Array(await response.arrayBuffer());
}

// Host-supplied loaders can read the same files from disk or an asset pack.
// Accept an already inflated file too, e.g. behind Content-Encoding: gzip.
export async function prepareCloudForm(kind,{load=download,worker=true}={}){
  const id=cloudFormKinds.indexOf(kind);
  if(id<0)throw new RangeError('Unknown cloud form: '+kind);
  let bytes=new Uint8Array(await load(new URL(files[kind])));
  if(bytes[0]===31&&bytes[1]===139){
    const stream=new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
    bytes=new Uint8Array(await new Response(stream).arrayBuffer());
  }
  const [a,w,f,version,index,width,height,depth]=bytes;
  const n=width*height*depth;
  const modern=version===2&&!(width%2||height%2||depth%2);
  if(a!==65||w!==87||f!==70||(!modern&&version!==1)||index!==id||Math.min(width,height,depth)<2||
     bytes.length!==8+n+(modern?n/4:0))throw new TypeError('Invalid '+kind+' density volume');
  await prepareDetail(worker);
  const volume={kind,width,height,depth,data:bytes.subarray(8,8+n)};
  if(modern){
    volume.distance=bytes.subarray(8+n,8+n+n/8);
    volume.material=bytes.subarray(8+n+n/8);
  }
  return Object.freeze(volume);
}

// Internal opt-in for art-directed captures. Not a CloudForm option.
export const formSunLoss=Symbol('formSunLoss');
const limit=4;
const erosion={congestus:1,supercell:.93,lenticular:.43,'kelvin-helmholtz':.81,mammatus:.48};
const finite=x=>Number.isFinite(x)&&Number.isFinite(Math.fround(x));
const point=p=>finite(p?.x)&&finite(p.y)&&finite(p.z);

// Snapshot edits before touching any live bindings or the shadow cache.
export function placements(forms){
  if(!Array.isArray(forms))throw new TypeError('Expected an array of cloud forms');
  if(forms.length>limit)throw new RangeError('At most four cloud forms per sky');
  return Array.from(forms,item=>{
    const {volume,position,size,bearing=0,density=1,drift=1,edge=0}=item??{};
    const {kind,data,width,height,depth}=volume??{};
    if(!cloudFormKinds.includes(kind)||!(data instanceof Uint8Array)||
      ![width,height,depth].every(n=>Number.isInteger(n)&&n>=2&&n<=255)||
      data.length!==width*height*depth||
      ((volume.distance!=null||volume.material!=null)&&
       (width%2||height%2||depth%2||!(volume.distance instanceof Uint8Array)||
        !(volume.material instanceof Uint8Array)||volume.distance.length!==data.length/8||
        volume.material.length!==data.length/8)))throw new TypeError('Expected a volume from prepareCloudForm()');
    if(!point(position)||!point(size)||![size.x,size.y,size.z].every(n=>n>0&&finite(1/n))||
      !finite(bearing)||!finite(density)||density<0||density>4||!finite(drift)||drift<0||drift>1||!finite(edge)||edge<0||edge>.25){
      throw new RangeError('Expected finite cloud position, positive size, bearing, density 0–4, drift 0–1 and edge 0–0.25');
    }
    const angle=(bearing%360)*Math.PI/180;
    // Coordinate scale is local to the moving box. Both lighting and
    // drawing see exactly the same repeating pattern even during wind.
    const spacing=Math.cbrt((size.x/width)*(size.y/height)*(size.z/depth));
    const period=Math.min(512,Math.max(32,spacing*(kind==='congestus'?8.21:10.4)));
    const grain=new Vector4(size.x/period,size.y/period,size.z/period,kind==='supercell'?.89:0);
    if(kind==='lenticular'){grain.x*=.296;grain.z*=.751}
    const sunLoss=item[formSunLoss]??0;
    return {volume,grain,sunLoss,cells:new Vector4(width,height,depth,period),x:position.x,y:position.y,z:position.z,density,drift,edge,
      turn:new Vector2(Math.cos(angle),Math.sin(angle)),
      scale:new Vector4(1/size.x,1/size.y,1/size.z,erosion[kind])};
  }).filter(item=>item.density>0);
}

function textureFor({kind,data,width,height,depth}){
  const texture=new Data3DTexture(data,width,height,depth);
  texture.name='Cloud · '+kind;
  texture.format=RedFormat;
  texture.minFilter=texture.magFilter=LinearFilter;
  texture.needsUpdate=true;
  return texture;
}

function detailTexture(){
  const tex=new Data3DTexture(formDetail(),tileWidth,tileWidth,tileWidth);
  tex.name='Cloud · billows and filaments';
  tex.wrapS=tex.wrapT=tex.wrapR=RepeatWrapping;
  tex.magFilter=LinearFilter;
  tex.minFilter=LinearMipmapLinearFilter;
  tex.generateMipmaps=true;
  tex.needsUpdate=true;
  return tex;
}


// One byte each for traversal, detail type, density scale and an upward
// slope. Estimate the slope once from the signed field, never per tap.
export const formSupport=volume=>finish(supportRows(volume));
function* supportRows({distance,material,width,height,depth}){
  if(!distance)return {data:new Uint8Array([0,255,255,128]),width:1,height:1,depth:1};
  const data=new Uint8Array(4*distance.length);
  const row=width/2;
  for(let i=0;i<distance.length;i++){
    if((i&4095)===0)yield;
    data[i*4]=distance[i];
    data[i*4+1]=(material[i]>>4)*17;
    data[i*4+2]=(material[i]&15)*17;
  }
  yield* slopeRows(distance,row,height/2,depth/2,data);
  return {data,width:row,height:height/2,depth:depth/2};
}

function texturesFor(volume,support){
  const profile=textureFor(volume);
  const {data,width,height,depth}=support??formSupport(volume);
  const bounds=new Data3DTexture(data,width,height,depth);
  bounds.name='Cloud · distance and material';
  bounds.minFilter=bounds.magFilter=LinearFilter;
  bounds.needsUpdate=true;
  return {profile,bounds,dispose(){profile.dispose();bounds.dispose()}};
}

// Textures belong to one controller, even when two skies share the bytes.
export function createFormSet(uniforms,initial,renderer){
  const noise=uniforms.formNoise={value:null};
  const grid=uniforms.formLightGrid={value:null},atlas=uniforms.formAtlas={value:new Vector4()};
  const loss=uniforms.formSunLoss={value:new Vector4(0,0,0,0)};
  const fade=uniforms.formFade={value:new Vector4(1,1,1,1)};
  const edge=uniforms.formEdge={value:new Vector4(0,0,0,0)},relief=uniforms.formRelief={value:0};
  let items=[],pending=initial,textures=new Map(),lights=null;
  let revision=0,staged=null,held=new Set();
  function replace(next,prepared=null){
    revision++;
    staged?.lights?.texture.dispose();
    staged=prepared;
    pending=next;
  }
  // Work entirely off the live bindings. A newer edit wins, even if its
  // grid is smaller or it removes the last placement while we yield.
  async function prepare(forms,direction,report){
    const next=placements(forms);
    if(!point(direction))throw new TypeError('Expected a finite light direction');
    const sun=new Vector3().copy(direction);
    if(Math.abs(sun.lengthSq()-1)>.001)throw new RangeError('Expected a unit light direction');
    return stage(next,sun,report);
  }
  async function stage(next,sun,report){
    const ticket=++revision,current=()=>ticket===revision;
    const support=new Map();
    if(next.length){
      await prepareDetail(true);
      for(const {volume} of next){
        if(!current())return false;
        if(!support.has(volume))support.set(volume,await inSlices(supportRows(volume),report,current));
      }
    }
    const grid=next.length?await inSlices(lightRows(next,sun),report,current):null;
    if(!current()){grid?.texture.dispose();return false}
    replace(next,{lights:grid,support});
    return true;
  }
  for(let i=0;i<limit;i++){
    uniforms['formData'+i]={value:null};
    uniforms['formBounds'+i]={value:null};
    uniforms['formCells'+i]={value:new Vector4()};
    uniforms['formGrain'+i]={value:new Vector4()};
    uniforms['formMap'+i]={value:new Vector4()};
    uniforms['formCentre'+i]={value:new Vector4()};
    uniforms['formTurn'+i]={value:new Vector2()};
    uniforms['formScale'+i]={value:new Vector4()};
  }
  let startX=0,startZ=0;
  return {
    get count(){return items.length},
    get attenuated(){return loss.value.lengthSq()>0},
    get pending(){return lights?.pending??0},
    get writes(){return lights?.writes??0},
    finish(){return lights?.advance(uniforms.sunDir.value,true)},
    prepare,
    // At creation the weather direction is unknown. Slice the distance,
    // support, density and vertical light grids before the first update.
    initialize:()=>stage(initial),
    replace(forms){replace(placements(forms))},
    // Optical depth per slot, 0 to 1. The light grid stays as it is, so a
    // placement can form or dissolve at the cost of one uniform.
    // detail adds depth to the folds within a kilometre of the eye.
    fade(weights,detail=0){
      if(!Array.isArray(weights)||weights.length>limit||weights.some(w=>!finite(w)||w<0||w>1)){
        throw new RangeError('Expected up to four weights from 0 to 1');
      }
      if(!finite(detail)||detail<0||detail>3)throw new RangeError('Expected a detail from 0 to 3');
      relief.value=detail;
      for(let i=0;i<limit;i++)fade.value.setComponent(i,weights[i]??1);
    },
    // Volumes that keep their textures while they are not placed.
    hold(volumes){held=new Set(volumes)},
    sync(flow){
      if(pending){
        const rebuild=!!staged||items.length!==pending.length||pending.some((item,i)=>{
          const old=items[i];
          return item.volume!==old.volume||item.density!==old.density||
            !item.turn.equals(old.turn)||!item.scale.equals(old.scale);
        });
        items=pending;pending=null;
        // The large, seed-dependent offset in flow is not a displacement.
        startX=flow.x;startZ=flow.z;
        if(items.length&&!noise.value){
          noise.value=detailTexture();
          // Reinstall the 3D mip chain even if the cached pass survives
          // removal of the last form and never needs compiling again.
          if(renderer.isWebGLRenderer)prepareVolumeGL(renderer,noise.value);
          else prepareVolume(renderer,noise.value);
        }else if(!items.length&&noise.value){
          noise.value.dispose();noise.value=null;
        }
        const next=new Map();
        loss.value.set(0,0,0,0);
        for(let i=0;i<limit;i++){
          const item=items[i],slot=uniforms['formData'+i];
          const support=uniforms['formBounds'+i];
          edge.value.setComponent(i,item?.edge??0);
          if(!item){slot.value=support.value=null;continue}
          loss.value.setComponent(i,item.sunLoss*item.density);
          const {volume,turn,scale,grain,cells}=item;
          const pair=next.get(volume)??textures.get(volume)??texturesFor(volume,staged?.support.get(volume));
          next.set(volume,pair);
          slot.value=pair.profile;support.value=pair.bounds;
          uniforms['formCells'+i].value.copy(cells);
          uniforms['formGrain'+i].value.copy(grain);
          uniforms['formTurn'+i].value.copy(turn);
          uniforms['formScale'+i].value.copy(scale);
        }
        for(const [key,texture] of textures){
          if(next.has(key))continue;
          if(held.has(key))next.set(key,texture);else texture.dispose();
        }
        textures=next;
        if(rebuild){
          lights?.texture.dispose();
          lights=staged?staged.lights:items.length?formLights(items):null;
          grid.value=lights?.texture??null;
          if(lights){
            const {width,height,depth}=grid.value.image;
            atlas.value.set(1/width,1/height,1/depth,0);
            let z=0;
            for(let i=0;i<items.length;i++){
              const {w,h,d}=lights.bricks[i];
              uniforms['formMap'+i].value.set(w,h,d,z);
              z+=d;
            }
          }
        }
        staged=null;
      }
      for(let i=0;i<items.length;i++){
        const {x,y,z,drift,density}=items[i];
        uniforms['formCentre'+i].value.set(x+(startX-flow.x)*drift,y,z+(startZ-flow.z)*drift,density*fade.value.getComponent(i));
      }
      return lights?.advance(uniforms.sunDir.value);
    },
    dispose(){
      for(const texture of textures.values())texture.dispose();
      noise.value?.dispose();noise.value=null;
      lights?.texture.dispose();lights=null;grid.value=null;
      textures.clear();items=[];replace(null);
    }
  };
}
