import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import scoring from '../server-shared/fantasy_public_score.cjs';
import { createFantasyService } from '../fantasy.mjs';
import { createPageRenderer } from '../page-document.mjs';

function fixture() {
  const types = [1,2,2,2,3,3,3,3,4,4,4,1,2,3,4];
  return {
    bootstrap: { elements: types.map((type, index) => ({ id:index+1, web_name:`Player ${index+1}`, element_type:type, team:index+1 })), events: [{id:1, deadline_time:'2020-01-01',data_checked:false}], teams:[] },
    picks: { picks: types.map((_,index) => ({ element:index+1, position:index+1, multiplier:index===4?2:index<11?1:0, is_captain:index===4,is_vice_captain:index===5 })), entry_history:{event_transfers_cost:4}, automatic_subs:[] },
    live:{elements:types.map((_,index)=>({id:index+1,stats:{total_points:2,minutes:90}}))},
    fixtures:types.map((_,index)=>({id:index+1,event:1,team_h:index+1,team_a:99,started:true,finished:true})),
    event:{id:1,data_checked:false},
  };
}
test('public score applies captain and subtracts hits exactly once',()=>{const d=fixture();const score=scoring.scorePublicSquad(d);assert.equal(score.grossPoints,24);assert.equal(score.points,20);});
test('triple captain transfers full multiplier to playing vice captain',()=>{const d=fixture();d.picks.active_chip='3xc';d.live.elements[4].stats={minutes:0,total_points:0};const score=scoring.scorePublicSquad(d);assert.equal(score.players[5].multiplier,3);assert.equal(score.players[4].multiplier,0);assert.equal(score.grossPoints,26);});
test('double gameweek retains absent captain until remaining fixture ends',()=>{const d=fixture();d.live.elements[4].stats={minutes:0,total_points:0};d.fixtures.push({event:1,team_h:5,team_a:98,started:false,finished:false});const score=scoring.scorePublicSquad(d);assert.equal(score.substitutions.length,0);assert.equal(score.players[5].multiplier,1);});
test('substitutions preserve minimum formation and bench order',()=>{const d=fixture();d.live.elements[1].stats={minutes:0,total_points:0};d.live.elements[12].stats={minutes:0,total_points:0};const score=scoring.scorePublicSquad(d);assert.equal(score.substitutions.length,0);d.live.elements[12].stats={minutes:90,total_points:6};const replaced=scoring.scorePublicSquad(d);assert.deepEqual(replaced.substitutions,[{incoming:13,outgoing:2,confirmed:false}]);});
test('Bench Boost includes all fifteen players without substitutions',()=>{const d=fixture();d.picks.active_chip='bboost';const score=scoring.scorePublicSquad(d);assert.equal(score.grossPoints,32);assert.equal(score.substitutions.length,0);});
test('settled gameweeks trust official multipliers, including zero-point substitutions',()=>{const d=fixture();d.event.data_checked=true;d.picks.picks[1].multiplier=0;d.picks.picks[12].multiplier=1;d.picks.automatic_subs=[{element_in:13,element_out:2}];d.live.elements[12].stats={minutes:90,total_points:0};const score=scoring.scorePublicSquad(d);assert.equal(score.players[12].multiplier,1);assert.equal(score.substitutions[0].confirmed,true);assert.equal(score.grossPoints,22);});
test('blank-gameweek goalkeeper is replaced only by a goalkeeper',()=>{const d=fixture();d.live.elements[0].stats={minutes:0,total_points:0};d.fixtures=d.fixtures.filter(f=>f.team_h!==1);const score=scoring.scorePublicSquad(d);assert.equal(score.substitutions[0].incoming,12);});
test('negative player points remain negative and are multiplied',()=>{const d=fixture();d.live.elements[4].stats.total_points=-2;assert.equal(scoring.scorePublicSquad(d).points,12);});
test('standalone scoring bundle matches canonical API source',async()=>{assert.equal(await fs.readFile(new URL('../server-shared/fantasy_public_score.cjs',import.meta.url),'utf8'),await fs.readFile(new URL('../../api/fantasy_public_score.js',import.meta.url),'utf8'));});
test('service deduplicates shared requests and rejects partial snapshots',async()=>{
 const d=fixture();let calls=0;let fail=false;
 const service=createFantasyService(async url=>{calls++;if(url.includes('fixtures/')&&fail)throw new Error('offline');const body=url.includes('bootstrap-static')?d.bootstrap:url.includes('/picks/')?d.picks:url.includes('/live/')?d.live:url.includes('fixtures/')?d.fixtures:{id:1,name:'Example'};return new Response(JSON.stringify(body));});
 const results=await Promise.all([service.squad(1,1),service.squad(1,1)]);assert.equal(calls,5);assert.equal(results[0].points,20);
 const failing=createFantasyService(async url=>{if(url.includes('fixtures/'))throw new Error('offline');const body=url.includes('bootstrap-static')?d.bootstrap:url.includes('/picks/')?d.picks:url.includes('/live/')?d.live:{id:1};return new Response(JSON.stringify(body));});
 await assert.rejects(()=>failing.squad(1,1),/offline/);
 await assert.rejects(()=>service.squad(1,99),/not published/);
});
test('FPL direct route returns useful metadata without accessing a private API',async()=>{const template='<html><head><title>x</title></head><body><div id="root"></div></body></html>';const result=await createPageRenderer('https://invalid.example')(template,'/fpl?entry=1','https://scores.test');assert.equal(result.status,200);assert.match(result.html,/Fantasy Premier League/);assert.doesNotMatch(result.html,/Page not found/);});
test('SSR seeds the same explicit public squad without browser preferences',async()=>{
 const template='<html><head><title>x</title></head><body><div id="root"></div></body></html>';
 const example={profile:{id:42,name:'Example'},points:20};let received;
 const render=createPageRenderer('https://invalid.example',(_url,seed)=>{received=seed;return '<h1>Example</h1>';},v=>v,{squad:async(entry,event)=>{assert.equal(entry,42);assert.equal(event,3);return example;}});
 const result=await render(template,'/fpl?entry=42&event=3','https://scores.test');
 assert.equal(result.status,200);assert.deepEqual(received.fantasy,example);assert.equal(received.fantasyPath,'/api/fpl/entry/42?event=3');
});
test('a zero-minute booking counts as participation, matching the app',()=>{const d=fixture();d.live.elements[4].stats={minutes:0,total_points:-1,yellow_cards:1};const score=scoring.scorePublicSquad(d);assert.equal(score.players[4].multiplier,2);assert.equal(score.players[5].multiplier,1);assert.equal(score.substitutions.length,0);});
test('missing participation data never triggers a speculative substitution',()=>{const d=fixture();d.live.elements=d.live.elements.filter(p=>p.id!==5);assert.equal(scoring.scorePublicSquad(d).substitutions.length,0);});

