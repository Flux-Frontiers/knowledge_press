// Ours, not AllWeatherJS's: its WebGPU renderer is left out. sky.js imports it
// only for a WebGPURenderer, which the forest never makes, but a build must find it.
export function createSkyBackend(){
  throw new Error('The WebGPU sky is not included');
}
