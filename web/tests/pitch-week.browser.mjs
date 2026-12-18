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
  [players[8].element_type, players[14].element_type] = [players[14].element_type, players[8].element_type];
  squad.chip = 'bboost';
  Object.assign(players[0], {inPlay:true, stats:{minutes:67}});
  Object.assign(players[1], {inPlay:true, stats:{minutes:0}});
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
      if(path.startsWith('/assets/') || path.startsWith('/generated-assets/')) return route.fulfill({path:asset(path.slice(1)).pathname});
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
        if (width === 320) {
          const active = field.locator('.fpl-player.is-live');
          assert.equal(await active.count(), keeper === 'Kinsky' ? 1 : 0);
          if (keeper === 'Kinsky') {
            assert.match(await active.getAttribute('aria-label'), /live/);
            const animation = () => active.evaluate(el => getComputedStyle(el, '::after').animationDuration);
            assert.match(await animation(), /^4s/);
            await page.emulateMedia({reducedMotion:'reduce'});
            assert.equal(await active.evaluate(el => getComputedStyle(el, '::after').animationName), 'none');
            await page.emulateMedia({reducedMotion:'no-preference'});
          }
        }
        const bounds = await field.evaluate(el=>[el,...el.querySelectorAll('.fpl-player')].map(n=>n.getBoundingClientRect().toJSON()));
        assert.equal(bounds.length,12);
        const badge = field.getByRole('img', {name:'Bench Boost active this gameweek'});
        assert.equal(await badge.count(), keeper === 'Kinsky' ? 1 : 0);
        if (keeper === 'Kinsky') {
          const rect = await badge.evaluate(async img => { await img.decode(); return img.getBoundingClientRect().toJSON(); });
          await field.getByRole('button', {name:'About Bench Boost'}).click();
          const dialog = page.getByRole('dialog', {name:'Bench Boost'});
          await dialog.getByText('Score points from all 15 players in your squad for one Gameweek.').waitFor();
          assert.ok((await dialog.locator('img').boundingBox()).width > rect.width);
          await page.keyboard.press('Escape');
          assert.equal(await dialog.count(), 0);
          assert.ok(rect.right <= bounds[0].right && rect.bottom <= bounds[0].bottom);
          assert.ok(bounds.slice(1).every(card => card.right <= rect.left || card.left >= rect.right || card.bottom <= rect.top), JSON.stringify({rect, overlapping:bounds.slice(1).filter(card => card.right > rect.left && card.left < rect.right && card.bottom > rect.top)}));
        }
        console.log(width,height,keeper,bounds[0].top,bounds[0].bottom);
        if(process.env.PITCH_SHOTS) await page.screenshot({path:'/tmp/pitch-'+width+'-'+keeper+'.png'});
        const bottom = await page.locator('.main-nav').evaluate(el=>getComputedStyle(el).position==='fixed' ? el.getBoundingClientRect().top : innerHeight);
        assert.ok(bounds.every(b=>b.bottom<=bottom && b.top>=0 && b.left>=0 && b.right<=width));
      }
    }
    await page.getByRole('button',{name:'GW14 team'}).click();
    for (const [code, label] of [['wildcard_2', 'Wildcard'], ['freehit', 'Free Hit'], ['3xc', 'Triple Captain']]) {
      pitch.chip = code;
      await page.getByRole('button',{name:'Refresh',exact:true}).click();
      await field.getByRole('button',{name:'About ' + label}).click();
      const dialog = page.getByRole('dialog',{name:label});
      await dialog.locator('img').evaluate(img => img.decode());
      assert.ok((await dialog.locator('p').innerText()).length > 30);
      await dialog.getByRole('button',{name:'Close'}).click();
    }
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

