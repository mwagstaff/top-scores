import test from 'node:test';
import assert from 'node:assert/strict';
import {createSyncStore} from '../fpl-sync.mjs';
const local = { manager:123, rivals:[456], leagues:[{id:8,name:'Friends'}], leagueOrder:[8] };
const identity = { provider:'google', subject:'sample' };

test('returning account restores competition and FPL data after all devices sign out', () => {
  const store = createSyncStore();
  try {
    const phone = store.signIn(identity, local, 'ios');
    const browser = store.signIn(identity, {...local, manager:789}, 'web');
    assert.deepEqual(browser.preferences,local);
    store.competitions(phone.token,{selectedFixtureViewOptionIDs:['competition:fa-cup']});
    store.competitions(browser.token,{showAllMatches:false});
    assert.deepEqual(store.competitions(phone.token,{}),{selectedFixtureViewOptionIDs:['competition:fa-cup'],showAllMatches:false});
    store.disconnect(phone.token); store.disconnect(browser.token); store.cleanup();
    const next = store.signIn(identity, {...local, manager:null}, 'web');
    assert.deepEqual(next.preferences,local);
    assert.equal(store.competitions(next.token,{}).showAllMatches,false);
    const other = store.signIn({...identity, provider:'apple'},local,'ios');
    assert.deepEqual(store.competitions(other.token,{}),{});
  } finally { store.close(); }
});

test('QR sessions cannot read account competition preferences', () => {
  const store = createSyncStore();
  try {
    const phone = store.signIn(identity,local,'ios');
    const pair = store.issue(phone.token);
    const browser = store.redeem({secret:pair.secret,preferences:local,revision:1,mode:'replace'},null,'web');
    assert.equal(store.account(browser.token),undefined);
    assert.throws(()=>store.competitions(browser.token,{}),{status:403});
    assert.throws(()=>store.competitions(phone.token,{selectedFixtureViewOptionIDs:123}),{status:400});
  } finally { store.close(); }
});

import express from 'express';
import { generateKeyPair, SignJWT } from 'jose';
import { accountAuth } from '../account-auth.mjs';

test('Google callback returns a single-use ticket bound to its original client', async () => {
  const app = express();
  const {publicKey, privateKey} = await generateKeyPair('RS256');
  let nonce;
  const auth = accountAuth(app,{TOP_SCORES_GOOGLE_ID:'client',TOP_SCORES_GOOGLE_SECRET:'test'}, {
    providerKeys:{google:publicKey}, requestTokens:async (_url,{body})=>{
      assert.equal(body.get('code'),'test-code');
      assert.ok(body.get('code_verifier'));
      const jwt = await new SignJWT({nonce}).setProtectedHeader({alg:'RS256'}).setIssuer('https://accounts.google.com')
        .setAudience('client').setSubject('test-user').setIssuedAt().setExpirationTime('5m').sign(privateKey);
      return Response.json({id_token:jwt});
    },
  });
  const server = app.listen(0,'127.0.0.1');
  await new Promise(resolve=>server.once('listening',resolve));
  try {
    const origin = 'https://top-scores.com';
    const login = auth.start('google',false,origin);
    const params = new URL(login.url).searchParams;
    nonce = params.get('nonce');
    const state = params.get('state');
    const response = await fetch('http://127.0.0.1:'+server.address().port+'/account/callback/google?code=test-code&state='+state,{redirect:'manual'});
    assert.equal(response.status,303);
    const ticket = new URLSearchParams(new URL(response.headers.get('location')).hash.slice(1)).get('state');
    assert.notEqual(ticket,state);
    assert.throws(()=>auth.claim({state,verifier:login.verifier},false,origin));
    assert.throws(()=>auth.claim({state:ticket,verifier:'wrong'},false,origin));
    assert.throws(()=>auth.claim({state:ticket,verifier:login.verifier},true,origin));
    assert.deepEqual(auth.claim({state:ticket,verifier:login.verifier},false,origin),{provider:'google',subject:'test-user'});
    assert.throws(()=>auth.claim({state:ticket,verifier:login.verifier},false,origin));
  } finally { server.close(); }
});

