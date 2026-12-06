export function hasScoutForecast({ weeks, players }) {
  return players.some(player => player.details.some(f => f.gw === weeks[0] && f.forecast));
}