test('Scout ranks among rivals, swaps the pitch and bench, and leaves planning available', async () => {
  const {preferences, squad} = fixture();
  squad.started = true;
  squad.points = 9;
  const scores = [37,11,10,9,2,0];
  preferences.rivals = scores.map((_,i) => i+2);
  const scout = {...squad, gw:13, points:8, value:995,
    players:squad.players.map(p => ({...p, web_name:'Scout '+p.id}))};
  const {html} = await createPageRenderer('https://example.test/api/v1',render)(
    await readFile(asset('index.html'),'utf8'),'/fpl','https://example.test');
  const browser = await chromium.launch({channel:process.env.PLAYWRIGHT_CHANNEL || 'chrome'});
  try {
    const page = await browser.newPage();
    page.setDefaultTimeout(5000);
    await page.route('**/*',route=>{
      const path = new URL(route.request().url()).pathname;
      if(path==='/fpl') return route.fulfill({contentType:'text/html',body:html});
      if(path.startsWith('/assets/')) return route.fulfill({path:asset(path.slice(1)).pathname});
      if(path==='/api/fpl-sync/state') return route.fulfill({json:{revision:1,preferences}});
      if(path==='/api/fpl/entry/1') return route.fulfill({json:squad});
      const id = Number(path.match(/^\/api\/fpl\/entry\/(\d+)$/)?.[1]);
      if(preferences.rivals.includes(id)) return route.fulfill({json:{
        ...squad, points:scores[id-2], profile:{...squad.profile,id,name:'Rival '+id}
      }});
      if(path==='/api/fpl/scout/13') return route.fulfill({json:scout});
      return route.fulfill({status:404,json:{error:'Unavailable'}});
    });
    await page.goto('https://example.test/fpl');
    for (const width of [1440,390]) {
      await page.setViewportSize({width,height:900});
      await page.getByText('You lead the Scout by 1 point').waitFor();
      const buttons = page.locator('.fpl-manager-strip .fpl-manager-pill');
      await buttons.nth(7).waitFor();
      assert.deepEqual(await buttons.locator('b').allTextContents(),['9','37','11','10','9','8','2','0']);
      await buttons.nth(5).click();
      await page.getByText('Scout 1',{exact:true}).waitFor();
      await page.getByText('Scout 15',{exact:true}).waitFor();
      assert.equal(await buttons.nth(5).getAttribute('aria-pressed'),'true');
      assert.equal(await page.locator('.fpl-scout-link').getAttribute('href'),'/fpl/scout');
      await buttons.first().click();
      await page.getByText('Kinsky',{exact:true}).waitFor();
    }
    scout.points = 40;
    await page.getByRole('button',{name:'Refresh',exact:true}).click();
    await page.getByText('The Scout leads you by 31 points').waitFor();
    assert.deepEqual(await page.locator('.fpl-manager-pill b').allTextContents(),['9','40','37','11','10','9','2','0']);
    scout.points = 9;
    await page.getByRole('button',{name:'Refresh',exact:true}).click();
    await page.getByText('You and the Scout are level').waitFor();
    assert.equal(await page.locator('.fpl-manager-pill').nth(5).getAttribute('aria-label'),'Scout, 9 points, gameweek 13');
  } finally { await browser.close(); }
});

