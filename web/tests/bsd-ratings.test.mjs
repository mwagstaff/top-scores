import test from "node:test";
import assert from "node:assert/strict";
import { build } from "esbuild";

test("fixture sorting prefers BSD IDs, preserves missing ratings and supports national names", async () => {
  const result = await build({
    entryPoints: ["src/client/matchGrouping.ts"], bundle: true, platform: "node",
    format: "esm", write: false,
  });
  const { TeamRatingLookup } = await import("data:text/javascript;base64," +
    Buffer.from(result.outputFiles[0].contents).toString("base64"));
  const lookup = new TeamRatingLookup([
    { name: "United", bsdId: "17", points: 1900, aliases: [] },
    { name: "United", bsdId: "18", points: null, aliases: [] },
    { name: "England", points: 2000, aliases: [] },
  ], 1000);
  assert.equal(lookup.resolvedRating("Other", "17"), 1900);
  assert.equal(lookup.resolvedRating("United", "18"), 1000);
  assert.equal(lookup.resolvedRating("England", "99"), 2000);
});