test('native Apple checks bundle audience, nonce and expiry before using the subject', async () => {
  const {publicKey,privateKey} = await generateKeyPair('RS256');
  const auth = accountAuth(express(),{TOP_SCORES_APPLE_BUNDLE_ID:'app.test'},{providerKeys:{apple:publicKey}});
  for (const valid of [false,true]) {
    const login = auth.start('apple',true,'');
    const token = await new SignJWT({nonce:login.nonce}).setProtectedHeader({alg:'RS256'}).setIssuer('https://appleid.apple.com')
      .setAudience(valid ? 'app.test':'another.app').setSubject('apple-user').setIssuedAt().setExpirationTime('2m').sign(privateKey);
    const complete = ()=>auth.nativeApple({...login,identityToken:token});
    if (valid) assert.deepEqual(await complete(),{provider:'apple',subject:'apple-user'});
    else await assert.rejects(complete());
    await assert.rejects(complete());
  }
});

test('account pitch consent covers future signed-in browsers and excludes QR-only browsers', () => {
  const store = createSyncStore();
  try {
    const phone = store.signIn(identity, local, 'ios');
    assert.equal(store.read(phone.token).accountSharesSquad,true);
    const browser = store.signIn(identity,local,'web');
    const other = store.signIn({...identity,subject:'other'},local,'web');
    const pair = store.issue(phone.token);
    const qr = store.redeem({secret:pair.secret,preferences:local,revision:1,mode:'replace'},null,'web');
    const team = {ids:Array.from({length:15},(_,i)=>i+1),captain:1,vice:2,bank:30};
    store.publishScout(phone.token,{manager:123,gw:12,team});
    assert.equal(store.scout(browser.token).team.bank,30);
    assert.equal(store.scout(other.token).team,undefined);
    assert.equal(store.scout(qr.token).allowed,false);
    store.shareAccountSquad(phone.token,false);
    assert.equal(store.scout(browser.token).allowed,false);
    const next = store.signIn(identity,local,'ios');
    assert.equal(store.read(next.token).accountSharesSquad,false);
    store.publishScout(next.token,{manager:123,gw:12,team});
    assert.equal(store.scout(browser.token).allowed,false);
  } finally { store.close(); }
});

test('deleting a verified account disconnects its devices and leaves other accounts available', () => {
  const store = createSyncStore();
  try {
    const phone = store.signIn(identity,local,'ios'), web = store.signIn(identity,local,'web');
    const other = store.signIn({...identity,subject:'other'},local,'web');
    assert.throws(()=>store.ownedSpace(other.token,identity),{status:403});
    store.deleteAccount(store.ownedSpace(phone.token,identity));
    assert.throws(()=>store.read(web.token),{status:401});
    assert.throws(()=>store.read(phone.token),{status:401});
    assert.deepEqual(store.read(other.token).preferences,local);
  } finally { store.close(); }
});

test('first-sync conflict preserves favourites until the user chooses', () => {
  for (const useLocal of [true,false]) {
    const store = createSyncStore();
    try {
      const phone = store.signIn(identity,local,'ios');
      const browser = store.signIn(identity,local,'web');
      const web = {showAllMatches:true};
      const app = {showAllMatches:false,favouriteFixtureViewOptionIDs:['competition:fa-cup']};
      store.competitions(browser.token,web);
      assert.deepEqual(store.competitions(phone.token,{},app,true),web);
      assert.deepEqual(store.competitions(browser.token,{}),web);
      assert.deepEqual(store.competitions(phone.token,useLocal ? app : {},app),
        {...app,showAllMatches:!useLocal});
    } finally { store.close(); }
  }
});
