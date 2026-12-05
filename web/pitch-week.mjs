// FPL supplies kick-off and completion flags, but no final-whistle timestamp.
// Use the expected finish day for the calendar boundary, gated by actual completion.
const london = new Intl.DateTimeFormat('en-GB', {
  timeZone: 'Europe/London', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', hourCycle: 'h23'
});
function localHour(ms) {
  const p = Object.fromEntries(london.formatToParts(ms).map(({type,value}) => [type,value]));
  return Number(p.year + p.month + p.day + p.hour);
}
export function preferUpcoming(fixtures, now = Date.now()) {
  if (!fixtures.length || fixtures.some(f => !f.finished && !f.finished_provisional)) return false;
  const last = Math.max(...fixtures.map(f => Date.parse(f.kickoff_time)));
  if (!Number.isFinite(last)) return false;
  const current = localHour(now);
  return current >= (Math.floor(localHour(last + 7200000) / 100) + 1) * 100 + 6;
}
