import {airRows,grainRows} from './bake.js';
import {postBake} from './preparation.js';

if(self.name==='grain')postBake(grainRows(),levels=>levels.map(level=>level.data.buffer));
else self.onmessage=({data})=>postBake(airRows(data,data.withCoverage),({daylight,coverage})=>
  coverage?[daylight.buffer,coverage.data.buffer]:[daylight.buffer]);
