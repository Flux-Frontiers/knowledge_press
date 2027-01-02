# AllWeatherJS: rain, snow, lightning, weather sound and clouds

Unchanged from [AllWeatherJS](https://github.com/maxliebscher/AllWeatherJS)
0.3.0, commit `d25ebd8effdea2f3248720fa229bdce6f0782cd1`, its `src/` folder:

| File | For |
| --- | --- |
| `precipitation.js`, `precipitation-core.js` | Rain and snow (`src/game/Precipitation.tsx`) |
| `directed-strikes.js`, `weather/strikes.js`, `weather/channel.js` | Bolts (`src/game/Lightning.tsx`) |
| `sound-dsp.js` | Rain and thunder (`src/game/weatherSoundWorker.ts`) |
| `sky.js` and the rest of `clouds/`, `weather/`, `gpu/volume.js`, `prepare.js`, `storm-front.js` | The `?clouds` sky (`src/game/CloudSky.tsx`) |

MIT, Max Liebscher and contributors; see `LICENSE`.
`public/licenses/allweatherjs.txt` carries the notice into every build. The
`.d.ts` files are ours and cover only what the forest uses.

Copied, not installed: the project is young and changes daily, and the forest
needs only these files. Keep them unedited so an update is a plain copy.

Its `sound.js` is left out: it plays through an AudioWorklet, which browsers
allow only on HTTPS and localhost.

`gpu/index.js` is ours: a stand-in for its WebGPU renderer, which is left out.
So are its sculpted cloud forms (`clouds/forms/*.bin`, 1 MB), which the forest
does not place.
