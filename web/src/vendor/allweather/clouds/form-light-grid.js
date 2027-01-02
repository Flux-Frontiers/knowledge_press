// A placement's grids move with it. No world-sized volume or 3D render
// target is required. The CPU writes a single packed texture on publication.
import {Data3DTexture,LinearFilter,Vector3} from 'three';
import {formDetail} from './form-detail.js';
import {finish} from './preparation.js';

export const formExtinction=.052;
export const broadRadius=390;
// Put six of the sixteen stops below unit optical depth. Filtering at a
// backlit edge then preserves the clear part of the footprint.
const pack=tau=>Math.min(255,Math.round((255/16)*Math.log2(1+64*tau)));
const clamp=x=>Math.min(1,Math.max(0,x));
const cubic=x=>x*x*(3-2*x);

// Each full-resolution centre is one quarter of a coarse texel away
// from its brick centre. Reconstruct the two nibbles independently,
// including the empty neighbours at a thin ice boundary.
function materialAt(src,i,x,y,z){
  return 27*src[i]+9*(src[i+x]+src[i+y]+src[i+z])+
    3*(src[i+x+y]+src[i+x+z]+src[i+y+z])+src[i+x+y+z];
}

// Filter the same eroded medium as the live view. Eight full-resolution
// samples per cell, with the repeat attached to the original local axes.
// Nearest fine noise is sufficient here because one cell spans many texels.
function* medium({volume,grain,scale,density},w,h,d){
  const {data,material,width,height,depth}=volume;
  const noise=formDetail(),out=new Float32Array(w*h*d);
  const sx=grain.x*128/width,sy=grain.y*128/height,sz=grain.z*128/depth;
  // The interpolation weights sum to 64. Each 4-bit channel therefore
  // fits in 10 bits after accumulation. Filter both in one integer sum.
  const mixed=material&&new Uint16Array(material.length);
  if(material)for(let i=0;i<material.length;i++){
    if((i&2047)===0)yield;
    const u=material[i];
    mixed[i]=((u&240)<<6)|(u&15);
  }
  const column=new Float64Array(width);
  for(let x=0;x<width;x++){
    const wake=Math.max(0,(x+.5)/width-.43);
    column[x]=(x+.5-width/2-width*grain.w*wake*wake/(.098+wake))*sx;
  }
  let p=0;
  for(let z=0;z<depth;z++)for(let y=0;y<height;y++){
    if((y&1)===0)yield;
    const Z=(z+.5-depth/2)*sz,Y=(y+.5-height/2)*sy;
    const group=mixed?((z>>1)*h+(y>>1))*w:
      (Math.floor((z+.5)*d/depth)*h+Math.floor((y+.5)*h/height))*w;
    const dy=y===0||y===height-1?0:(y&1?w:-w);
    const dz=z===0||z===depth-1?0:(z&1?w*h:-w*h);
    for(let x=0;x<width;x++,p++){
      if(!data[p])continue;
      const i=group+(mixed?x>>1:Math.floor((x+.5)*w/width));
      let mass=1,billow=1;
      if(mixed){
        const dx=x===0||x===width-1?0:(x&1?1:-1);
        const both=materialAt(mixed,i,dx,dy,dz);
        mass=(both&1023)/960;
        billow=(both>>10)/960;
      }
      const profile=data[p]/255;
      const t=cubic(clamp((Math.sqrt(Math.sqrt(profile))-.53)/.45));
      const X=column[x];
      const a=Math.floor(.83*X+.47*Z-.35*Y)&127,b=Math.floor(.72*Y+.64*X+.21*Z)&127;
      const c=Math.floor(.87*Z-.45*X+.33*Y)&127;
      const q=4*(a+128*(b+128*c));
      const round=noise[q]+t*(noise[q+1]-noise[q]);
      const wisp=noise[q+2]+(.29+.57*t)*(noise[q+3]-noise[q+2]);
      const keep=(wisp+billow*(round-wisp))/255;
      const cut=scale.w*Math.min(.68,Math.max(.091,(1-keep)*(.64-.21*billow)+.026));
      if(profile>cut)out[i]+=mass*((profile-cut)/(1-cut)*mass)**(.3+.3*mass);
    }
  }
  const sigma=formExtinction*density*w*h*d/data.length;
  for(let i=0;i<out.length;i++){
    if((i&2047)===0)yield;
    out[i]*=sigma;
  }
  return out;
}

// Moving average with an open boundary. Blur *transmission*, not depth,
// to keep small illuminated gaps between otherwise opaque columns.
function blur(src,dst,stride,length,r,start=0,end=src.length/length){
  const scale=1/(2*r+1);
  for(let line=start;line<end;line++){
    const offset=line%stride,first=(line-offset)*length+offset;
    let sum=r;
    for(let j=0;j<=r;j++)sum+=src[first+j*stride];
    let i=first;
    for(let j=0;j<length;j++,i+=stride){
      dst[i]=sum*scale;
      sum+=(j+r+1<length?src[i+(r+1)*stride]:1)-(j>=r?src[i-r*stride]:1);
    }
  }
}

