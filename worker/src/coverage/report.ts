import type { LaunchLeague } from './launchLeagues.ts';
import { type ProviderFixture, type ProviderLeague, STAT } from './schema.ts';

/** Gate from docs/03-architecture.md 3.3. */
export const THRESHOLDS = { lineups: 0.95, minutes: 0.95, ratings: 0.9 } as const;
const MIN_FIXTURES = 10;
/** A match counts as having a statistic when at least this many players have a value. */
const MIN_PLAYERS_WITH_STAT = 5;

export interface Coverage {
  fixtures: number;
  lineups: number;
  minutes: number;
  ratings: number;
  tackles: number;
  clearances: number;
  xg: number;
}

type Entry = NonNullable<ProviderFixture['lineups']>[number];

const normalise = (text: string) =>
  text
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/ı/g, 'i')
    .toLowerCase()
    .replace(/[^a-z0-9]/g, '');

export function findLeague(
  wanted: LaunchLeague,
  available: readonly ProviderLeague[],
): ProviderLeague | undefined {
  const countries = wanted.countries.map(normalise);
  const inCountry = available.filter((l) => countries.includes(normalise(l.country?.name ?? '')));
  for (const name of wanted.names) {
    const match = inCountry.find((l) => normalise(l.name) === normalise(name));
    if (match !== undefined) return match;
  }
  return undefined;
}

function stat(entry: Entry, typeId: number): number | undefined {
  const all = [...(entry.details ?? []), ...(entry.xglineup ?? [])];
  const value = all.find((s) => s.type_id === typeId)?.data?.value;
  const number = typeof value === 'string' ? Number(value) : value;
  return typeof number === 'number' && Number.isFinite(number) ? number : undefined;
}

const share = (part: number, whole: number) => (whole === 0 ? 0 : part / whole);

export function measure(fixtures: readonly ProviderFixture[]): Coverage {
  let completeTeams = 0;
  let starters = 0;
  let startersWithMinutes = 0;
  let rateable = 0;
  let rated = 0;
  const matchesWith = { tackles: 0, clearances: 0, xg: 0 };

  for (const fixture of fixtures) {
    const lineups = fixture.lineups ?? [];
    const perTeam = new Map<number, number>();
    for (const entry of lineups) {
      const minutes = stat(entry, STAT.minutes);
      if (entry.type_id === 11) {
        perTeam.set(entry.team_id, (perTeam.get(entry.team_id) ?? 0) + 1);
        starters++;
        if (minutes !== undefined) startersWithMinutes++;
      }
      // Providers do not rate very short appearances, so those are not held against a league.
      if (entry.type_id === 11 || (minutes ?? 0) >= 20) {
        rateable++;
        if (stat(entry, STAT.rating) !== undefined) rated++;
      }
    }
    completeTeams += [...perTeam.values()].filter((count) => count === 11).length;
    for (const key of ['tackles', 'clearances', 'xg'] as const) {
      const players = lineups.filter((entry) => stat(entry, STAT[key]) !== undefined).length;
      if (players >= MIN_PLAYERS_WITH_STAT) matchesWith[key]++;
    }
  }

  return {
    fixtures: fixtures.length,
    lineups: share(completeTeams, fixtures.length * 2),
    // Missing lineups lower this too: 22 starters are expected in every match.
    minutes: share(startersWithMinutes, Math.max(starters, fixtures.length * 22)),
    ratings: share(rated, rateable),
    tackles: share(matchesWith.tackles, fixtures.length),
    clearances: share(matchesWith.clearances, fixtures.length),
    xg: share(matchesWith.xg, fixtures.length),
  };
}

export interface LeagueResult {
  league: LaunchLeague;
  providerId?: number;
  coverage?: Coverage;
  problem?: string;
}

export function verdict({ league, coverage, problem }: LeagueResult): string {
  if (coverage === undefined) return `FAIL: ${problem ?? 'no data'}`;
  const failed: string[] = [];
  if (coverage.fixtures < MIN_FIXTURES) failed.push(`only ${coverage.fixtures} matches found`);
  for (const key of ['lineups', 'minutes', 'ratings'] as const) {
    if (coverage[key] < THRESHOLDS[key]) failed.push(key);
  }
  if (failed.length > 0) return `FAIL: ${failed.join(', ')}`;
  const notes: string[] = [];
  if (coverage.tackles < 0.9 || coverage.clearances < 0.9) {
    notes.push('turn off the defensive bonus');
  }
  if (league.expectsXg && coverage.xg < 0.9) notes.push('xG missing, use estimates');
  return notes.length > 0 ? `Pass, ${notes.join('; ')}` : 'Pass';
}

export function toMarkdown(results: readonly LeagueResult[], date: string, calls: number): string {
  const percent = (value: number) => `${Math.round(value * 100)}%`;
  const rows = results.map((result) => {
    const c = result.coverage;
    const cells =
      c === undefined
        ? Array<string>(7).fill('–')
        : [
            String(c.fixtures),
            ...[c.lineups, c.minutes, c.ratings, c.tackles, c.clearances, c.xg].map(percent),
          ];
    return `| ${result.league.code} | ${result.providerId ?? '–'} | ${cells.join(' | ')} | ${verdict(result)} |`;
  });
  const passed = results.filter((r) => verdict(r).startsWith('Pass')).length;
  return [
    '# Provider coverage report',
    '',
    `Run on ${date}. ${calls} API calls. **${passed} of ${results.length} leagues pass.**`,
    '',
    'Gate: lineups and minutes at least 95%, ratings at least 90%, 10 finished matches.',
    '',
    '| League | Provider ID | Matches | Lineups | Minutes | Ratings | Tackles | Clearances | xG | Result |',
    '|---|---|---|---|---|---|---|---|---|---|',
    ...rows,
    '',
  ].join('\n');
}
