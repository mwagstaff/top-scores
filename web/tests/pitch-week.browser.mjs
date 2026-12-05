import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createPageRenderer } from '../page-document.mjs';
import { render } from '../dist-server/server-entry.js';
const { chromium } = await import(process.env.PLAYWRIGHT_MODULE || 'playwright');
const asset = path => new URL('../dist/' + path, import.meta.url);

function fixture() {
  const preferences = {manager:1,rivals:[],leagues:[]};
  const players = [1,2,2,2,3,3,3,3,3,4,4,1,2,2,4].map((element_type,i)=>({
    id:i+1, pickPosition:i+1, element_type, web_name:i ? 'Player '+i : 'Kinsky', team:1,
    fixtures:[{team_h:1,team_a:2}], stats:{}, rawPoints:3, multiplier:1, started:true, status:'a'
  }));
  const event = {id:13,name:'Gameweek 13'};
  const deadline = new Date(Date.now()+3600000).toISOString();
  const squad = {profile:{id:1,name:'Magic Muck',player_first_name:'Mike',player_last_name:'W',leagues:{classic:[]}},
    players,event,events:[event],teams:[{id:2,short_name:'TOT'}],preferUpcoming:true,nextDeadline:deadline,
    finalized:true,points:43,history:{value:1021,total_points:763},notes:[],substitutions:[]};
  return {preferences, players, deadline, squad};
}

test('private and scoring XIs fit above the fold and revoked picks disappear', async () => {
  const {preferences, players, deadline, squad} = fixture();
  let pitch = {manager:1,gw:14,updated:Date.now(),deadline,value:1021,players:[{...players[0],web_name:'Raya'},...players.slice(1)]};
  const {html} = await createPageRenderer('https://example.test/api/v1',render)(
    await readFile(asset('index.html'),'utf8'),'/fpl','https://example.test');
  const browser = await chromium.launch({channel:process.env.PLAYWRIGHT_CHANNEL || 'chrome'});
  try {
    const page = await browser.newPage();
    page.setDefaultTimeout(6000);
    const errors = [];
    page.on('pageerror',e=>errors.push(e.message));
    await page.route('**/*',route=>{
      const path = new URL(route.request().url()).pathname;
      if(path==='/fpl') return route.fulfill({contentType:'text/html',body:html});
      if(path.startsWith('/assets/')) return route.fulfill({path:asset(path.slice(1)).pathname});
      if(path==='/api/fpl-sync/state') return route.fulfill({json:{revision:1,preferences}});
      if(path==='/api/fpl-sync/pitch') return route.fulfill({contentType:'application/json',body:JSON.stringify(pitch)});
      if(path==='/api/fpl/entry/1') return route.fulfill({json:squad});
      return route.fulfill({status:404,json:{error:'Unavailable'}});
    });
    await page.goto('https://example.test/fpl');
    const field = page.locator('.fpl-pitch');
    await field.getByText('Raya',{exact:true}).waitFor();
    for(const [width,height] of [[320,568],[375,667],[390,844],[768,1024],[1024,768],[1280,600],[1366,650],[1440,900]]) {
      await page.setViewportSize({width,height});
      for(const [button,keeper] of [['GW14 team','Raya'],['GW13 points','Kinsky']]) {
        await page.getByRole('button',{name:button,exact:true}).click();
        await field.getByText(keeper,{exact:true}).waitFor();
        await page.evaluate(async()=>{window.scrollTo(0,0);await document.fonts.ready;await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));});
        const bounds = await field.evaluate(el=>[el,...el.querySelectorAll('.fpl-player')].map(n=>n.getBoundingClientRect().toJSON()));
        assert.equal(bounds.length,12);
        console.log(width,height,keeper,bounds[0].top,bounds[0].bottom);
        if(process.env.PITCH_SHOTS) await page.screenshot({path:'/tmp/pitch-'+width+'-'+keeper+'.png'});
        const bottom = await page.locator('.main-nav').evaluate(el=>getComputedStyle(el).position==='fixed' ? el.getBoundingClientRect().top : innerHeight);
        assert.ok(bounds.every(b=>b.bottom<=bottom && b.top>=0 && b.left>=0 && b.right<=width));
      }
    }
    await page.getByRole('button',{name:'GW14 team'}).click();
    pitch=null;
    await page.getByRole('button',{name:'Refresh',exact:true}).click();
    await field.getByText('Kinsky',{exact:true}).waitFor();
    assert.deepEqual(errors,[]);
  } finally { await browser.close(); }
});

