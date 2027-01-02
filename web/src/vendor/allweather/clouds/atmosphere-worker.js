import {atmosphereRows} from '../weather/atmosphere.js';
import {postBake} from './preparation.js';

self.onmessage=({data})=>postBake(atmosphereRows(data),tables=>[tables.beam.buffer,tables.bounce.buffer]);