test('Form matches history colours, opens the exact row and Escape returns to the FPL pitch', async () => {
  const {preferences, squad} = fixture();
  const teams = [{id:1,name:'Brighton',short_name:'BHA'}, {id:2,name:'Nottingham Forest',short_name:'NFO'}];
  const player = {...squad.players[0],first_name:'Test',second_name:'Defender',now_cost:56,ep_next:'3.0'};
  const history = Array.from({length:6},(_,i)=>({fixture:i+1,round:i+1,opponent_team:2,was_home:false,
    team_h_score:2,team_a_score:0,total_points:[-1,8,0,1,2,5][i],minutes:[95,90,0,1,59,60][i],goals_scored:0,assists:0,bonus:1}));
  const fixtures = Array.from({length:7},(_,i)=>({id:i+7,event:i<3?7:i+7,team_h:1,team_a:2,is_home:true,difficulty:3,xp:2.5}));
  const {html} = await createPageRenderer('https://example.test/api/v1',render)(
    await readFile(asset('index.html'),'utf8'),'/fpl','https://example.test');
  const browser = await chromium.launch({channel:process.env.PLAYWRIGHT_CHANNEL || 'chrome'});
  try {
    for (const width of [1280,375,320]) {
      const page = await browser.newPage({viewport:{width,height:680}});
      page.setDefaultTimeout(5000);
      const errors = [];
      page.on('pageerror',e=>errors.push(e.message));
      let requests = 0;
      let beforeKickoff = false;
      let started = false;
      await page.route('**/*',route=>{
        const path = new URL(route.request().url()).pathname;
        if(path==='/fpl') return route.fulfill({contentType:'text/html',body:html});
        if(path.startsWith('/assets/')) return route.fulfill({path:asset(path.slice(1)).pathname});
        if(path==='/logos/team') return route.fulfill({path:asset('generated-assets/team-logos/nottm-forest.png').pathname});
        if(path==='/api/fpl-sync/state') return route.fulfill({json:{revision:1,preferences}});
        if(path==='/api/fpl/entry/1') return route.fulfill({json:squad});
        if(path==='/api/fpl/player/1') {
          requests++;
          const rows = beforeKickoff ? [...history, {...history[0], fixture:7, round:7, minutes:0, total_points:0,
            team_h_score:null, team_a_score:null, kickoff_time:new Date(Date.now()+86400000).toISOString()}] : history;
          return route.fulfill({json:{player,teams,history:rows,fixtures,alternatives:[]}});
        }
        if(path.endsWith('/live-match') && beforeKickoff && !started) return route.fulfill({json:{match:null}});
        if(path.endsWith('/live-match')) return route.fulfill({json:{fpl_fixture_id:7,fpl_points:started ? 0 : 4,substituted_off_at:"45+2'",
          match:{date:'2026-12-05',home_team:'Brighton',away_team:'Nottingham Forest',league:'Premier League',score_status:'HT',home_score:1,away_score:0}}});
        return route.fulfill({status:404,json:{error:'Unavailable'}});
      });
      try {
        await page.goto('https://example.test/fpl?event=13&player=1');
        const summary = page.locator('.fpl-match-summary');
        await summary.getByText('12 pts · includes live match').waitFor();
        const hero = page.locator('.fpl-player-hero .fpl-game-points');
        assert.equal(await hero.innerText(), 'FPL points 4');
        assert.equal(await hero.getAttribute('data-colour'), await page.locator('.player-live-match .fpl-game-points').getAttribute('data-colour'));
        await page.getByText("Substituted off at 45+2'").waitFor();
        assert.equal(await summary.locator('button').count(),10);
        assert.equal(await summary.locator('img.team-crest').count(),10);
        assert.ok(await summary.evaluate(e=>e.scrollWidth<=e.clientWidth));
        await summary.locator('button').nth(3).click();
        const list = page.locator('.fpl-match-list');
        assert.equal(await list.locator('[data-match="6"]').getAttribute('aria-expanded'),'true');
        assert.match(await list.innerText(),/L 0–2/);
        assert.match(await list.innerText(),/HT 1–0/);
        assert.match(await list.innerText(),/Bonus 1/);
        assert.ok(await list.evaluate(e=>e.scrollWidth<=e.clientWidth));
        await list.getByText('Show earlier matches').click();
        assert.equal(await list.locator('[data-match]').count(),7);
        const pills = await list.locator('.fpl-game-points').evaluateAll(nodes =>
          nodes.map(n => [n.textContent, n.dataset.colour]));
        assert.deepEqual(pills, [
          ['4','amber'], ['—','grey'], ['5','light-green'], ['60','green'],
          ['2','orange'], ['59','amber'], ['1','orange'], ['1','amber'],
          ['0','red'], ['0','red'], ['8','green'], ['90','green'], ['-1','red'], ['95','green'],
        ]);
        const colours = nodes => nodes.map(n => [getComputedStyle(n).backgroundColor, getComputedStyle(n).color]);
        const form = summary.locator('.fpl-game-points');
        assert.deepEqual(await form.allTextContents(), ['0 pts','1 pt','2 pts','5 pts','4 pts']);
        assert.deepEqual(await form.evaluateAll(colours),
          (await list.locator('td:nth-child(4) .fpl-game-points').evaluateAll(colours)).slice(0,5).reverse());
        await summary.getByText('LIVE',{exact:true}).waitFor();
        await summary.locator('button').nth(6).click();
        assert.equal(await page.evaluate(()=>document.activeElement.dataset.match),'9');
        assert.ok(await list.locator('[data-match="9"]').evaluate(e=>e.getBoundingClientRect().bottom<=innerHeight));
        assert.equal(await list.locator('[data-match]').count(),6);
        assert.match(await list.innerText(),/No fixture scheduled/);
        await summary.locator('button').last().click();
        assert.equal(await page.evaluate(()=>document.activeElement.dataset.match),'12');
        await summary.locator('button').nth(4).press('Enter');
        assert.equal(await list.locator('[data-match="7"]').getAttribute('aria-expanded'),'true');
        assert.equal(requests,1);
        await page.keyboard.press('Escape');
        await page.locator('.fpl-player-panel').waitFor({state:'detached'});
        assert.equal(new URL(page.url()).pathname, '/fpl');
        assert.equal(new URL(page.url()).search, '?event=13');
        const keeper = page.locator('.fpl-player').filter({hasText:'Kinsky'});
        beforeKickoff = true;
        await keeper.click();
        await summary.getByText('8 pts',{exact:true}).waitFor();
        const upcoming = form.last();
        assert.equal(await upcoming.innerText(),'TBC');
        assert.equal(await upcoming.getAttribute('data-colour'),'grey');
        await upcoming.click();
        assert.equal(await list.locator('td:nth-child(4) .fpl-game-points').first().innerText(),'TBC');
        started = true;
        await page.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
        await summary.getByText('LIVE',{exact:true}).waitFor();
        assert.equal(await upcoming.innerText(),'0 pts');
        assert.equal(await upcoming.getAttribute('data-colour'),'red');
        await page.keyboard.press('Escape');
        await page.locator('.fpl-player-panel').waitFor({state:'detached'});
        assert.equal(await keeper.evaluate(el=>el===document.activeElement),true);
        for (const selector of ['.fpl-manager-add', '.fpl-add-rival']) {
          const add = page.locator(selector);
          if (!await add.isVisible()) continue;
          const url = page.url();
          await add.click();
          const input = page.getByLabel('Rival manager ID or team link');
          await input.fill('123');
          await keeper.click();
          await page.locator('.fpl-player-panel[open]').waitFor();
          await page.keyboard.press('Escape');
          await page.locator('.fpl-player-panel').waitFor({state:'detached'});
          assert.equal(await input.inputValue(), '123');
          await input.focus();
          await page.keyboard.press('Escape');
          await input.waitFor({state:'hidden'});
          assert.equal(page.url(),url);
          assert.ok(await add.evaluate(el=>el===document.activeElement));
        }
        await page.getByRole('link',{name:'FPL team settings'}).click();
        await page.getByRole('button',{name:'Back to FPL'}).waitFor();
        await page.keyboard.press('Escape');
        await keeper.waitFor();
        assert.equal(new URL(page.url()).search, '?event=13');
        await page.keyboard.press('Escape');
        await page.waitForURL(url=>url.pathname==='/');
        assert.deepEqual(errors,[]);
      } catch (error) {
        console.error(errors, (await page.locator('body').innerText()).slice(-1000));
        throw error;
      } finally { await page.close(); }
    }
  } finally { await browser.close(); }
});

