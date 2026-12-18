import { useMemo, useSyncExternalStore } from "react";
import type { MatchScope } from "./matchViewPreferences";

export type Fields = Record<string, string[] | boolean | string>;
export const accountKey = 'top-scores.account.provider';
export const baseKey = 'top-scores.account.competitions';
export const choiceKey = baseKey + '.choice';
export const editsKey = baseKey + '.edits';
export const scopeFields = (scope: MatchScope): Fields => ({
  showAllMatches: scope === 'all', fixtureAllMajorMatchesEnabled: false,
  ...(scope === 'all' ? {} : { selectedFixtureViewOptionIDs: scope === 'top' ? ['preset:top-teams'] : ['competition:premier-league','rule:premier-league-teams','competition:uefa-champions-league','competition:uefa-europa-league','competition:uefa-conference-league','competition:uefa-super-cup'] }),
});
export function read(key: string): Fields {
  try { return JSON.parse(localStorage.getItem(key) || '{}'); } catch { return {}; }
}
export function editCompetitions(changes: Fields) {
  if (!localStorage.getItem(accountKey)) return;
  localStorage.setItem(editsKey, JSON.stringify({...read(editsKey), ...changes}));
  window.dispatchEvent(new Event('account-edits'));
}
export function accountFields(): Fields {
  try {
    return typeof window !== 'undefined' && localStorage.getItem(accountKey) ? {...read(baseKey), ...read(editsKey)} : {};
  } catch { return {}; }
}
function subscribe(listener: () => void) {
  const events = ['storage', 'account-competitions', 'account-edits'];
  for (const event of events) window.addEventListener(event, listener);
  return () => { for (const event of events) window.removeEventListener(event, listener); };
}
function currentProvider() {
  try { return localStorage.getItem(accountKey); } catch { return null; }
}
export function useAccountProvider() {
  return useSyncExternalStore(subscribe, currentProvider, () => null);
}
export function setAccountProvider(provider: string) {
  localStorage.setItem(accountKey, provider);
  window.dispatchEvent(new Event('account-edits'));
}
export function useAccountFields(): Fields {
  const raw = useSyncExternalStore(subscribe, () => JSON.stringify(accountFields()), () => '{}');
  return useMemo(() => JSON.parse(raw), [raw]);
}
export function accountSelection(fields = accountFields()): string[] {
  const ids = fields.fixtureAllMajorMatchesEnabled ? fields.favouriteFixtureViewOptionIDs : fields.selectedFixtureViewOptionIDs;
  return !fields.showAllMatches && Array.isArray(ids) ? ids : [];
}
export function clearCompetitionSession() {
  try { for (const key of [accountKey, baseKey, editsKey, choiceKey]) localStorage.removeItem(key); window.dispatchEvent(new Event('account-competitions')); } catch { /* Storage may be unavailable. */ }
}
