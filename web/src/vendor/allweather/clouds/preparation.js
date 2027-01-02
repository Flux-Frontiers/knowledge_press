// Run the same kernels for an offline bake and for an interactive load.
// Await a task boundary (a microtask would just extend the current task).
// Leave headroom under 8 ms for the last row, GC and delivery to the host.
export function finish(work){
  let step;
  do step=work.next();while(!step.done);
  return step.value;
}

// One queue per thread. Concurrent sky, terrain and atmosphere requests
// must not spend three budgets in the same animation callback.
const waiting=[];
function resume(){
  waiting.shift()();
  if(waiting.length)schedule();
}
function schedule(){
  if(globalThis.scheduler?.yield)globalThis.scheduler.yield().then(resume);
  else if(typeof setImmediate==='function')setImmediate(resume);
  else if(typeof document!=='undefined'&&!document.hidden&&typeof requestAnimationFrame==='function'){
    requestAnimationFrame(resume);
  }else setTimeout(resume,0);
}
export function nextTask(){
  return new Promise(resolve=>{
    if(waiting.push(resolve)===1)schedule();
  });
}

export async function inSlices(work,report,current){
  for(;;){
    await nextTask();
    if(current&&!current())return;
    const start=performance.now();
    let step;
    do step=work.next();while(!step.done&&performance.now()-start<1.5);
    report?.(performance.now()-start);
    if(step.done)return step.value;
  }
}

// A blocked module worker (e.g. a content security policy) must not
// turn into a blocking bake on the UI thread.
export function bakeInWorker(create,work,input){
  return new Promise((resolve,reject)=>{
    const job=create();
    job.onmessage=e=>{
      job.terminate();
      if(e.data?.error)reject(new Error(e.data.error));
      else resolve(e.data);
    };
    job.onmessageerror=job.onerror=event=>{
      event.preventDefault?.();
      job.terminate();
      reject(new Error(event.message||'Cloud worker unavailable'));
    };
    if(input!==undefined){
      try{job.postMessage(input)}
      catch(error){job.terminate();reject(error)}
    }
  }).catch(()=>inSlices(work()));
}

// A dedicated worker has no input to serve. Run straight through.
export function postBake(work,transfers){
  try{
    const value=finish(work);
    self.postMessage(value,transfers(value));
  }catch(error){self.postMessage({error:String(error)})}
}
