import assert from 'node:assert/strict';
import test from 'node:test';
import { buildEnglishClubs, isEnglishClub } from '../src/client/englishClubs.ts';

test('European highlights use BSD IDs before names, including mixed legacy rosters', () => {
  const clubs = buildEnglishClubs([
    { name: 'Newcastle United', aliases: ['Newcastle'], source_team_ids: ['4'] },
    { name: 'Coventry City', aliases: ['Coventry'], source_team_ids: [] },
  ]);
  assert.equal(isEnglishClub(clubs, 'Newcastle', '3097'), false);
  assert.equal(isEnglishClub(clubs, 'Other name', '4'), true);
  assert.equal(isEnglishClub(clubs, 'Newcastle'), true);
  assert.equal(isEnglishClub(clubs, 'Coventry', '100'), true);
});
