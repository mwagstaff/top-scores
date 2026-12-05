"use strict";
const { Worker, isMainThread, parentPort, workerData } = require("node:worker_threads");
const { plan, solve } = require("./planner");
async function calculate({ data, options }) {
  if (options) return plan(data, options);
  const [standard] = await solve(data.players);
  const [unlimited] = await solve(data.players, { cap: null });
  return { standard, unlimited };
}
if (!isMainThread)
  calculate(workerData).then(
    (value) => parentPort.postMessage({ value }),
    (e) => parentPort.postMessage({ error: e.message, status: e.status || 422 }),
  );

// Terminating a superseded private request also releases the solver's WASM heap.
function pool(limit = 2) {
  let active = 0;
  const queue = [],
    running = new Set();
  function pump() {
    while (active < limit && queue.length) {
      const job = queue.shift();
      if (job.signal?.aborted) {
        job.reject(new Error("Cancelled"));
        continue;
      }
      const w = new Worker(__filename, { workerData: job.input });
      active++;
      running.add(w);
      const stop = () => void w.terminate();
      const timer = setTimeout(stop, 55000);
      job.signal?.addEventListener("abort", stop, { once: true });
      w.once("message", (m) =>
        m.error ? job.reject(Object.assign(new Error(m.error), { status: m.status })) : job.resolve(m.value),
      );
      w.once("error", job.reject);
      w.once("exit", () => {
        clearTimeout(timer);
        job.signal?.removeEventListener("abort", stop);
        job.reject(new Error("Planning timed out. Try a shorter horizon."));
        running.delete(w);
        active--;
        pump();
      });
    }
  }
  return {
    run: (input, signal) =>
      new Promise((resolve, reject) => {
        if (queue.length >= 12)
          return reject(Object.assign(new Error("Scout is busy. Please retry."), { status: 429 }));
        queue.push({ input, signal, resolve, reject });
        pump();
      }),
    close() {
      for (const job of queue.splice(0)) job.reject(new Error("Stopped"));
      for (const w of running) void w.terminate();
    },
  };
}
module.exports = { pool };
