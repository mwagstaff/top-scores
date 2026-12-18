import express from 'express';
import { randomBytes, createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { parseEnv } from 'node:util';
import { readFile } from 'node:fs/promises';
import { SignJWT, importPKCS8, createRemoteJWKSet, jwtVerify } from 'jose';

const random = () => randomBytes(32).toString('base64url');
const digest = value => createHash('sha256').update(value).digest('base64url');
const apple = 'https://appleid.apple.com';
const providers = {
  apple: { authorize: apple + '/auth/authorize', token: apple + '/auth/token', issuer: apple, keys: createRemoteJWKSet(new URL(apple + '/auth/keys')) },
  google: { authorize: 'https://accounts.google.com/o/oauth2/v2/auth', token: 'https://oauth2.googleapis.com/token', issuer: ['https://accounts.google.com', 'accounts.google.com'], keys: createRemoteJWKSet(new URL('https://www.googleapis.com/oauth2/v3/certs')) },
};

function accountConfig() {
  try {
    const local = parseEnv(readFileSync(new URL('./.env.local', import.meta.url), 'utf8'));
    return { ...local, ...process.env };
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    return process.env;
  }
}

export function accountAuth(app, config = accountConfig(), { requestTokens = fetch, providerKeys = {} } = {}) {
  const pending = new Map();
  const ids = { google: config.TOP_SCORES_GOOGLE_ID, apple: config.TOP_SCORES_APPLE_ID };
  const enabled = provider => provider === 'google' ? ids.google && config.TOP_SCORES_GOOGLE_SECRET :
    provider === 'apple' && ids.apple && config.TOP_SCORES_APPLE_TEAM && config.TOP_SCORES_APPLE_KEY_ID && config.TOP_SCORES_APPLE_KEY_FILE;
  const callback = provider => (config.TOP_SCORES_ACCOUNT_ORIGIN || 'https://top-scores.com') + '/account/callback/' + provider;
  const fail = message => { throw Object.assign(new Error(message), { status: 400 }); };
  async function appleSecret() {
    const key = await importPKCS8(await readFile(config.TOP_SCORES_APPLE_KEY_FILE, 'utf8'), 'ES256');
    return new SignJWT({}).setProtectedHeader({ alg: 'ES256', kid: config.TOP_SCORES_APPLE_KEY_ID })
      .setIssuer(config.TOP_SCORES_APPLE_TEAM).setSubject(ids.apple).setAudience(apple).setIssuedAt().setExpirationTime('5m').sign(key);
  }
  app.all('/account/callback/:provider', express.urlencoded({ extended: false, limit: '8kb' }), async (req, res) => {
    res.set({ 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer' });
    const input = req.method === 'POST' ? req.body : req.query;
    const flow = pending.get(input?.state);
    if (!flow || flow.expires < Date.now() || flow.provider !== req.params.provider || flow.used)
      return res.status(400).send('Sign-in expired. Return to Top Scores and try again.');
    flow.used = true;
    const destination = flow.native ? 'topscores://account' : flow.origin + '/account';
    try {
      const provider = flow.provider, spec = providers[provider];
      if (typeof input.code !== 'string') throw Error();
      const clientSecret = provider === 'apple' ? await appleSecret() : config.TOP_SCORES_GOOGLE_SECRET;
      const response = await requestTokens(spec.token, { method: 'POST', signal: AbortSignal.timeout(12000),
        body: new URLSearchParams({ grant_type: 'authorization_code', code: input.code, redirect_uri: callback(provider),
          client_id: ids[provider], client_secret: clientSecret, ...(provider === 'google' ? {code_verifier: flow.pkce} : {}) }) });
      if (!response.ok) throw Error();
      const tokens = await response.json();
      const { payload } = await jwtVerify(tokens.id_token, providerKeys[provider] || spec.keys, { algorithms: ['RS256'], issuer: spec.issuer, audience: ids[provider], requiredClaims: ['exp','sub','iat','nonce'] });
      if (payload.nonce !== flow.nonce || typeof payload.sub !== 'string' || !payload.sub) throw Error();
      flow.subject = payload.sub;
      if (flow.deleting && provider === 'apple') {
        if (!tokens.refresh_token) throw Error();
        flow.revokeToken = tokens.refresh_token;
      }
      const ticket = random();
      pending.delete(input.state);
      pending.set(ticket, flow);
      return res.redirect(303, destination + '#state=' + ticket);
    } catch {
      pending.delete(input.state);
      return res.redirect(303, destination + '#error=signin');
    }
  });
  return {
    providers: native => Object.keys(providers).filter(provider => native && provider === 'apple' ? config.TOP_SCORES_APPLE_BUNDLE_ID : enabled(provider)),
    async nativeApple({ state, verifier, identityToken }) {
      const flow = pending.get(state);
      if (!config.TOP_SCORES_APPLE_BUNDLE_ID || !flow?.nativeApple || flow.expires < Date.now() ||
          typeof verifier !== 'string' || digest(verifier) !== flow.proof) fail('Sign-in expired. Please try again.');
      pending.delete(state);
      try {
        const { payload } = await jwtVerify(identityToken, providerKeys.apple || providers.apple.keys, { algorithms: ['RS256'], issuer: apple,
          audience: config.TOP_SCORES_APPLE_BUNDLE_ID, requiredClaims: ['exp','sub','iat','nonce'] });
        if (payload.nonce !== flow.nonce || typeof payload.sub !== 'string' || !payload.sub) throw Error();
        return { provider: 'apple', subject: payload.sub };
      } catch { fail('Apple could not verify your identity. Please try again.'); }
    },
    start(provider, native, origin, deleting = false) {
      const nativeApple = native && !deleting && provider === 'apple' && !!config.TOP_SCORES_APPLE_BUNDLE_ID;
      if (!nativeApple && !enabled(provider)) fail('This sign-in provider is unavailable.');
      for (const [id, value] of pending) if (value.expires < Date.now()) pending.delete(id);
      if (pending.size >= 4096) fail('Please retry sign-in shortly.');
      const state = random(), verifier = random(), nonce = random(), pkce = random();
      pending.set(state, { provider, native, nativeApple, deleting, origin, proof: digest(verifier), nonce, pkce, expires: Date.now() + 600000 });
      if (nativeApple) return { state, verifier, nonce };
      const url = new URL(providers[provider].authorize);
      url.search = new URLSearchParams({ client_id: ids[provider], redirect_uri: callback(provider), response_type: 'code', state, nonce,
        ...(provider === 'google' ? {scope: 'openid', code_challenge_method: 'S256', code_challenge: digest(pkce)} : {response_mode: 'form_post'}) });
      return { url: url.href, verifier };
    },
    async revokeApple(refreshToken) {
      const response = await requestTokens(apple + '/auth/revoke', { method:'POST', signal:AbortSignal.timeout(12000),
        body:new URLSearchParams({client_id:ids.apple, client_secret:await appleSecret(), token:refreshToken, token_type_hint:'refresh_token'}) });
      if (!response.ok) fail('Apple could not revoke sign-in. Please retry deletion.');
    },
    claim({ state, verifier }, native, origin, deleting = false) {
      const flow = pending.get(state);
      if (!flow?.subject || flow.deleting !== deleting || flow.expires < Date.now() || flow.native !== native || flow.origin !== origin ||
          typeof verifier !== 'string' || digest(verifier) !== flow.proof) fail('Sign-in expired. Please try again.');
      pending.delete(state);
      return { provider: flow.provider, subject: flow.subject, ...(flow.revokeToken ? { revokeToken:flow.revokeToken } : {}) };
    },
  };
}