test('squad exposes badges, league types and the next deadline',async()=>{
 const d=fixture();d.bootstrap.events.push({id:2,deadline_time:'2099-01-01T11:00:00Z'});
 const profile={id:1,name:'Example',club_badge_src:'https://example.test/badge.png',leagues:{classic:[{id:10,name:'Friends',league_type:'x'},{id:1,name:'Overall',league_type:'s'}]}};
 const service=createFantasyService(async url=>new Response(JSON.stringify(url.includes('bootstrap-static')?d.bootstrap:url.includes('/picks/')?d.picks:url.includes('/live/')?d.live:url.includes('fixtures/')?d.fixtures:profile)));
 const result=await service.squad(1,1);
 assert.equal(result.profile.club_badge_src,profile.club_badge_src);
 assert.equal(result.profile.leagues.classic[0].league_type,'x');
 assert.equal(result.nextDeadline,'2099-01-01T11:00:00Z');
});

test('live squad exposes the prior season total and separates double-gameweek points by fixture', async () => {
  const d = fixture();
  d.bootstrap.events.push({ id: 2, deadline_time: '2020-01-08' });
  d.live.elements[4].explain = [
    { fixture: 71, stats: [{ points: 2 }, { points: 5 }] },
    { fixture: 83, stats: [{ identifier: 'red_cards', value: 1, points: -3 }] },
  ];
  const service = createFantasyService(async url => {
    const body = url.includes('bootstrap-static') ? d.bootstrap
      : url.includes('event/1/picks') ? { entry_history: { total_points: 120 } }
      : url.includes('/picks/') ? d.picks : url.includes('/live/') ? d.live
      : url.includes('fixtures/') ? d.fixtures : { id: 1, started_event: 1 };
    return new Response(JSON.stringify(body));
  });
  const squad = await service.squad(1, 2);
  assert.equal(squad.previousTotal, 120);
  assert.deepEqual(squad.players[4].fixturePoints, { 71: 7, 83: -3 });
  assert.deepEqual(squad.players[4].redCardFixtures, [83]);
});

