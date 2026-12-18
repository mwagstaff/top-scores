import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createPageRenderer } from '../page-document.mjs';
import { render } from '../dist-server/server-entry.js';

const {chromium} = await import(process.env.PLAYWRIGHT_MODULE || 'playwright');
const assets = new URL('../dist/', import.meta.url);
test('account sign-in restores FPL and saved competitions, and web edits sync back', async () => {
  const browser = await chromium.launch({channel:'chrome'});
  try {
    const page = await browser.newPage({viewport:{width:390,height:844}});
    const pageErrors = [];
    page.on('pageerror',e=>pageErrors.push(e.message));
    const template = await readFile(new URL('index.html',assets),'utf8');
    const {html} = await createPageRenderer('https://unused.test',render)(template,'/account','https://example.test');
    const snapshot = {preferences:{manager:77,rivals:[88],leagues:[]},revision:1};
    let signedIn=false;
    const fields={selectedFixtureViewOptionIDs:['competition:fa-cup'],showAllMatches:false,favouriteFixtureViewOptionIDs:['competition:premier-league']};
    await page.route('**/*', async route=>{
      const path=new URL(route.request().url()).pathname;
      if(path==='/account') return route.fulfill({contentType:'text/html',body:html});
      if(path==='/provider') return route.fulfill({status:302,headers:{location:'https://example.test/account#state=ticket'}});
      if(path.startsWith('/assets/')) return route.fulfill({path:new URL(path.slice(1),assets).pathname});
      if(path.endsWith('/account/start')) return route.fulfill({json:{url:'https://example.test/provider',verifier:'verifier'}});
      if(path.endsWith('/account/finish')) {
        assert.equal(route.request().postDataJSON().verifier,'verifier');
        signedIn=true;
        return route.fulfill({json:{...snapshot,provider:'google'}});
      }
      if(path.endsWith('/fpl-sync/account')) return route.fulfill({json:{providers:['google','apple'],provider:signedIn?'google':undefined}});
      if(path.endsWith('/account/competitions')) {
        Object.assign(fields,route.request().postDataJSON().changes);
        return route.fulfill({json:fields});
      }
      if(path.endsWith('/disconnect')) { signedIn=false; return route.fulfill({json:{ok:true}}); }
      if(path.endsWith('/state')) return route.fulfill(signedIn?{json:snapshot}:{status:401,json:{error:'Signed out'}});
      if(path.endsWith('/competitions/catalog')) return route.fulfill({json:{competitions:[{id:'fa-cup',name:'FA Cup',aliases:[],weight:1},{id:'premier-league',name:'Premier League',aliases:[],weight:2}]}});
      return route.fulfill({json:[]});
    });
    await page.goto('https://example.test/account');
    const accountLink=page.getByRole('navigation',{name:'Primary'}).locator('a[href="/account"]');
    assert.equal(await accountLink.getAttribute('aria-label'),null);
    await page.evaluate(()=>localStorage.setItem('top-scores.match-view.v1',JSON.stringify({scope:'epl'})));
    await page.getByRole('button',{name:'Sign in with Google'}).click();
    await page.getByText('Signed in with Google').waitFor();
    await page.getByRole('heading',{name:'Which competition settings should sync?'}).waitFor();
    assert.equal(await page.getByLabel('Competition list').isDisabled(),true);
    await page.reload();
    await page.getByRole('button',{name:'Use account settings'}).click();
    await page.waitForFunction(()=>document.querySelectorAll('fieldset input:checked').length===1);
    for (const width of [390,820,1440]) {
      await page.setViewportSize({width,height:844});
      assert.equal(await accountLink.getAttribute('aria-label'),'Account, signed in');
      assert.equal(await accountLink.locator('img').evaluate(img=>img.naturalWidth > 0 && img.getBoundingClientRect().width > 0),true);
      const signOut=await page.getByRole('button',{name:'Sign out'}).boundingBox();
      const remove=await page.getByRole('button',{name:'Delete account'}).boundingBox();
      assert.ok(remove.x >= signOut.x+signOut.width+8 || remove.y >= signOut.y+signOut.height+8);
      const list=await page.getByLabel('Competition list').boundingBox();
      const sort=await page.getByLabel('Match order').boundingBox();
      assert.ok(sort.x >= list.x+list.width+8 || sort.y >= list.y+list.height+8, JSON.stringify({width,list,sort}));
    }
    await page.setViewportSize({width:390,height:844});
    const cup=page.getByRole('checkbox',{name:'FA Cup',exact:true});
    await page.waitForFunction(()=>document.querySelectorAll('fieldset input:checked').length===1);
    assert.equal(await cup.isChecked(),true);
    assert.equal(await page.evaluate(()=>JSON.parse(localStorage.getItem('top-scores.web.fpl.v1')).manager),77);
    await page.getByRole('checkbox',{name:'Premier League',exact:true}).check();
    await page.waitForFunction(()=>JSON.parse(localStorage.getItem('top-scores.account.competitions')).selectedFixtureViewOptionIDs.length===2);
    assert.deepEqual(fields.selectedFixtureViewOptionIDs,['competition:fa-cup','competition:premier-league']);
    assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),true);
    await page.getByRole('button',{name:'Use saved favourite view'}).click();
    await page.waitForFunction(()=>JSON.parse(localStorage.getItem('top-scores.account.competitions')).fixtureAllMajorMatchesEnabled);
    assert.deepEqual(fields.favouriteFixtureViewOptionIDs,['competition:premier-league']);
    await page.getByRole('button',{name:'Sign out'}).click();
    await page.getByRole('button',{name:'Sign in with Google'}).waitFor();
    assert.equal(await accountLink.locator('img').count(),0);
    assert.deepEqual(pageErrors,[]);
  } finally { await browser.close(); }
});
