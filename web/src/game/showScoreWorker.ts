/// <reference lib="webworker" />
// Makes the drone show's sound off the main thread: it takes a few seconds.
import { showScore } from "./showScore";

const score = showScore();
(self as unknown as DedicatedWorkerGlobalScope).postMessage(score, score.map((x) => x.buffer));
