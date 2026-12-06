import assert from 'node:assert/strict';
import test from 'node:test';
import { build } from 'esbuild';

const { chromium } = await import(process.env.PLAYWRIGHT_MODULE || 'playwright');

test('FPL switches at 15 minutes without a feed update and fits both amber labels', async () => {
  const bundle = await build({
    stdin: { resolveDir: process.cwd(), loader: 'tsx', contents: `
      import { createRoot } from 'react-dom/client';
      import { MemoryRouter } from 'react-router-dom';
      import { normalizeMatch } from './src/client/api';
      import { TodaysGames } from './src/client/components/FantasyScreen';
      import './src/client/football.css';
      const root = createRoot(document.getElementById('root'));
      const date = '2026-12-05';
      window.show = (scoreStatus, update) => root.render(<MemoryRouter><TodaysGames date={date} games={{ data: [normalizeMatch({
        match_details_id: '209671', date, time: '15:00', kickoff_at: date + 'T15:00:00Z', score_status: scoreStatus, kickoff_update: update,
        league: 'Premier League', home_team: 'Man Utd', away_team: 'Coventry', tv_channels: []
      })] }} /></MemoryRouter>);
    ` },
    external: ['/fpl-updating.png'], bundle: true, write: false, outdir: 'out', jsx: 'automatic', loader: { '.woff2': 'empty' },
  });
  const browser = await chromium.launch({ channel: process.env.PLAYWRIGHT_CHANNEL || 'chrome' });
  try {
    const page = await browser.newPage({ timezoneId: "Europe/London", locale: "en-GB", viewport: { width: 375, height: 640 } });
    await page.route('https://scores.test/', route => route.fulfill({ contentType: 'text/html', body: '<div id="root"></div>' }));
    await page.goto('https://scores.test/');
    await page.clock.install({ time: new Date('2026-12-05T15:14:00Z') });
    for (const file of bundle.outputFiles) {
      if (file.path.endsWith('.css')) await page.addStyleTag({ content: file.text });
      if (file.path.endsWith('.js')) await page.addScriptTag({ content: file.text });
    }
    await page.evaluate(() => window.show('LIVE'));
    await page.locator('.fpl-game').waitFor();
    assert.equal(await page.locator('.live-clock, .kickoff-pill').count(), 0);
    await page.clock.fastForward(61_000);
    for (const [label, full] of [['Delayed', 'Delayed'], ['Postp', 'Postponed']]) {
      if (label === 'Postp') await page.evaluate(() => window.show('POSTPONED'));
      const pill = page.locator('.kickoff-pill[title="' + full + '"]');
      await pill.waitFor();
      assert.equal(await pill.locator('[aria-hidden]').innerText(), label);
      assert.equal(await pill.locator('.sr-only').textContent(), full);
      assert.equal(await pill.evaluate(el => el.offsetWidth <= el.parentElement.offsetWidth), true);
      assert.equal(await page.locator('.live-dot').count(), 0);
    }
    const update = {
      reason: 'Team coach delayed by protests', source: 'Sky Sports', url: 'https://example.org/report',
      published_at: '2026-12-05T12:54:00Z', revised_kickoff_at: '2026-12-05T16:35:00Z',
      time_source: { source: 'Club', url: 'https://example.org/club', published_at: '2026-12-05T15:45:00Z' },
    };
    await page.evaluate(value => window.show('DELAYED', value), update);
    const notice = page.locator('.kickoff-notice');
    await notice.waitFor();
    assert.match(await notice.innerText(), /16:35/);
    assert.match(await notice.innerText(), /Team coach delayed by protests/);
    assert.deepEqual(await notice.locator('a').evaluateAll(nodes => nodes.map(a => a.href)), [update.time_source.url, update.url]);
    assert.equal(await page.locator('.fpl-game .kickoff-notice').count(), 0);
    assert.equal(await notice.evaluate(el => el.scrollWidth <= el.clientWidth), true);
    await page.evaluate(value => window.show('1', value), update);
    await page.locator('.live-clock .live-dot').waitFor();
    assert.equal(await page.locator('.kickoff-pill, .kickoff-notice').count(), 0);
  } finally { await browser.close(); }
});

