import {bakeInWorker,finish,inSlices} from './preparation.js';
import {levelRows,rememberLevels} from '../gpu/volume.js';

// Periodic rounded cells, built by stamping compact caps into their own
// small neighbourhood. Squaring the envelope makes the joins pinched
// without carving cracks all the way through a billow.

export const tileWidth=128;
const mask=tileWidth-1;
function* caps(cells,seed){
  const n=tileWidth,pitch=n/cells;
  const field=new Float32Array(n*n*n);
  function random(){
    seed=(Math.imul(seed,1103515245)+12345)>>>0;
    return seed/4294967296;
  }
  for(let k=0;k<cells;k++)for(let j=0;j<cells;j++)for(let i=0;i<cells;i++){
    if(pitch>8||(i&7)===0)yield;
    const cx=(i+.13+.74*random())*pitch,cy=(j+.13+.74*random())*pitch;
    const cz=(k+.13+.74*random())*pitch,r=(.866+.253*random())*pitch;
    const inv=1/(r*r);
    for(let z=Math.ceil(cz-r);z<=cz+r;z++)for(let y=Math.ceil(cy-r);y<=cy+r;y++){
      if(pitch>16&&y===Math.ceil(cy-r))yield;
      const row=n*((y&mask)+n*(z&mask));
      const h=1-inv*((y-cy)**2+(z-cz)**2);
      if(h<=0)continue;
      for(let x=Math.ceil(cx-r);x<=cx+r;x++){
        const d=h-inv*(x-cx)*(x-cx);
        const p=row+(x&mask);
        if(d>0)field[p]=Math.max(field[p],d*d);
      }
    }
  }
  return field;
}

function wrapSample(field,x,y,z){
  const i=Math.floor(x),j=Math.floor(y),k=Math.floor(z);
  x-=i;y-=j;z-=k;
  const a=i&mask,b=(i+1)&mask,c=(j&mask)*128,d=((j+1)&mask)*128;
  const e=(k&mask)*16384,f=((k+1)&mask)*16384;
  return (1-z)*((1-y)*((1-x)*field[a+c+e]+x*field[b+c+e])+y*((1-x)*field[a+d+e]+x*field[b+d+e]))+
    z*((1-y)*((1-x)*field[a+c+f]+x*field[b+c+f])+y*((1-x)*field[a+d+f]+x*field[b+d+f]));
}

let tile;
export const formDetail=()=>tile??=finish(detailRows());
function* detailRows(){
  if(tile)return tile;
  const n=tileWidth;
  const low=yield* caps(5,404),middle=yield* caps(12,982),high=yield* caps(31,3137);
  const bytes=new Uint8Array(4*n**3);
  const sine=new Float32Array(n);
  for(let i=0;i<n;i++)sine[i]=Math.sin(i*2*Math.PI/n);
  let p=0;
  for(let z=0;z<n;z++)for(let y=0;y<n;y++)for(let x=0;x<n;x++,p++){
    if(x===0&&(y&1)===0)yield;
    // Curl of three periodic potentials. Each component of the offset
    // excludes its own axis so the warp is divergence free.
    const u=x+6.9*sine[(2*y-2*z)&mask]+2.48*sine[(5*z+7*y)&mask];
    const v=y+8.1*sine[(2*z+3*x)&mask]+3.14*sine[(4*x-7*z)&mask];
    const w=z+7.7*sine[(3*x-y)&mask]+2.73*sine[(6*y-3*x)&mask];
    const a=wrapSample(low,u,v,w),b=wrapSample(middle,u,v,w),c=wrapSample(high,u,v,w);
    const cap=wrapSample(low,x+.23*(u-x),y+.23*(v-y),z+.23*(w-z));
    bytes[4*p]=Math.round(255*(.70*cap+.22*middle[p]+.08*high[p]));
    bytes[4*p+1]=Math.round(255*(.59*middle[p]+.41*high[p]));
    bytes[4*p+2]=Math.round(255*(1-.69*a-.31*b));
    bytes[4*p+3]=Math.round(255*(1-.45*b-.55*c));
  }
  return bytes;
}

export function* detailLevels(){
  const data=yield* detailRows();
  return yield* levelRows({data,width:tileWidth,height:tileWidth,depth:tileWidth});
}

let baking;
export function prepareDetail(worker){
  if(tile)return tile;
  if(!baking){
    const job=worker&&typeof Worker!=='undefined'?bakeInWorker(
      ()=>new Worker(new URL('./form-worker.js',import.meta.url),{type:'module'}),detailLevels):inSlices(detailLevels());
    baking=job.then(levels=>{
      rememberLevels(levels);
      return tile=levels[0].data;
    });
  }
  return baking;
}