test('avatar scores follow each squad through a substitution without selecting the rival', async () => {
  const {preferences, squad} = fixture();
  preferences.rivals = [2];
  const date = new Date().toISOString().slice(0, 10);
  Object.assign(squad, {started:true, finalized:false, teams:[
    {id:1,name:'Arsenal',short_name:'ARS'}, {id:2,name:'Chelsea',short_name:'CHE'},
    {id:3,name:'Brighton',short_name:'BHA'}
  ]});
  const active = (id, name) => ({...squad.players[0], id, web_name:name, first_name:'Test', second_name:name,
    team:3, inPlay:true, stats:{minutes:0}, fixtures:[{team_h:3,team_a:2,started:true,kickoff_time:date+'T15:00:00Z'}]});
  const rival = {...squad, profile:{...squad.profile,id:2,name:'Rival'}, points:0,
    players:[active(101,'Outgoing'), ...squad.players.slice(1)]};
  const scout = {...squad, gw:13, value:995, players:[active(102,'Incoming'), ...squad.players.slice(1)]};
  const match = {match_details_id:'777',date,time:'15:00',league:'Premier League',home_team:'Brighton',
    away_team:'Chelsea',home_score:0,away_score:0,score_status:'61'};
  const home = {starting_lineup:[{name:'Outgoing'}], substitutes:[{name:'Incoming'}], substitutions:[]};
  const {html} = await createPageRenderer('https://example.test/api/v1',render)(
    await readFile(asset('index.html'),'utf8'),'/fpl','https://example.test');
  const browser = await chromium.launch({channel:process.env.PLAYWRIGHT_CHANNEL || 'chrome'});
  try {
    const page = await browser.newPage({timezoneId:'UTC',viewport:{width:390,height:844}});
    page.setDefaultTimeout(6000);
    await page.route('**/*',route=>{
      const path = new URL(route.request().url()).pathname;
      if(path==='/fpl') return route.fulfill({contentType:'text/html',body:html});
      if(path.startsWith('/assets/')) return route.fulfill({path:asset(path.slice(1)).pathname});
      const json = ({
        '/api/fpl-sync/state':{revision:1,preferences}, '/api/fpl/entry/1':squad, '/api/fpl/entry/2':rival,
        '/api/fpl/scout/13':scout, '/api/v1/matches':[match], '/api/v1/matches/777':{...match,team_lineups:{home}}
      })[path];
      return json ? route.fulfill({json}) : route.fulfill({status:404,json:{}});
    });
    await page.goto('https://example.test/fpl');
    const live = page.locator('.fpl-manager-circle > b.live-pulse-border');
    await page.getByRole('button',{name:'Rival, 0 points, live'}).waitFor();
    assert.deepEqual(await live.allTextContents(), ['0']);
    assert.deepEqual(await live.evaluate(el => [getComputedStyle(el).color, getComputedStyle(el).backgroundColor,
      getComputedStyle(el,'::after').animationDuration]), ['rgb(255, 255, 255)','rgb(230, 0, 58)','4s, 2s']);
    if(process.env.PITCH_SHOTS) await page.locator('.fpl-manager-strip').screenshot({path:'/tmp/avatar-web.png'});
    home.substitutions.push({minute:"62'",player_off:{name:'Outgoing'},player_on:{name:'Incoming'}});
    rival.players[0].stats.minutes = 62;
    await page.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
    await page.getByRole('button',{name:'Scout, 43 points, gameweek 13, live'}).waitFor();
    assert.deepEqual(await live.allTextContents(), ['43']);
    await page.emulateMedia({reducedMotion:'reduce'});
    assert.equal(await live.evaluate(el=>getComputedStyle(el,'::after').animationName),'none');
  } finally { await browser.close(); }
});
