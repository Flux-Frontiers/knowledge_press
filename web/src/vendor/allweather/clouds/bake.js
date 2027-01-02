import {noiseRows,volumeWidth} from './noise.js';
import {daylightRows} from '../weather/solar-air.js';
import {optics} from '../weather/optics.js';
import {coverageRows} from '../weather/coverage.js';
import {levelRows} from '../gpu/volume.js';
import {finish} from './preparation.js';

// Two halves of similar cost, so that two workers can share the wait.
export function* airRows(options,withCoverage=true){
  const {turbidity,groundAlbedo}=optics(options);
  const daylight=yield* daylightRows(options);
  const coverage=withCoverage?yield* coverageRows():null;
  return {daylight,coverage,turbidity,groundAlbedo};
}
export function* grainRows(){
  const noise=yield* noiseRows();
  return yield* levelRows({data:noise,width:volumeWidth,height:volumeWidth,depth:volumeWidth});
}
export const joinSky=({coverage,...air},levels)=>({fields:{...air,noise:levels[0].data},coverage,levels});
export function* skyRows(options){
  return joinSky(yield* airRows(options),yield* grainRows());
}

export const bakeSky=options=>finish(skyRows(options)).fields;
