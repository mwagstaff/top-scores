// Run after the web build. Intercept all requests, including images, so the
// rendered route exercises hydration and planning without a running API.
import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createPageRenderer } from "../page-document.mjs";
import { render } from "../dist-server/server-entry.js";
import { sample } from "../../api/scout/fixture.cjs";
import { solve, plan } from "../../api/scout/planner.js";
const { chromium } = await import(process.env.PLAYWRIGHT_MODULE || "playwright");
const asset = (path) => new URL("../dist/" + path, import.meta.url);
test("SSR Scout hydrates, edits, switches pitches and fits narrow and wide screens", async (t) => {
  const data = process.env.SCOUT_SAMPLE
    ? JSON.parse(await readFile(process.env.SCOUT_SAMPLE, "utf8"))
    : sample();
  data.deadline = "2099-09-18T10:00:00.000Z";
  if (!process.env.SCOUT_SAMPLE) data.players[0].details = [{ gw: 15, forecast: true, opponent: "NEW (H)", points: 4, clean: 0.4, minutes: 90 }];
  data.standard = (await solve(data.players))[0];
  data.unlimited = (await solve(data.players, { cap: null }))[0];
  const team = {
    ...data.standard,
    sell: Object.fromEntries(data.players.map((p) => [p.id, p.price])),
    bank: 4,
    free: 1,
    chips: [],
  };
  t.mock.method(globalThis, "fetch", async () => Response.json(data));
  const { html } = await createPageRenderer("https://example.test/api/v1", render)(
    await readFile(asset("index.html"), "utf8"),
    "/fpl/scout",
    "https://example.test",
  );
  assert.match(html, /Projected points/);
  const landing = await createPageRenderer("https://example.test/api/v1", render)(
    await readFile(asset("index.html"), "utf8"),
    "/fpl",
    "https://example.test",
  );
  const browser = await chromium.launch({ channel: process.env.PLAYWRIGHT_CHANNEL || "chrome" });
  try {
    const page = await browser.newPage({ locale: "en-GB", timezoneId: "Europe/London" });
    const errors = [];
    page.on("pageerror", (e) => errors.push(e.message));
    await page.addInitScript(() =>
      localStorage.setItem("top-scores.web.fpl.v1", JSON.stringify({ manager: 1, rivals: [], leagues: [] })),
    );
    let plans = 0,
      forecasts = 0,
      blocked = false,
      blockStatus = false;
    await page.route("**/*", async (r) => {
      const u = new URL(r.request().url()),
        path = u.pathname;
      if (u.host !== "example.test") return r.abort();
      if (path === "/fpl") return r.fulfill({ contentType: "text/html", body: landing.html });
      if (path === "/fpl/scout") return r.fulfill({ contentType: "text/html", body: html });
      if (path.startsWith("/assets/")) return r.fulfill({ path: asset(path.slice(1)).pathname });
      if (path.endsWith("/plan")) plans++;
      if (path.endsWith("/scout")) forecasts++;
      if (blocked || (blockStatus && path.endsWith("/status"))) return r.abort();
      if (path.endsWith("/manager/1")) return r.fulfill({ json: { gw: 14, team, scores: {} } });
      if (path.endsWith("/history")) return r.fulfill({ json: {
        expertTotals: { FFScout: { scout: 101, expert: 110, weeks: 2, retrospective: 1 }, PL: { scout: 51, expert: 0, weeks: 1, retrospective: 0 } },
        rows: [
          { season: "2026", gw: 14, projected: 61, score: 68, average: 44, captainScore: 18, experts: { FFScout: { scout: 51, expert: 60, retrospective: true }, PL: { scout: 51, expert: 0, retrospective: false } } },
          { season: "2026", gw: 13, projected: 58, score: 62, average: 40, captainScore: 16, experts: { FFScout: { scout: 50, expert: 50, retrospective: false } } },
        ],
      } });
      if (path.endsWith("/plan")) {
        const response = await plan(data, r.request().postDataJSON());
        // Force an incoming bench player to exercise the marker independently
        // of whether the optimiser prefers rolling this particular transfer.
        const pick = response.plans[0];
        if (pick) {
          const incoming = pick.ids.at(-1);
          const outgoing = data.players.find(
            (p) => !pick.ids.includes(p.id) && p.pos === data.players.find((x) => x.id === incoming).pos,
          );
          pick.moves = [{ in: incoming, out: outgoing.id, sale: 45, buy: 45, playerGain: 1, starts: false }];
        }
        return r.fulfill({ json: response });
      }
      if (path.endsWith("/status"))
        return r.fulfill({
          json: {
            revision: data.revision,
            updated: data.updated,
            stale: false,
            warnings: ["Checked for new projections."],
          },
        });
      if (path.endsWith("/scout")) return r.fulfill({ json: data });
      return r.fulfill({ status: 404, json: { error: "Fixture unavailable" } });
    });
    const warmed = page.waitForResponse((r) => r.url().endsWith("/plan") && r.ok());
    await page.goto("https://example.test/fpl");
    const launch = page.getByRole("link", { name: /Scout/ }).first();
    await launch.waitFor({ timeout: 6000 });
    assert.equal(await launch.evaluate((el) => getComputedStyle(el).backgroundColor), "rgb(98, 239, 208)");
    await warmed;
    await launch.click();
    page.setDefaultTimeout(8000);
    const tabs = page.locator(".sc-tabs button");
    await page
      .locator('.sc-tabs button[aria-label^="Best existing XI, "]:not([aria-label*="enter squad"])')
      .waitFor();
    assert.deepEqual(await tabs.locator("span").allTextContents(), ["Scout", "Mine", "Best XI", "Transfers"]);
    await tabs.nth(2).click();
    assert.equal(await tabs.nth(2).getAttribute("aria-pressed"), "true");
    await page.getByRole("link", { name: /Projected points/ }).click();
    await page.locator(".sc-choice").first().waitFor();
    assert.equal(await page.locator(".fpl-pitch").count(), 0);
    assert.equal(await page.locator(".sc-choice").count(), 4);
    await page.locator(".sc-choice").filter({ hasText: "Recommended transfers" }).click();
    await page.locator(".fpl-bench .sc-incoming .sc-in-badge").waitFor({ timeout: 5000 });
    assert.match(await page.locator(".sc-change").innerText(), /in for/);
    await page.getByRole("link", { name: /Captain and chips/ }).click();
    await page.getByText("Captain options", { exact: true }).waitFor();
    await page.goBack();
    await page.locator(".sc-tabs").waitFor();
    assert.equal(await tabs.nth(3).getAttribute("aria-pressed"), "true");
    blocked = true;
    await page.getByRole("link", { name: "← FPL" }).click();
    await launch.click();
    await page.locator(".sc-in-badge").waitFor({ timeout: 1500 });
    assert.equal(await tabs.nth(3).getAttribute("aria-pressed"), "true");
    assert.equal(await page.locator(".fpl-player").count(), 15);
    assert.equal(plans, 1);
    assert.equal(forecasts, 1);
    blocked = false;

    // A new document can plan from the complete public cache even if status fails.
    blockStatus = true;
    await page.reload();
    await page
      .locator('.sc-tabs button[aria-label^="Best existing XI, "]:not([aria-label*="enter squad"])')
      .waitFor();
    assert.equal(forecasts, 1);
    blockStatus = false;
    await tabs.first().click();
    assert.equal(await page.locator(".sc-in-badge").count(), 0);
    await page.evaluate(() => window.dispatchEvent(new Event("focus")));
    await page.getByText("Checked for new projections.").waitFor({ timeout: 5000 });
    for (const width of [320, 390, 1280]) {
      await page.setViewportSize({ width, height: 900 });
      assert.equal(await page.locator(".fpl-pitch .fpl-player").count(), 11);
      assert.equal(await page.locator(".fpl-pitch + .fpl-bench .fpl-player").count(), 4);
      assert.equal(await page.locator(".fpl-player .fpl-player-photo").count(), 15);
      assert.equal(await page.locator(".fpl-player .fpl-player-score").count(), 15);
      assert.equal(await page.locator(".fpl-player .fpl-player-detail").count(), 15);
      assert.equal(await page.locator(".fpl-player-photo b").count(), 2);
      assert.equal(
        await page.locator(".fpl-points-stat strong").innerText(),
        data.standard.points.toFixed(1),
      );
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true);
      if (process.env.SCOUT_SCREENSHOTS)
        await page.screenshot({ path: process.env.SCOUT_SCREENSHOTS + "/" + width + ".png", fullPage: true });
    }
    await page.getByRole("button", { name: "Table", exact: true }).click();
    await page.locator(".sc-player").first().click();
    await page.getByText("Lock in XI", { exact: true }).waitFor();
    await page.keyboard.press("Escape");
    await page.locator("dialog[open]").waitFor({state:"hidden"});
    assert.equal(new URL(page.url()).pathname, "/fpl/scout");
    await page.locator(".sc-player").first().click();
    await page.getByText("Lock in XI", { exact: true }).click();
    await page.getByText(/Custom Scout picks/).waitFor();
    await page.getByRole("link", { name: /Squad settings/ }).click();
    await page.getByText("Reset Scout picks").click();
    await page.getByRole("link", { name: /Squad settings/ }).click();
    await page.getByText("Edit planning inputs").click();
    await page.getByLabel("Free transfers left").fill("0");
    await page.getByText("Use this squad").click();
    await page.getByText("Manual scenario").waitFor();
    await page.keyboard.press("Escape");
    await page.waitForURL(url => url.pathname === "/fpl/scout" && !url.searchParams.has("view"));
    await page.getByRole("link", { name: /Transfer planner/ }).click();
    await page.getByLabel("Plan for").selectOption("3");
    await page.getByText("Performance", { exact: true }).click();
    await page.getByText("Scout performance").waitFor();
    const season = page.locator(".sc-expert-season");
    await season.getByText("Fantasy Football Scout").waitFor();
    assert.match(await season.innerText(), /2 shared weeks · 1 captured after deadline/);
    assert.match(await season.innerText(), /Top Scores\s+101/);
    assert.match(await season.innerText(), /Expert\s+110/);
    const weeks = page.locator(".sc-history-row");
    assert.match(await weeks.first().innerText(), /Expert\s+0/);
    assert.match(await weeks.last().innerText(), /No selection recorded/);
    for (const width of [320, 1280]) {
      await page.setViewportSize({width, height: 844});
      assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
      if (process.env.SCOUT_SCREENSHOTS)
        await page.locator(".sc-history").screenshot({path: process.env.SCOUT_SCREENSHOTS + "/performance-" + width + ".png"});
    }
    await page.getByText("Upcoming picks", { exact: true }).click();
    assert.equal(await page.getByLabel("Plan for").inputValue(), "3");
    await page.getByRole("link", { name: /Back to pitch/ }).click();
    await page.getByText("Manual scenario").waitFor();
    // A changed revision downloads the new forecast. An expired disk entry
    // must also trigger a full read, even when its revision still matches.
    data.revision += "-new";
    const changed = page.waitForResponse((r) => r.url().endsWith("/fantasy/scout"));
    await page.getByRole("button", { name: "Refresh", exact: true }).click();
    await changed;
    await page.waitForFunction(async (revision) => {
      const saved = await caches.match("/api/v1/fantasy/scout");
      return saved && (await saved.json()).revision === revision;
    }, data.revision);
    await page.evaluate(async () => {
      const cache = await caches.open("top-scores-scout-v1");
      const path = "/api/v1/fantasy/scout";
      const saved = await (await cache.match(path)).json();
      await cache.put(path, Response.json({ ...saved, deadline: "2000-01-01T00:00:00Z" }));
    });
    const renewed = page.waitForResponse((r) => r.url().endsWith("/fantasy/scout"));
    await page.goto("https://example.test/fpl");
    await renewed;
    assert.equal(forecasts, 3);
    assert.deepEqual(errors, []);
  } finally {
    await browser.close();
  }
});