test('Scores retains the summary across partial refreshes and links to the full report', async () => {
  const bundle = await build({
    stdin: { resolveDir: process.cwd(), loader: 'tsx', contents: `
      import { createRoot } from 'react-dom/client';
      import { BrowserRouter, Routes, Route } from 'react-router-dom';
      import { loadDay } from './src/client/dayStore';
      import { FixtureRow } from './src/client/components/FixtureRow';
      import MatchPage from './src/client/components/MatchPage';
      import './src/client/football.css';
      const root = createRoot(document.getElementById('root'));
      window.refresh = async () => {
        const match = (await loadDay('2026-12-05', false, true)).matches[0];
        root.render(<BrowserRouter><Routes>
          <Route path="/" element={<FixtureRow match={match} />} />
          <Route path="/matches/:id" element={<MatchPage />} />
        </Routes></BrowserRouter>);
      };
      window.refresh();
    ` },
    external: ['/match-lineup-pitch.webp', '/fpl-updating.png'], bundle: true, write: false, outdir: 'out', jsx: 'automatic', loader: { '.woff2': 'empty' },
  });
  const browser = await chromium.launch({ channel: process.env.PLAYWRIGHT_CHANNEL || 'chrome' });
  try {
    const page = await browser.newPage({ timezoneId: 'Europe/London', locale: 'en-GB', viewport: { width: 375, height: 740 } });
    page.setDefaultTimeout(6000);
    const fixture = { match_details_id: '209671', date: '2026-12-05', time: '15:00', kickoff_at: '2026-12-05T15:00:00Z',
      score_status: 'DELAYED', league: 'Premier League', home_team: 'Man Utd', away_team: 'Coventry', tv_channels: [] };
    const report = { reason: 'Team coach delayed by protests', source: 'Sky Sports', url: 'https://example.org/report',
      published_at: '2026-12-05T12:54:00Z', revised_kickoff_at: '2026-12-05T16:35:00Z',
      time_source: { source: 'Club', url: 'https://example.org/club', published_at: '2026-12-05T15:45:00Z' } };
    let list = { ...fixture, kickoff_update: report };
    const detail = { ...fixture, time: '16:35', kickoff_at: report.revised_kickoff_at };
    let detailsRequested = false;
    await page.route('**/*', route => {
      const path = new URL(route.request().url()).pathname;
      if (route.request().isNavigationRequest()) return route.fulfill({ contentType: 'text/html', body: '<div id="root"></div>' });
      if (path === '/api/v1/matches') return route.fulfill({ json: [list] });
      if (path === '/api/v1/matches/209671') {
        detailsRequested = true;
        return route.fulfill({ json: detail });
      }
      return route.abort();
    });
    async function open(path) {
      await page.goto('https://scores.test' + path);
      for (const file of bundle.outputFiles) {
        if (file.path.endsWith('.css')) await page.addStyleTag({ content: file.text });
        if (file.path.endsWith('.js')) await page.addScriptTag({ content: file.text });
      }
    }
    await open('/');
    const pill = page.locator('.kickoff-summary');
    await pill.waitFor();
    list = detail;
    await page.evaluate(() => window.refresh());
    assert.match(await pill.innerText(), /16:35/);
    assert.equal(await page.locator('.kickoff-source').count(), 0);
    assert.ok(await pill.evaluate(el => el.getBoundingClientRect().right <= innerWidth));
    await pill.click();
    const notice = page.locator('.match-hero .kickoff-notice');
    await page.locator('.hero-match-date').filter({ hasNotText: 'Originally scheduled' }).waitFor();
    assert.ok(detailsRequested);
    assert.match(await notice.innerText(), /Team coach delayed by protests/);
    assert.deepEqual(await notice.locator('a').evaluateAll(nodes => nodes.map(a => a.href)), [report.time_source.url, report.url]);
    list = { ...fixture, kickoff_update: report };
    await open('/matches/209671?date=2026-12-05');
    await notice.waitFor();
    assert.match(await notice.innerText(), /16:35/);
    await open('/');
    await pill.waitFor();
    list = { ...fixture, kickoff_update: null };
    await page.evaluate(() => window.refresh());
    await pill.waitFor({ state: 'detached' });

    const clock = page.locator('.fixture-state');
    const border = () => clock.evaluate(el => getComputedStyle(el, '::after').animationName);
    async function showClock(status, label = status) {
      list = { ...fixture, score_status: status, home_score: 1, away_score: 0 };
      await page.evaluate(() => window.refresh());
      await clock.getByText(label, { exact: true }).waitFor();
    }
    await showClock('45+2', "45+2'");
    const lap = await clock.evaluate(el => {
      const animations = el.getAnimations({ subtree: true });
      for (const effect of animations) effect.pause();
      const animation = animations.find(a => a.animationName === 'live-border-lap');
      const frames = [0, 1000, 4000].map(time => {
        animation.currentTime = time;
        return getComputedStyle(el, '::after').backgroundImage;
      });
      return { duration: animation.effect.getTiming().duration, frames };
    });
    assert.equal(lap.duration, 4000);
    assert.notEqual(lap.frames[0], lap.frames[1]);
    assert.equal(lap.frames[0], lap.frames[2]);
    await showClock('HT');
    assert.equal(await border(), 'none');
    await showClock('46', "46'");
    assert.match(await border(), /live-border-lap/);
    await page.emulateMedia({ reducedMotion: 'reduce' });
    assert.equal(await border(), 'none');
    assert.notEqual(await clock.evaluate(el => getComputedStyle(el, '::after').boxShadow), 'none');
    await page.emulateMedia({ reducedMotion: 'no-preference' });
    await showClock('FT');
    assert.equal(await border(), 'none');
  } finally { await browser.close(); }
});