test('pitch rolls at 06:00 London after all fixtures, including both clock changes', async () => {
  const {preferUpcoming} = await import('../pitch-week.mjs');
  for (const [kickoff, boundary] of [
    ['2026-12-03T20:00Z','2026-12-04T06:00Z'],
    ['2026-03-28T20:00Z','2026-03-29T05:00Z'],
    ['2026-10-24T19:00Z','2026-10-25T06:00Z'],
  ]) {
    const games = [{kickoff_time:kickoff,finished_provisional:true}];
    const time = Date.parse(boundary);
    assert.equal(preferUpcoming(games,time-1),false);
    assert.equal(preferUpcoming(games,time),true);
    assert.equal(preferUpcoming([...games,{finished:false}],time),false);
    assert.equal(preferUpcoming([],time),false);
  }
});

test('private pitch uses ordered saved picks and upcoming fixtures only', async () => {
  const d=fixture();
  d.bootstrap.events.push({id:2,deadline_time:'2099-01-01T11:00:00Z'});
  const service=createFantasyService(async url=>Response.json(url.includes('bootstrap') ? d.bootstrap : [{team_h:2,team_a:1}]));
  const team={ids:[12,2,3,4,5,6,7,8,9,10,11,1,13,14,15],captain:10,vice:9,bank:45};
  const request={manager:7,gw:2,updated:1,team};
  const pitch=await service.upcoming(request);
  assert.deepEqual(pitch.players.map(p=>p.id),team.ids);
  assert.equal(pitch.players[9].isCaptain,true);
  assert.equal(pitch.players[8].isViceCaptain,true);
  assert.equal(pitch.players[11].fixtures.length,1);
  assert.equal(pitch.bank,undefined);
  assert.equal(await service.upcoming({...request,gw:1}),null);
  assert.equal(await service.upcoming({...request,team:{...team,vice:1}}),null);
});

test('deadline publication gap keeps the previous team labelled until new picks arrive', async () => {
  const d=fixture();
  d.bootstrap.events.push({id:2,deadline_time:'2020-01-08'});
  let waiting=true;
  const service=createFantasyService(async url=>{
    if(waiting && url.includes('/event/2/picks/')) return new Response(null,{status:404});
    return Response.json(url.includes('bootstrap-static') ? d.bootstrap : url.includes('/picks/') ? d.picks :
      url.includes('/live/') ? d.live : url.includes('fixtures/') ? d.fixtures : {id:1,name:'Example'});
  });
  const old=await service.squad(1);
  assert.equal(old.awaitingPublication,true);
  assert.equal(old.event.id,1);
  waiting=false;
  assert.equal((await service.squad(1)).event.id,2);
});

test('explicit FPL maintenance survives successful, forbidden and unavailable responses', async () => {
  for (const [status, body] of [[200, '"The game is being updated"'], [403, '{"detail":"The game is updating"}'], [503, '<h1>The game is updating and will be available soon.</h1>']]) {
    const service = createFantasyService(async () => new Response(body, {status}));
    await assert.rejects(service.get('bootstrap-static/'), {status:503, code:'fantasy_game_updating'});
  }
});

