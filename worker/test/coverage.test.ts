import { describe, expect, it } from 'vitest';
import { CoverageClient, ProviderError } from '../src/coverage/client.ts';
import { launchLeagues } from '../src/coverage/launchLeagues.ts';
import { findLeague, measure, toMarkdown, verdict } from '../src/coverage/report.ts';
import { fixtureSchema, type ProviderFixture, STAT } from '../src/coverage/schema.ts';

/** Invented match in the documented shape. Replace with recorded payloads after the first run. */
function match(
  options: { starters?: number; rated?: boolean; xg?: boolean } = {},
): ProviderFixture {
  const { starters = 11, rated = true, xg = true } = options;
  const lineups = [1, 2].flatMap((team) =>
    Array.from({ length: starters }, (_, i) => ({
      player_id: team * 100 + i,
      team_id: team,
      type_id: 11,
      details: [
        { type_id: STAT.minutes, data: { value: 90 } },
        { type_id: STAT.tackles, data: { value: 1 } },
        { type_id: STAT.clearances, data: { value: 2 } },
        ...(rated ? [{ type_id: STAT.rating, data: { value: '7.1' } }] : []),
      ],
      xglineup: xg ? [{ type_id: STAT.xg, data: { value: 0.03 } }] : [],
    })),
  );
  return fixtureSchema.parse({ id: 1, lineups });
}
const ten = (fixture: ProviderFixture) => Array.from({ length: 10 }, () => fixture);
const league = (code: string) => {
  const found = launchLeagues.find((l) => l.code === code);
  if (found === undefined) throw new Error(code);
  return found;
};

describe('findLeague', () => {
  const available = [
    { id: 1, name: 'Serie A', country: { name: 'Brazil' } },
    { id: 2, name: 'Serie A', country: { name: 'Italy' } },
    { id: 3, name: 'Süper Lig', country: { name: 'Türkiye' } },
  ];
  it('uses the country to separate leagues with the same name', () => {
    expect(findLeague(league('ITA1'), available)?.id).toBe(2);
    expect(findLeague(league('BRA1'), available)?.id).toBe(1);
  });
  it('ignores accents, and does not guess', () => {
    expect(findLeague(league('TUR1'), available)?.id).toBe(3);
    expect(findLeague(league('ESP1'), available)).toBeUndefined();
  });
});

describe('measure and verdict', () => {
  const check = (code: string, fixtures: ProviderFixture[]) =>
    verdict({ league: league(code), coverage: measure(fixtures) });

  it('passes complete data', () => expect(check('ENG1', ten(match()))).toBe('Pass'));
  it('fails incomplete lineups, which also lowers minutes', () =>
    expect(check('ENG1', ten(match({ starters: 10 })))).toBe('FAIL: lineups, minutes'));
  it('fails missing ratings', () =>
    expect(check('ENG1', ten(match({ rated: false })))).toBe('FAIL: ratings'));
  it('notes missing xG only where it was promised', () => {
    expect(check('ENG1', ten(match({ xg: false })))).toBe('Pass, xG missing, use estimates');
    expect(check('EGY1', ten(match({ xg: false })))).toBe('Pass');
  });
  it('fails when there are too few matches', () => {
    expect(check('ENG1', [match()])).toBe('FAIL: only 1 matches found');
    expect(check('ENG1', [])).toContain('only 0 matches');
  });
  it('prints one row per league', () => {
    const text = toMarkdown([{ league: league('ENG1'), problem: 'not in subscription' }], 'x', 1);
    expect(text).toContain('| ENG1 | – |');
    expect(text).toContain('**0 of 1 leagues pass.**');
  });
});

describe('CoverageClient', () => {
  const reply = (status: number, body: unknown = {}) =>
    new Response(JSON.stringify(body), { status });

  it('retries 429, follows pages, and keeps the token out of the URL', async () => {
    const urls: string[] = [];
    const replies = [
      reply(429),
      reply(200, { data: [1], pagination: { has_more: true } }),
      reply(200, { data: [2], pagination: { has_more: false } }),
    ];
    const client = new CoverageClient({
      token: 'secret',
      sleep: () => Promise.resolve(),
      fetch: (url) => {
        urls.push(url);
        return Promise.resolve(replies.shift() ?? reply(500));
      },
    });
    expect(await client.getAll('/leagues', {})).toEqual([1, 2]);
    expect(client.calls).toBe(3);
    expect(urls.join()).not.toContain('secret');
  });

  it('does not retry a refused request', async () => {
    const client = new CoverageClient({ token: 'x', fetch: () => Promise.resolve(reply(403)) });
    await expect(client.getPage('/leagues', {})).rejects.toThrow(ProviderError);
    expect(client.calls).toBe(1);
  });
});

it('lists 30 leagues with unique codes', () => {
  expect(new Set(launchLeagues.map((l) => l.code)).size).toBe(30);
});
