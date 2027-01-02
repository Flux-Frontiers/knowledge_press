# AllWeatherJS: rain, snow, lightning and weather sound

Unchanged from [AllWeatherJS](https://github.com/maxliebscher/AllWeatherJS)
0.3.0, commit `d25ebd8effdea2f3248720fa229bdce6f0782cd1`, its `src/` folder:

| File | For |
| --- | --- |
| `precipitation.js`, `precipitation-core.js` | Rain and snow (`src/game/Precipitation.tsx`) |
| `directed-strikes.js`, `weather/strikes.js`, `weather/channel.js` | Bolts (`src/game/Lightning.tsx`) |
| `sound-dsp.js` | Rain and thunder (`src/game/weatherSoundWorker.ts`) |

MIT, Max Liebscher and contributors; see `LICENSE`.
`public/licenses/allweatherjs.txt` carries the notice into every build. The
`.d.ts` files are ours and cover only what the forest uses.

Copied, not installed: the project is young and changes daily, and the forest
needs only these files. Keep them unedited so an update is a plain copy.

Its `sound.js` is left out: it plays through an AudioWorklet, which browsers
allow only on HTTPS and localhost.
