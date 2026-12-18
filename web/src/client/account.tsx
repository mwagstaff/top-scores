import { useEffect, useState } from 'react';
import { syncRequest, type Snapshot, type useFantasyPreferences } from './fantasySync';
import { readMatchViewPreferences, saveMatchViewPreferences } from './matchViewPreferences';
import { loadCompetitions, type Competition } from './catalog';

import { setAccountProvider, accountKey, baseKey, editsKey, choiceKey, scopeFields, read, editCompetitions, accountFields, accountSelection, clearCompetitionSession, type Fields } from './accountCompetitions';
const verifierKey = 'top-scores.account.verifier';
export function useAccountCompetitions() {
  useEffect(() => {
    let running = false, active = true;
    const sync = async () => {
      const provider = localStorage.getItem(accountKey);
      if (!provider || running || document.hidden) return;
      running = true;
      try {
        const captured = read(editsKey);
        const view = readMatchViewPreferences();
        const defaults = localStorage.getItem(baseKey) || !localStorage.getItem('top-scores.match-view.v1') ? {} : {...scopeFields(view.scope), highlightEnglishEuropeanClubs:view.highlightEnglishEuropean};
        const choice = localStorage.getItem(choiceKey);
        if (choice === 'pending') return;
        const checkConflict = !choice && Object.keys(defaults).length > 0;
        const remote = await syncRequest<Fields>('account/competitions', {changes:choice === 'local' ? {...defaults,...captured} : captured, defaults, checkConflict});
        if (!active || provider !== localStorage.getItem(accountKey)) return;
        if (checkConflict && Object.entries(defaults).some(([key,value]) =>
          key in remote && JSON.stringify(remote[key]) !== JSON.stringify(value))) {
          localStorage.setItem(choiceKey,'pending');
          window.dispatchEvent(new Event('account-competitions'));
          return;
        }
        localStorage.removeItem(choiceKey);
        const pending = read(editsKey);
        for (const key of Object.keys(captured)) if (JSON.stringify(pending[key]) === JSON.stringify(captured[key])) delete pending[key];
        localStorage.setItem(editsKey, JSON.stringify(pending));
        const previous = localStorage.getItem(baseKey);
        localStorage.setItem(baseKey, JSON.stringify(remote));
        if (previous !== JSON.stringify(remote)) {
          const ids = accountSelection();
          const scope = ids.includes('preset:top-teams') ? 'top' : ids.includes('rule:premier-league-teams') ? 'epl' : 'all';
          saveMatchViewPreferences({ scope, ...(typeof remote.highlightEnglishEuropeanClubs === 'boolean' ? {highlightEnglishEuropean:remote.highlightEnglishEuropeanClubs} : {}) });
          window.dispatchEvent(new Event('account-competitions'));
        }
      } catch { /* Pending local edits retry on wake. */ } finally { running = false; }
    };
    void sync();
    const timer = setInterval(sync, 15000);
    for (const event of ['online','account-edits','focus']) window.addEventListener(event,sync);
    return () => { active=false; clearInterval(timer); for (const event of ['online','account-edits','focus']) window.removeEventListener(event,sync); };
  }, []);
}
export function AccountPage({sync}: {sync: ReturnType<typeof useFantasyPreferences>}) {
  const [account,setAccount] = useState<{provider?: string; providers:string[]}>();
  const [error,setError] = useState(''), [busy,setBusy] = useState(false);
  const [catalog,setCatalog] = useState<Competition[]>([]);
  const [fields,setFields] = useState<Fields>({});
  const [needsChoice,setNeedsChoice] = useState(false);
  function choose(source: 'local' | 'remote') {
    localStorage.setItem(choiceKey,source);
    window.dispatchEvent(new Event('account-edits'));
  }
  const [list,setList] = useState('selectedFixtureViewOptionIDs');
  const selection = Array.isArray(fields[list]) ? fields[list] as string[] : [];
  function edit(changes: Fields) { editCompetitions(changes); setFields(accountFields()); }
  useEffect(() => {
    const update = () => {
      setFields(accountFields());
      setNeedsChoice(localStorage.getItem(choiceKey) === 'pending');
    };
    update(); window.addEventListener('account-competitions',update);
    return () => window.removeEventListener('account-competitions',update);
  }, []);
  useEffect(() => {
    if (!sync.ready) return;
    async function load() {
      const fragment = new URLSearchParams(location.hash.slice(1));
      if (fragment.has('state') || fragment.has('error')) {
        history.replaceState(null,'','/account');
        if (fragment.has('error')) throw Error('Sign-in was cancelled or expired. Try again.');
        const verifier = sessionStorage.getItem(verifierKey);
        sessionStorage.removeItem(verifierKey);
        if (sessionStorage.getItem(verifierKey + '.delete') === 'true') {
          await syncRequest('account/delete',{state:fragment.get('state'),verifier});
          sessionStorage.removeItem(verifierKey + '.delete');
          localStorage.removeItem('top-scores.web.fpl.sync.v1');
          clearCompetitionSession(); location.reload(); return;
        }
        const session = await syncRequest<Snapshot & {provider:string}>('account/finish',{state:fragment.get('state'),verifier,preferences:sync.preferences});
        sync.acceptAccount(session); clearCompetitionSession(); setAccountProvider(session.provider);
      }
      const status = await syncRequest<{provider?:string;providers:string[]}>('account');
      setAccount(status);
      if (status.provider) { setAccountProvider(status.provider); setCatalog(await loadCompetitions()); }
      else clearCompetitionSession();
    }
    void load().catch(e=>setError(e.message));
  }, [sync.ready]);
  async function start(provider:string, deleting = false) {
    setBusy(true); setError('');
    try {
      const result = await syncRequest<{url:string;verifier:string}>('account/start',{provider,deleting});
      sessionStorage.setItem(verifierKey + '.delete',String(deleting));
      sessionStorage.setItem(verifierKey,result.verifier); location.assign(result.url);
    } catch(e) {setError((e as Error).message); setBusy(false);}
  }
  return <section className="account-page"><h1>Top Scores account</h1><p>Sync your competitions, FPL team, rivals, leagues, pitch and Scout across your devices.</p>
    {error && <p role="alert">{error} <button onClick={()=>location.reload()}>Retry</button></p>}
    {account?.provider ? <><p>Signed in with {account.provider === 'apple' ? 'Apple' : 'Google'}</p>
      <div className="account-actions"><button onClick={async()=>{try { await sync.disconnect(); clearCompetitionSession(); location.reload(); } catch(e) { setError((e as Error).message); }}}>Sign out</button>
      <button disabled={busy} onClick={()=>{if (window.confirm('Permanently delete the synced account and disconnect all devices? Local settings will stay on each device.')) void start(account.provider!,true);}}>Delete account</button></div>
      {needsChoice && <section><h2>Which competition settings should sync?</h2>
        <p>Your browser and account have different match-view preferences.</p>
        <div className="account-actions"><button onClick={()=>choose('local')}>Use browser settings</button>
        <button onClick={()=>choose('remote')}>Use account settings</button></div></section>}
      <fieldset disabled={needsChoice}><legend>Competition preferences</legend>
      <div className="account-selects"><label>Competition list <select value={list} onChange={e=>setList(e.target.value)}>
        <option value="selectedFixtureViewOptionIDs">Scores</option><option value="favouriteFixtureViewOptionIDs">Favourites</option>
        <option value="selectedNotificationViewOptionIDs">Match notifications</option>
      </select></label>
      <label>Match order <select value={String(fields.matchGroupSortOrder || 'kickoffThenAlphabetical')} onChange={e=>edit({matchGroupSortOrder:e.target.value})}>
        <option value="kickoffThenAlphabetical">Kick-off, then alphabetical</option><option value="kickoffThenTeamScore">Kick-off, then team rating</option>
        <option value="alphabetical">Alphabetical</option><option value="teamScore">Team rating</option>
      </select></label>
      </div>
      {Array.isArray(fields.favouriteFixtureViewOptionIDs) && fields.favouriteFixtureViewOptionIDs.length > 0 &&
        (fields.showAllMatches || !fields.fixtureAllMajorMatchesEnabled) &&
        <button onClick={()=>edit({fixtureAllMajorMatchesEnabled:true,showAllMatches:false,hasSavedFavouriteFixtureView:true,competitionFilterEnabled:false})}>Use saved favourite view</button>}
      <div className="account-competitions">{catalog.map(c=><label key={c.id}><input type="checkbox" checked={selection.includes('competition:'+c.id)} onChange={event=>{
        const id='competition:'+c.id, ids=event.target.checked ? [...selection,id] : selection.filter(x=>x!==id);
        edit({[list]:ids, ...(list === 'favouriteFixtureViewOptionIDs' ? {hasSavedFavouriteFixtureView:true} : {}), ...(list === 'selectedNotificationViewOptionIDs' ? {notificationMatchesFixturesEnabled:false,notificationAllMajorMatchesEnabled:false} :
          {fixtureAllMajorMatchesEnabled:list === 'favouriteFixtureViewOptionIDs',showAllMatches:false,competitionFilterEnabled:true})});
      }}/>{c.name}</label>)}</div></fieldset></> :
      <><div className="account-actions">{['google','apple'].map(p=><button key={p} disabled={busy || !account?.providers.includes(p)} onClick={()=>start(p)}>Sign in with {p==='apple'?'Apple':'Google'}</button>)}</div>
      {account && !account.providers.length && <p>Account sign-in is currently unavailable.</p>}</>}
    {sync.conflict && <p>FPL settings differ. <button onClick={()=>sync.resolve('local')}>Keep browser settings</button> <button onClick={()=>sync.resolve('remote')}>Keep synced settings</button></p>}
    <p><a href="/account-privacy.html">Account privacy</a></p>
  </section>;
}