test('FPL maintenance, unreachable service, cached squad and automatic recovery', async () => {
  const {preferences, squad} = fixture();
  const {html} = await createPageRenderer('https://example.test/api/v1',render)(
    await readFile(asset('index.html'),'utf8'),'/fpl','https://example.test');
  const browser = await chromium.launch({channel:process.env.PLAYWRIGHT_CHANNEL || 'chrome'});
  try {
    const page = await browser.newPage({viewport:{width:320,height:720}});
    page.setDefaultTimeout(6000);
    await page.clock.install();
    let requests = 0;
    let state = 'updating';
    await page.route('**/*', route => {
      const path = new URL(route.request().url()).pathname;
      if (path === '/fpl') return route.fulfill({contentType:'text/html',body:html});
      if (path.startsWith('/assets/') || path.startsWith('/generated-assets/') || path === '/fpl-updating.png') return route.fulfill({path:asset(path.slice(1)).pathname});
      if (path === '/api/fpl-sync/state') return route.fulfill({json:{revision:1,preferences}});
      if (path === '/api/fpl/entry/1') {
        requests++;
        if (state === 'offline') return route.abort();
        if (state === 'updating') return route.fulfill({status:503,json:{code:'fantasy_game_updating'}});
        return route.fulfill({json:squad});
      }
      return route.fulfill({status:404,json:{error:'Unavailable'}});
    });
    await page.goto('https://example.test/fpl');
    await page.getByText('The game is updating').waitFor();
    const ball = page.locator('.fpl-server-ball');
    const positions = await ball.evaluate(el => [0, 750].map(time => {
      for (const animation of el.getAnimations()) {
        animation.pause();
        animation.currentTime = time;
      }
      return getComputedStyle(el).backgroundPosition;
    }));
    assert.notEqual(positions[0], positions[1]);
    assert.ok(await ball.evaluate(el=>el.closest('section').getBoundingClientRect().right <= innerWidth));
    if (process.env.PITCH_SHOTS) await page.screenshot({path:'/tmp/fpl-mobile.png'});
    await page.emulateMedia({reducedMotion:'reduce'});
    assert.equal(await ball.evaluate(el=>el.getAnimations().length),0);
    state = 'offline';
    await page.getByText('Check now').click();
    await page.getByText('Waiting for FPL').waitFor();
    state = 'ready';
    await page.clock.fastForward(31000);
    await page.locator('.fpl-pitch').waitFor();
    await page.setViewportSize({width:1280,height:800});
    state = 'updating';
    await page.getByRole('button',{name:'Refresh',exact:true}).click();
    await page.getByText(/Showing your last saved team/).waitFor();
    assert.ok(await page.locator('.fpl-pitch').isVisible());
    if (process.env.PITCH_SHOTS) await page.screenshot({path:'/tmp/fpl-cached.png'});
    await page.getByText(/Scores may be out of date/).waitFor();
    state = 'ready';
    const before = requests;
    await page.clock.fastForward(60000);
    assert.equal(requests, before);
    await page.clock.fastForward(60000);
    await ball.waitFor({state:'detached'});
  } finally { await browser.close(); }
});

test('today’s games distinguish no scoring players from zero points', async () => {
  const { preferences, squad, players } = fixture();
  squad.preferUpcoming = false;
  const clubs = ['Arsenal', 'Chelsea', 'Liverpool', 'Everton', 'Fulham', 'Brentford', 'Leeds', 'Brighton'];
  squad.teams = clubs.map((name, i) => ({ id: i + 1, name, short_name: name.slice(0, 3) }));
  const { html } = await createPageRenderer('https://example.test/api/v1', render)(
    await readFile(asset('index.html'), 'utf8'), '/fpl', 'https://example.test');
  const browser = await chromium.launch({ channel: process.env.PLAYWRIGHT_CHANNEL || 'chrome' });
  try {
    const page = await browser.newPage({ timezoneId: 'UTC' });
    const date = new Date().toISOString().slice(0, 10);
    const matches = [0, 2, 4, 6].map(i => ({
      date, time: '15:00', league: 'Premier League', home_team: clubs[i], away_team: clubs[i + 1],
    }));
    players.forEach((player, i) => {
      const bench = i >= 11;
      player.team = bench ? 3 : i === 0 ? 7 : 1;
      player.fixtures = [{ team_h: player.team, team_a: player.team + 1, kickoff_time: date + 'T15:00:00Z' }];
      player.multiplier = bench ? 0 : i === 0 ? 2 : 1;
      player.rawPoints = bench ? 3 : i === 0 ? 2 : 0;
    });
    await page.route('**/*', route => {
      const path = new URL(route.request().url()).pathname;
      if (path === '/fpl') return route.fulfill({ contentType: 'text/html', body: html });
      if (path.startsWith('/assets/')) return route.fulfill({ path: asset(path.slice(1)).pathname });
      if (path === '/api/fpl-sync/state') return route.fulfill({ json: { revision: 1, preferences } });
      if (path === '/api/fpl/entry/1') return route.fulfill({ json: squad });
      if (path === '/api/v1/matches') return route.fulfill({ json: matches });
      return route.fulfill({ status: 404, json: {} });
    });
    await page.goto('https://example.test/fpl');
    const pills = page.locator('.fpl-game-points');
    await pills.first().waitFor({ timeout: 6000 });
    assert.deepEqual(await pills.evaluateAll(nodes => nodes.map(node =>
      [node.querySelector('[aria-hidden]')?.textContent ?? node.textContent.trim(), getComputedStyle(node).backgroundColor])), [
      ['0 pts', 'rgb(171, 44, 42)'], ['-', 'rgb(98, 105, 115)'],
      ['-', 'rgb(98, 105, 115)'], ['4 pts', 'rgb(242, 186, 72)'],
    ]);
  } finally { await browser.close(); }
});