// The interactive bake only yields between independent scan lines.
// Sun motion still uses the allocation-free, full-pass kernel above.
function* blurRows(src,dst,stride,length,r){
  const rows=src.length/length,batch=Math.max(1,Math.floor(2048/length));
  for(let i=0;i<rows;i+=batch){
    blur(src,dst,stride,length,r,i,Math.min(rows,i+batch));
    yield;
  }
}

// Estimate the orientation of a whole head. Differentiating the raw
// distance at adjacent bricks makes the diffuse term follow every nick
// in the surface. Two box filters approximate a five-brick Gaussian.
// Outside the texture is clear air, just as for solar transmission.
export function* slopeRows(distance,w,h,d,rgba){
  const air=new Float32Array(distance.length),temp=new Float32Array(air.length);
  for(let i=0;i<air.length;i++){
    if((i&2047)===0)yield;
    air[i]=clamp(.47+(distance[i]-110)/24);
  }
  for(const r of [5,6]){
    yield* blurRows(air,temp,1,w,Math.min(w-1,r));
    yield* blurRows(temp,air,w,h,Math.min(h-1,r));
  }
  yield* blurRows(air,temp,w*h,d,Math.min(d-1,5));
  yield* blurRows(temp,air,w*h,d,Math.min(d-1,6));
  for(let i=0;i<air.length;i++){
    if((i&2047)===0)yield;
    const y=Math.floor(i/w)%h;
    const down=y?air[i-w]:1,up=y<h-1?air[i+w]:1;
    rgba[4*i+3]=Math.round(255*clamp(.5+3.3*(up-down)));
  }
}

function* lightBrick(item,w,h,d,sun){
  const density=yield* medium(item,w,h,d);
  const n=density.length;
  const direct=new Float32Array(n),temp=new Float32Array(n),smooth=new Float32Array(n);
  const output=new Uint8Array(4*n);
  const dims=[w,h,d],strides=[1,w,w*h];
  const metres=[1/(w*item.scale.x),1/(h*item.scale.y),1/(d*item.scale.z)];
  const radii=r=>metres.map((m,i)=>Math.min(dims[i]-1,Math.max(0,Math.round(r/m))));
  const tight=radii(89),wide=radii(broadRadius);
  const velocity=[0,0,0];
  const plane=new Float32Array((2*Math.max(w,h,d)+2)**2);
  // Interpolate the four neighbouring columns with a shifted harmonic
  // mean. Uniform media retain their exact depth, but a partly lit cell
  // stays transmissive beside a very opaque column. The offset is in
  // optical depth units and was selected on the training directions.
  const offset=.25;

  for(let z=0;z<d;z++)for(let x=0;x<w;x++){
    if((x&31)===0)yield;
    let depth=0;
    for(let y=h-1;y>=0;y--){
      const i=x+w*(y+h*z),tau=density[i]*metres[1];
      output[4*i+3]=pack(depth+.5*tau);
      depth+=tau;
    }
  }

  // Shear onto the plane perpendicular to the fastest grid axis. Each
  // layer reads and splats to one running column map. A thin shadow is
  // resampled once, rather than diffusing again at every successive slice.
  let axis,u,v,ds,du,dv,pitch,positive;
  function begin(sun){
    const c=item.turn.x,s=item.turn.y;
    velocity[0]=(sun.x*c+sun.z*s)/metres[0];
    velocity[1]=sun.y/metres[1];
    velocity[2]=(sun.z*c-sun.x*s)/metres[2];
    axis=Math.abs(velocity[1])>Math.abs(velocity[0])?1:0;
    if(Math.abs(velocity[2])>Math.abs(velocity[axis]))axis=2;
    u=(axis+1)%3;v=(axis+2)%3;
    ds=1/Math.max(1e-12,Math.abs(velocity[axis]));
    du=velocity[u]*ds;dv=velocity[v]*ds;
    positive=velocity[axis]>0;
    pitch=dims[axis]+dims[u]+1;
    plane.fill(offset);
  }
  // Finish all reads for layer k before depositing any of its density.
  // This order also allows the initial bake to yield within large planes.
  function project(k,deposit,first,last){
    const length=dims[axis],W=dims[u],sx=strides[u],sy=strides[v];
    const origin=(positive?length-1-k:k)*strides[axis];
    const x=(du<0?length:0)+k*du,y=(dv<0?length:0)+k*dv;
    const X=Math.floor(x),Y=Math.floor(y),p=x-X,q=y-Y;
    const a=(1-p)*(1-q),b=p*(1-q),c=(1-p)*q,e=p*q;
    for(let j=first;j<last;j++){
      let at=origin+j*sy,uv=X+(Y+j)*pitch;
      if(deposit){
        for(let i=0;i<W;i++,at+=sx,uv++){
          if(!density[at])continue;
          const tau=ds*density[at];
          plane[uv]+=tau*a;plane[uv+1]+=tau*b;
          plane[uv+pitch]+=tau*c;plane[uv+pitch+1]+=tau*e;
        }
      }else{
        for(let i=0;i<W;i++,at+=sx,uv++){
          const column=a/plane[uv]+b/plane[uv+1]+c/plane[uv+pitch]+e/plane[uv+pitch+1];
          const before=column<1/offset-1e-7?1/column-offset:0;
          const tau=before+.5*ds*density[at];
          output[4*at]=tau?pack(tau):0;
          direct[at]=tau?Math.exp(-tau):1;
        }
      }
    }
  }
  function step(index,sun){
    if(index===0)begin(sun);
    if(index<4){
      const end=Math.floor((index+1)*dims[axis]/4);
      for(let k=Math.floor(index*dims[axis]/4);k<end;k++){
        project(k,false,0,dims[v]);
        project(k,true,0,dims[v]);
      }
      return;
    }
    const r=index<6?tight:wide;
    if(index%2===0){
      blur(direct,temp,1,w,r[0]);
      blur(temp,smooth,w,h,r[1]);
    }else{
      blur(smooth,temp,w*h,d,r[2]);
      const channel=index===5?1:2;
      quantise(channel,0,n);
    }
  }
  function quantise(channel,first,last){
    for(let i=first;i<last;i++)output[4*i+channel]=Math.round(255*temp[i]);
  }
  if(sun){
    begin(sun);
    const rows=Math.max(1,Math.floor(1024/dims[u]));
    for(let k=0;k<dims[axis];k++)for(let pass=0;pass<2;pass++){
      for(let j=0;j<dims[v];j+=rows){
        project(k,pass===1,j,Math.min(j+rows,dims[v]));
        yield;
      }
    }
    for(const r of [tight,wide]){
      yield* blurRows(direct,temp,1,w,r[0]);
      yield* blurRows(temp,smooth,w,h,r[1]);
      yield* blurRows(smooth,temp,w*h,d,r[2]);
      for(let i=0;i<n;i+=4096){
        quantise(r===tight?1:2,i,Math.min(n,i+4096));
        yield;
      }
    }
  }
  return {step,output,w,h,d};
}