test("Scout waits for this round, keeps Performance open and recovers on refresh", async (t) => {
  const data = sample();
  data.deadline = "2099-09-18T10:00:00.000Z";
  data.standard = data.unlimited = (await solve(data.players))[0];
  const player = data.players.find(p => !data.standard.ids.includes(p.id));
  player.details = [{ gw: 16, forecast: true }];
  t.mock.method(globalThis, "fetch", async () => Response.json(data));
  const { html } = await createPageRenderer("https://example.test/api/v1", render)(
    await readFile(asset("index.html"), "utf8"), "/fpl/scout", "https://example.test",
  );
  assert.match(html, /The Scout is in the stands/);
  assert.doesNotMatch(html, /class="sc-tabs"/);
  const browser = await chromium.launch({ channel: process.env.PLAYWRIGHT_CHANNEL || "chrome" });
  try {
    const page = await browser.newPage({ reducedMotion: "no-preference", timezoneId: "Europe/London",
      locale: Intl.DateTimeFormat().resolvedOptions().locale, viewport: { width: 1440, height: 844 } });
    page.setDefaultTimeout(8000);
    await page.route("**/*", r => {
      const path = new URL(r.request().url()).pathname;
      if (path === "/fpl/scout") return r.fulfill({ contentType: "text/html", body: html });
      if (/^\/(assets\/|generated-assets\/|scout-stands.webp)/.test(path))
        return r.fulfill({ path: asset(path.slice(1)).pathname });
      if (path.endsWith("/scout")) return r.fulfill({ json: data });
      if (path.endsWith("/status")) return r.fulfill({ json: { revision: data.revision } });
      if (path.endsWith("/history")) return r.fulfill({ json: { rows: [] } });
      return r.fulfill({ status: 404, json: {} });
    });
    await page.goto("https://example.test/fpl/scout");
    assert.equal(await page.locator(".site-header").count(), 1);
    const art = page.locator(".sc-stands");
    await art.locator("img").evaluate(img => img.decode());
    assert.equal(await art.evaluate(el => el.getAnimations({ subtree: true }).length), 2);
    for (const width of [1440, 375]) {
      await page.setViewportSize({ width, height: 844 });
      assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
      if (process.env.SCOUT_SCREENSHOTS)
        await page.screenshot({ path: process.env.SCOUT_SCREENSHOTS + "/waiting-" + width + ".png" });
    }
    await page.emulateMedia({ reducedMotion: "reduce" });
    assert.equal(await art.evaluate(el => el.getAnimations({ subtree: true }).length), 0);
    await page.getByRole("button", { name: "Performance" }).click();
    await page.getByText("Scout performance").waitFor();
    await page.getByRole("button", { name: "Upcoming picks" }).click();
    await art.waitFor();
    player.details[0].gw = 15;
    data.revision += "-partial";
    data.warnings = ["Some BSD forecasts are missing."];
    await page.evaluate(() => window.dispatchEvent(new Event("focus")));
    await page.getByText(data.warnings[0]).waitFor();
    await page.locator(".sc-tabs").waitFor();
    assert.equal(await art.count(), 0);
  } finally {
    await browser.close();
  }
});
