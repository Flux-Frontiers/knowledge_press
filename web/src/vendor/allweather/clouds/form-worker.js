import {detailLevels} from './form-detail.js';
import {postBake} from './preparation.js';

postBake(detailLevels(),levels=>levels.map(level=>level.data.buffer));