// One Z stack for all placements avoids exhausting WebGL2's sixteen
// fragment samplers. The half-texel clamp in the shader separates bricks.
export const formLights=items=>finish(lightRows(items));
export function* lightRows(items,initialSun){
  let width=0,height=0,depth=0;
  const bricks=[];
  for(const item of items){
    const {volume}=item;
    const w=volume.width>>1,h=volume.height>>1,d=volume.depth>>1;
    width=Math.max(width,w);height=Math.max(height,h);depth+=d;
    bricks.push(yield* lightBrick(item,w,h,d,initialSun));
  }
  const image=new Uint8Array(4*width*height*depth);
  const texture=new Data3DTexture(image,width,height,depth);
  texture.name='Cloud · solar depth, local and broad visibility, sky depth';
  texture.minFilter=texture.magFilter=LinearFilter;
  const sun=new Vector3(),target=new Vector3();
  let tick=0,writes=0,behind=false;
  function copy({output,w,h},start,first,end){
    let i=first*w*4;
    for(let row=first;row<end;row++){
      let j=start+4*width*(row%h+height*Math.floor(row/h));
      for(let x=0;x<w*4;x++)image[j++]=output[i++];
    }
  }
  function publish(){
    let start=0;
    for(let b=0;b<bricks.length;b++){
      const {output,w,h,d}=bricks[b];
      if(w===width&&h===height)image.set(output,start);
      else copy(bricks[b],start,0,h*d);
      start+=4*width*height*d;
    }
    sun.copy(target);
    texture.needsUpdate=true;
    writes++;
  }
  if(initialSun){
    let start=0;
    for(const brick of bricks){
      const lines=brick.h*brick.d;
      for(let i=0;i<lines;i+=32){
        copy(brick,start,i,Math.min(lines,i+32));
        yield;
      }
      start+=4*width*height*brick.d;
    }
    sun.copy(initialSun);
    texture.needsUpdate=true;
    writes=1;
  }
  function advance(direction,finish=false){
    if(!tick&&writes&&(finish?direction.equals(sun):direction.distanceToSquared(sun)<1e-8)){
      behind=false;
      return false;
    }
    // Initialise a complete field for the first frame and hard cuts. A
    // continuous sun change spends eight calls on an unpublished back grid.
    const all=finish||!writes||direction.distanceToSquared(sun)>.068;
    if(all)tick=0;
    if(!tick)target.copy(direction);
    do{
      for(let i=0;i<bricks.length;i++)bricks[i].step(tick,target);
      if(++tick===8){
        publish();tick=0;
        // A final pointer movement can arrive on the publication frame.
        // Let on-demand hosts drain the newer direction before going idle.
        behind=direction.distanceToSquared(sun)>=1e-8;
        return true;
      }
    }while(all);
    return false;
  }
  return {advance,texture,bricks,get pending(){return tick?8-tick:behind?8:0},get writes(){return writes}};
}