test('missing picks and malformed responses do not claim confirmed maintenance', async () => {
  const missing = createFantasyService(async () => new Response(null, {status:404}));
  await assert.rejects(missing.get('picks/'), {status:404});
  const malformed = createFantasyService(async () => new Response('<h1>Gateway failure</h1>'));
  await assert.rejects(malformed.get('bootstrap-static/'), error => !error.code && /temporarily unavailable/.test(error.message));
});

test('confirmed updates mark public 503s and stop rival requests, ordinary failures stay actionable', async t => {
  const { registerFantasy } = await import('../fantasy.mjs');
  let calls = 0;
  t.mock.method(globalThis, 'fetch', async () => ++calls === 1
    ? new Response('Bad gateway', {status:403})
    : Response.json({detail:'The game is being updated.'}, {status:503}));
  const routes = new Map();
  registerFantasy({get:(path, handler) => routes.set(path, handler)});
  async function profile(id) {
    const headers = {};
    const res = {
      set(key, value) { headers[key] = value; return this; },
      status(value) { this.statusCode = value; return this; },
      json(value) { this.body = value; },
    };
    await routes.get('/api/fpl/profile/:id')({params:{id},query:{}},res);
    assert.equal(res.statusCode,503);
    return {headers, body:res.body};
  }
  assert.equal((await profile('1')).headers['X-FPL-Maintenance'],undefined);
  for (const id of ['2','3','4']) {
    const {headers,body} = await profile(id);
    assert.equal(headers['X-FPL-Maintenance'],'confirmed');
    assert.equal(headers['Retry-After'],'90');
    assert.equal(body.code,'fantasy_game_updating');
  }
  assert.equal(calls,2);
});

test('locked Scout keeps captain succession and bench scoring after finalisation without manager hits', async () => {
  const d = fixture();
  d.bootstrap.events[0].data_checked = true;
  d.live.elements[4].stats = { minutes: 0, total_points: 0 };
  let reads = 0;
  const service = createFantasyService(async url => {
    if (url.endsWith('/pitch/1')) {
      reads++;
      return Response.json({ gw: 1, deadline: '2020-01-01T00:00:00.000Z', ids: d.picks.picks.map(p => p.element), captain: 5, vice: 6, cost: 996 });
    }
    return Response.json(url.includes('bootstrap') ? d.bootstrap : url.includes('fixtures') ? d.fixtures : d.live);
  }, 'https://example.test');
  const score = await service.scout(1);
  assert.equal(score.points, 24);
  assert.equal(score.transferCost, 0);
  assert.equal(score.players[5].multiplier, 2);
  assert.equal(score.players[12].multiplier, 1);
  assert.equal(score.finalized, true);
  assert.equal(score.value, 996);
  await service.scout(1);
  assert.equal(reads, 1);
});

test('player detail splits a double gameweek forecast and leaves unscheduled xP unknown', async () => {
  const bootstrap = {elements:[{id:1,team:1,element_type:2,ep_next:"6.0"}],teams:[],events:[{id:12,is_next:true}]};
  const summary = {history:[],fixtures:[{id:1,event:12},{id:2,event:12},{id:3,event:null}]};
  const service = createFantasyService(async url => Response.json(url.includes('bootstrap') ? bootstrap : summary));
  const data = await service.player(1);
  assert.deepEqual(data.fixtures.map(f=>f.xp),[2.9,2.9,null]);
});

test('league chip badges use the requested page and gameweek even when another entry has no picks', async () => {
  const replies = new Map([
    ['leagues-classic/7/standings/?page_standings=2', { standings: { results: [{ entry: 11 }, { entry: 12 }, { entry: 13 }] } }],
    ['entry/11/event/15/picks/', { active_chip: 'bboost' }],
    ['entry/12/event/15/picks/', { active_chip: null }],
  ]);
  const service = createFantasyService(async url => {
    const data = replies.get(url.split('/api/')[1]);
    return Response.json(data || {}, { status: data ? 200 : 404 });
  });
  assert.deepEqual(await service.leagueChips(7, 2, 15), { 11: 'bboost' });
});
