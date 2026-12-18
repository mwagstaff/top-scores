import { accountAuth } from './account-auth.mjs';
import maintenance from './server-shared/fpl_maintenance.cjs';
import Database from 'better-sqlite3';
import express from 'express';
import { randomBytes, randomUUID, createHash } from 'node:crypto';
import { mkdirSync, chmodSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { homedir } from 'node:os';
import QRCode from 'qrcode';

const hash = value => createHash('sha256').update(value).digest('hex');
const secret = () => randomBytes(32).toString('base64url');
const equal = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const fail = (status, message, extra = {}) => { throw Object.assign(new Error(message), { status, ...extra }); };
const lifetime = 180 * 86400_000;
export function validatePreferences(value) {
  const validID = n => Number.isSafeInteger(n) && n > 0 && n < 1e9;
  if (!value || (value.manager !== null && !validID(value.manager)) ||
      !Array.isArray(value.rivals) || value.rivals.length > 100 || !value.rivals.every(validID) ||
      (value.leagueOrder !== undefined && (!Array.isArray(value.leagueOrder) || value.leagueOrder.length > 100 || !value.leagueOrder.every(validID))) ||
      !Array.isArray(value.leagues) || value.leagues.length > 100 ||
      !value.leagues.every(l => l && validID(l.id) && typeof l.name === 'string' && l.name.length <= 200)) {
    fail(400, 'Invalid FPL preferences. Use up to 100 rivals and 100 leagues.');
  }
  return { manager: value.manager, rivals: [...new Set(value.rivals)].filter(id => id !== value.manager),
    leagues: [...new Map(value.leagues.map(l => [l.id, { id: l.id, name: l.name }])).values()],
    ...(value.leagueOrder !== undefined ? { leagueOrder: [...new Set(value.leagueOrder)] } : {}) };
}

// Three-way merge: independent additions/removals combine; competing edits and
// reorders require an explicit choice. Display names do not create conflicts.
export function mergePreferences(base, local, remote) {
  const conflicts = [];
  const merge = (key, b, l, r) => {
    if (equal(l, b)) return r;
    if (equal(r, b) || equal(l, r)) return l;
    if (key === 'manager') { conflicts.push(key); return r; }
    const common = b.filter(id => l.includes(id) && r.includes(id));
    const lo = l.filter(id => common.includes(id)), ro = r.filter(id => common.includes(id));
    if (!equal(lo, common) && !equal(ro, common) && !equal(lo, ro)) conflicts.push(key);
    const removed = b.filter(id => !l.includes(id) || !r.includes(id));
    const order = !equal(lo, common) ? l : r;
    return [...new Set([...order, ...l, ...r])].filter(id => !removed.includes(id));
  };
  const manager = merge('manager', base.manager, local.manager, remote.manager);
  const rivals = merge('rivals', base.rivals, local.rivals, remote.rivals).filter(id => id !== manager);
  const leagueIDs = merge('leagues', base.leagues.map(l => l.id), local.leagues.map(l => l.id), remote.leagues.map(l => l.id));
  const names = new Map([...local.leagues, ...remote.leagues].map(l => [l.id, l]));
  const order = [base, local, remote].some(p => p.leagueOrder !== undefined) ? { leagueOrder: merge('leagueOrder', base.leagueOrder || [], local.leagueOrder ?? base.leagueOrder ?? [], remote.leagueOrder ?? base.leagueOrder ?? []) } : {};
  return { preferences: { manager, rivals, leagues: leagueIDs.map(id => names.get(id)), ...order }, conflicts };
}

export function createSyncStore(filename = ':memory:', now = Date.now) {
  if (filename !== ':memory:') mkdirSync(dirname(filename), { recursive: true, mode: 0o700 });
  const db = new Database(filename);
  if (filename !== ':memory:') chmodSync(filename, 0o600);
  db.pragma('journal_mode = WAL');
  db.pragma('foreign_keys = ON');
  db.exec(`CREATE TABLE IF NOT EXISTS spaces (id TEXT PRIMARY KEY, preferences TEXT NOT NULL, revision INTEGER NOT NULL, touched INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS devices (id TEXT PRIMARY KEY, space TEXT NOT NULL REFERENCES spaces(id) ON DELETE CASCADE, token TEXT UNIQUE NOT NULL, label TEXT NOT NULL, expires INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS accounts (provider TEXT NOT NULL, subject TEXT NOT NULL, space TEXT UNIQUE NOT NULL REFERENCES spaces(id) ON DELETE CASCADE, competitions TEXT NOT NULL DEFAULT '{}', PRIMARY KEY(provider,subject));
    CREATE TABLE IF NOT EXISTS account_devices (id TEXT PRIMARY KEY REFERENCES devices(id) ON DELETE CASCADE);
    CREATE TABLE IF NOT EXISTS squad_sharing_disabled (space TEXT PRIMARY KEY REFERENCES accounts(space) ON DELETE CASCADE);
    CREATE TABLE IF NOT EXISTS account_squads (
      space TEXT PRIMARY KEY REFERENCES accounts(space) ON DELETE CASCADE,
      phone TEXT NOT NULL REFERENCES account_devices(id) ON DELETE CASCADE,
      manager INTEGER NOT NULL, expires INTEGER NOT NULL, payload TEXT, updated INTEGER
    );
    CREATE TABLE IF NOT EXISTS pairs (token TEXT PRIMARY KEY, code TEXT UNIQUE NOT NULL, space TEXT NOT NULL REFERENCES spaces(id) ON DELETE CASCADE, issuer TEXT NOT NULL REFERENCES devices(id) ON DELETE CASCADE, expires INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS scout_grants (
      browser TEXT PRIMARY KEY REFERENCES devices(id) ON DELETE CASCADE,
      phone TEXT NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
      manager INTEGER NOT NULL, expires INTEGER NOT NULL, payload TEXT, updated INTEGER
    );
    CREATE INDEX IF NOT EXISTS devices_space ON devices(space);
    CREATE TABLE IF NOT EXISTS browser_pairs (
      id TEXT PRIMARY KEY, owner TEXT UNIQUE NOT NULL, scan TEXT UNIQUE NOT NULL,
      code TEXT NOT NULL, preferences TEXT NOT NULL, mode TEXT NOT NULL, once_only INTEGER NOT NULL,
      expires INTEGER NOT NULL, space TEXT REFERENCES spaces(id) ON DELETE CASCADE,
      approver TEXT REFERENCES devices(id) ON DELETE CASCADE,
      device TEXT REFERENCES devices(id) ON DELETE CASCADE, imported TEXT
    );`);
  const snapshot = id => {
    const row = db.prepare('SELECT * FROM spaces WHERE id = ?').get(id);
    return { preferences: JSON.parse(row.preferences), revision: row.revision };
  };
  const device = token => {
    const row = db.prepare('SELECT * FROM devices WHERE token = ? AND expires > ?').get(hash(token || ''), now());
    if (!row) fail(401, 'Connection expired or disconnected. Pair again to resume sync.');
    db.prepare('UPDATE devices SET expires = ? WHERE id = ?').run(now() + lifetime, row.id);
    db.prepare('UPDATE spaces SET touched = ? WHERE id = ?').run(now(), row.space);
    return row;
  };
  const addDevice = (space, label) => {
    const token = secret(), id = randomUUID();
    db.prepare('INSERT INTO devices VALUES (?, ?, ?, ?, ?)').run(id, space, hash(token), label === 'ios' ? 'iPhone / iPad' : 'Web browser', now() + lifetime);
    return { token, deviceID: id, ...snapshot(space) };
  };
  const accountSharing = d => d.label === 'iPhone / iPad' && !!db.prepare(
    'SELECT 1 FROM account_devices WHERE id=? AND NOT EXISTS (SELECT 1 FROM squad_sharing_disabled WHERE space=?)'
  ).get(d.id,d.space);
  const save = (space, preferences) => {
    preferences = validatePreferences(preferences);
    if (snapshot(space).preferences.manager !== preferences.manager) {
      db.prepare('DELETE FROM account_squads WHERE space=?').run(space);
      db.prepare('DELETE FROM scout_grants WHERE browser IN (SELECT id FROM devices WHERE space = ?)').run(space);
    }
    if (!equal(snapshot(space).preferences, preferences)) db.prepare('UPDATE spaces SET preferences = ?, revision = revision + 1, touched = ? WHERE id = ?').run(JSON.stringify(preferences), now(), space);
    return snapshot(space);
  };
  const pair = input => {
    if (typeof input !== 'string' || input.length > 100) fail(400, 'Enter a valid pairing code or open the link from the app.');
    const row = db.prepare('SELECT * FROM pairs WHERE (token = ? OR code = ?) AND expires > ?').get(hash(input), hash(input.replace(/[ -]/g, '').toUpperCase()), now());
    if (!row) fail(410, 'This link or code has expired or was already used. Create a new one in the app.');
    return row;
  };
  const browserPair = (value, column, id) => {
    if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{43}$/.test(value)) fail(410, 'This QR code has expired or was cancelled. Generate a new one on the website.');
    const row = db.prepare(`SELECT * FROM browser_pairs WHERE ${column} = ? AND expires > ?`).get(hash(value), now());
    if (!row || (id && row.id !== id)) fail(410, 'This QR code has expired or was cancelled. Generate a new one on the website.');
    return row;
  };
  return {
    close: () => db.close(),
    cleanup: () => db.transaction(() => {
      db.prepare('DELETE FROM account_squads WHERE expires <= ?').run(now());
      db.prepare('UPDATE account_squads SET payload=NULL WHERE updated < ?').run(now()-6*3600_000);
      db.prepare('DELETE FROM scout_grants WHERE expires <= ?').run(now());
      db.prepare('UPDATE scout_grants SET payload = NULL WHERE updated < ?').run(now()-6*3600_000);
      db.prepare('DELETE FROM pairs WHERE expires <= ?').run(now());
      db.prepare('DELETE FROM browser_pairs WHERE expires <= ?').run(now());
      db.prepare('DELETE FROM devices WHERE expires <= ?').run(now());
      db.prepare('DELETE FROM spaces WHERE NOT EXISTS (SELECT 1 FROM accounts WHERE accounts.space = spaces.id) AND (touched < ? OR NOT EXISTS (SELECT 1 FROM devices WHERE devices.space = spaces.id))').run(now() - lifetime);
    })(),
    create: db.transaction((preferences, label) => {
      preferences = validatePreferences(preferences);
      const space = randomUUID();
      db.prepare('INSERT INTO spaces VALUES (?, ?, 1, ?)').run(space, JSON.stringify(preferences), now());
      return addDevice(space, label);
    }),
    signIn: db.transaction(({ provider, subject }, preferences, label, oldToken) => {
      preferences = validatePreferences(preferences);
      let space = db.prepare('SELECT space FROM accounts WHERE provider=? AND subject=?').get(provider, subject)?.space;
      if (!space) {
        space = randomUUID();
        db.prepare('INSERT INTO spaces VALUES (?, ?, 1, ?)').run(space, JSON.stringify(preferences), now());
        db.prepare('INSERT INTO accounts(provider,subject,space) VALUES (?,?,?)').run(provider, subject, space);
      }
      if (oldToken) db.prepare('DELETE FROM devices WHERE token=?').run(hash(oldToken));
      if (db.prepare('SELECT count(*) AS n FROM devices WHERE space=? AND expires>?').get(space,now()).n >= 20)
        fail(400, 'Disconnect an unused device before signing in on another.');
      const session = addDevice(space, label);
      db.prepare('INSERT INTO account_devices VALUES (?)').run(session.deviceID);
      return { ...session, provider };
    }),
    ownedSpace: (token, identity) => {
      const d = device(token);
      const account = db.prepare('SELECT space FROM accounts JOIN account_devices ON account_devices.id=? WHERE space=? AND provider=? AND subject=?').get(d.id,d.space,identity.provider,identity.subject);
      if (!account) fail(403, 'Verify the same account to delete it.');
      return account.space;
    },
    deleteAccount: space => db.prepare('DELETE FROM spaces WHERE id=?').run(space),
    account: token => {
      const d = device(token);
      return db.prepare('SELECT provider, competitions FROM accounts JOIN account_devices ON account_devices.id=? WHERE space=?').get(d.id, d.space);
    },
    competitions: db.transaction((token, changes, defaults = {}, checkConflict = false) => {
      const d = device(token);
      const row = db.prepare('SELECT competitions FROM accounts JOIN account_devices ON account_devices.id=? WHERE space=?').get(d.id, d.space);
      if (!row) fail(403, 'Sign in to sync competitions.');
      const value = JSON.parse(row.competitions);
      if (checkConflict && Object.entries(defaults).some(([key, field]) => Object.hasOwn(value,key) && !equal(value[key],field))) return value;
      const missing = Object.fromEntries(Object.entries(defaults).filter(([key]) => !Object.hasOwn(value,key)));
      const patch = {...missing,...changes};
      for (const [key, field] of Object.entries(patch)) {
        const lists = ['selectedLeagues','selectedFixtureViewOptionIDs','favouriteFixtureViewOptionIDs','selectedNotificationLeagues','selectedNotificationViewOptionIDs'];
        const flags = ['hasSavedFavouriteFixtureView','showAllMatches','fixtureAllMajorMatchesEnabled','competitionFilterEnabled','notificationMatchesFixturesEnabled','notificationAllMajorMatchesEnabled','highlightEnglishEuropeanClubs','englishPremierLeagueTeamsOnly','majorUEFAClubGamesEnabled','homeNationsFilterEnabled','majorTournamentsFilterEnabled','notificationPremierLeagueTeamsOnly','notificationMajorUEFAClubGamesEnabled','notificationHomeNationsFilterEnabled','notificationMajorTournamentsFilterEnabled','premierLeagueMatchesFirst','showFACupEarlyRounds'];
        if (!(lists.includes(key) && Array.isArray(field) && field.length <= 500 && field.every(v => typeof v === 'string' && v.length <= 200)) &&
            !(flags.includes(key) && typeof field === 'boolean') &&
            !(key === 'matchGroupSortOrder' && ['alphabetical','teamScore','kickoffThenAlphabetical','kickoffThenTeamScore'].includes(field))) fail(400, 'Invalid competition preference.');
        value[key] = field;
      }
      if (Object.keys(patch).length) db.prepare('UPDATE accounts SET competitions=? WHERE space=?').run(JSON.stringify(value),d.space);
      return value;
    }),
    beginBrowserPair: db.transaction((owner, input) => {
      const preferences = validatePreferences(input.preferences);
      if (!['replace', 'merge'].includes(input.mode)) fail(400, 'Choose how to import your settings.');
      const scan = secret(), id = randomUUID(), expiresAt = now() + 600_000;
      const code = String(randomBytes(4).readUInt32BE() % 1_000_000).padStart(6, '0');
      db.prepare('DELETE FROM browser_pairs WHERE owner = ?').run(hash(owner));
      db.prepare('INSERT INTO browser_pairs (id, owner, scan, code, preferences, mode, once_only, expires) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
        .run(id, hash(owner), hash(scan), code, JSON.stringify(preferences), input.mode, input.once === true ? 1 : 0, expiresAt);
      return { requestID: id, secret: scan, code, expiresAt };
    }),
    inspectBrowserPair: scan => {
      const p = browserPair(scan, 'scan');
      if (p.space) fail(409, 'This browser has already been approved. Return to the website.');
      return { code: p.code, expiresAt: p.expires, mode: p.mode, once: !!p.once_only };
    },
    approveBrowserPair: db.transaction((token, scan) => {
      const d = device(token), p = browserPair(scan, 'scan');
      if (p.space) {
        if (p.approver !== d.id) fail(409, 'This browser has already been connected by another device.');
        return { ok: true }; // A lost phone response can safely retry.
      }
      if (!snapshot(d.space).preferences.manager) fail(400, 'Set up your FPL team in the app before connecting the website.');
      db.prepare('UPDATE browser_pairs SET space = ?, approver = ? WHERE id = ?').run(d.space, d.id, p.id);
      return { ok: true };
    }),
    finishBrowserPair: db.transaction((owner, id, oldToken) => {
      if (typeof id !== 'string' || !id) fail(400, 'Missing pairing request.');
      const p = browserPair(owner, 'owner', id);
      if (!p.space) return { status: 'waiting' };
      if (p.imported && p.once_only) return { status: 'connected', once: true, ...JSON.parse(p.imported) };
      if (p.device) {
        const d = db.prepare('SELECT * FROM devices WHERE id = ? AND expires > ?').get(p.device, now());
        if (!d) fail(410, 'This connection was revoked. Generate a new QR code.');
        if (d.token === hash(oldToken || '')) return { status: 'connected', once: false, ...snapshot(p.space) };
        // Recover a lost Set-Cookie response using the browser-only request cookie.
        const token = secret(); db.prepare('UPDATE devices SET token = ? WHERE id = ?').run(hash(token), d.id);
        return { status: 'connected', once: false, token, ...snapshot(p.space) };
      }
      const remote = snapshot(p.space), local = JSON.parse(p.preferences);
      const preferences = p.mode === 'replace' ? remote.preferences : validatePreferences({
        manager: remote.preferences.manager,
        rivals: [...new Set([...remote.preferences.rivals, ...local.rivals])],
        leagues: [...new Map([...local.leagues, ...remote.preferences.leagues].map(l => [l.id, l])).values()],
        ...(remote.preferences.leagueOrder !== undefined ? { leagueOrder: remote.preferences.leagueOrder } : {}),
      });
      if (p.once_only) {
        const result = { preferences, revision: remote.revision };
        db.prepare('UPDATE browser_pairs SET imported = ? WHERE id = ?').run(JSON.stringify(result), p.id);
        if (oldToken) db.prepare('DELETE FROM devices WHERE token = ?').run(hash(oldToken));
        return { status: 'connected', once: true, ...result };
      }
      if (db.prepare('SELECT count(*) AS n FROM devices WHERE space = ?').get(p.space).n >= 20) fail(400, 'Disconnect an unused device before connecting another.');
      save(p.space, preferences);
      // Do not revoke the approving phone even if a caller supplies its token.
      if (oldToken && hash(oldToken) !== db.prepare('SELECT token FROM devices WHERE id = ?').get(p.approver)?.token) db.prepare('DELETE FROM devices WHERE token = ?').run(hash(oldToken));
      const added = addDevice(p.space, 'web');
      db.prepare('UPDATE browser_pairs SET device = ? WHERE id = ?').run(added.deviceID, p.id);
      return { status: 'connected', once: false, ...added };
    }),
    cancelBrowserPair: (owner, id) => db.prepare('DELETE FROM browser_pairs WHERE owner = ? AND id = ?').run(hash(owner || ''), id || ''),
    shareAccountSquad: db.transaction((token, allow) => {
      const d = device(token);
      if (d.label !== 'iPhone / iPad' || !db.prepare('SELECT id FROM account_devices WHERE id=?').get(d.id) ||
          typeof allow !== 'boolean') fail(403, 'Sign in on your phone to change squad sharing.');
      if (allow) db.prepare('DELETE FROM squad_sharing_disabled WHERE space=?').run(d.space);
      else {
        db.prepare('INSERT OR IGNORE INTO squad_sharing_disabled VALUES (?)').run(d.space);
        db.prepare('DELETE FROM account_squads WHERE space=?').run(d.space);
      }
      return {ok:true};
    }),
    scoutPermission: db.transaction((token,{browser,allow})=>{
      const d=device(token), manager=snapshot(d.space).preferences.manager;
      if(d.label!=='iPhone / iPad'||!manager||typeof allow!=='boolean'||!db.prepare("SELECT id FROM devices WHERE id=? AND space=? AND label='Web browser' AND expires>?").get(browser,d.space,now())) fail(403,'Choose a paired browser on your phone.');
      if(allow) db.prepare('INSERT OR REPLACE INTO scout_grants(browser,phone,manager,expires) VALUES (?,?,?,?)').run(browser,d.id,manager,now()+30*86400_000);
      else db.prepare('DELETE FROM scout_grants WHERE browser=?').run(browser);
      return {ok:true};
    }),
    publishScout: db.transaction((token,{manager,gw,team})=>{
      const d=device(token), valid=n=>Number.isInteger(n)&&n>0&&n<1e9;
      if(d.label!=='iPhone / iPad'||manager!==snapshot(d.space).preferences.manager)fail(403,'Team does not match this connection.');
      if(!valid(gw)||!Array.isArray(team?.ids)||team.ids.length!==15||!team.ids.every(valid)||!valid(team.captain)||!valid(team.vice))fail(400,'Invalid Scout squad.');
      const amount=n=>Number.isInteger(n)&&n>=0&&n<10000?n:null;
      const allowed=['3xc','bboost','freehit','wildcard'];
      const clean={ids:team.ids,captain:team.captain,vice:team.vice,free:amount(team.free),bank:amount(team.bank),used:amount(team.used),spent:amount(team.spent),
        sell:Object.fromEntries(team.ids.filter(id=>amount(team.sell?.[id])!=null).map(id=>[id,team.sell[id]])),
        chips:allowed.filter(c=>team.chips?.includes(c)),active:allowed.includes(team.active)?team.active:'',previousFreeHit:team.previousFreeHit===true};
      if (accountSharing(d)) db.prepare(
        'INSERT OR REPLACE INTO account_squads(space,phone,manager,expires,payload,updated) VALUES (?,?,?,?,?,?)'
      ).run(d.space,d.id,manager,now()+6*3600_000,JSON.stringify({gw,team:clean}),now());
      db.prepare('UPDATE scout_grants SET payload=?,updated=? WHERE phone=? AND manager=? AND expires>?').run(JSON.stringify({gw,team:clean}),now(),d.id,manager,now());
      return {ok:true};
    }),
    scout: token=>{
      const d=device(token);
      const individual=db.prepare('SELECT g.* FROM scout_grants g JOIN devices d ON d.id=g.phone WHERE browser=? AND g.expires>? AND d.expires>?').get(d.id,now(),now());
      const shared = d.label === 'Web browser' && db.prepare('SELECT g.* FROM account_squads g JOIN account_devices a ON a.id=? JOIN devices p ON p.id=g.phone WHERE g.space=? AND g.expires>? AND p.expires>?').get(d.id,d.space,now(),now());
      const grant = [individual,shared].filter(Boolean).sort((a,b)=>(b.updated || 0)-(a.updated || 0))[0];
      const enabled = d.label === 'Web browser' && db.prepare(
        'SELECT 1 FROM account_devices WHERE id=? AND NOT EXISTS (SELECT 1 FROM squad_sharing_disabled WHERE space=?)'
      ).get(d.id,d.space);
      const info={device:d.id.slice(0,8),allowed:!!(grant || enabled)};
      if(!grant?.payload||grant.updated<now()-6*3600_000||grant.manager!==snapshot(d.space).preferences.manager)return info;
      return {...info,manager:grant.manager,updated:grant.updated,...JSON.parse(grant.payload)};
    },
    read: token => {
      const d = device(token);
      return { ...snapshot(d.space), accountSharesSquad: accountSharing(d), deviceID: d.id, devices: db.prepare('SELECT id, label FROM devices WHERE space = ? AND expires > ?').all(d.space, now()).map(row=>db.prepare('SELECT 1 FROM scout_grants WHERE browser=? AND phone=? AND expires>?').get(row.id,d.id,now())?{...row,scout:true}:row) };
    },
    update: db.transaction((token, input) => {
      const d = device(token), remote = snapshot(d.space);
      const base = validatePreferences(input.base?.preferences), local = validatePreferences(input.preferences);
      if (!Number.isSafeInteger(input.base?.revision) || input.base.revision < 1 || input.base.revision > remote.revision) fail(400, 'Invalid sync revision.');
      const merged = mergePreferences(base, local, remote.preferences);
      if (merged.conflicts.length) fail(409, 'These settings changed on another device. Choose which version to keep.', { snapshot: remote, conflicts: merged.conflicts });
      return save(d.space, merged.preferences);
    }),
    issue: db.transaction(token => {
      const d = device(token);
      db.prepare('DELETE FROM pairs WHERE issuer = ?').run(d.id);
      const tokenValue = secret(), code = randomBytes(5).toString('hex').toUpperCase(), expiresAt = now() + 600_000;
      db.prepare('INSERT INTO pairs VALUES (?, ?, ?, ?, ?)').run(hash(tokenValue), hash(code), d.space, d.id, expiresAt);
      return { secret: tokenValue, code, expiresAt };
    }),
    preview: input => { const p = pair(input); return { ...snapshot(p.space), expiresAt: p.expires }; },
    redeem: db.transaction((input, oldToken, label) => {
      const p = pair(input.secret), remote = snapshot(p.space), local = validatePreferences(input.preferences);
      if (input.revision !== remote.revision) fail(409, 'The app settings changed. Review the updated import.', { snapshot: remote });
      if (!['merge', 'replace'].includes(input.mode)) fail(400, 'Choose merge or replace.');
      if (local.manager && remote.preferences.manager && local.manager !== remote.preferences.manager && !['local', 'remote'].includes(input.manager)) fail(400, 'Choose which team to keep.');
      const preferences = input.mode === 'replace' ? remote.preferences : validatePreferences({
        manager: input.manager === 'local' ? local.manager : remote.preferences.manager || local.manager,
        rivals: [...new Set([...remote.preferences.rivals, ...local.rivals])],
        leagues: [...new Map([...local.leagues, ...remote.preferences.leagues].map(l => [l.id, l])).values()],
        ...(remote.preferences.leagueOrder !== undefined ? { leagueOrder: remote.preferences.leagueOrder } : {}),
      });
      db.prepare('DELETE FROM pairs WHERE token = ?').run(p.token);
      if (input.once === true) {
        if (oldToken) db.prepare('DELETE FROM devices WHERE token = ?').run(hash(oldToken));
        return { preferences, revision: remote.revision };
      }
      if (db.prepare('SELECT count(*) AS n FROM devices WHERE space = ?').get(p.space).n >= 20) fail(400, 'Disconnect an unused device before connecting another.');
      save(p.space, preferences);
      // Re-pairing replaces this browser's old credential, not its other devices.
      if (oldToken) db.prepare('DELETE FROM devices WHERE token = ?').run(hash(oldToken));
      return addDevice(p.space, label);
    }),
    disconnect: db.transaction((token, id) => {
      const d = device(token);
      if (id && db.prepare('SELECT id FROM account_devices WHERE id=?').get(id) && !db.prepare('SELECT id FROM account_devices WHERE id=?').get(d.id))
        fail(403, 'Sign in to manage account devices.');
      db.prepare('DELETE FROM devices WHERE space = ? AND id = ?').run(d.space, id || d.id);
    }),
  };
}

export function registerFantasySync(app, { fantasyService, store = createSyncStore(process.env.FPL_SYNC_DB || join(homedir(), '.local/share/top-scores-web/fpl-sync.sqlite')), origin = process.env.TOP_SCORES_WEB_ORIGIN || 'https://top-scores.skynolimit.dev', secure = process.env.NODE_ENV === 'production' } = {}) {
  const router = express.Router(), limits = new Map();
  // Both public hosts serve this app. Keep the QR URL on the configured
  // Universal Link host, while allowing each website's same-origin requests.
  const allowedOrigins = new Set([origin, 'https://top-scores.com', 'https://top-scores.skynolimit.dev']);
  const cookieName = secure ? '__Host-fpl-sync' : 'fpl-sync';
  const pendingCookie = secure ? '__Host-fpl-pair' : 'fpl-pair';
  const readCookie = (req, name) => req.headers.cookie?.split(';').map(v => v.trim()).find(v => v.startsWith(`${name}=`))?.slice(name.length + 1) || '';
  const native = req => req.get('X-FPL-Client') === 'ios';
  const token = req => req.get('Authorization')?.replace(/^Bearer /, '') || req.headers.cookie?.split(';').map(v => v.trim()).find(v => v.startsWith(`${cookieName}=`))?.slice(cookieName.length + 1) || '';
  const send = (req, res, result) => {
    if (result.token && !native(req)) {
      res.cookie(cookieName, result.token, { httpOnly: true, secure, sameSite: 'strict', path: '/', maxAge: lifetime });
      const { token: _token, ...body } = result;
      return res.json(body);
    }
    return res.json(result);
  };
  router.use((req, res, next) => {
    res.set({ 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer' });
    if (req.get('Origin') && !allowedOrigins.has(req.get('Origin'))) return res.status(403).json({ error: 'This website address is not supported for FPL sync. Please use https://top-scores.com/fpl.' });
    if (req.get('Sec-Fetch-Site') === 'cross-site') return res.status(403).json({ error: 'Cross-site requests are not allowed.' });
    if (req.method !== 'GET' && !req.is('application/json')) return res.status(415).json({ error: 'JSON required.' });
    const sensitive = ['/account/start', '/account/finish', '/session', '/preview', '/redeem', '/pair', '/browser-pair', '/browser-pair/inspect', '/browser-pair/approve'].includes(req.path);
    const peer = req.socket.remoteAddress || '';
    const ip = /^(::ffff:)?127\.|^::1$/.test(peer) ? req.get('CF-Connecting-IP') || peer : peer;
    const key = `${ip}:${sensitive ? 'pair' : 'sync'}`, time = Date.now();
    if (limits.size > 10_000) for (const [k, v] of limits) if (v.until <= time) limits.delete(k);
    if (limits.size > 20_000) return res.status(429).json({ error: 'Please try again shortly.' });
    const bucket = limits.get(key) || { n: 0, until: time + 60_000 };
    if (bucket.until <= time) { bucket.n = 0; bucket.until = time + 60_000; }
    limits.set(key, bucket);
    if (++bucket.n > (sensitive ? 20 : 180)) return res.status(429).set('Retry-After', '60').json({ error: 'Too many attempts. Please wait a minute.' });
    next();
  });
  router.use(express.json({ limit: '32kb' }));
  const route = fn => (req, res, next) => { try { Promise.resolve(fn(req, res)).catch(next); } catch (error) { next(error); } };
  const auth = accountAuth(app);
  const clientOrigin = req => native(req) ? '' : req.get('Origin');
  router.get('/account', route((req,res) => {
    let provider;
    try { provider = store.account(token(req))?.provider; } catch (e) { if (e.status !== 401) throw e; }
    res.json({ provider, providers: auth.providers(native(req)) });
  }));
  router.post('/account/start', route((req,res) => {
    if (!native(req) && !allowedOrigins.has(clientOrigin(req))) return res.sendStatus(403);
    if (req.body.deleting && store.account(token(req))?.provider !== req.body.provider) return res.sendStatus(403);
    res.json(auth.start(req.body.provider, native(req), clientOrigin(req), req.body.deleting === true));
  }));
  router.post('/account/finish', route(async (req,res) => {
    const identity = native(req) && req.body.identityToken ? await auth.nativeApple(req.body) : auth.claim(req.body, native(req), clientOrigin(req));
    send(req,res,store.signIn(identity, req.body.preferences, native(req) ? 'ios' : 'web', token(req)));
  }));
  router.post('/account/delete', route(async (req,res) => {
    const identity = auth.claim(req.body, native(req), clientOrigin(req), true);
    const space = store.ownedSpace(token(req), identity);
    if (identity.provider === 'apple') await auth.revokeApple(identity.revokeToken);
    store.deleteAccount(space);
    res.clearCookie(cookieName, {httpOnly:true, secure, sameSite:'strict', path:'/'});
    res.json({ok:true});
  }));
  router.post('/account/squad-sharing', route((req,res) => res.json(store.shareAccountSquad(token(req), req.body.allow))));
  router.post('/account/competitions', route((req,res) => res.json(store.competitions(token(req), req.body.changes, req.body.defaults, req.body.checkConflict === true))));
  router.post('/browser-pair', route(async (req, res) => {
    const previous = readCookie(req, pendingCookie);
    const owner = /^[A-Za-z0-9_-]{43}$/.test(previous) ? previous : secret();
    const pair = store.beginBrowserPair(owner, req.body);
    const url = `${origin}/fpl/connect#pair=${pair.secret}`;
    const qr = await QRCode.toDataURL(url, { width: 280, margin: 4, errorCorrectionLevel: 'M' });
    res.cookie(pendingCookie, owner, { httpOnly: true, secure, sameSite: 'strict', path: '/', maxAge: 600_000 });
    res.json({ requestID: pair.requestID, code: pair.code, expiresAt: pair.expiresAt, url, qr, mode: req.body.mode, once: req.body.once === true });
  }));
  router.post('/browser-pair/inspect', route((req, res) => res.json(store.inspectBrowserPair(req.body.secret))));
  router.post('/browser-pair/approve', route((req, res) => res.json(store.approveBrowserPair(token(req), req.body.secret))));
  router.post('/browser-pair/status', route((req, res) => {
    const result = store.finishBrowserPair(readCookie(req, pendingCookie), req.body.requestID, token(req));
    if (result.status === 'connected' && result.once) res.clearCookie(cookieName, { httpOnly: true, secure, sameSite: 'strict', path: '/' });
    // Always use a cookie here, including when someone spoofs the native header.
    if (result.token) {
      res.cookie(cookieName, result.token, { httpOnly: true, secure, sameSite: 'strict', path: '/', maxAge: lifetime });
      const { token: _token, ...body } = result; res.json(body);
    } else res.json(result);
  }));
  router.post('/browser-pair/cancel', route((req, res) => { store.cancelBrowserPair(readCookie(req, pendingCookie), req.body.requestID); res.json({ ok: true }); }));
  router.post('/session', route((req, res) => send(req, res, store.create(req.body.preferences, native(req) ? 'ios' : 'web'))));
  const sendState = (req, res, state) => {
    const cookie = readCookie(req, cookieName);
    if (cookie && !req.get('Authorization')) {
      res.cookie(cookieName, cookie, { httpOnly: true, secure, sameSite: 'strict', path: '/', maxAge: lifetime });
    }
    res.json(state);
  };
  router.get('/pitch', route(async (req,res) => {
    const key = token(req);
    const snapshot = store.scout(key);
    if (!snapshot.team || snapshot.manager !== Number(req.query.manager)) return res.json(null);
    const pitch = await fantasyService.upcoming(snapshot);
    // A grant can expire or be revoked while the public fixtures load.
    const latest = store.scout(key);
    res.json(latest.manager === snapshot.manager && latest.updated === snapshot.updated ? pitch : null);
  }));
  router.get('/scout',route((req,res)=>res.json(store.scout(token(req)))));
  router.post('/scout/permission',route((req,res)=>res.json(store.scoutPermission(token(req),req.body))));
  router.post('/scout',route((req,res)=>res.json(store.publishScout(token(req),req.body))));
  router.get('/state', route((req, res) => sendState(req, res, store.read(token(req)))));
  router.put('/state', route((req, res) => sendState(req, res, store.update(token(req), req.body))));
  router.post('/pair', route((req, res) => res.json(store.issue(token(req)))));
  router.post('/preview', route((req, res) => res.json(store.preview(req.body.secret))));
  router.post('/redeem', route((req, res) => {
    const result = store.redeem(req.body, token(req), native(req) ? 'ios' : 'web');
    if (req.body.once === true) res.clearCookie(cookieName, { httpOnly: true, secure, sameSite: 'strict', path: '/' });
    send(req, res, result);
  }));
  router.post('/disconnect', route((req, res) => {
    store.disconnect(token(req), req.body.deviceID);
    if (!req.body.deviceID) res.clearCookie(cookieName, { httpOnly: true, secure, sameSite: 'strict', path: '/' });
    res.json({ ok: true });
  }));
  router.use((error, _req, res, next) => {
    if (error.code !== 'fantasy_game_updating') return next(error);
    maintenance.markResponse(res);
    res.status(503).json({ error: error.message, code: error.code });
  });
  router.use((error, _req, res, _next) => res.status(error.status || 500).json({ error: error.status ? error.message : 'Sync is temporarily unavailable. Your local settings are safe.', ...(error.snapshot ? { snapshot: error.snapshot, conflicts: error.conflicts } : {}) }));
  app.use('/api/fpl-sync', router);
  store.cleanup();
  const cleanup = setInterval(() => store.cleanup(), 3600_000); cleanup.unref();
  return { store, close: () => { clearInterval(cleanup); store.close(); } };
}
