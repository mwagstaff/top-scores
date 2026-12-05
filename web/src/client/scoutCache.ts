import { useEffect, useRef, useState } from "react";
import { fetchFantasy } from "./fantasyData";
import { base, type Snapshot } from "./scout";

// Only the public forecast goes to disk. The SSR seed contains just the starting squad.
const cacheName = "top-scores-scout-v1";
async function restore(seed?: Snapshot): Promise<Snapshot | undefined> {
  try {
    const cache = await caches.open(cacheName);
    const saved: Snapshot | undefined = await (await cache.match(base))?.json();
    if (!saved) return;
    if (!(Date.parse(saved.deadline) > Date.now())) {
      await cache.delete(base);
      return;
    }
    if (!saved.standard || !saved.unlimited || !saved.players?.length || !saved.weeks?.length) return;
    if (seed && seed.revision !== saved.revision && !(Date.parse(saved.updated) > Date.parse(seed.updated)))
      return;
    return { ...saved, stale: saved.stale || Date.now() - Date.parse(saved.updated) > 900000 };
  } catch {
    return;
  }
}

async function save(data: Snapshot) {
  try {
    const cache = await caches.open(cacheName);
    await cache.put(base, Response.json(data));
  } catch {
    // Private browsing and storage quotas must not prevent in-memory reuse.
  }
}

export function useForecast(seed: Snapshot | undefined, refresh: number) {
  const full = useRef<Snapshot | undefined>(undefined);
  const [data, setData] = useState(seed);
  const [error, setError] = useState("");
  useEffect(() => {
    const controller = new AbortController();
    const { signal } = controller;
    async function load() {
      if (!full.current) {
        const saved = await restore(seed);
        if (signal.aborted) return;
        if (saved) {
          full.current = saved;
          setData(saved);
        }
      }
      const previous = full.current;
      const status =
        previous && Date.parse(previous.deadline) > Date.now()
          ? await fetchFantasy<Pick<Snapshot, "revision" | "updated" | "warnings" | "stale">>(
              base + "/status",
              signal,
            )
          : undefined;
      if (signal.aborted) return;
      const next =
        previous && status?.revision === previous.revision
          ? { ...previous, ...status }
          : await fetchFantasy<Snapshot>(base, signal);
      if (signal.aborted) return;
      full.current = next;
      setData(next);
      setError("");
      if (previous?.revision !== next.revision || previous.updated !== next.updated) void save(next);
    }
    load().catch((e) => {
      if (!signal.aborted) setError(e.message);
    });
    return () => controller.abort();
  }, [seed, refresh]);
  return { data, error };
}
